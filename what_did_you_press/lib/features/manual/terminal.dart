import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:what_did_you_press/features/game/game_controller.dart';
import 'package:what_did_you_press/features/game/game_event.dart';
import 'package:what_did_you_press/core/app_theme.dart';
import 'package:what_did_you_press/core/manual_data.dart';

class TerminalPage extends ConsumerStatefulWidget {
  const TerminalPage({super.key});

  @override
  ConsumerState<TerminalPage> createState() => _TerminalPageState();
}

class _TerminalPageState extends ConsumerState<TerminalPage> {
  HackType? get _active => ref.read(gameControllerProvider).manualHack;
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final Random _random = Random();
  final List<String> _lines = [
    'SISTEMA WDYP v0.1',
    'Escreve "ajuda" para ver os comandos.',
  ];
  late final String _password =
      blackoutPasswords[_random.nextInt(blackoutPasswords.length)];
  late final int _shift = 1 + _random.nextInt(5);
  bool _countered = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(gameControllerProvider.select((game) => game.manualHack), (
      _,
      next,
    ) {
      if (_countered) return;
      setState(() => _lines.addAll(_analysis()));
      _scrollToEnd();
    });
    if (_active != null) _lines.addAll(_analysis());
  }

  List<String> _analysis() {
    return switch (_active) {
      null => ['Sistema limpo.'],
      HackType.lights => [
        'ALERTA: corte de energia.',
        '',
        'SENHA    ${caesarShift(_password, -_shift)}',
        'REGRA    cada letra anda $_shift',
        '         para a frente no alfabeto',
        '         (depois do Z vem o A)',
        '',
        'Ex.: A passa a ${caesarShift('A', _shift)}, '
            'Z passa a ${caesarShift('Z', _shift)}',
        '',
        'ABCDEFGHIJKLMNOPQRSTUVWXYZ',
        '',
        'Decifra e escreve:',
        '$restoreCommand <senha>',
      ],
      final hack => [
        'ALERTA: ${hack.symptom.toLowerCase()}.',
        'Contramedida: ${hack.command}',
      ],
    };
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  List<String> _execute(String command) {
    if (command == 'ajuda') {
      return [
        'analisar   procura intrusões e diz como as travar',
        'sair       volta ao manual',
      ];
    }
    if (command == 'analisar') return _analysis();

    // Checked before the generic match so "<senha>" typed literally fails.
    if (command.startsWith(restoreCommand)) {
      if (_active != HackType.lights) {
        return ['Contra-ataque falhou.'];
      }
      final attempt = command.substring(restoreCommand.length).trim();
      if (attempt.toUpperCase() != _password) return ['Senha incorreta.'];
      _countered = true;
      return ['Senha aceite. Energia reposta.'];
    }

    final hack = HackType.values
        .where((hack) => hack != HackType.silence && hack.command == command)
        .firstOrNull;
    if (hack == null) return ['Comando desconhecido: $command'];
    if (hack != _active) return ['Contra-ataque falhou.'];

    _countered = true;
    return ['Contra-ataque bem sucedido. Sistema restaurado.'];
  }

  void _runCommand(String input) {
    final command = input.trim();
    _inputController.clear();
    if (command.isEmpty) return;
    if (command == 'sair') {
      Navigator.of(context).pop();
      return;
    }

    setState(() => _lines.addAll(['> $command', ..._execute(command)]));

    _scrollToEnd();
    if (_countered) {
      ref.read(gameControllerProvider.notifier).dispatch(const HackCountered());
      Future.delayed(const Duration(seconds: 1), () {
        if (mounted && ModalRoute.isCurrentOf(context) == true) {
          Navigator.of(context).pop();
        }
      });
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  /// Monospace so the labelled lines of the analysis line up in columns.
  static const _mono = TextStyle(
    fontFamily: 'monospace',
    fontFamilyFallback: ['Courier New', 'Courier'],
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: AppColors.success,
        title: Text('TERMINAL'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  itemCount: _lines.length,
                  itemBuilder: (context, index) => Text(
                    _lines[index],
                    style: _mono.copyWith(
                      color: AppColors.success,
                      height: 1.6,
                    ),
                  ),
                ),
              ),
              TextField(
                controller: _inputController,
                autofocus: true,
                enabled: !_countered,
                style: _mono.copyWith(color: AppColors.success),
                onSubmitted: _runCommand,
                decoration: InputDecoration(
                  prefixText: '> ',
                  prefixStyle: TextStyle(color: AppColors.success),
                  fillColor: Colors.black,
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: AppColors.metalGrey),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: AppColors.success),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
