import 'dart:async';

import 'package:flutter/material.dart';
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

  void tick() => _send('snapshot', {
    'timeLeftMs': _timeLeft -= 1000,
    'strikes': 0,
    'solvedModules': <int>[],
    'status': 'running',
    'seed': loadout.seed,
    'modules': loadout.toJson(),
  });

  void open(int? index) => _send('command', {
    'command': 'module_focus',
    'moduleIndex': index,
    'source': 'defuser',
  });
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('the manual follows the operator without fighting the reader', (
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

    double offset() => tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;

    await settle();
    operator.tick();
    await settle();

    // A section far below the screen is reached.
    operator.open(1);
    await settle();
    final focused = offset();
    expect(focused, greaterThan(600));

    // Reading further down survives the once-per-second snapshots.
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -300),
    );
    await settle();
    final reading = offset();
    expect(reading, greaterThan(focused));
    operator.tick();
    await settle();
    operator.tick();
    await settle();
    expect(offset(), reading);

    // Opening another module, or this one again, still moves the manual.
    operator.open(0);
    await settle();
    expect(offset(), lessThan(focused));
    operator.open(null);
    operator.open(1);
    await settle();
    expect(offset(), closeTo(focused, 1));

    await tester.pumpWidget(const SizedBox());
  });
}
