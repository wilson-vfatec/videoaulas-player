import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:web/web.dart' as web;

import 'package:fladder/models/media_playback_model.dart';
import 'package:fladder/models/playback/playback_model.dart';
import 'package:fladder/models/playback/tv_playback_model.dart';
import 'package:fladder/providers/settings/video_player_settings_provider.dart';
import 'package:fladder/providers/video_player_provider.dart';
import 'package:fladder/screens/video_player/components/video_player_guide_wrapper.dart';
import 'package:fladder/screens/video_player/components/video_player_next_wrapper.dart';
import 'package:fladder/screens/video_player/components/painel_aulas.dart';
import 'package:fladder/screens/video_player/video_player_controls.dart';
import 'package:fladder/util/adaptive_layout/adaptive_layout.dart';
import 'package:fladder/util/themes_data.dart';
import 'package:fladder/widgets/shared/ambient_blur.dart';
import 'package:fladder/widgets/shared/back_intent_dpad.dart';

/// videoaulas.online: giro do video feito pelo app (quartos de volta no sentido horario: 0, 1 ou 3).
/// Usado quando o celular nao gira a pagina (o navegador/app instalado fica em retrato): o sensor
/// de inclinacao do aparelho deita o video sozinho, e o botao "Girar a tela" faz na mao.
final giroVideoProvider = StateProvider<int>((ref) => 0);
final giroManualProvider = StateProvider<bool>((ref) => false);

void girarVideoNaMao(WidgetRef ref) {
  final atual = ref.read(giroVideoProvider);
  ref.read(giroManualProvider.notifier).state = true;
  ref.read(giroVideoProvider.notifier).state = atual == 0 ? 1 : (atual == 1 ? 3 : 0);
}

class VideoPlayer extends ConsumerStatefulWidget {
  const VideoPlayer({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _VideoPlayerState();
}

class _VideoPlayerState extends ConsumerState<VideoPlayer> with WidgetsBindingObserver {
  double lastScale = 0.0;

  bool errorPlaying = false;

  late PlaybackModel? currentPlaybackModel = ref.read(playBackModel);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    //Don't manage the wakelock on desktop focus loss
    if (!(AdaptiveLayout.of(context).isDesktop || kIsWeb)) {
      if (state == AppLifecycleState.resumed) {
        // Android drops the keep-screen-on flag on resume; re-apply it.
        ref.read(videoPlayerProvider).reassertWakelock();
      }
    }
  }

  web.EventListener? _sensor;
  web.EventListener? _telaCheia;

  // celular deitado (pelo sensor) com a pagina ainda em retrato: deita o video pelo app
  void _aoInclinar(web.Event e) {
    if (!mounted || ref.read(giroManualProvider)) return;
    final ev = e as web.DeviceOrientationEvent;
    final beta = ev.beta, gamma = ev.gamma;
    if (beta == null || gamma == null) return;
    final retrato = MediaQuery.sizeOf(context).height > MediaQuery.sizeOf(context).width;
    var giro = ref.read(giroVideoProvider);
    if (!retrato) {
      giro = 0; // o navegador ja girou a pagina
    } else if (gamma.abs() > 55 && beta.abs() < 40) {
      giro = gamma > 0 ? 3 : 1; // lado direito para baixo -> gira para a esquerda, e vice-versa
    } else if (gamma.abs() < 25 && beta > 45) {
      giro = 0; // em pe de novo
    }
    if (giro != ref.read(giroVideoProvider)) ref.read(giroVideoProvider.notifier).state = giro;
  }

  // videoaulas.online: situacao do NAS (gravada na VPS a cada 5 min pelo videoaulas-nas-vigia.py).
  // Com o NAS fora o video so fica carregando: mostra o aviso em vez disso.
  Timer? _nasTimer;
  // videoaulas.online: coluna de aulas ao lado do video (null = automatico: aberta em tela larga)
  // videoaulas.online: o player sempre abre com a lista de aulas recolhida (pedido de 08/12/2026); a aba lateral abre
  bool _painelAberto = false;
  DateTime? _nasForaDesde;

  Future<void> _conferirNas() async {
    try {
      final r = await web.window.fetch('/va-nas.json?t=${DateTime.now().millisecondsSinceEpoch}'.toJS).toDart;
      if (!r.ok) return;
      final j = (await r.json().toDart) as JSObject?;
      if (j == null || !mounted) return;
      final ok = (j.getProperty<JSBoolean?>('ok'.toJS))?.toDart ?? true;
      final desde = (j.getProperty<JSNumber?>('desde'.toJS))?.toDartDouble;
      final fora = ok ? null : DateTime.fromMillisecondsSinceEpoch(((desde ?? 0) * 1000).round());
      if (fora != _nasForaDesde) setState(() => _nasForaDesde = fora);
    } catch (_) {}
  }

  @override
  void dispose() {
    _nasTimer?.cancel();
    if (_sensor != null) web.window.removeEventListener('deviceorientation', _sensor);
    if (_telaCheia != null) web.document.removeEventListener('fullscreenchange', _telaCheia);
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (kIsWeb) {
      _sensor = _aoInclinar.toJS;
      web.window.addEventListener('deviceorientation', _sensor);
      // videoaulas.online: acompanha a tela cheia do navegador (Esc/F11 saiam e o botao ficava trocado,
      // mostrando "sair da tela cheia" com a pagina normal - o clique entao nao fazia nada)
      _telaCheia = ((web.Event _) {
        if (!mounted) return;
        ref
            .read(mediaPlaybackProvider.notifier)
            .update((st) => st.copyWith(fullScreen: web.document.fullscreenElement != null));
      }).toJS;
      web.document.addEventListener('fullscreenchange', _telaCheia);
      _conferirNas();
      _nasTimer = Timer.periodic(const Duration(seconds: 30), (_) => _conferirNas());
      Future.microtask(() => ref
          .read(mediaPlaybackProvider.notifier)
          .update((st) => st.copyWith(fullScreen: web.document.fullscreenElement != null)));
    }
    Future.microtask(() {
      ref.read(giroVideoProvider.notifier).state = 0;
      ref.read(giroManualProvider.notifier).state = false;
      ref.read(mediaPlaybackProvider.notifier).update((state) => state.copyWith(state: VideoPlayerState.fullScreen));
      final orientations = ref.read(videoPlayerSettingsProvider.select((value) => value.allowedOrientations));
      SystemChrome.setPreferredOrientations(
          orientations?.isNotEmpty == true ? orientations!.toList() : DeviceOrientation.values);
      return ref.read(videoPlayerSettingsProvider.notifier).setSavedBrightness();
    });
  }

  @override
  Widget build(BuildContext context) {
    final fillScreen = ref.watch(videoPlayerSettingsProvider.select((value) => value.fillScreen));
    final videoFit = ref.watch(videoPlayerSettingsProvider.select((value) => value.videoFit));
    final padding = MediaQuery.of(context).padding;

    final playerController = ref.watch(videoPlayerProvider.select((value) => value));

    //Watch playbackModel type changes to switch between normal players
    ref.listen(
      playBackModel,
      (previous, next) {
        if (next == null) return;
        if (previous.runtimeType != next.runtimeType) {
          setState(() {
            currentPlaybackModel = next;
            errorPlaying = false;
          });
        }
      },
    );

    ref.listen(
      videoPlayerSettingsProvider.select((value) => value.allowedOrientations),
      (previous, next) {
        if (previous != next) {
          SystemChrome.setPreferredOrientations(next?.isNotEmpty == true ? next!.toList() : DeviceOrientation.values);
        }
      },
    );

    final playerState = ref.watch(mediaPlaybackProvider.select((v) => v.state));

    final player = playerState == VideoPlayerState.disposed
        ? const SizedBox.shrink()
        : Padding(
            padding: fillScreen ? EdgeInsets.zero : EdgeInsets.only(left: padding.left, right: padding.right),
            child: playerController.videoWidget(
              const Key("VideoPlayer"),
              fillScreen
                  ? (MediaQuery.of(context).orientation == Orientation.portrait ? videoFit : BoxFit.cover)
                  : videoFit,
            ),
          );

    final giro = kIsWeb ? ref.watch(giroVideoProvider) : 0;
    return BackIntentDpad(
      child: RotatedBox(
       quarterTurns: giro,
       child: Material(
        color: Colors.black,
        child: Theme(
          data: ThemesData.of(context).dark,
          child: Container(
            color: Colors.black,
            child: GestureDetector(
              onScaleUpdate: (details) {
                lastScale = details.scale;
              },
              onScaleEnd: (details) {
                if (lastScale < 1.0) {
                  ref.read(videoPlayerSettingsProvider.notifier).setFillScreen(false, context: context);
                } else if (lastScale > 1.0) {
                  ref.read(videoPlayerSettingsProvider.notifier).setFillScreen(true, context: context);
                }
                lastScale = 0.0;
              },
              child: LayoutBuilder(builder: (context, caixa) {
               final largo = caixa.maxWidth >= 1000;
               final temPainel = currentPlaybackModel is! TvPlaybackModel;
               final aberto = temPainel && _painelAberto;
               final painelW = largo ? 360.0 : (caixa.maxWidth * 0.85).clamp(260.0, 360.0);
               final painel = PainelAulas(aoFechar: () => setState(() => _painelAberto = false));
               final palco = Stack(children: [
                if (!kIsWeb && ref.watch(videoPlayerSettingsProvider.select((value) => value.ambientBlur)))
                  AmbientBlur(
                    child: playerController.videoWidget(
                          const Key("VideoPlayerBlur"),
                          BoxFit.cover,
                        ) ??
                        const SizedBox.shrink(),
                  ),
                switch (currentPlaybackModel) {
                  TvPlaybackModel _ => VideoPlayerGuideWrapper(
                      key: const Key("VideoPlayerGuideWrapper"),
                      child: player,
                    ),
                  _ => VideoPlayerNextWrapper(
                      video: player,
                      controlsBuilder: (nextUpVisible) => DesktopControls(nextUpVisible: nextUpVisible),
                      overlays: [
                        if (errorPlaying) const _VideoErrorWidget(),
                      ],
                    ),
                },
                if (_nasForaDesde != null) _AvisoNasFora(desde: _nasForaDesde!),
                if (temPainel && !aberto)
                  Positioned(
                    right: 0,
                    top: caixa.maxHeight * 0.38,
                    child: _AbaAulas(aoAbrir: () => setState(() => _painelAberto = true)),
                  ),
                if (aberto && !largo)
                  Positioned(top: 0, bottom: 0, right: 0, width: painelW, child: painel),
              ]);
               // sempre a mesma arvore (Row): abrir/fechar a lista nao recria o video, que seguia pausado (08/12/2026)
               final lado = aberto && largo;
               return Row(children: [
                 Expanded(child: palco),
                 SizedBox(width: lado ? painelW : 0, child: lado ? painel : null),
               ]);
              }),
            ),
          ),
        ),
       ),
      ),
    );
  }
}

/// videoaulas.online: aba na borda direita para abrir a lista de aulas
class _AbaAulas extends StatelessWidget {
  final VoidCallback aoAbrir;
  const _AbaAulas({required this.aoAbrir});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Aulas desta seção',
      child: Material(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(8)),
        child: InkWell(
          onTap: aoAbrir,
          borderRadius: const BorderRadius.horizontal(left: Radius.circular(8)),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 14),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.chevron_left_rounded, color: Colors.white70),
              SizedBox(height: 4),
              Icon(Icons.format_list_bulleted_rounded, color: Colors.white70, size: 20),
            ]),
          ),
        ),
      ),
    );
  }
}

class _VideoErrorWidget extends StatelessWidget {
  const _VideoErrorWidget();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.error_rounded,
            size: 46,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(width: 8),
          Text(
            "Error playing file",
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ],
      ),
    );
  }
}

/// videoaulas.online: aviso de "servidor de videos fora do ar" (NAS), por cima do video, sem bloquear os
/// controles (Voltar continua funcionando). Some sozinho quando a VPS volta a enxergar o NAS.
class _AvisoNasFora extends StatelessWidget {
  final DateTime desde;
  const _AvisoNasFora({required this.desde});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final h = desde.toLocal();
    String dois(int n) => n.toString().padLeft(2, '0');
    final hoje = DateTime.now();
    final quando = (h.year == hoje.year && h.month == hoje.month && h.day == hoje.day)
        ? 'desde as ${dois(h.hour)}:${dois(h.minute)}'
        : 'desde ${dois(h.day)}/${dois(h.month)} as ${dois(h.hour)}:${dois(h.minute)}';
    return IgnorePointer(
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cs.primary.withValues(alpha: 0.6)),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off_rounded, size: 40, color: cs.primary),
            const SizedBox(height: 10),
            const Text('Servidor de vídeos temporariamente indisponível',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text('O armazenamento das aulas está fora do ar $quando. '
                'A aula volta a tocar sozinha assim que ele voltar.',
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 14)),
          ]),
        ),
      ),
    );
  }
}
