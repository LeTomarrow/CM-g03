import 'package:flutter/material.dart';
import 'package:what_did_you_press/core/app_theme.dart';
import 'package:what_did_you_press/features/game/silence_challenge.dart';
import 'package:what_did_you_press/features/game/sound_meter.dart';

void main() => runApp(
  MaterialApp(
    theme: AppTheme.darkTheme,
    debugShowCheckedModeBanner: false,
    home: const SoundMeterPreview(),
  ),
);

class SoundMeterPreview extends StatefulWidget {
  const SoundMeterPreview({super.key});
  @override
  State<SoundMeterPreview> createState() => _SoundMeterPreviewState();
}

class _SoundMeterPreviewState extends State<SoundMeterPreview> {
  double _db = -23;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('SENSOR DE SOM')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          const Text(
            'NÍVEL SIMULADO',
            style: TextStyle(
              color: AppColors.textSecondary,
              letterSpacing: 1.5,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 12),
          SoundMeter(reading: SoundReading(_db, 7, true)),
          Slider(
            min: -60,
            max: 0,
            divisions: 120,
            value: _db,
            onChanged: (v) => setState(() => _db = v),
          ),
          const SizedBox(height: 18),
          const Text(
            'ESTADOS DO SENSOR',
            style: TextStyle(
              color: AppColors.textSecondary,
              letterSpacing: 1.5,
              fontSize: 12,
            ),
          ),
          for (final sample in const [
            SoundReading(-49, 2, false),
            SoundReading(-39, 9, true),
            SoundReading(-12, 4, true),
          ]) ...[const SizedBox(height: 12), SoundMeter(reading: sample)],
        ],
      ),
    ),
  );
}
