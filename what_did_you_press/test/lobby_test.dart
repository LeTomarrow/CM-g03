import 'dart:async';
import 'package:what_did_you_press/core/player_profile.dart';
import 'package:what_did_you_press/core/player_avatar.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:what_did_you_press/core/app_theme.dart';
import 'package:what_did_you_press/core/game_models.dart';
import 'package:what_did_you_press/core/widgets.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:what_did_you_press/features/game/peer_session.dart';
import 'package:what_did_you_press/features/game/result.dart';
import 'package:what_did_you_press/features/lobby.dart';
import 'package:what_did_you_press/services/room_service.dart';
import 'package:what_did_you_press/services/service_providers.dart';

Widget _lobby(FakeRooms rooms) => ProviderScope(
  overrides: [roomServiceFactoryProvider.overrideWithValue(() => rooms)],
  child: MaterialApp(theme: AppTheme.darkTheme, home: const LobbyPage()),
);

class FakeRooms implements RoomService {
  @override
  bool muted = false;

  @override
  void setMuted(bool value) => muted = value;

  @override
  Object? get closeReason => null;

  FakeRooms(this.uid);
  final String uid;
  final events = StreamController<Room?>.broadcast();
  int closes = 0;
  String status = 'ready';
  String? guestUid = 'guest';
  bool swapRequested = false;
  final answers = <bool>[];

  @override
  Future<void> answerSwap(String roomId, {required bool accept}) async =>
      answers.add(accept);

  @override
  bool get canRematch => status == 'playing';
  @override
  RoomConnection rematch() {
    status = 'rematch';
    return const RoomConnection(roomId: '123456', code: '123456');
  }

  Room state(String status) => Room(
    id: '123456',
    code: '123456',
    hostUid: 'host',
    guestUid: guestUid,
    status: status,
    expiresAt: DateTime(2099),
    localProfile: const PlayerProfile('Ana'),
    remoteProfile: const PlayerProfile('Rui'),
    hostRole: PlayerRole.defuser,
    swapRequested: swapRequested,
  );

  @override
  String get currentUserId => uid;
  @override
  Future<RoomConnection> createRoom() async =>
      const RoomConnection(roomId: '123456', code: '123456');
  @override
  Future<RoomConnection> joinRoom(String code) => createRoom();
  @override
  Stream<Room?> watchRoom(String id) => Stream<Room?>.multi((controller) {
    controller.add(state(status));
    final subscription = events.stream.listen(controller.add);
    controller.onCancel = subscription.cancel;
  });

  @override
  Future<void> close() async {
    closes++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('world results show both players side by side', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ResultPage(
          defused: true,
          timeLeft: Duration(seconds: 20),
          strikes: 1,
          world: true,
          operatorProfile: PlayerProfile('Ana'),
          manualProfile: PlayerProfile('Rui'),
        ),
      ),
    );
    final avatars = find.byType(PlayerAvatar);
    expect(avatars, findsNWidgets(2));
    expect(
      tester.getCenter(avatars.first).dy,
      tester.getCenter(avatars.last).dy,
    );
    expect(
      tester.getCenter(find.text('Ana')).dx,
      lessThan(tester.getCenter(find.text('Rui')).dx),
    );
    expect(find.text('VOLTAR AO MAPA'), findsOneWidget);
  });

  testWidgets('lobby mic controls the connected room', (tester) async {
    final rooms = FakeRooms('guest');
    await tester.pumpWidget(_lobby(rooms));
    expect(find.byIcon(Icons.mic), findsNothing);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.ensureVisible(find.text('ENTRAR'));
    await tester.tap(find.text('ENTRAR'));
    await tester.pumpAndSettle();
    expect(find.text('Ana (tu)'), findsOneWidget);
    expect(find.text('Rui'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Rui')).dy,
      lessThan(tester.getTopLeft(find.text('Ana (tu)')).dy),
    );
    expect(find.byType(PlayerAvatar), findsNWidgets(2));
    await tester.tap(find.byTooltip('Silenciar microfone'));
    await tester.pump();
    expect(rooms.muted, isTrue);
    expect(find.byIcon(Icons.mic_off), findsOneWidget);
    await tester.tap(find.byTooltip('Ativar microfone'));
    await tester.pump();
    expect(rooms.muted, isFalse);
  });

  testWidgets('remote host closure clears guest lobby and shows one modal', (
    tester,
  ) async {
    final rooms = FakeRooms('guest');
    await tester.pumpWidget(_lobby(rooms));
    await tester.enterText(find.byType(TextField), '123456');
    await tester.ensureVisible(find.text('ENTRAR'));
    await tester.tap(find.text('ENTRAR'));
    await tester.pumpAndSettle();
    expect(find.text('123456'), findsOneWidget);

    // The DataChannel emits closed without a separate error. This previously
    // left the guest's room and create/join buttons stuck in the active state.
    rooms.events.add(rooms.state('closed'));
    await tester.pumpAndSettle();
    expect(find.text('SALA ENCERRADA'), findsOneWidget);
    expect(find.textContaining('O anfitrião encerrou'), findsOneWidget);
    expect(find.text('------'), findsOneWidget);
    expect(find.text('123456'), findsNothing);
    expect(rooms.closes, greaterThanOrEqualTo(2));
    await tester.tap(find.text('ENTENDIDO'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('ENTRAR'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await rooms.events.close();
  });

  testWidgets('host close uses the shared menu button and resets its lobby', (
    tester,
  ) async {
    final rooms = FakeRooms('host');
    await tester.pumpWidget(_lobby(rooms));
    await tester.ensureVisible(find.text('CRIAR'));
    await tester.tap(find.text('CRIAR'));
    await tester.pumpAndSettle();
    final button = find.widgetWithText(MenuButton, 'ENCERRAR SALA');
    expect(button, findsOneWidget);
    expect(tester.widget<MenuButton>(button).color, AppColors.danger);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('------'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await rooms.events.close();
  });

  testWidgets('the host invites by QR code until a guest joins', (
    tester,
  ) async {
    final rooms = FakeRooms('host')..guestUid = null;
    await tester.pumpWidget(_lobby(rooms));
    await tester.ensureVisible(find.text('CRIAR'));
    await tester.tap(find.text('CRIAR'));
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    rooms.guestUid = 'guest';
    rooms.events.add(rooms.state('ready'));
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await rooms.events.close();
  });

  Future<void> pumpResult(WidgetTester tester, FakeRooms rooms) {
    final session = PeerSession(
      service: rooms,
      roomId: '123456',
      role: PlayerRole.defuser,
    );
    return tester.pumpWidget(
      ProviderScope(
        overrides: [
          roomServiceFactoryProvider.overrideWithValue(
            () => FakeRooms('unused'),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: PeerSessionOwner(
            session: session,
            child: ResultPage(
              defused: true,
              timeLeft: const Duration(seconds: 30),
              strikes: 0,
              session: session,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('playing again returns to the lobby on the open connection', (
    tester,
  ) async {
    final rooms = FakeRooms('host')..status = 'playing';
    await pumpResult(tester, rooms);
    await tester.pumpAndSettle();
    await tester.tap(find.text('JOGAR NOVAMENTE'));
    await tester.pumpAndSettle();
    expect(find.text('À ESPERA QUE O PARCEIRO VOLTE AO LOBBY'), findsOneWidget);
    expect(find.text('123456'), findsOneWidget);
    expect(rooms.closes, 0);
    // Leaving the lobby is what ends the connection.
    await tester.pumpWidget(const SizedBox());
    expect(rooms.closes, 1);
    await rooms.events.close();
  });

  testWidgets('the result offers a new room once the partner left', (
    tester,
  ) async {
    final rooms = FakeRooms('host')..status = 'playing';
    await pumpResult(tester, rooms);
    await tester.pumpAndSettle();
    rooms.status = 'closed';
    rooms.events.add(rooms.state('closed'));
    await tester.pumpAndSettle();
    expect(find.text('JOGAR NOVAMENTE'), findsNothing);
    expect(find.text('NOVA SALA'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(rooms.closes, 1);
    await rooms.events.close();
  });

  testWidgets('only the host is asked to accept a role swap', (tester) async {
    for (final uid in ['host', 'guest']) {
      final rooms = FakeRooms(uid)..swapRequested = true;
      await tester.pumpWidget(_lobby(rooms));
      await tester.ensureVisible(find.text('CRIAR'));
      await tester.tap(find.text('CRIAR'));
      await tester.pumpAndSettle();
      if (uid == 'host') {
        await tester.ensureVisible(find.text('RECUSAR'));
        await tester.tap(find.text('RECUSAR'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('ACEITAR'));
        await tester.pumpAndSettle();
        expect(rooms.answers, [false, true]);
      } else {
        expect(find.text('ACEITAR'), findsNothing);
        expect(find.textContaining('À espera que o anfitrião'), findsOneWidget);
        final ask = find.widgetWithText(MenuButton, 'PEDIR TROCA');
        expect(tester.widget<MenuButton>(ask).enabled, isFalse);
      }
      await tester.pumpWidget(const SizedBox());
      await rooms.events.close();
    }
  });
}
