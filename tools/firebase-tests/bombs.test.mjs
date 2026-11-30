import {readFile} from 'node:fs/promises';
import {randomUUID} from 'node:crypto';
import {after, before, beforeEach, test} from 'node:test';
import {initializeTestEnvironment, assertFails, assertSucceeds}
  from '@firebase/rules-unit-testing';
import {doc, setDoc, updateDoc, deleteDoc, collection, getDocs, query, where,
  serverTimestamp, Timestamp, getDoc, writeBatch} from 'firebase/firestore';

// Each helper mirrors a write made by lib/services/bomb_service.dart.
let env;
before(async () => {
  if (!process.env.FIRESTORE_EMULATOR_HOST) throw Error('Use the emulator');
  const [host, port] = process.env.FIRESTORE_EMULATOR_HOST.split(':');
  env = await initializeTestEnvironment({projectId: 'demo-wdyp-bombs', firestore: {
    host, port: Number(port),
    rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8'),
  }});
});
beforeEach(async () => env.clearFirestore());
after(async () => env?.cleanup());

const GEOHASH = 'eycs0p8eu';
const LONG_AGO = Timestamp.fromMillis(0);
const db = (uid) => uid ? env.authenticatedContext(uid).firestore()
  : env.unauthenticatedContext().firestore();
const ref = (uid, id = 'planter_0') => doc(db(uid), 'bombs', id);
const data = (uid, overrides = {}) => ({lat: 38.7569, lng: -9.1569,
  geohash: GEOHASH, plantedBy: uid, status: 'armed', active: true,
  claimedBy: null, claimedAt: null, createdAt: serverTimestamp(),
  lifetimeSeconds: 259200, roundId: randomUUID().replaceAll('-', ''), ...overrides});
const plant = (uid, slot = 0, value = data(uid)) =>
  setDoc(ref(uid, `${uid}_${slot}`), value);
const claim = (uid, extra = {}) => updateDoc(ref(uid), {status: 'claimed',
  claimedBy: uid, claimedAt: serverTimestamp(), ...extra});
const abandon = (uid) => updateDoc(ref(uid), {status: 'armed', claimedBy: null,
  claimedAt: null});
const resolve = async (uid, status, extra = {}) => {
  const firestore = db(uid);
  const bombRef = doc(firestore, 'bombs', 'planter_0');
  const bomb = (await getDoc(bombRef)).data();
  const batch = writeBatch(firestore);
  batch.update(bombRef, {status, active: false, resolvedBy: uid,
    resolvedAt: serverTimestamp(), ...extra});
  batch.set(doc(firestore, 'worldRewards', bomb.roundId ?? 'planter_0'), {
    bombId: 'planter_0', recipient: status === 'defused' ? uid : bomb.plantedBy,
    points: status === 'defused' ? 5 : 10, outcome: status,
    createdAt: serverTimestamp(),
  });
  return batch.commit();
};
const age = (fields) => env.withSecurityRulesDisabled((context) =>
  updateDoc(doc(context.firestore(), 'bombs', 'planter_0'), fields));

test('players plant only valid bombs in their three slots', async () => {
  await assertFails(setDoc(ref(null), data('planter')));
  await assertFails(setDoc(ref('other'), data('other')));
  await assertFails(plant('planter', 3));
  await assertFails(plant('planter', 0, data('planter', {lat: 91})));
  await assertFails(plant('planter', 0, data('planter', {geohash: 'aaaaaaaaa'})));
  await assertFails(plant('planter', 0, data('planter', {status: 'claimed'})));
  await assertFails(plant('planter', 0, data('planter', {createdAt: Timestamp.now()})));
  await assertFails(plant('planter', 0, data('planter', {roomId: null})));
  for (const slot of [0, 1, 2]) await assertSucceeds(plant('planter', slot));
});

test('a slot is reused only after its bomb is gone', async () => {
  await plant('planter');
  await assertFails(plant('planter'));
  await age({createdAt: LONG_AGO});
  await assertFails(plant('planter'));
  await assertSucceeds(resolve('planter', 'exploded'));
  await assertSucceeds(plant('planter'));
  await claim('op');
  await resolve('op', 'defused');
  await assertSucceeds(plant('planter'));
});

test('the map is readable by signed-in players only', async () => {
  await plant('planter');
  const nearby = (uid) => getDocs(query(collection(db(uid), 'bombs'),
    where('active', '==', true),
    where('geohash', '>=', GEOHASH.slice(0, 5)),
    where('geohash', '<', `${GEOHASH.slice(0, 5)}~`)));
  await assertSucceeds(nearby('op'));
  await assertFails(nearby(null));
});

test('one player claims a bomb until the lease expires', async () => {
  await plant('planter');
  await assertFails(claim('planter'));
  await assertFails(claim('op', {claimedAt: Timestamp.now()}));
  await assertFails(claim('op', {lat: 0}));
  await assertSucceeds(claim('op'));
  await assertFails(claim('rival'));
  await age({claimedAt: LONG_AGO});
  await assertSucceeds(claim('rival'));
  await assertFails(resolve('op', 'defused'));
});

test('dead bombs cannot be claimed', async () => {
  await plant('planter');
  await age({createdAt: LONG_AGO});
  await assertFails(claim('op'));
});

test('only the claimer abandons or resolves', async () => {
  await plant('planter');
  await claim('op');
  await assertFails(abandon('rival'));
  await assertSucceeds(abandon('op'));
  await claim('op');
  await assertFails(resolve('rival', 'defused'));
  await assertFails(resolve('op', 'armed'));
  await assertFails(resolve('op', 'defused', {lat: 0}));
  await assertFails(resolve('op', 'defused', {resolvedAt: Timestamp.now()}));
  await assertSucceeds(resolve('op', 'exploded'));
  await assertFails(resolve('op', 'defused'));
  await assertFails(claim('rival'));
});

test('nobody deletes bombs', async () => {
  await plant('planter');
  await assertFails(deleteDoc(ref('planter')));
});


test('defusing awards exactly five points to the operator', async () => {
  await plant('planter');
  const bomb = (await getDoc(ref('op'))).data();
  await claim('op');
  await assertSucceeds(resolve('op', 'defused'));
  const reward = doc(db('op'), 'worldRewards', bomb.roundId);
  const receipt = (await assertSucceeds(getDoc(reward))).data();
  if (receipt.points !== 5 || receipt.recipient !== 'op') throw Error('wrong reward');
  await assertFails(getDoc(doc(db('planter'), 'worldRewards', bomb.roundId)));
  await assertFails(updateDoc(reward, {points: 100}));
  await assertFails(deleteDoc(reward));
  await assertFails(resolve('op', 'defused'));
});

test('explosion awards ten points to the planter, including timed expiry', async () => {
  await plant('planter');
  const bomb = (await getDoc(ref('op'))).data();
  await assertFails(resolve('rival', 'exploded'));
  await age({createdAt: LONG_AGO});
  await assertFails(resolve('op', 'defused'));
  await assertSucceeds(resolve('op', 'exploded'));
  const reward = doc(db('planter'), 'worldRewards', bomb.roundId);
  const receipt = (await assertSucceeds(getDoc(reward))).data();
  if (receipt.points !== 10 || receipt.recipient !== 'planter') throw Error('wrong reward');
  await assertFails(resolve('planter', 'exploded'));
});

test('a reward cannot be forged or omitted from a bomb resolution', async () => {
  await plant('planter');
  const bomb = (await getDoc(ref('op'))).data();
  await claim('op');
  await assertFails(setDoc(doc(db('op'), 'worldRewards', bomb.roundId), {
    bombId: 'planter_0', recipient: 'op', points: 5, outcome: 'defused',
    createdAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(ref('op'), {status: 'defused', active: false,
    resolvedBy: 'op', resolvedAt: serverTimestamp()}));
  const firestore = db('op');
  const batch = writeBatch(firestore);
  batch.update(doc(firestore, 'bombs', 'planter_0'), {status: 'defused', active: false,
    resolvedBy: 'op', resolvedAt: serverTimestamp()});
  batch.set(doc(firestore, 'worldRewards', bomb.roundId), {
    bombId: 'planter_0', recipient: 'op', points: 100, outcome: 'defused',
    createdAt: serverTimestamp(),
  });
  await assertFails(batch.commit());
});

test('reusing a slot preserves the old reward and allows one new reward', async () => {
  await plant('planter');
  const first = (await getDoc(ref('op'))).data();
  await claim('op');
  await resolve('op', 'exploded');
  await assertFails(plant('planter', 0, data('planter', {roundId: first.roundId})));
  await assertSucceeds(plant('planter'));
  await claim('op');
  await resolve('op', 'exploded');
  const rewards = await getDocs(query(collection(db('planter'), 'worldRewards'),
    where('recipient', '==', 'planter')));
  if (rewards.size !== 2) throw Error('lost or duplicated receipt');
});

test('abandonment gives no reward', async () => {
  await plant('planter');
  await claim('op');
  await abandon('op');
  const rewards = await getDocs(query(collection(db('op'), 'worldRewards'),
    where('recipient', '==', 'op')));
  if (rewards.size !== 0) throw Error('abandonment awarded points');
});

test('shared lifetime can be shortened by an admin but never by a player', async () => {
  const settings = doc(db('planter'), 'settings', 'world');
  await assertFails(setDoc(settings, {bombLifetimeSeconds: 30}));
  await env.withSecurityRulesDisabled((context) => setDoc(
    doc(context.firestore(), 'settings', 'world'), {bombLifetimeSeconds: 30}));
  await assertFails(plant('planter'));
  await assertSucceeds(plant('planter', 0, data('planter', {lifetimeSeconds: 30})));
  await age({createdAt: Timestamp.fromMillis(Date.now() - 60000)});
  await assertSucceeds(resolve('planter', 'exploded'));
});

test('legacy bombs without lifetime or round id can expire and award once', async () => {
  await env.withSecurityRulesDisabled((context) => {
    const legacy = data('planter', {createdAt: LONG_AGO});
    delete legacy.lifetimeSeconds;
    delete legacy.roundId;
    return setDoc(doc(context.firestore(), 'bombs', 'planter_0'), legacy);
  });
  await assertSucceeds(resolve('planter', 'exploded'));
  await assertFails(resolve('op', 'exploded'));
  await assertSucceeds(plant('planter'));
});


test('two players settling the same expiration create only one reward', async () => {
  await plant('planter');
  await age({createdAt: LONG_AGO});
  const attempts = await Promise.allSettled([
    resolve('planter', 'exploded'), resolve('op', 'exploded'),
  ]);
  if (attempts.filter((attempt) => attempt.status === 'fulfilled').length !== 1) {
    throw Error('expiration was not awarded exactly once');
  }
  const rewards = await getDocs(query(collection(db('planter'), 'worldRewards'),
    where('recipient', '==', 'planter')));
  if (rewards.size !== 1) throw Error('duplicate reward');
});
