import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:what_did_you_press/features/game/sound_meter.dart';
import '../tool/voice_preview.dart' as preview;

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('operator opens with a centered looping meter', (tester) async {
    await tester.pumpWidget(preview.voicePreview(manual: false));
    await tester.pump();
    expect(find.text('AVISA O MANUAL'), findsOneWidget);
    expect(
      tester.getCenter(find.byType(SoundMeter)),
      tester.getCenter(find.byType(Scaffold)),
    );
    for (final seconds in [3, 2, 1]) {
      expect(find.text('$seconds s'), findsOneWidget);
      expect(
        tester.widget<SoundMeter>(find.byType(SoundMeter)).reading!.armed,
        isFalse,
      );
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('10 s'), findsOneWidget);
    expect(
      tester.widget<SoundMeter>(find.byType(SoundMeter)).reading!.armed,
      isTrue,
    );
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('manual can restore voice through the terminal', (tester) async {
    await tester.pumpWidget(preview.voicePreview(manual: true));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.mic_off), findsOneWidget);
    await tester.tap(find.byTooltip('Abrir terminal'));
    await tester.pumpAndSettle();
    expect(find.text('Contramedida: voz --repor'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'voz --repor');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.mic), findsOneWidget);
  });
}
