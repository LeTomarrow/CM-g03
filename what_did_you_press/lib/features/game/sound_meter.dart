import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:what_did_you_press/core/manual_data.dart';
import 'package:what_did_you_press/features/game/game_controller.dart';
import 'package:what_did_you_press/core/app_theme.dart';
import 'package:what_did_you_press/features/game/silence_challenge.dart';

/// Keep the route mounted and centre the meter independently of its scroll position.
class SoundMeterOverlay extends ConsumerWidget {
  const SoundMeterOverlay({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(
      gameControllerProvider.select((game) => game.hack == HackType.silence),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (active && ModalRoute.isCurrentOf(context) != false)
          IgnorePointer(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Material(
                    elevation: 12,
                    child: SoundMeter(
                      reading: ref.watch(
                        gameControllerProvider.select((game) => game.sound),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class SoundMeter extends StatelessWidget {
  const SoundMeter({super.key, required this.reading});

  final SoundReading? reading;

  static Color _zone(double db) => db > SilenceChallenge.limitDb
      ? AppColors.led
      : db >= SilenceChallenge.warningDb
      ? AppColors.amber
      : AppColors.success;

  @override
  Widget build(BuildContext context) {
    final sample = reading;
    final db = sample?.db ?? SilenceChallenge.floorDb.toDouble();
    final color = _zone(db);
    final label = switch (sample) {
      null => 'A VERIFICAR SOM',
      SoundReading(armed: false) => 'AVISA O MANUAL',
      _ when sample.exceeded => 'LIMITE EXCEDIDO',
      _ when db >= SilenceChallenge.warningDb => 'BAIXA O SOM',
      _ => 'SILÊNCIO NO MANUAL',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(left: BorderSide(color: color, width: 4)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.graphic_eq, size: 20, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                ),
              ),
              if (sample != null) ...[
                Text(
                  '${db.toStringAsFixed(1)} dBFS',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${sample.seconds} s',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          _LevelBar(db: db),
          const SizedBox(height: 5),
          const SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Text(
                  'Aviso · ${SilenceChallenge.warningDb} dBFS',
                  style: TextStyle(color: AppColors.amber, fontSize: 12),
                ),
                Text(
                  'Explosão > ${SilenceChallenge.limitDb} dBFS',
                  style: TextStyle(color: Color(0xffff887d), fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LevelBar extends StatelessWidget {
  const _LevelBar({required this.db});
  final double db;

  @override
  Widget build(BuildContext context) => Row(
    children: List.generate(40, (i) {
      final level = SilenceChallenge.floorDb * (1 - (i + .5) / 40);
      final tint = SoundMeter._zone(level);
      return Expanded(
        child: Container(
          height: 15,
          margin: const EdgeInsets.symmetric(horizontal: 1),
          color: tint.withValues(alpha: db >= level ? 1 : .22),
        ),
      );
    }),
  );
}
