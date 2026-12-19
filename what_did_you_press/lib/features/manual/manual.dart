import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:what_did_you_press/core/game_models.dart';
import 'package:what_did_you_press/features/game/bomb_loadout.dart';
import 'package:vibration/vibration.dart';
import 'package:what_did_you_press/core/app_theme.dart';
import 'package:what_did_you_press/features/manual/manual_library.dart';
import 'package:what_did_you_press/core/manual_data.dart';
import 'package:what_did_you_press/core/segment_display.dart';
import 'package:what_did_you_press/core/widgets.dart';
import 'package:what_did_you_press/features/manual/terminal.dart';
import 'package:what_did_you_press/features/game/game_controller.dart';
import 'package:what_did_you_press/features/game/hack_effects.dart';
import 'package:what_did_you_press/features/game/game_event.dart';
import 'package:what_did_you_press/features/game/game_state.dart';
import 'package:what_did_you_press/features/game/peer_session.dart';
import 'package:what_did_you_press/features/lobby.dart';
import 'package:what_did_you_press/services/game_transport.dart';
import 'package:what_did_you_press/features/app_state.dart';

class ManualPage extends ConsumerStatefulWidget {
  const ManualPage({super.key, this.transport, this.session});

  final GameTransport? transport;

  /// Lets the same players go again after the game.
  final PeerSession? session;

  @override
  ConsumerState<ManualPage> createState() => _ManualPageState();
}

class _ManualPageState extends ConsumerState<ManualPage> {
  Timer? _hackVibration;
  String? _shownConnectionNotice;
  int? _openVolume;
  late final AppLifecycleListener _lifecycle;
  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => ref
          .read(gameControllerProvider.notifier)
          .dispatch(const AppLifecycleChanged(foreground: false)),
      onShow: () => ref
          .read(gameControllerProvider.notifier)
          .dispatch(const AppLifecycleChanged(foreground: true)),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref
            .read(gameControllerProvider.notifier)
            .start(
              moduleCount: BombLoadout.defaultModuleCount,
              transport: widget.transport,
              onMicrophoneMuted: (muted) =>
                  widget.session?.service.setMuted(muted),
              authority: false,
            ),
      );
      final name = ref.read(profileProvider).asData?.value.name;
      if (name != null) {
        ref.read(gameControllerProvider.notifier).dispatch(PlayerNameSet(name));
      }
    });
  }

  @override
  void dispose() {
    _stopHackVibration();
    _lifecycle.dispose();

    super.dispose();
  }

  void _goToIndex() => setState(() => _openVolume = null);

  /// The "continuous vibration" attack buzzes this phone until countered.
  void _syncHackVibration(bool active) {
    if (!active) return _stopHackVibration();
    if (_hackVibration != null) return;
    void buzz() => Vibration.vibrate(duration: 600).catchError((Object _) {});
    buzz();
    _hackVibration = Timer.periodic(
      const Duration(milliseconds: 850),
      (_) => buzz(),
    );
  }

  void _stopHackVibration() {
    if (_hackVibration == null) return;
    _hackVibration!.cancel();
    _hackVibration = null;
    Vibration.cancel().catchError((Object _) {});
  }

  Future<void> _openTerminal() async {
    final active = ref.read(gameControllerProvider).hack;
    final countered = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (context) => TerminalPage(activeHack: active)),
    );
    if (!mounted || countered != true) return;
    ref.read(gameControllerProvider.notifier).dispatch(const HackCountered());
  }

  void _rematch(PeerSession session) {
    session.take(); // The lobby keeps the connection.
    // The terminal may be open above this page.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => LobbyPage(session: session)),
      (route) => route.isFirst,
    );
  }

  Future<void> _confirmLeave() async {
    final leave = await confirmLeaveGame(
      context,
      'O teu parceiro fica sozinho com a bomba.',
    );
    if (leave && mounted) Navigator.of(context).pop();
  }

  Widget _buildHackBanner(HackType hack) {
    return Container(
      padding: const EdgeInsets.all(16),
      color: AppColors.danger,
      child: Row(
        children: [
          const Icon(Icons.warning_amber, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'ATAQUE HACKER — ${hack.symptom}. Abre o terminal: ele diz '
              'como o travar.',
              style: TextStyle(color: Colors.white),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: _openTerminal,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.danger,
              backgroundColor: Colors.white,
            ),
            child: const Text('TERMINAL'),
          ),
        ],
      ),
    );
  }

  Widget _buildBombStatus(GameState game) {
    final modules = game.loadout.modules;
    final solved = modules.where((module) => module.solved).length;
    return Column(
      children: [
        if (game.linkWarning != null)
          Text(
            game.linkWarning!,
            style: const TextStyle(color: AppColors.amber),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SegmentDisplay(
                text: formatTime(game.timeLeft),
                height: 22,
                color: game.timeLeft.inSeconds < 60
                    ? AppColors.led
                    : AppColors.amber,
              ),
              Text(
                '$solved/${modules.length} RESOLVIDOS',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < 3; i++)
                    Icon(
                      i < game.strikes ? Icons.close : Icons.circle_outlined,
                      size: 19,
                      color: i < game.strikes
                          ? AppColors.danger
                          : AppColors.metalGrey,
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBlackout() {
    return Container(
      color: Colors.black,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.lightbulb_outline,
            size: 64,
            color: AppColors.textDim,
          ),
          const SizedBox(height: 16),
          Text('SEM LUZ', style: TextStyle(color: AppColors.textDim)),
          const SizedBox(height: 8),
          Text(
            'Os hackers cortaram a energia. Abre o terminal: ele mostra a '
            'senha cifrada e como a decifrar.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textDim, height: 1.5),
          ),
          const SizedBox(height: 32),
          MenuButton(
            label: 'TERMINAL',
            onPressed: _openTerminal,
            color: AppColors.success,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = ref.watch(gameControllerProvider);
    final visibleHack = game.hack;
    ref.listen<GameState>(gameControllerProvider, (_, next) {
      _syncHackVibration(next.hack == HackType.vibration);
      final notice = next.connectionNotice;
      if (notice == null || notice == _shownConnectionNotice || !mounted) {
        return;
      }
      _shownConnectionNotice = notice;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final pageNavigator = Navigator.of(context);
        final finished =
            notice == 'A bomba foi desarmada.' || notice == 'A bomba explodiu.';
        showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            backgroundColor: AppColors.card,
            title: Text(finished ? 'FIM DE JOGO' : 'LIGAÇÃO TERMINADA'),
            content: Text(notice),
            actions: [
              if (finished)
                RematchBuilder(
                  session: widget.session,
                  builder: (context, available) => available
                      ? TextButton(
                          onPressed: () => Navigator.of(context).pop(true),
                          child: const Text('JOGAR NOVAMENTE'),
                        )
                      : const SizedBox.shrink(),
                ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('VOLTAR AO MENU'),
              ),
            ],
          ),
        ).then((again) {
          if (!mounted) return;
          final session = widget.session;
          if (again == true && session != null) return _rematch(session);
          if (pageNavigator.canPop()) pageNavigator.pop();
        });
      });
    });
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_openVolume != null) return _goToIndex();
        _confirmLeave();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: AppColors.neonBlue,
          title: Text('MANUAL · ${game.partnerName}'),
          actions: [
            IconButton(
              icon: Icon(
                game.microphoneMuted ? Icons.mic_off : Icons.mic,
                color: game.microphoneMuted
                    ? AppColors.danger
                    : AppColors.success,
              ),
              tooltip: game.microphoneMuted
                  ? 'Ativar microfone'
                  : 'Silenciar microfone',
              onPressed: () => ref
                  .read(gameControllerProvider.notifier)
                  .toggleMicrophoneMute(),
            ),
            if (_openVolume != null)
              IconButton(
                icon: const Icon(Icons.list),
                tooltip: 'Voltar ao índice',
                onPressed: _goToIndex,
              ),
            IconButton(
              icon: const Icon(Icons.terminal),
              tooltip: 'Abrir terminal',
              onPressed: _openTerminal,
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (widget.transport != null) _buildBombStatus(game),
              // Outside the shake, so it stays readable during the attack.
              if (visibleHack != null && visibleHack != HackType.lights)
                _buildHackBanner(visibleHack),
              Expanded(
                child: Stack(
                  children: [
                    HackShake(
                      active: visibleHack == HackType.vibration,
                      child: ManualLibrary(
                        modules: game.loadout.modules,
                        volume: _openVolume,
                        onOpen: (index) => setState(() => _openVolume = index),
                      ),
                    ),
                    if (visibleHack == HackType.lights)
                      Positioned.fill(child: _buildBlackout()),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
