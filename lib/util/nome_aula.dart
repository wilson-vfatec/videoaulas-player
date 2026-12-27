final _resolucao = RegExp(r'[\s\-–_]*\(?\b\d{3,4}x\d{3,4}\b\)?(\s*\d+\s*K)?(?:_(\d))?\s*$', caseSensitive: false);

/// videoaulas.online: tira do nome da aula o resto tecnico do arquivo ("… - 1280x720 1190K").
/// So na tela: o arquivo e o cadastro no Jellyfin ficam como estao.
String nomeAula(String nome) {
  // arquivo repetido ("… 358K_2") vira "… (2)", para nao ficar igual ao primeiro
  var limpo = nome.replaceFirstMapped(_resolucao, (m) => m[2] == null ? '' : ' (${m[2]})');
  if (limpo.contains('_')) {
    // o Windows nao aceita : ? " em nome de arquivo, e eles viraram "_"
    limpo = limpo
        .replaceAllMapped(RegExp(r'(^|[\s(])_([^\s_](?:[^_]*[^\s_])?)_(?=[\s),.;]|$)'), (m) => '${m[1]}“${m[2]}”')
        .replaceAll(RegExp(r'\s*_+\s*(?=⭐)'), ' ')
        .replaceAll(RegExp(r'\s*_+\s*(?=\)|$)'), '')
        .replaceAll(RegExp(r'\s+_+\s+'), ' - ')
        .replaceAll(RegExp(r'_+\s+'), ': ')
        .replaceAll(RegExp(r'_+'), ' ');
  }
  limpo = limpo.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
  return limpo.isEmpty ? nome : limpo;
}
