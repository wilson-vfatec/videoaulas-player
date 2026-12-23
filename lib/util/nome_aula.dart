final _resolucao = RegExp(r'[\s\-–_]*\(?\b\d{3,4}x\d{3,4}\b\)?(\s*\d+\s*K)?\s*$', caseSensitive: false);

/// videoaulas.online: tira do nome da aula o resto tecnico do arquivo ("… - 1280x720 1190K").
/// So na tela: o arquivo e o cadastro no Jellyfin ficam como estao.
String nomeAula(String nome) {
  final limpo = nome.replaceFirst(_resolucao, '').trim();
  return limpo.isEmpty ? nome : limpo;
}
