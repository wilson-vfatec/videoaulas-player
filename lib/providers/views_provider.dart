import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/legacy.dart';

import 'package:fladder/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/models/view_model.dart';
import 'package:fladder/models/views_model.dart';
import 'package:fladder/providers/api_provider.dart';
import 'package:fladder/providers/jellyfin_websocket_provider.dart';
import 'package:fladder/providers/service_provider.dart';
import 'package:fladder/providers/settings/client_settings_provider.dart';
import 'package:fladder/providers/user_provider.dart';

//Known supported collection types
const enableCollectionTypes = {
  CollectionType.movies,
  CollectionType.books,
  CollectionType.tvshows,
  CollectionType.homevideos,
  CollectionType.boxsets,
  CollectionType.playlists,
  CollectionType.photos,
  CollectionType.livetv,
  CollectionType.folders,
  CollectionType.music,
  CollectionType.musicvideos,
};

final viewsProvider = StateNotifierProvider<ViewsNotifier, ViewsModel>((ref) {
  return ViewsNotifier(ref);
});

class ViewsNotifier extends StateNotifier<ViewsModel> {
  ViewsNotifier(this.ref) : super(ViewsModel());

  final Ref ref;

  late final JellyService api = ref.read(jellyApiProvider);

  final _requests = LatestRequests();

  Future<Map<String, String>> _nomesDoMenu() async {
    try {
      final token = ref.read(userProvider)?.credentials.token ?? '';
      final r = await http.get(Uri.base.resolve('mat/api/menu-nomes'), headers: {'Authorization': 'MediaBrowser Token="$token"'});
      if (r.statusCode != 200) return {};
      final m = (jsonDecode(utf8.decode(r.bodyBytes))['nomes'] as Map?) ?? {};
      return m.map((k, v) => MapEntry(k.toString(), v.toString()));
    } catch (_) {
      return {};
    }
  }

  /// videoaulas.online: troca o nome de uma biblioteca na hora (depois de gravar no servico)
  void definirNome(String id, String nome) {
    ViewModel troca(ViewModel v) => v.id == id ? v.copyWith(name: nome) : v;
    state = state.copyWith(
        views: state.views.map(troca).toList(), dashboardViews: state.dashboardViews.map(troca).toList());
  }

  Future<ViewsModel?> fetchViews() async {
    if (state.loading) return null;
    try {
      final showAllCollections = ref.read(clientSettingsProvider.select((value) => value.showAllCollectionTypes));
      final response = await api.usersUserIdViewsGet();
      final previousViews = {for (final view in state.views) view.id: view};
      final newList = response.body?.items
              ?.map((e) => ViewModel.fromBodyDto(e, ref))
              .where((element) => showAllCollections ? true : enableCollectionTypes.contains(element.collectionType))
              .map((e) => e.copyWith(recentlyAdded: previousViews[e.id]?.recentlyAdded))
              .toList() ??
          [];

      // videoaulas.online: nome dado no menu (Renomear) - guardado no servico /mat, o Jellyfin fica como esta
      final nomes = await _nomesDoMenu();
      final comNomes = [for (final v in newList) nomes[v.id] != null ? v.copyWith(name: nomes[v.id]) : v];
      state = state.copyWith(
          views: _applyLibraryOrdering(comNomes), dashboardViews: _dashboardViews(comNomes), loading: false);
      return state;
    } catch (e) {
      return state.copyWith(loading: false);
    }
  }

  Future<void> fetchRecentlyAdded({Set<String> libraryIds = const {}}) async {
    // videoaulas.online: sem as fileiras "mais recentes" na inicial (eram 43 consultas e poluiam a tela)
    return;
    final showAllCollections = ref.read(clientSettingsProvider.select((value) => value.showAllCollectionTypes));
    final views = state.dashboardViews.where((view) => libraryIds.isEmpty || libraryIds.contains(view.id));
    if (views.isEmpty) return;
    final revision = _requests.startAll(views.map((view) => view.id));
    try {
      final recentlyAdded = Map.fromEntries(await Future.wait(views.map((e) async {
        final recents = await api.usersUserIdItemsLatestGet(
          parentId: e.id,
          imageTypeLimit: 1,
          limit: 16,
          includeItemTypes:
              (e.collectionType == CollectionType.books && !showAllCollections) ? [BaseItemKind.book] : null,
          enableImageTypes: [
            ImageType.primary,
            ImageType.backdrop,
            ImageType.thumb,
          ],
          fields: [
            ItemFields.parentid,
            ItemFields.mediastreams,
            ItemFields.mediasources,
            ItemFields.candelete,
            ItemFields.candownload,
            ItemFields.primaryimageaspectratio,
            ItemFields.overview,
          ],
        );
        return MapEntry(
            e.id, recents.body?.map((e) => ItemBaseModel.fromBaseDto(e, ref)).toList() ?? <ItemBaseModel>[]);
      })))
        ..removeWhere((id, _) => !_requests.isLatest(id, revision));

      ViewModel withRecents(ViewModel view) =>
          recentlyAdded.containsKey(view.id) ? view.copyWith(recentlyAdded: recentlyAdded[view.id]) : view;

      state = state.copyWith(
        views: state.views.map(withRecents).toList(),
        dashboardViews: state.dashboardViews.map(withRecents).toList(),
      );
    } catch (_) {}
  }

  void updateRecentlyAddedItems(ItemBaseModel Function(ItemBaseModel) update) {
    ViewModel updateView(ViewModel view) => view.copyWith(recentlyAdded: view.recentlyAdded.map(update).toList());

    state = state.copyWith(
      views: state.views.map(updateView).toList(),
      dashboardViews: state.dashboardViews.map(updateView).toList(),
    );
  }

  void removeRecentlyAddedItems(Set<String> ids) {
    if (ids.isEmpty) return;
    ViewModel removeFromView(ViewModel view) =>
        view.copyWith(recentlyAdded: view.recentlyAdded.where((item) => !ids.contains(item.id)).toList());

    state = state.copyWith(
      views: state.views.map(removeFromView).toList(),
      dashboardViews: state.dashboardViews.map(removeFromView).toList(),
    );
  }

  List<ViewModel> _dashboardViews(List<ViewModel> views) => _applyLibraryOrdering(
      views.where((element) => !(ref.read(userProvider)?.latestItemsExcludes.contains(element.id) ?? true)).toList());

  List<ViewModel> _applyLibraryOrdering(List<ViewModel> views) {
    final orderedViews = ref.read(userProvider)?.userConfiguration?.orderedViews ?? [];
    if (orderedViews.isEmpty) return views;

    final viewMap = {for (var v in views) v.id: v};
    final ordered = <ViewModel>[];

    for (final id in orderedViews) {
      final view = viewMap.remove(id);
      if (view != null) ordered.add(view);
    }
    ordered.addAll(viewMap.values);
    return ordered;
  }

  void clear() {
    _requests.clear();
    state = ViewsModel();
  }
}
