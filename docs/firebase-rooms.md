# Rooms: Firestore signaling and client protocol

Room logic now lives in Dart. There are no Cloud Functions or callable
endpoints. Firestore is a mailbox used to find a peer and exchange WebRTC
connection information. After connection, lobby messages use a reliable,
ordered WebRTC DataChannel named `room-v1`.

## Responsibilities

- `services/room_service.dart`: anonymous sign-in, code reservation/claim,
  Firestore signaling, WebRTC transport, cleanup, and the existing lobby API.
- `services/room_protocol.dart`: small, testable client state machine and JSON
  format. The host coordinates decisions; it need not be the operator.
- `features/lobby_controller.dart` owns the room session and exposes lobby state to `features/lobby.dart`.
- `firestore.rules`: permits only valid membership and signaling writes.

The host creates a random six-digit code with a transaction that checks for
collisions. A guest claims the empty guest slot in another transaction. Two
simultaneous guests cannot both claim it. A 128-bit random `session` identifies
that particular connection even if a code is reused later. Both clients sign
in anonymously; use separate browser profiles/private windows to test them.

## Firestore document

```text
rooms/{sixDigitCode}
  version: 1
  session: random 32-character hexadecimal string
  hostUid: creator's authenticated UID
  guestUid: null, then the admitted guest's UID
  createdAt: server timestamp
  expiresAt: timestamp, approximately one hour later
  offer: null, then { type: "offer", sdp: "..." }
  answer: null, then { type: "answer", sdp: "..." }
  hostCandidates: [ { candidate, sdpMid, sdpMLineIndex }, ... ]
  guestCandidates: [ { candidate, sdpMid, sdpMLineIndex }, ... ]
```

These fields describe discovery and signaling, not gameplay. There is no
Firestore `hostRole`, `status`, game timer, puzzle state or start endpoint.
Candidates live inside the document (at most 128 per peer), so deleting the
room does not leave orphan candidate subcollections. SDP is limited to 64 KiB.

The host creates the DataChannel and offer. The guest applies the offer and
publishes an answer. Both apply the other peer's ICE candidates only after
setting their remote description. Snapshot processing is serialized so an
offer cannot be applied twice while an async operation is in progress.

Exact document reads are allowed to authenticated users who know/guess the
code; this is necessary for joining and collision checking. Collection listing
is denied. The six-digit code is an invitation, not a strong secret. Do not
store private gameplay/profile data here. Rules enforce immutable identity and
session, one guest, one SDP per sender, and append-only own ICE candidates.
Only the host can delete the document. Expired rooms reject joins/signaling;
there is no background cleanup job. Existing pre-migration rooms are not valid
version-1 signaling documents; create a new room after upgrading both clients.

## Local room state

`watchRoom()` now emits local room state, combining admitted member IDs and
peer messages. The lobby can keep using the same subscription API:

```dart
final rooms = RoomService();
final connection = await rooms.createRoom(); // guest uses joinRoom(code)
final subscription = rooms.watchRoom(connection.roomId).listen(
  (room) { /* display role and connection state */ },
  onError: (Object error) { /* display error / allow a new connection */ },
);
```

Phases are `waiting → ready → starting → playing`, or `closed` on failure.
A claimed guest slot does not mean ready: the DataChannel must actually open.
A host may choose its role while waiting. Once connected, either player can
request a swap; only the host changes canonical state. The guest's role is
always the opposite of `hostRole`, so the roles cannot accidentally match.

## DataChannel protocol, version 1

Every message is UTF-8 JSON (maximum 2 KiB):

```json
{
  "version": 1,
  "session": "0123456789abcdef0123456789abcdef",
  "type": "state",
  "revision": 2,
  "hostRole": "manual"
}
```

`hostRole` is `defuser` or `manual`. Only the host increments `revision` and
publishes authoritative state. Sender identity comes from the established
peer connection, never a UID supplied in a message. Invalid versions, roles,
sessions, message types and stale states are ignored/rejected.

| Type | Sender → receiver | Meaning |
| --- | --- | --- |
| `hello` | guest → host | DataChannel is open; send current roles |
| `state` | host → guest | Apply current revision and roles; lobby is ready |
| `swap` | guest → host | Ask the host to swap the revision the guest has seen |
| `prepare` | host → guest | Freeze these roles and prepare to start |
| `ack` | guest → host | Confirm this exact prepared revision and role |
| `start` | host → guest | Enter the game with those prepared roles |
| `closed` | either → other | Session is ending |
| `rematch` | guest → host | Guest left the finished game for the lobby |

After a finished game (`game_finished`) both players may return to the lobby on
the same DataChannel (phase `rematch`). When both are back the host publishes
`state` and the room is `ready` again; no Firestore document is involved. A
world bomb is spent by its game, so its locked room offers no rematch.

For a host swap, the host changes its local role, increments revision and sends
`state`. For a guest swap, the guest sends `swap`; if its revision matches, the
host player accepts (new revision) or declines (same revision), and either
answer is a `state`. This avoids replaying stale
swap requests. Role changes cannot be applied while starting or playing.

## Start and deletion

1. Host presses COMEÇAR. A connected guest is required.
2. Host freezes the roles, increments revision and sends `prepare`.
3. Guest stores the prepared roles, detaches its Firestore listener and sends
   `ack` for that revision. It does not enter the game yet.
4. Host waits up to 10 seconds for matching `ack`, detaches its listener and
   deletes the Firestore signaling document with a session-checked transaction.
5. Host sends `start`. Both enter the screen corresponding to their local role.

Deleting a room by itself never means start. Only a valid `start` following
`prepare` does. If acknowledgement/deletion fails, the host reports failure
and restores lobby state. The guest times out if start never arrives. As with
any two-device protocol, a broken connection during the final exchange may
leave one device ahead; failures require a new room rather than claiming both
started successfully.

## Profiles and voice

Each device reads its local profile from SharedPreferences. When the channel
opens, each peer sends a session-scoped game `command` with `command: profile`,
the display name and an optional base64-encoded 64 × 64 PNG thumbnail.
The lobby uses membership IDs to place the two profiles. A display name is
never proof of identity. Photos and names are not written to the signaling
document. Missing photos use a generic avatar.

Audio travels on WebRTC media tracks. The lobby mute button controls the
local track and the same setting carries into gameplay. The manual can
restore jammed communications through its terminal. The operator measures
incoming audio locally for the silence challenge.

## Gameplay and reconnection

The lobby hands its live connection to `PeerSession`. The operator runs
`BombEngine` in a Dart isolate. `GameController` sends timer snapshots about
once a second and publishes score changes immediately. The manual ignores
stale snapshots. Drawing strokes travel separately at most every 100 ms
during drawing, with a final update on completion.

During a match the host can restart ICE using `reconnects/{session}` after
the original room document is deleted. The recovery window lasts 30 seconds.
Both apps must remain alive. If recovery fails, the game reports a lost
connection. See [architecture](architecture.md) for the heartbeat rules.

A normal match retains the connection for a possible rematch. A world match
returns players to the map. Closing a host lobby removes its mailbox.
A guest leaving ends the session. Create a fresh room for a different peer.

## Connectivity

STUN helps find routes; TURN is needed when direct connectivity fails. The app
accepts `WEBRTC_STUN_URL` (defaults to Google's public STUN), `WEBRTC_TURN_URL`,
`WEBRTC_TURN_USERNAME`, and `WEBRTC_TURN_CREDENTIAL` as Dart defines. No TURN
service is provisioned. Use only temporary/scoped TURN credentials for testing;
Dart defines are compiled into the app and cannot hide provider secrets.
Firestore/Auth can run on Spark within quotas; TURN is a separate service.

## Open-world bombs

The MUNDO screen (`features/world/`) uses `services/bomb_service.dart` and
the phone's GPS (`geolocator`). Bombs are ordinary Firestore documents:

```text
bombs/{uid}_{0..2}      one of three slots per player, which caps live bombs
  lat, lng, geohash     position; geohash (9 chars) powers nearby queries
  plantedBy             planter's UID
  status                armed | claimed | defused | exploded
  active                false once defused or exploded
  claimedBy, claimedAt  current claim; the lease lasts 10 minutes
  createdAt             server timestamp; default lifetime is 3 days
  lifetimeSeconds       lifetime frozen when planted (default 259200)
  roundId               unique planting ID, retained until the slot is reused
  resolvedBy, resolvedAt  set when defused or exploded
```

A player within 50 m claims a bomb (a transaction checks it is free), then
the lobby opens in bomb mode: it creates an ordinary room automatically, the
claimer hosts as operator and roles are locked (`RoomService.rolesLocked`).
The manual joins with the code as usual. When `BombPage` ends, the host
records `defused` or `exploded`; leaving the lobby before starting re-arms the
bomb. Rules enforce slots, server-timestamped lifetimes, one claimer per
lease, and that only the claimer resolves. The 50 m radius is checked only on
the client, since rules cannot see GPS. Nearby bombs are read with geohash
range queries over the cell and its neighbours, which need the composite
index in `firestore.indexes.json` (deployed with the rules).

## World points and timed explosions

The radar shows a Firestore-backed score: **5 points** for the operator who
successfully defuses a world bomb, **10 points** for the planter when it
explodes (failed game or lifetime expiry). Abandonment gives no points and
re-arms the bomb. A deadline reached during a game takes precedence over a
late defuse/abandon result. Normal lobby games do not award world points.

Resolution and an immutable `worldRewards/{roundId}` receipt are written in
one transaction. Rules check the beneficiary, amount and outcome against the
bomb transition. A receipt cannot be changed or awarded twice; replacing a
slot uses a new `roundId` and preserves previous rewards. Points are the sum
of receipts whose `recipient` is the current authenticated UID. Anonymous
identity is retained on the installation; reinstalling/clearing app data can
lose access to that identity. As before, the operator's game outcome is
trusted: rules cannot run the local puzzle engine or verify GPS.

Bomb lifetime defaults to **259200 seconds (3 days)**. For testing, use the
Firestore Console (or Emulator UI) to create `settings/world` with the integer
field `bombLifetimeSeconds: 60`. All clients and rules read this same value;
players cannot edit it through the app. Allowed values are 1–2592000 seconds.
Remove the document to restore the default. Changes apply **only to newly
planted bombs**; each bomb stores its original lifetime. Legacy bombs without
`lifetimeSeconds` use the three-day default and can be settled once.

The radar checks expiry every five seconds, observing the player's own bombs
even if they have moved away, plus nearby bombs. Expired bombs leave the radar
and cannot be claimed. Their rewards are settled while radar is open, on next
opening it, or before replacing an expired planting slot. No scheduled backend
is deployed: expiry is logical at the deadline, but if everyone is offline,
the terminal write and point credit wait for the next settlement. An expired
slot cannot be overwritten until its explosion has been credited.

Deploy `firestore.rules` with the app update; old clients cannot plant the new
schema or resolve bombs without a reward receipt. The new queries use default
single-field indexes and require no additional composite indexes.

## Checks

Dart protocol/game tests, from `what_did_you_press/`:

```bash
flutter test
flutter analyze
```

Firestore rule tests, from the repository root:

```bash
npm --prefix tools/firebase-tests ci
firebase emulators:exec --project demo-wdyp-signaling --only firestore 'npm --prefix tools/firebase-tests test'
```

These test claims, unauthorized writes, signaling ownership, expiration,
protocol revisions, frozen roles and start ordering. `bombs.test.mjs` covers
bomb slots, claims, leases and resolution. Test two real browser
profiles/devices for network reachability and relay requirements too.

A real-browser smoke entry point is available at
`what_did_you_press/integration_test/room_web_smoke.dart`. It uses an isolated
`demo-wdyp-signaling` project with Auth on 9199 and Firestore on 8180. Build
with `flutter build web --debug --target integration_test/room_web_smoke.dart`,
serve `build/web` on localhost, and inspect `globalThis.roomSmokeResult` in the
browser console. It creates two independent Firebase app identities, opens real
peer connections, swaps roles both ways, starts, and verifies mailbox deletion.
It is a test entry point, not the normal app. Do not run database-clearing rule
tests concurrently against the same demo project.
