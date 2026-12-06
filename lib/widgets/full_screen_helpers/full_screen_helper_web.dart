import 'dart:js_interop';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web/web.dart' as html;

import 'package:fladder/providers/video_player_provider.dart';
import 'package:fladder/widgets/full_screen_helpers/full_screen_wrapper.dart';

class FullScreenHelper implements FullScreenWrapper {
  const FullScreenHelper._();
  factory FullScreenHelper.instantiate() => const FullScreenHelper._();
  @override
  Future<void> closeFullScreen(WidgetRef ref) async {
    if (html.document.fullscreenElement != null) {
      html.document.exitFullscreen();
      await Future.delayed(const Duration(milliseconds: 500));
      ref.read(mediaPlaybackProvider.notifier).update((state) => state.copyWith(fullScreen: false));
    }
  }

  @override
  Future<void> toggleFullScreen(WidgetRef ref) async {
    final isFullScreen = html.document.fullscreenElement != null;

    if (isFullScreen) {
      html.document.exitFullscreen();
      //Wait for 1 second
      await Future.delayed(const Duration(seconds: 1));
    } else {
      try {
        await html.document.documentElement?.requestFullscreen().toDart;
      } catch (_) {}
      // videoaulas.online: deixa o video girar com o celular (o manifesto antigo prendia em retrato)
      // no celular deita o video (como o YouTube); se o navegador nao deixar, so libera a rotacao
      final s = html.window.screen;
      final celular = (s.width < s.height ? s.width : s.height) < 600;
      try {
        await html.window.screen.orientation.lock(celular ? 'landscape' : 'any').toDart;
      } catch (_) {
        try {
          await html.window.screen.orientation.lock('any').toDart;
        } catch (_) {}
      }
    }
    ref
        .read(mediaPlaybackProvider.notifier)
        .update((state) => state.copyWith(fullScreen: html.document.fullscreenElement != null));
  }
}
