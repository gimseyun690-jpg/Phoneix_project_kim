import 'package:flutter/material.dart';

import '../app.dart';
import '../core/favorite_sites_store.dart';
import '../core/kmz_site_catalog.dart';
import '../models/app_models.dart';
import '../repositories/app_repository.dart';

class SiteListScreen extends StatefulWidget {
  const SiteListScreen({
    super.key,
    required this.repository,
    required this.user,
    required this.importedSites,
    this.selectedSite,
    this.onSelectSiteForMap,
  });

  final AppRepository repository;
  final AppUser user;
  final List<ImportedParaglidingSite> importedSites;
  final MapSiteSelection? selectedSite;
  final ValueChanged<MapSiteSelection>? onSelectSiteForMap;

  @override
  State<SiteListScreen> createState() => _SiteListScreenState();
}

class _SiteListScreenState extends State<SiteListScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FavoriteSitesStore _favoriteSitesStore = FavoriteSitesStore();

  late Future<List<SiteSummary>> _future;
  Set<String> _favoriteKeys = <String>{};
  bool _favoritesOnly = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _future = widget.repository.getSites(pilotLevel: widget.user.pilotLevel);
    _loadFavorites();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadFavorites() async {
    final favorites = await _favoriteSitesStore.loadFavorites();
    if (!mounted) {
      return;
    }
    setState(() {
      _favoriteKeys = favorites.map((item) => item.storageKey).toSet();
    });
  }

  void _search() {
    FocusScope.of(context).unfocus();
    setState(() {
      _query = _searchController.text.trim();
      _future = widget.repository.getSites(
        pilotLevel: widget.user.pilotLevel,
        query: _query,
      );
    });
  }

  bool _isRegisteredFavorite(int siteId) =>
      _favoriteKeys.contains(FavoriteSiteEntry.registered(siteId).storageKey);

  bool _isImportedFavorite(String sourceId) =>
      _favoriteKeys.contains(FavoriteSiteEntry.imported(sourceId).storageKey);

  Future<void> _toggleFavorite(FavoriteSiteEntry entry, String siteName) async {
    final existed = _favoriteKeys.contains(entry.storageKey);
    final updatedFavorites = await _favoriteSitesStore.toggle(entry);
    if (!mounted) {
      return;
    }
    setState(() {
      _favoriteKeys = updatedFavorites.map((item) => item.storageKey).toSet();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          existed ? '$siteName 즐겨찾기를 해제했습니다.' : '$siteName 즐겨찾기를 추가했습니다.',
        ),
      ),
    );
  }

  List<ImportedParaglidingSite> _filterImportedSites() {
    final query = _query;
    var filtered = widget.importedSites.where((site) {
      if (query.isEmpty) {
        return true;
      }
      return site.name.contains(query) ||
          site.regionHint.contains(query) ||
          (site.windNote?.contains(query) ?? false);
    }).toList(growable: false);

    if (_favoritesOnly) {
      filtered = filtered
          .where((site) => _isImportedFavorite(site.sourceId))
          .toList(growable: false);
    }
    return filtered;
  }

  List<SiteSummary> _filterRegisteredSites(List<SiteSummary> sites) {
    if (!_favoritesOnly) {
      return sites;
    }
    return sites
        .where((site) => _isRegisteredFavorite(site.id))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final importedSites = _filterImportedSites();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              hintText: '활공장 이름 · 지역',
              filled: true,
              fillColor: Colors.white,
              prefixIcon: const Icon(Icons.search, color: Color(0xFF006D65)),
              suffixIcon: TextButton(
                onPressed: _search,
                child: const Text('검색'),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            children: [
              FilterChip(
                label: const Text('즐겨찾기만 보기'),
                selected: _favoritesOnly,
                onSelected: (value) => setState(() => _favoritesOnly = value),
              ),
              if (widget.onSelectSiteForMap != null)
                Text('활공장을 누르면 지도가 열려요',
                    style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<SiteSummary>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: TextButton.icon(
                    onPressed: _search,
                    icon: const Icon(Icons.refresh),
                    label: const Text('활공장 다시 불러오기'),
                  ),
                );
              }
              final registeredSites = _filterRegisteredSites(
                  snapshot.data ?? const <SiteSummary>[]);
              if (registeredSites.isEmpty && importedSites.isEmpty) {
                return Center(
                  child: Text(
                    _favoritesOnly && _query.isEmpty
                        ? '별표를 눌러 자주 가는 활공장을 추가하세요.'
                        : '검색 결과가 없습니다.',
                  ),
                );
              }

              return ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                children: [
                  if (registeredSites.isNotEmpty) ...[
                    _sectionHeader('주요 비행장', registeredSites.length),
                    ...registeredSites.map(_buildRegisteredCard),
                  ],
                  if (importedSites.isNotEmpty) ...[
                    _sectionHeader('추가 이륙장', importedSites.length),
                    ...importedSites.map(_buildImportedCard),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _sectionHeader(String title, int count) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: const Color(0xFF0F2D34),
                    fontWeight: FontWeight.w800)),
          ),
          Text('$count곳',
              style: const TextStyle(
                  color: Color(0xFF006D65), fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _buildRegisteredCard(SiteSummary site) {
    return _siteRow(
      name: site.name,
      metadata:
          '${site.region} · ${site.difficulty.siteDifficultyLabel}${site.beginnerAllowed ? '' : ' · 초급 제한'}',
      selected: widget.selectedSite?.matchesRegistered(site.id) ?? false,
      favorite: FavoriteSiteEntry.registered(site.id),
      mapSelection: MapSiteSelection.registered(site.id),
      detail:
          SiteDetailArgs(siteId: site.id, pilotLevel: widget.user.pilotLevel),
    );
  }

  Widget _buildImportedCard(ImportedParaglidingSite site) {
    final memo = site.summaryLine.trim().isEmpty
        ? site.descriptionText.trim()
        : site.summaryLine.trim();
    return _siteRow(
      name: site.name,
      metadata: [
        if (site.regionHint.trim().isNotEmpty) site.regionLabel,
        site.siteTypeLabel,
        site.dataQuality.label,
      ].join(' · '),
      selected: widget.selectedSite?.matchesImported(site.sourceId) ?? false,
      favorite: FavoriteSiteEntry.imported(site.sourceId),
      mapSelection: MapSiteSelection.imported(site.sourceId),
      detail: SiteDetailArgs(
          importedSite: site, pilotLevel: widget.user.pilotLevel),
      notes: [
        Text(
          site.hasPreferredWindInfo
              ? '참고 풍향  ${site.preferredWindLabel}'
              : '풍향 정보 없음',
          style: const TextStyle(
              color: Color(0xFF006D65), fontWeight: FontWeight.w700),
        ),
        if (memo.isNotEmpty) Text('메모  $memo'),
        if (site.stationLabel != null) Text('관측 지점  ${site.stationLabel}'),
        if (site.windyUrl != null || site.windguruUrl != null)
          Text([
            if (site.windyUrl != null) 'Windy',
            if (site.windguruUrl != null) 'Windguru',
            '상세 예보 링크',
          ].join(' · ')),
      ],
    );
  }

  Widget _siteRow({
    required String name,
    required String metadata,
    required bool selected,
    required FavoriteSiteEntry favorite,
    required MapSiteSelection mapSelection,
    required SiteDetailArgs detail,
    List<Widget> notes = const [],
  }) {
    final isFavorite = _favoriteKeys.contains(favorite.storageKey);
    final showMap = widget.onSelectSiteForMap;
    void openDetail() {
      Navigator.pushNamed(context, AppRoutes.siteDetail, arguments: detail);
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      color: selected ? const Color(0xFFE6F6F2) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? const Color(0xFF006D65) : const Color(0xFFDDEAE7),
        ),
      ),
      child: InkWell(
        onTap: showMap == null ? openDetail : () => showMap(mapSelection),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    selected ? Icons.location_on : Icons.map_outlined,
                    semanticLabel: selected ? '지도에서 선택됨' : '지도에서 보기',
                    size: 21,
                    color: selected
                        ? const Color(0xFFF97043)
                        : const Color(0xFF006D65),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                    color: const Color(0xFF0F2D34),
                                    fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(metadata,
                            style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  if (showMap != null)
                    TextButton(
                      onPressed: openDetail,
                      style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8)),
                      child: const Text('사이트 상세'),
                    ),
                  IconButton(
                    tooltip: isFavorite ? '즐겨찾기 해제' : '즐겨찾기 추가',
                    onPressed: () => _toggleFavorite(favorite, name),
                    icon: Icon(
                      isFavorite
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      color: isFavorite
                          ? const Color(0xFFF97043)
                          : const Color(0xFF526D73),
                    ),
                  ),
                ],
              ),
              if (notes.isNotEmpty) ...[
                const Divider(height: 20, endIndent: 10),
                for (final note in notes)
                  Padding(
                    padding: const EdgeInsets.only(right: 10, bottom: 4),
                    child: DefaultTextStyle(
                      style: Theme.of(context).textTheme.bodySmall!,
                      child: note,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
