import 'dart:async';
import 'package:what_did_you_press/features/game/result.dart';

import 'package:flutter/material.dart';
import 'package:what_did_you_press/features/game/sound_meter.dart';
import 'package:what_did_you_press/features/manual/book_opening.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:what_did_you_press/core/app_theme.dart';
import 'package:what_did_you_press/core/game_models.dart';
import 'package:what_did_you_press/features/game/bomb_loadout.dart';
import 'package:what_did_you_press/features/manual/manual.dart';
import 'package:what_did_you_press/services/game_protocol.dart';
import 'package:what_did_you_press/services/game_transport.dart';

class _Operator implements GameTransport {
  final _messages = StreamController<GameMessage>.broadcast();
  final loadout = BombLoadout(
    seed: 1,
    modules: [
      for (final type in [ModuleType.gyro, ModuleType.drawing])
        BombModuleState(id: type.name, type: type, variant: 0),
    ],
  );
  int _revision = 0;
  int _timeLeft = 300000;

  @override
  Stream<GameMessage> get gameMessages => _messages.stream;
  @override
  Stream<bool> get linkStatus => const Stream.empty();
  @override
  Future<void> sendGameMessage({
    required String type,
    required int revision,
    Map<String, dynamic> payload = const {},
  }) async {}

  void _send(String type, Map<String, dynamic> payload) => _messages.add(
    GameMessage(
      session: 's',
      type: type,
      revision: _revision++,
      payload: payload,
    ),
  );

  void tick({String? hack}) => _send('snapshot', {
    'timeLeftMs': _timeLeft -= 1000,
    'activeHack': hack,
    'strikes': 0,
    'solvedModules': <int>[],
    'status': 'running',
    'seed': loadout.seed,
    'modules': loadout.toJson(),
  });
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  for (final (status, title) in [
    ('defused', 'DESARMADA'),
    ('exploded', 'BOOM!'),
    ('abandoned', 'PARTIDA ABANDONADA'),
  ]) {
    testWidgets('manual shows shared result over terminal for $status', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final operator = _Operator();
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: ManualPage(transport: operator),
          ),
        ),
      );
      await tester.pumpAndSettle();
      operator.tick();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Abrir terminal'));
      await tester.pumpAndSettle();
      operator._send('ended', {
        'reason': status == 'abandoned' ? 'operator_left' : 'game_finished',
        'status': status,
      });
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      final result = tester.widget<ResultPage>(find.byType(ResultPage));
      expect(result.timeLeft, const Duration(seconds: 299));
      expect(result.strikes, 0);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('only the reader moves the manual, with the index', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final operator = _Operator();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: ManualPage(transport: operator),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await settle();
    operator.tick();
    await settle();
    expect(find.byType(GridView), findsOneWidget);
    await tester.tap(find.text('DESENHO'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 430));
    expect(find.text('DESENHO'), findsOneWidget);
    expect(find.byType(TurnedPages), findsNothing);
    operator.tick();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('—  3  —'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    await settle();
    expect(find.text('DESENHO DO OPERADOR (EM DIRETO)'), findsOneWidget);
    final scroll = find.byType(SingleChildScrollView).first;
    await tester.drag(scroll, const Offset(0, -200));
    await settle();
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
        )
        .position;
    final reading = position.pixels;
    expect(reading, greaterThan(0));
    operator.tick();
    await settle();
    expect(position.pixels, reading);
    expect(find.byType(TurnedPages), findsOneWidget);
    final reader = find.byKey(const ValueKey('manual-reader'));
    await tester.drag(reader, const Offset(-35, 0));
    await tester.pumpAndSettle();
    expect(position.pixels, reading);

    await tester.fling(reader, const Offset(-160, 0), 2500);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('DESENHO'), findsOneWidget);
    expect(find.text('HACKERS'), findsOneWidget);
    expect(find.byType(TurnedPages), findsNothing);
    await tester.flingFrom(
      tester.getCenter(reader),
      const Offset(-160, 0),
      2500,
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('—  4  —'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('HACKERS'), findsOneWidget);
    expect(find.text('3 / 9'), findsOneWidget);
    expect(find.byType(TurnedPages), findsOneWidget);
    await tester.timedDrag(
      reader,
      const Offset(-150, 0),
      const Duration(milliseconds: 800),
    );
    await tester.pumpAndSettle();
    expect(find.text('BÚSSOLA'), findsOneWidget);
    await tester.fling(reader, const Offset(160, 0), 1800);
    await tester.pumpAndSettle();
    expect(find.text('3 / 9'), findsOneWidget);
    await tester.tap(find.byTooltip('Voltar ao índice'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('—  4  —'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(BookOpening), findsNothing);
    await tester.tap(find.text("DESENHO"));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(BookOpening), findsNothing);
    expect(find.byType(GridView), findsOneWidget);

    operator.tick(hack: 'silence');
    await settle();
    expect(find.byType(SoundMeter), findsNothing);
    expect(find.textContaining('sensor de som'), findsNothing);
    await tester.tap(find.byTooltip('Abrir terminal'));
    await settle();
    expect(find.byType(SoundMeter), findsNothing);
    expect(find.textContaining('sensor de som'), findsNothing);
    operator.tick();
    await settle();
    operator.tick(hack: 'flash');
    await settle();
    expect(find.byType(SoundMeter), findsNothing);
    expect(find.text('Contramedida: bloquear --ecra'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'bloquear --ecra');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(seconds: 1));
    await settle();
    expect(find.textContaining('ATAQUE HACKER'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
