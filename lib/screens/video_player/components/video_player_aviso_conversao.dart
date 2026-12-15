import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fladder/models/playback/playback_model.dart';
import 'package:fladder/models/playback/transcode_playback_model.dart';
import 'package:fladder/providers/video_player_provider.dart';

/// videoaulas.online: aviso no meio do video enquanto ele carrega (pedido do usuario em 15/12/2026).
/// Quando o servidor esta convertendo a aula (remux/transcode), o carregamento demora e parecia travado.
/// Aparece depois de 1,5 s carregando, fica visivel mesmo com os controles escondidos e mostra o tempo de espera.
class VideoPlayerAvisoConversao extends ConsumerStatefulWidget {
  const VideoPlayerAvisoConversao({super.key});

  @override
  ConsumerState<VideoPlayerAvisoConversao> createState() => _VideoPlayerAvisoConversaoState();
}

class _VideoPlayerAvisoConversaoState extends ConsumerState<VideoPlayerAvisoConversao> {
  Timer? _relogio;
  DateTime? _desde;
  int _segundos = 0;

  void _atualizar(bool carregando) {
    if (carregando && _desde == null) {
      _desde = DateTime.now();
      _segundos = 0;
      _relogio?.cancel();
      _relogio = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (!mounted || _desde == null) return;
        final s = DateTime.now().difference(_desde!).inMilliseconds ~/ 1000;
        if (s != _segundos || _segundos == 0) setState(() => _segundos = s);
      });
    } else if (!carregando && _desde != null) {
      _relogio?.cancel();
      _relogio = null;
      _desde = null;
      if (mounted) setState(() => _segundos = 0);
    }
  }

  @override
  void dispose() {
    _relogio?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final carregando = ref.watch(mediaPlaybackProvider.select((v) => v.buffering));
    final modelo = ref.watch(playBackModel);
    WidgetsBinding.instance.addPostFrameCallback((_) => _atualizar(carregando));
    final visivel = carregando && _desde != null && DateTime.now().difference(_desde!).inMilliseconds >= 1500;

    final tentativa = modelo == null ? 0 : (vaTentativaErro[modelo.item.id] ?? 0);
    final convertendo = modelo is TranscodePlaybackModel;
    final titulo = tentativa > 0
        ? 'Ajustando o vídeo para o seu aparelho…'
        : convertendo
            ? 'Convertendo o vídeo…'
            : 'Carregando o vídeo…';
    final texto = convertendo || tentativa > 0
        ? 'O servidor está preparando esta aula para tocar no seu aparelho. Aguarde, o vídeo começa sozinho.'
        : 'Aguarde, o vídeo começa sozinho.';
    final demora = _segundos >= 20 ? ' Pode levar até 1 minuto.' : '';

    return IgnorePointer(
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 250),
        opacity: visivel ? 1 : 0,
        child: Align(
          alignment: const Alignment(0, 0.45),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            margin: const EdgeInsets.symmetric(horizontal: 24),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$titulo${_segundos > 0 ? ' ${_segundos}s' : ''}',
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$texto$demora',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
