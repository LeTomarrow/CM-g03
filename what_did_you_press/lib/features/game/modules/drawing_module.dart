import 'package:flutter/material.dart';
import 'package:what_did_you_press/core/app_theme.dart';
import 'package:what_did_you_press/core/drawing.dart';
import 'package:what_did_you_press/core/game_models.dart';
import 'package:what_did_you_press/core/manual_data.dart';
import 'package:what_did_you_press/features/game/modules/module_frame.dart';

class DrawingModulePage extends StatefulWidget {
  const DrawingModulePage({
    super.key,
    this.variant = 0,
    this.onDrawingChanged,
    this.onDrawingCompleted,
  });

  /// How long a finished stroke stays visible to the operator.
  static const inkFade = Duration(milliseconds: 800);

  final int variant;
  final ValueChanged<List<Stroke>>? onDrawingChanged;
  final ValueChanged<List<Stroke>>? onDrawingCompleted;

  @override
  State<DrawingModulePage> createState() => _DrawingModulePageState();
}

class _DrawingModulePageState extends State<DrawingModulePage> {
  late final _puzzle = drawingPuzzle(widget.variant);
  int? _selected;

  @override
  void initState() {
    super.initState();
    liveDrawing.value = [];
    widget.onDrawingChanged?.call(const []);
  }

  void _confirm() {
    if (_selected == null) return;
    Navigator.of(
      context,
    ).pop(_selected == _puzzle.glyph.rule.solve(_puzzle.wires));
  }

  Widget _buildWire(int index) {
    final wire = _puzzle.wires[index];
    final isSelected = index == _selected;

    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selected = index),
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: wire.color.withValues(alpha: isSelected ? 1 : 0.3),
            border: Border.all(
              color: isSelected ? AppColors.textPrimary : Colors.transparent,
              width: 2,
            ),
          ),
          child: Text(
            wire.label,
            style: TextStyle(
              color: isSelected ? AppColors.background : AppColors.textPrimary,
              fontSize: 11,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ModuleFrame(
      type: ModuleType.drawing,
      subtitle: 'Desenha o símbolo para o manual e corta o fio indicado.',
      onConfirm: _confirm,
      // Wires are pinned above the confirm button, so they are always on
      // screen however tall the drawing pad gets.
      action: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'FIOS',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < _puzzle.wires.length; i++) ...[
                _buildWire(i),
                if (i != _puzzle.wires.length - 1) const SizedBox(width: 8),
              ],
            ],
          ),
        ],
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: glowingCardDecoration(
            glowColor: AppColors.neonPurple.withValues(alpha: 0.18),
            borderColor: AppColors.neonPurple.withValues(alpha: 0.5),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 64,
                child: DrawingView(
                  strokes: _puzzle.glyph.lines,
                  color: AppColors.neonPurple,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Desenha este símbolo. O traço apaga-se logo: só o teu '
                  'parceiro vê o desenho completo. Corta o fio que ele indicar.',
                  style: TextStyle(color: AppColors.textSecondary, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Capped so the pad never pushes the page into scrolling on a
        // normal phone; Center lets AspectRatio shrink its width to match.
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 260),
            child: DrawingPad(
              color: AppColors.neonPurple,
              inkFade: DrawingModulePage.inkFade,
              onChanged: (strokes) {
                liveDrawing.value = strokes;
                widget.onDrawingChanged?.call(strokes);
              },
              onStrokeEnd: widget.onDrawingCompleted,
            ),
          ),
        ),
      ],
    );
  }
}
