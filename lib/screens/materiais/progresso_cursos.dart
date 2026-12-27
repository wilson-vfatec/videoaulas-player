import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:fladder/providers/dashboard_provider.dart';
import 'package:fladder/providers/user_provider.dart';

/// videoaulas.online: aulas concluidas em cada curso (id da biblioteca -> feitas, total), do usuario logado.
/// Uma consulta so ao servico /mat para todos os cursos; recarrega quando o player fecha e quando uma aula
/// e marcada/desmarcada como concluida (user_provider).
final progressoCursosProvider = FutureProvider<Map<String, (int, int)>>((ref) async {
  ref.watch(dashboardProvider.select((s) => s.resumeVideo));
  final token = ref.watch(userProvider.select((u) => u?.credentials.token)) ?? '';
  if (token.isEmpty) return {};
  try {
    final r = await http.get(Uri.base.resolve('mat/api/progresso'),
        headers: {'Authorization': 'MediaBrowser Token="$token"'});
    if (r.statusCode != 200) return {};
    final c = jsonDecode(utf8.decode(r.bodyBytes))['cursos'] as Map<String, dynamic>? ?? {};
    return c.map((k, v) => MapEntry(k, ((v as List)[0] as int, v[1] as int)));
  } catch (_) {
    return {};
  }
});
