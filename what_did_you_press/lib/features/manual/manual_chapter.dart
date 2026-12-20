import 'package:flutter/material.dart';
import 'package:what_did_you_press/features/manual/stitched_paper.dart';
import 'package:what_did_you_press/core/drawing.dart';
import 'package:what_did_you_press/core/game_models.dart';
import 'package:what_did_you_press/core/manual_data.dart';

const _ink = Color(0xff30271f);

class ManualChapter extends StatelessWidget {
  const ManualChapter({super.key, required this.type});
  final ModuleType? type;

  Widget _buildRow(String left, String right) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(left, style: TextStyle(color: _ink)),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              right,
              textAlign: TextAlign.end,
              style: TextStyle(color: const Color(0xff793811)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGlyph(Glyph glyph) {
    final color = switch (glyph.rule.color) {
      WireColor.red => const Color(0xff982823),
      WireColor.blue => const Color(0xff174e80),
      WireColor.green => const Color(0xff235c38),
      WireColor.yellow => const Color(0xff815005),
      null => _ink,
    };
    return StitchedPaper(
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: DrawingView(strokes: glyph.lines, color: _ink),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              glyph.rule.label,
              style: TextStyle(color: color, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildText(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(text, style: TextStyle(color: _ink, height: 1.5)),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: switch (type) {
      ModuleType.gyro => [
        _buildText(
          'Com o telemóvel na vertical, roda-o até ao ângulo indicado.',
        ),
        _buildText(
          'Pede ao operador os quatro símbolos, da esquerda '
          'para a direita, e calcula o ângulo:',
        ),
        for (int i = 0; i < angleRules.length; i++)
          _buildText('${i + 1}. ${angleRules[i]}'),
      ],
      ModuleType.compass => [
        _buildText(
          'Pede ao operador os quatro números e descobre para '
          'que ponto cardeal deve virar o telemóvel:',
        ),
        for (int i = 0; i < compassRules.length; i++)
          _buildText('${i + 1}. ${compassRules[i]}'),
      ],
      ModuleType.morse => [
        _buildText('Descodifica a palavra e indica a frequência.'),
        for (final entry in morseFrequencies.entries)
          _buildRow(entry.key, entry.value),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            for (final entry in morseCode.entries)
              Text(
                '${entry.key} ${entry.value}',
                style: TextStyle(color: _ink),
              ),
          ],
        ),
      ],
      ModuleType.symbols => [
        for (int i = 0; i < symbolRules.length; i++)
          _buildText('${i + 1}. ${symbolRules[i]}'),
      ],
      ModuleType.arPanels => [
        _buildText(
          'Módulo de realidade aumentada: o operador vê 8 '
          'painéis à volta dele, através da câmara.',
        ),
        for (int i = 0; i < arPanelRules.length; i++)
          _buildText('${i + 1}. ${arPanelRules[i]}'),
      ],
      ModuleType.arDetector => [
        _buildText(
          'Módulo de realidade aumentada: uma peça está '
          'escondida algures à volta do operador.',
        ),
        for (int i = 0; i < arDetectorRules.length; i++)
          _buildText('${i + 1}. ${arDetectorRules[i]}'),
      ],
      ModuleType.switches => [
        _buildText(
          'Pede ao operador a cor e a posição inicial de cada '
          'interruptor, da esquerda para a direita.',
        ),
        for (int i = 0; i < switchRules.length; i++)
          _buildText(i == 0 ? switchRules[i] : '$i. ${switchRules[i]}'),
      ],
      ModuleType.drawing => [
        _buildText(
          'O operador desenha o símbolo que vê, mas não vê o '
          'próprio traço. Encontra-o abaixo — os símbolos de '
          'cada família só diferem num pormenor — e diz-lhe que '
          'fio cortar. Os fios dele estão por uma ordem '
          'aleatória: pede-lha quando a regra depende da posição.',
        ),
        _buildText(wireRulesNote),
        const SizedBox(height: 12),
        Text('DESENHO DO OPERADOR (EM DIRETO)', style: TextStyle(color: _ink)),
        const SizedBox(height: 8),
        StitchedPaper(
          child: ValueListenableBuilder<List<Stroke>>(
            valueListenable: liveDrawing,
            builder: (context, strokes, _) =>
                DrawingView(strokes: strokes, color: const Color(0xff542875)),
          ),
        ),
        const SizedBox(height: 16),
        for (final glyph in glyphs) _buildGlyph(glyph),
      ],
      null => [
        for (final type in HackType.values)
          _buildRow(type.symptom, type.command),
        const SizedBox(height: 12),
        _buildText(
          'Com o sensor de som, mantém o silêncio até a contagem terminar. '
          'Nos restantes ataques abre o terminal (ícone no topo) e '
          'escreve "analisar": diz-te o ataque e o comando que '
          'o trava. No apagão mostra a senha cifrada e quantas '
          'letras andar para a frente no alfabeto (ex.: andar '
          '2: B passa a D, Z passa a B).',
        ),
      ],
    },
  );
}
