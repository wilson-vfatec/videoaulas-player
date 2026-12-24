// videoaulas.online: fileiras numeradas estilo Netflix (Continuar assistindo, Fila de exibicao, Continuar lendo).
// O ranking e calculado na VPS (videoaulas-top10.py) e publicado em /top10.json.

import 'package:auto_route/auto_route.dart';
import 'package:collection/collection.dart';
import 'package:fladder/util/refresh_state.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fladder/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:fladder/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/providers/api_provider.dart';
import 'package:fladder/util/item_base_model/play_item_helpers.dart';
import 'package:fladder/providers/dashboard_provider.dart';
import 'package:fladder/util/fladder_image.dart';
import 'package:fladder/screens/shared/fladder_notification_overlay.dart';
import 'package:fladder/widgets/shared/horizontal_list.dart';
import 'package:fladder/screens/materiais/materiais.dart';

// nome gravado no Jellyfin: nao mudar (as filas dos alunos sao achadas por ele); na tela e "Próximas aulas"
const filaNome = 'Fila de exibição';

/// videoaulas.online: no celular os cartoes numerados ficam menores (cabem ~1,5 por tela em vez de 1)
bool telaCelular(BuildContext context) => MediaQuery.sizeOf(context).width < 600;
const _videoCelW = 180.0, _videoCelH = 180.0 * 9 / 16;
double alturaFileiraVideo(BuildContext context) =>
    telaCelular(context) ? CartaoNumerado.alturaPara(_videoCelH, 0) : 170;

/// Acha (ou cria) a playlist da fila de exibicao do usuario logado e devolve o id.
Future<String?> filaId(Ref ref, {bool criar = true}) async {
  final api = ref.read(jellyApiProvider);
  final uid = api.account?.id;
  final pl = await api.api.usersUserIdItemsGet(
    userId: uid,
    recursive: true,
    includeItemTypes: [BaseItemKind.playlist],
    searchTerm: filaNome,
  );
  final id = pl.body?.items?.firstWhere((e) => e.name == filaNome, orElse: () => const BaseItemDto()).id;
  if (id != null || !criar) return id;
  final r = await api.api.playlistsPost(body: CreatePlaylistDto(name: filaNome, ids: const [], userId: uid));
  return r.body?.id;
}

final filaIdProvider = FutureProvider.autoDispose<String?>((ref) => filaId(ref));

/// Adiciona o video (ou curso) a fila de exibicao do usuario logado.
/// [aSeguir] = "fura-fila": coloca o video na primeira posicao.
Future<void> adicionarNaFila(BuildContext context, WidgetRef ref, ItemBaseModel item, {bool aSeguir = false}) async {
  try {
    final id = await ref.read(filaIdProvider.future);
    if (id == null) throw Exception('fila nao encontrada');
    final api = ref.read(jellyApiProvider);
    final uid = api.account?.id;
    await api.api.playlistsPlaylistIdItemsPost(playlistId: id, ids: [item.id], userId: uid);
    if (aSeguir) {
      final itens = (await api.api.playlistsPlaylistIdItemsGet(playlistId: id, userId: uid)).body?.items ?? [];
      final entrada = itens.lastWhere((e) => e.id == item.id, orElse: () => const BaseItemDto());
      if (entrada.playlistItemId != null) {
        await api.api.playlistsPlaylistIdItemsItemIdMoveNewIndexPost(
            playlistId: id, itemId: entrada.playlistItemId, newIndex: 0);
      }
    }
    ref.invalidate(top10Provider);
    if (context.mounted) {
      FladderSnack.show(aSeguir ? 'Próxima aula: ${item.name}' : 'Adicionada às próximas aulas: ${item.name}',
          context: context);
    }
  } catch (e) {
    if (context.mounted) FladderSnack.show('Não foi possível adicionar às próximas aulas', context: context);
  }
}

/// "Fila de exibicao": playlist do usuario com os videos programados para assistir (na ordem da fila).
/// Se ainda nao existir, e criada vazia. Para enfileirar: menu da aula > Adicionar a playlist > Minha fila.
final top10Provider = FutureProvider.autoDispose<List<ItemBaseModel>>((ref) async {
  try {
    final api = ref.read(jellyApiProvider);
    final id = await filaId(ref);
    if (id == null) return [];
    final r = await api.api.playlistsPlaylistIdItemsGet(
      playlistId: id,
      userId: api.account?.id,
      limit: 10,
      enableUserData: true,
      enableImageTypes: [ImageType.primary, ImageType.thumb],
      imageTypeLimit: 1,
    );
    filaEntradas
      ..clear()
      ..addAll({for (final e in r.body?.items ?? []) if (e.id != null && e.playlistItemId != null) e.id!: e.playlistItemId!});
    return r.body?.items?.map((e) => ItemBaseModel.fromBaseDto(e, ref)).toList() ?? [];
  } catch (_) {
    return [];
  }
});

/// id do item -> id da entrada na playlist (para "Tirar da fila")
final Map<String, String> filaEntradas = {};

Future<void> tirarDaFila(BuildContext context, WidgetRef ref, ItemBaseModel item) async {
  final api = ref.read(jellyApiProvider);
  final id = await ref.read(filaIdProvider.future);
  if (id == null) return;
  // a lista do dashboard so tem as 10 primeiras: as demais entradas sao procuradas na playlist inteira
  var entrada = filaEntradas[item.id] ?? item.playlistId;
  if (entrada == null) {
    final r = await api.api.playlistsPlaylistIdItemsGet(playlistId: id, userId: api.account?.id);
    entrada = (r.body?.items ?? []).firstWhereOrNull((e) => e.id == item.id)?.playlistItemId;
  }
  if (entrada == null) {
    if (context.mounted) FladderSnack.show('Esta aula não está em Próximas aulas', context: context);
    return;
  }
  await api.api.playlistsPlaylistIdItemsDelete(playlistId: id, entryIds: [entrada]);
  filaEntradas.remove(item.id);
  ref.invalidate(top10Provider); // recarrega e renumera
  if (context.mounted) {
    FladderSnack.show('Tirada de Próximas aulas: ${item.name}', context: context);
    // dentro da propria fila: a tela atualiza sem a aula
    if (context.router.currentUrl.contains(id)) context.refreshData();
  }
}

/// Tira do "Continuar assistindo": zera o ponto de parada da aula (so do usuario logado).
Future<void> tirarDoContinuar(BuildContext context, WidgetRef ref, ItemBaseModel item) async {
  final api = ref.read(jellyApiProvider);
  await api.api.userItemsItemIdUserDataPost(
    userId: api.account?.id,
    itemId: item.id,
    body: const UpdateUserItemDataDto(playbackPositionTicks: 0, playedPercentage: 0),
  );
  ref.invalidate(continuarProvider);
  if (context.mounted) FladderSnack.show('Tirado de "Continuar assistindo": ${item.name}', context: context);
}

/// Continuar assistindo: as 10 ultimas aulas em andamento (numeradas como a fila).
final continuarProvider = FutureProvider.autoDispose<List<ItemBaseModel>>((ref) async {
  // recarrega junto com o "continuar" do Fladder (atualizacoes do servidor pelo websocket, retorno a tela)
  ref.watch(dashboardProvider.select((s) => s.resumeVideo));
  try {
    final api = ref.read(jellyApiProvider);
    final r = await api.api.userItemsResumeGet(
      userId: api.account?.id,
      limit: 10,
      mediaTypes: [MediaType.video],
      enableUserData: true,
      enableImageTypes: [ImageType.primary, ImageType.thumb],
      imageTypeLimit: 1,
    );
    return r.body?.items?.map((e) => ItemBaseModel.fromBaseDto(e, ref)).toList() ?? [];
  } catch (_) {
    return [];
  }
});

class ContinuarRow extends ConsumerWidget {
  final EdgeInsets padding;
  const ContinuarRow({required this.padding, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(continuarProvider).value ?? [];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: HorizontalList<ItemBaseModel>(
        label: 'Continuar assistindo',
        items: items,
        height: alturaFileiraVideo(context),
        contentPadding: padding,
        itemBuilder: (context, i) => _Top10Card(position: i + 1, item: items[i], noContinuar: true),
      ),
    );
  }
}

class Top10Row extends ConsumerWidget {
  final EdgeInsets padding;
  const Top10Row({required this.padding, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(top10Provider);
    final items = async.value ?? [];
    if (items.isEmpty) {
      if (async.isLoading) return const SizedBox.shrink();
      return Padding(
        padding: padding.copyWith(top: 4, bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Próximas aulas', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text('Nenhuma aula por aqui. No menu ⋮ de qualquer aula ou curso, escolha "Adicionar às próximas aulas".',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: HorizontalList<ItemBaseModel>(
        label: 'Próximas aulas',
        items: items,
        height: alturaFileiraVideo(context),
        contentPadding: padding,
        itemBuilder: (context, i) => _Top10Card(position: i + 1, item: items[i], naFila: true),
      ),
    );
  }
}

/// Continuar lendo: os ultimos PDFs abertos no leitor (numerados como o "Continuar assistindo").
class ContinuarLendoRow extends ConsumerWidget {
  static const _capaW = 165.0, _capaH = 220.0, _rodapeH = 52.0; // proporcao 0,75 dos cartoes da Biblioteca
  final EdgeInsets padding;
  final String rotulo; // videoaulas.online: na Biblioteca vira "Lidos por último"
  final bool Function(Material_ m)? filtro; // so os PDFs da colecao aberta (Biblioteca)
  final bool compacto;
  final int inicio; // numero do primeiro cartao (na Biblioteca o 1 e o destaque, entao a fileira vai de 2 a 10)
  final bool favoritos; // videoaulas.online: mesma fileira com os favoritos (ex.: "Favoritos nesta coleção")
  const ContinuarLendoRow(
      {required this.padding,
      this.favoritos = false,
      this.rotulo = 'Continuar lendo',
      this.filtro,
      this.compacto = false,
      this.inicio = 1,
      super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compacto = this.compacto || telaCelular(context);
    final cw = compacto ? 105.0 : _capaW, ch = compacto ? 140.0 : _capaH, rh = compacto ? 46.0 : _rodapeH;
    final meus = ref.watch(meusMateriaisProvider).value ?? MeusMateriais.vazio;
    final doServidor = favoritos ? meus.favoritos : meus.lidos;
    // leituras feitas agora neste aparelho vem na frente, ja com a pagina nova (sem esperar o servidor)
    final local = ref.watch(paginasLidasProvider);
    final ordem = local.keys.toList().reversed.toList();
    final itens = [
      for (final r in ordem) ...doServidor.where((m) => m.rel == r),
      ...doServidor.where((m) => !local.containsKey(m.rel)),
    ].where((m) => filtro == null || filtro!(m)).take(11 - inicio).toList(); // ate o numero 10
    if (itens.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: HorizontalList<Material_>(
        label: rotulo,
        items: itens,
        height: CartaoNumerado.alturaPara(ch, rh),
        contentPadding: padding,
        itemBuilder: (context, i) {
          final m = itens[i];
          return CartaoNumerado(
            position: i + inicio,
            titulo: m.nome,
            // mesmo cartao da Biblioteca de PDFs: capa em pe inteira, nome e tamanho embaixo
            thumbW: cw,
            thumbH: ch,
            rodapeH: rh,
            rodape: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.nome, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                  Text(m.tamanhoTxt,
                      style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
            onTap: () => abrirMaterial(m, context, ref),
            // barra de andamento da leitura, igual a do video: pagina atual / total de paginas
            progresso: () {
              final pg = local[m.rel] ?? m.pagina;
              return m.paginas > 0 && pg > 0 ? (pg / m.paginas).clamp(0.0, 1.0).toDouble() : null;
            }(),
            // na fileira de favoritos o X tira dos favoritos (antes tirava de "Continuar lendo")
            tooltipFechar: favoritos ? 'Tirar dos favoritos' : 'Tirar de Continuar lendo',
            onFechar: () async {
              await meusMateriaisAcao(ref, favoritos ? 'desfavoritar' : 'tirar_lido', m);
              if (context.mounted) {
                FladderSnack.show(
                    favoritos ? 'Tirado dos favoritos: ${m.nome}' : 'Tirado de "Continuar lendo": ${m.nome}',
                    context: context);
              }
            },
            imagem: Stack(
              fit: StackFit.expand,
              children: [
                Center(child: Icon(Icons.picture_as_pdf_outlined, size: 48, color: const Color(0xFFE5534B))),
                // capa da pagina onde o usuario parou (a 1a pagina se ainda nao virou nenhuma)
                if (m.miniatura != null)
                  Builder(builder: (_) {
                    final pg = local[m.rel] ?? m.pagina;
                    return CapaPdf(pg > 1 ? '${m.miniatura!}&p=$pg' : m.miniatura!);
                  }),
                Positioned(
                  left: 6,
                  top: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: const Color(0xFFE5534B), borderRadius: BorderRadius.circular(3)),
                    child: Text(m.tipo.toUpperCase(),
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white)),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Top10Card extends ConsumerWidget {
  final int position;
  final ItemBaseModel item;
  final bool naFila;
  final bool noContinuar;
  const _Top10Card({required this.position, required this.item, this.naFila = false, this.noContinuar = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CartaoNumerado(
      position: position,
      titulo: item.name,
      // videoaulas.online: no "Continuar assistindo" o clique ja retoma a aula de onde parou;
      // na fila abre os detalhes
      onTap: noContinuar ? () => item.play(context, ref) : () => item.navigateTo(context, ref: ref),
      imagem: _capaVideo(item),
      thumbW: telaCelular(context) ? _videoCelW : 250,
      thumbH: telaCelular(context) ? _videoCelH : 250 * 9 / 16,
      progresso: item.userData.progress > 0 ? (item.userData.progress / 100).clamp(0.0, 1.0).toDouble() : null,
      tooltipFechar: naFila ? 'Tirar de Próximas aulas' : 'Tirar de Continuar assistindo',
      onFechar: naFila
          ? () => tirarDaFila(context, ref, item)
          : noContinuar
              ? () => tirarDoContinuar(context, ref, item)
              : null,
    );
  }
}

/// Cartao no estilo Netflix: numero grande vazado + miniatura 16:9 encostada nele.
/// Usado pelo "Continuar assistindo", pela "Fila de exibicao" e pelo "Continuar lendo".
class CartaoNumerado extends StatefulWidget {
  final int position;
  final String titulo;
  final Widget imagem;
  final VoidCallback onTap;
  final VoidCallback? onFechar;
  final String tooltipFechar;
  final double? progresso;

  /// tamanho da miniatura (padrao 16:9 das aulas; o PDF usa capa em pe, como na Biblioteca)
  final double thumbW, thumbH;

  /// texto abaixo da miniatura (no lugar do titulo sobre a imagem), como nos cartoes da Biblioteca
  final Widget? rodape;
  final double rodapeH;
  const CartaoNumerado({
    required this.position,
    required this.titulo,
    required this.imagem,
    required this.onTap,
    this.onFechar,
    this.tooltipFechar = 'Tirar',
    this.progresso,
    this.thumbW = 250,
    this.thumbH = 250 * 9 / 16,
    this.rodape,
    this.rodapeH = 0,
    super.key,
  });

  /// altura total do item (para a fileira)
  static double alturaPara(double thumbH, double rodapeH) => thumbH + 29.375 + rodapeH;

  @override
  State<CartaoNumerado> createState() => _CartaoNumeradoState();
}

class _CartaoNumeradoState extends State<CartaoNumerado> {
  bool hover = false;

  // escala do numero: 1 = miniatura de 140,6 px de altura (16:9 com 250 de largura)
  double get _k => widget.thumbH / 140.625;

  TextStyle _numStyle(Paint p) => TextStyle(
        fontFamily: 'Montserrat',
        fontSize: 186 * _k, // altura do algarismo (Montserrat Black ~0,75 em) = altura da miniatura
        height: 1.0,
        fontWeight: FontWeight.w900,
        letterSpacing: widget.position >= 10 ? -10 * _k : 0,
        foreground: p,
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final thumbW = widget.thumbW;
    final thumbH = widget.thumbH;
    final rodapeH = widget.rodape == null ? 0.0 : widget.rodapeH;
    final alturaItem = CartaoNumerado.alturaPara(thumbH, rodapeH);
    // largura real do algarismo (para a miniatura encostar nele, como na Netflix)
    final tp = TextPainter(
      text: TextSpan(text: '${widget.position}', style: _numStyle(Paint())),
      textDirection: TextDirection.ltr,
    )..layout();
    final numW = tp.width;
    final sobreposicao = numW * 0.28; // a miniatura cobre ~1/4 do lado direito do numero (como na Netflix)
    // alinha a BASE do algarismo com a base da miniatura
    final baseline = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final baseY = alturaItem - 4 - rodapeH; // base da miniatura dentro do item (margem 4)
    final numTop = baseY - baseline - 18 * _k; // ajuste fino medido na tela (overshoot do glifo)
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: SizedBox(
          width: numW - sobreposicao + thumbW + 20, // 20 = espaco ate o proximo numero (mais junto, sem colar)
          height: alturaItem,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomLeft,
            children: [
              // numero no estilo Netflix: algarismo geometrico pesado, miolo da cor do fundo,
              // contorno cinza fino em degrade (mais claro embaixo)
              Positioned(
                left: 0,
                top: numTop,
                child: Stack(
                  children: [
                    Text('${widget.position}', style: _numStyle(Paint()..color = cs.surface)),
                    // contorno em degrade (shader direto no pincel: cobre o glifo inteiro, sem pontas brancas)
                    Text(
                      '${widget.position}',
                      style: _numStyle(Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = 2.0
                        ..shader = const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF3C3C3C), Color(0xFF8A8A8A)],
                        ).createShader(Rect.fromLTWH(0, -40 * _k, 400 * _k, 240 * _k))),
                    ),
                  ],
                ),
              ),
              if (widget.rodape != null)
                Positioned(
                  left: numW - sobreposicao,
                  bottom: 0,
                  width: thumbW,
                  height: rodapeH,
                  child: widget.rodape!,
                ),
              Positioned(
                left: numW - sobreposicao,
                bottom: 4 + rodapeH,
                child: Container(
                  width: thumbW,
                  height: thumbH,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10, offset: Offset(-4, 0))],
                  ),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: cs.primary.withValues(alpha: hover ? 1 : 0), width: 2),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Container(color: cs.surfaceContainerHigh),
                        widget.imagem,
                        if (widget.rodape == null)
                          Align(
                          alignment: Alignment.bottomLeft,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(8, 18, 8, 6),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Colors.black87],
                              ),
                            ),
                            child: Text(
                              widget.titulo,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ),
                        if (widget.onFechar != null)
                          Positioned(
                            top: 4,
                            right: 4,
                            child: AnimatedOpacity(
                              opacity: hover ? 1 : 0,
                              duration: const Duration(milliseconds: 150),
                              child: Material(
                                color: Colors.black.withValues(alpha: 0.7),
                                shape: const CircleBorder(),
                                child: IconButton(
                                  tooltip: widget.tooltipFechar,
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.close_rounded, size: 18, color: Colors.white),
                                  onPressed: widget.onFechar,
                                ),
                              ),
                            ),
                          ),
                        if (widget.progresso != null)
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: LinearProgressIndicator(
                              value: widget.progresso,
                              minHeight: 3,
                              color: cs.primary,
                              backgroundColor: Colors.black54,
                            ),
                          ),
                      ],
                    ),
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

/// Capa do cartao de aula. Se a aula ja foi comecada, mostra o quadro do ponto onde parou
/// (gerado pelo servico /mat/quadro, como a pagina do PDF no "Continuar lendo"); enquanto ele
/// nao chega - ou se falhar - fica a capa normal do Jellyfin.
Widget _capaVideo(ItemBaseModel item) {
  final capa = FladderImage(image: item.images?.primary ?? item.images?.thumb, fit: BoxFit.cover);
  final seg = item.userData.playBackPosition.inSeconds ~/ 10 * 10;
  final tipoOk = item.type == FladderItemType.episode || item.type == FladderItemType.movie || item.type == FladderItemType.video;
  if (!tipoOk || seg < 10 || item.userData.played) return capa;
  return Stack(fit: StackFit.expand, children: [
    capa,
    Image.network(
      Uri.base.resolve('mat/quadro/${item.id}/$seg.jpg').toString(),
      key: ValueKey('${item.id}-$seg'),
      fit: BoxFit.cover,
      gaplessPlayback: true,
      frameBuilder: (_, child, frame, sync) => AnimatedOpacity(
        opacity: frame == null ? 0 : 1,
        duration: const Duration(milliseconds: 250),
        child: child,
      ),
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    ),
  ]);
}
