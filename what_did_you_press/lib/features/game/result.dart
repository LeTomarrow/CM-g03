import 'package:flutter/material.dart';
import 'package:what_did_you_press/features/game/game_state.dart';
import 'package:what_did_you_press/core/app_theme.dart';
import 'package:what_did_you_press/core/game_models.dart';
import 'package:what_did_you_press/core/widgets.dart';
import 'package:what_did_you_press/features/game/peer_session.dart';
import 'package:what_did_you_press/features/lobby.dart';
import 'package:what_did_you_press/features/world/world.dart';

class ResultPage extends StatelessWidget {
  const ResultPage({
    super.key,
    required this.defused,
    required this.timeLeft,
    required this.strikes,
    this.abandoned = false,
    this.notice,
    this.session,
    this.world = false,
  });

  final bool defused;
  final Duration timeLeft;
  final int strikes;
  final bool abandoned;
  final String? notice;

  /// Set while the partner may still be there for another game.
  final PeerSession? session;

  /// The bomb of the map is spent, so the way on is the map, not a rematch.
  final bool world;

  /// Replace the game and any open module or terminal, retaining the peer
  /// connection only when the players can start another round.
  static void show(
    BuildContext context, {
    required GameState game,
    required bool defused,
    required bool abandoned,
    required PeerSession? session,
    required bool allowRematch,
  }) {
    // Someone who left on purpose or lost the link has no partner to return to.
    final rematch = allowRematch && session?.canRematch == true
        ? session
        : null;
    final result = ResultPage(
      defused: defused,
      timeLeft: game.timeLeft,
      strikes: game.strikes,
      abandoned: abandoned,
      notice: abandoned ? game.connectionNotice : null,
      session: rematch,
      world: session?.world ?? false,
    );
    // The game's owner must not close it while it is being removed.
    rematch?.take();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (context) => rematch == null
            ? result
            : PeerSessionOwner(session: rematch, child: result),
      ),
      (route) => route.isFirst,
    );
  }

  void _open(BuildContext context, Widget page) => Navigator.of(
    context,
  ).pushReplacement(MaterialPageRoute(builder: (context) => page));

  void _rematch(BuildContext context, PeerSession session) {
    session.take(); // The lobby keeps the connection.
    _open(context, LobbyPage(session: session));
  }

  Widget _buildStat(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        color: AppColors.card,
        child: Column(
          children: [
            Text(value, style: TextStyle(color: color, fontSize: 28)),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = abandoned
        ? AppColors.amber
        : defused
        ? AppColors.success
        : AppColors.danger;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Icon(
                abandoned
                    ? Icons.link_off
                    : defused
                    ? Icons.verified_user
                    : Icons.local_fire_department,
                size: 96,
                color: color,
              ),
              const SizedBox(height: 24),
              Text(
                abandoned
                    ? 'PARTIDA ABANDONADA'
                    : defused
                    ? 'DESARMADA'
                    : 'BOOM!',
                textAlign: TextAlign.center,
                style: TextStyle(color: color, fontSize: abandoned ? 28 : 40),
              ),
              const SizedBox(height: 8),
              Text(
                abandoned
                    ? notice ?? 'A ligação ao teu parceiro terminou.'
                    : defused
                    ? 'Bom trabalho de equipa.'
                    : 'O que é que carregaste?!',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 40),
              Row(
                children: [
                  _buildStat('TEMPO', formatTime(timeLeft), AppColors.amber),
                  const SizedBox(width: 12),
                  _buildStat('ERROS', '$strikes', AppColors.danger),
                ],
              ),
              const Spacer(),
              if (world)
                MenuButton(
                  label: 'VOLTAR AO MAPA',
                  onPressed: () => _open(context, const WorldPage()),
                  color: AppColors.neonBlue,
                )
              else
                RematchBuilder(
                  session: session,
                  builder: (context, available) => MenuButton(
                    label: available ? 'JOGAR NOVAMENTE' : 'NOVA SALA',
                    onPressed: () => available
                        ? _rematch(context, session!)
                        : _open(context, const LobbyPage()),
                    color: AppColors.neonBlue,
                  ),
                ),
              const SizedBox(height: 16),
              MenuButton(
                label: 'MENU',
                onPressed: () => Navigator.of(context).pop(),
                color: AppColors.metalGrey,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
