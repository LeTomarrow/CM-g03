import 'dart:async';

import 'package:what_did_you_press/core/player_profile.dart';
import 'package:what_did_you_press/core/player_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:what_did_you_press/core/app_theme.dart';
import 'package:what_did_you_press/core/widgets.dart';
import 'package:what_did_you_press/core/game_models.dart';
import 'package:what_did_you_press/core/room_code.dart';
import 'package:what_did_you_press/features/game/bomb.dart';
import 'package:what_did_you_press/features/game/game_controller.dart';
import 'package:what_did_you_press/features/game/peer_session.dart';
import 'package:what_did_you_press/features/lobby_controller.dart';
import 'package:what_did_you_press/features/manual/manual.dart';
import 'package:what_did_you_press/features/scan_room.dart';

class LobbyPage extends ConsumerStatefulWidget {
  const LobbyPage({super.key, this.bombId, this.session});

  /// Back from a finished game, to play again with the same partner.
  final PeerSession? session;

  /// Open-world bomb claimed by this player, who hosts as the operator.
  final String? bombId;

  @override
  ConsumerState<LobbyPage> createState() => _LobbyPageState();
}

/// View of [LobbyController]: renders [LobbyState], forwards taps, and owns
/// only UI concerns (text field, dialogs, snackbars and navigation).
class _LobbyPageState extends ConsumerState<LobbyPage> {
  final TextEditingController _codeController = TextEditingController();

  LobbyController get _controller =>
      ref.read(lobbyControllerProvider(widget.bombId).notifier);

  @override
  void initState() {
    super.initState();
    final session = widget.session;
    if (session == null) return;
    // Providers cannot change while the tree is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.resume(session);
    });
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _onStateChanged(LobbyState? previous, LobbyState next) {
    final notice = next.closedNotice;
    if (notice != null && notice != previous?.closedNotice) {
      _codeController.clear();
      _showClosedDialog(notice);
    }
    if (previous?.startedRole == null && next.startedRole != null) {
      _openGame(_controller.handOff());
    }
  }

  void _showClosedDialog(String message) {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: AppColors.card,
          title: Text(
            'SALA ENCERRADA',
            style: TextStyle(color: AppColors.danger),
          ),
          content: Text(
            message,
            style: TextStyle(color: AppColors.textPrimary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'ENTENDIDO',
                style: TextStyle(color: AppColors.amber),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openGame(PeerSession session) {
    // A previous game may still be animating out; never reuse its state.
    ref.invalidate(gameControllerProvider);
    final Widget page = session.role == PlayerRole.manual
        ? ManualPage(transport: session.service, session: session)
        : BombPage(
            transport: session.service,
            session: session,
            onFinished: session.onFinished,
          );
    // Acknowledged peer start; keep the DataChannel alive while playing.
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => PeerSessionOwner(session: session, child: page),
      ),
    );
  }

  Future<void> _scanCode() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (context) => const ScanRoomPage()),
    );
    if (code == null || !mounted) return;
    _codeController.text = code;
    await _controller.connect(create: false, code: code);
  }

  Future<void> _leaveRoom() async {
    _codeController.clear();
    await _controller.leave();
  }

  Future<void> _startGame(LobbyState lobby) async {
    if (lobby.busy || lobby.opening) return;
    if (lobby.room?.status != 'ready') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Espera que outro jogador entre na sala.'),
        ),
      );
      return;
    }
    await _controller.startGame();
  }

  Widget _buildPlayerSlot(
    PlayerProfile? profile,
    String role,
    bool isConnected,
    bool local,
  ) {
    final name = !isConnected
        ? 'À espera...'
        : '${profile?.name ?? 'Jogador'}${local ? ' (tu)' : ''}';
    Color color = isConnected ? AppColors.success : AppColors.amber;

    return Row(
      children: [
        PlayerAvatar(profile),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isConnected
                  ? AppColors.textPrimary
                  : AppColors.textSecondary,
              fontSize: 15,
            ),
          ),
        ),
        Text(role, style: TextStyle(color: color, fontSize: 12)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = lobbyControllerProvider(widget.bombId);
    ref.listen(provider, _onStateChanged);
    final lobby = ref.watch(provider);
    final room = lobby.room;
    final isHost = lobby.isHost;
    final busy = lobby.busy;
    final connection = lobby.connection;
    final rolesFixed = _controller.rolesFixed;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: AppColors.danger,
        title: Text('LOBBY'),
        actions: [
          if (connection != null)
            IconButton(
              tooltip: lobby.muted ? 'Ativar microfone' : 'Silenciar microfone',
              onPressed: lobby.opening
                  ? null
                  : _controller.toggleMicrophoneMute,
              icon: Icon(
                lobby.muted ? Icons.mic_off : Icons.mic,
                color: lobby.muted ? AppColors.danger : AppColors.success,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24.0),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              color: AppColors.card,
              child: Column(
                children: [
                  Text(
                    'CÓDIGO DA SALA',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    connection?.code ?? '------',
                    style: TextStyle(color: AppColors.amber, fontSize: 32),
                  ),
                  if (connection != null &&
                      isHost &&
                      room?.guestUid == null) ...[
                    const SizedBox(height: 12),
                    // Dark on white, which every camera reads.
                    QrImageView(
                      data: roomQrData(connection.code),
                      size: 180,
                      backgroundColor: Colors.white,
                      semanticsLabel: 'QR code da sala ${connection.code}',
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (widget.bombId != null || room?.rolesLocked == true)
                    Text(
                      widget.bombId != null
                          ? 'BOMBA DO MUNDO · ÉS O OPERADOR'
                          : 'BOMBA DO MUNDO · ÉS O MANUAL',
                      style: TextStyle(color: AppColors.success),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              color: AppColors.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'JOGADORES',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  _buildPlayerSlot(
                    isHost ? room?.localProfile : room?.remoteProfile,
                    (room?.hostRole ?? PlayerRole.defuser).label,
                    room != null,
                    isHost,
                  ),
                  const Divider(color: AppColors.metalGrey, height: 24),
                  _buildPlayerSlot(
                    isHost ? room?.remoteProfile : room?.localProfile,
                    (room?.hostRole ?? PlayerRole.defuser).partner.label,
                    room?.guestUid != null,
                    !isHost,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            if (connection != null) ...[
              if (room != null) ...[
                MenuButton(
                  label: room.status == 'ready'
                      ? (isHost ? 'COMEÇAR JOGO' : 'À ESPERA DO ANFITRIÃO')
                      : 'A AGUARDAR JOGADOR',
                  onPressed: () => _startGame(lobby),
                  color: AppColors.success,
                  enabled: lobby.canStart,
                ),
                const SizedBox(height: 16),
              ],
              Row(
                children: [
                  Expanded(
                    child: MenuButton(
                      label: isHost ? 'TROCAR PAPÉIS' : 'PEDIR TROCA',
                      onPressed: _controller.switchRoles,
                      color: AppColors.metalGrey,
                      enabled: !rolesFixed,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: MenuButton(
                      label: isHost ? 'ENCERRAR SALA' : 'SAIR DA SALA',
                      onPressed: _leaveRoom,
                      color: isHost ? AppColors.danger : AppColors.metalGrey,
                      enabled: !busy,
                    ),
                  ),
                ],
              ),
              if (room != null && room.swapRequested) ...[
                const SizedBox(height: 16),
                Text(
                  isHost
                      ? 'O outro jogador quer trocar de papéis.'
                      : 'À espera que o anfitrião aceite a troca...',
                  style: const TextStyle(color: AppColors.amber),
                ),
                if (isHost) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: MenuButton(
                          label: 'ACEITAR',
                          onPressed: () => _controller.answerSwap(accept: true),
                          color: AppColors.success,
                          enabled: !busy,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: MenuButton(
                          label: 'RECUSAR',
                          onPressed: () =>
                              _controller.answerSwap(accept: false),
                          color: AppColors.metalGrey,
                          enabled: !busy,
                        ),
                      ),
                    ],
                  ),
                ],
              ] else if (room != null && room.swapDeclined) ...[
                const SizedBox(height: 16),
                const Text(
                  'O anfitrião recusou a troca de papéis.',
                  style: TextStyle(color: AppColors.danger),
                ),
              ],
            ] else if (widget.bombId == null) ...[
              // A bomb room is created automatically; joining by code is
              // for ordinary rooms only.
              TextField(
                controller: _codeController,
                enabled: !busy,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                style: TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(
                  labelText: 'INTRODUZ O CÓDIGO',
                  labelStyle: TextStyle(color: AppColors.textSecondary),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: AppColors.metalGrey),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: AppColors.amber),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: MenuButton(
                      label: 'ENTRAR',
                      onPressed: () => _controller.connect(
                        create: false,
                        code: _codeController.text,
                      ),
                      color: AppColors.neonBlue,
                      enabled: !busy,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: MenuButton(
                      label: 'CRIAR',
                      onPressed: () => _controller.connect(create: true),
                      color: AppColors.amber,
                      enabled: !busy,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              MenuButton(
                label: 'LER QR CODE',
                onPressed: _scanCode,
                color: AppColors.metalGrey,
                enabled: !busy,
              ),
            ] else if (!busy)
              MenuButton(
                label: 'CRIAR SALA',
                onPressed: () => _controller.connect(create: true),
                color: AppColors.amber,
              ),
            const SizedBox(height: 16),
            if (busy) const LinearProgressIndicator(),
            if (lobby.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  lobby.error!,
                  style: TextStyle(color: AppColors.danger),
                ),
              ),
            if (room != null) ...[
              const SizedBox(height: 16),
              Text(switch (room.status) {
                'ready' => 'LIGAÇÃO ENTRE JOGADORES ESTABELECIDA',
                'starting' => 'A CONFIRMAR O INÍCIO...',
                'rematch' => 'À ESPERA QUE O PARCEIRO VOLTE AO LOBBY',
                'closed' => 'LIGAÇÃO ENCERRADA',
                _ =>
                  room.guestUid == null
                      ? 'À ESPERA DE OUTRO JOGADOR'
                      : 'A LIGAR AO OUTRO JOGADOR...',
              }, style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 16),
            ],
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
