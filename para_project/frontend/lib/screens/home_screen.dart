import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../core/app_config.dart';
import '../core/favorite_sites_store.dart';
import '../core/flight_record_manager.dart';
import '../core/kmz_site_catalog.dart';
import '../core/utils.dart';
import '../models/app_models.dart';
import '../repositories/app_repository.dart';
import '../widgets/status_chip.dart';
import '../widgets/wind_compass.dart';

const _green = Color(0xFF006D65);
const _ink = Color(0xFF0F2D34);
const _orange = Color(0xFFF97043);
const _muted = Color(0xFF526D74);

String _windText(int? direction) =>
    direction == null ? '풍향 미수신' : '${formatHeading(direction.toDouble())}풍';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.repository,
    required this.user,
    required this.flightRecordManager,
    required this.onOpenFlightRecorder,
  });

  final AppRepository repository;
  final AppUser user;
  final FlightRecordManager flightRecordManager;
  final VoidCallback onOpenFlightRecorder;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final FavoriteSitesStore _favoriteSitesStore = FavoriteSitesStore();
  late Future<_HomeBundle> _future;
  bool _savingFavorite = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _future = _loadBundle();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      return;
    }
    unawaited(_reload());
  }

  Future<_HomeBundle> _loadBundle() async {
    final results = await Future.wait<Object>([
      widget.repository.getHome(pilotLevel: widget.user.pilotLevel),
      widget.repository.getSites(pilotLevel: widget.user.pilotLevel),
      _favoriteSitesStore.loadFavorites(),
    ]);
    return _HomeBundle(
      homeData: results[0] as HomeData,
      registeredSites: results[1] as List<SiteSummary>,
      favorites: results[2] as List<FavoriteSiteEntry>,
      importedSites: await ImportedParaglidingSiteCatalog.load(),
    );
  }

  Future<void> _reload() async {
    setState(() {
      _future = _loadBundle();
    });
    await _future;
  }

  Future<void> _toggleFavorite(
    _HomeBundle bundle,
    FavoriteSiteEntry entry,
  ) async {
    if (_savingFavorite) {
      return;
    }
    setState(() => _savingFavorite = true);
    try {
      final favorites = await _favoriteSitesStore.toggle(entry);
      if (mounted) {
        setState(() => bundle.favorites = favorites);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('즐겨찾기를 저장하지 못했어요. 다시 시도해 주세요.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _savingFavorite = false);
      }
    }
  }

  List<_FavoriteSiteCardData> _resolveFavoriteCards(_HomeBundle bundle) {
    final resolved = <_FavoriteSiteCardData>[];
    for (final entry in bundle.favorites) {
      if (entry.type == FavoriteSiteType.registered &&
          entry.registeredSiteId != null) {
        SiteSummary? matched;
        for (final site in bundle.registeredSites) {
          if (site.id == entry.registeredSiteId) {
            matched = site;
            break;
          }
        }
        if (matched != null) {
          resolved.add(_FavoriteSiteCardData.registered(matched));
        }
        continue;
      }

      if (entry.type == FavoriteSiteType.imported &&
          entry.importedSiteSourceId != null) {
        ImportedParaglidingSite? matched;
        for (final site in bundle.importedSites) {
          if (site.sourceId == entry.importedSiteSourceId) {
            matched = site;
            break;
          }
        }
        if (matched != null) {
          resolved.add(_FavoriteSiteCardData.imported(matched));
        }
      }
    }
    return resolved;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_HomeBundle>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return Center(
            child: FilledButton(
              onPressed: _reload,
              child: const Text('홈 데이터를 다시 불러오기'),
            ),
          );
        }

        final bundle = snapshot.data!;
        final data = bundle.homeData;
        final favorites = _resolveFavoriteCards(bundle);

        final site = data.recommendedSite;
        final heading = Theme.of(context).textTheme.titleMedium?.copyWith(
              color: _ink,
              fontWeight: FontWeight.w800,
            );

        return RefreshIndicator(
          onRefresh: _reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              if (site == null)
                const _HomeCard(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('현재 추천 가능한 사이트가 없습니다.'),
                  ),
                )
              else
                _WindBriefing(
                  site: site,
                  pilotLevel: widget.user.pilotLevel,
                  isFavorite: bundle.favorites.any(
                    (entry) => entry.registeredSiteId == site.id,
                  ),
                  onToggle: _savingFavorite
                      ? null
                      : () => _toggleFavorite(
                            bundle,
                            FavoriteSiteEntry.registered(site.id),
                          ),
                ),
              const SizedBox(height: 12),
              AnimatedBuilder(
                animation: widget.flightRecordManager,
                builder: (context, _) {
                  final activeSession =
                      widget.flightRecordManager.activeSession;
                  return _HomeCard(
                    child: ListTile(
                      onTap: widget.onOpenFlightRecorder,
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 16),
                      leading: Icon(
                        activeSession == null
                            ? Icons.paragliding_rounded
                            : Icons.fiber_manual_record,
                        color: activeSession == null ? _green : _orange,
                      ),
                      title: Text(
                        activeSession == null ? '비행 기록 열기' : '진행 중 기록 보기',
                        style: heading,
                      ),
                      subtitle: Text(
                        activeSession == null
                            ? '기록을 시작하거나 지난 비행을 확인하세요.'
                            : '${activeSession.displaySiteName} · ${formatDuration(activeSession.duration)} 기록 중',
                        style: const TextStyle(fontSize: 12, color: _muted),
                      ),
                      trailing: const Icon(Icons.chevron_right, color: _green),
                    ),
                  );
                },
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Text('즐겨찾기', style: heading),
                  const SizedBox(width: 6),
                  Text(
                    '${favorites.length}',
                    style: heading?.copyWith(color: _green),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (favorites.isEmpty)
                const _HomeCard(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(Icons.star_border_rounded, color: _orange),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '자주 가는 활공장의 별표를 누르면 여기에 모아 볼 수 있어요.',
                            style: TextStyle(color: _muted, height: 1.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                for (final favorite in favorites)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _FavoriteSiteCard(
                      data: favorite,
                      pilotLevel: widget.user.pilotLevel,
                      onRemove: _savingFavorite
                          ? null
                          : () => _toggleFavorite(
                                bundle,
                                favorite.isRegistered
                                    ? FavoriteSiteEntry.registered(
                                        favorite.registeredSite!.id,
                                      )
                                    : FavoriteSiteEntry.imported(
                                        favorite.importedSite!.sourceId,
                                      ),
                              ),
                    ),
                  ),
              if (data.notices.isNotEmpty) ...[
                const SizedBox(height: 22),
                Text('최근 공지', style: heading),
                const SizedBox(height: 10),
                _HomeCard(
                  child: Column(
                    children: [
                      for (final notice in data.notices)
                        ListTile(
                          title: Text(notice.title),
                          subtitle: Text(
                            notice.body,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: notice.isPinned
                              ? const Icon(Icons.push_pin_outlined,
                                  color: _green)
                              : null,
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _HomeCard extends StatelessWidget {
  const _HomeCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: Color(0xFFE0ECEA)),
      ),
      child: child,
    );
  }
}

class _WindBriefing extends StatelessWidget {
  const _WindBriefing({
    required this.site,
    required this.pilotLevel,
    required this.isFavorite,
    required this.onToggle,
  });

  final SiteSummary site;
  final PilotLevel pilotLevel;
  final bool isFavorite;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final weather = site.weather;
    final text = Theme.of(context).textTheme;
    final source = AppConfig.useMockApi
        ? '시연용 기상 자료'
        : '${formatDateTime(weather.observedAt)} 기준';
    final heading = _windText(weather.windDirection);
    return _HomeCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '오늘 추천 사이트',
                        style: TextStyle(
                          color: _green,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        site.name,
                        style: text.headlineSmall?.copyWith(
                          color: _ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                _FavoriteButton(selected: isFavorite, onPressed: onToggle),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              '${site.region}  ·  $source',
              style: text.bodySmall?.copyWith(color: _muted),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 285;
                return Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '평균 풍속',
                            style: TextStyle(
                              color: _green,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text.rich(
                              TextSpan(
                                text:
                                    weather.averageWindSpeed.toStringAsFixed(1),
                                children: const [
                                  TextSpan(
                                    text: '  m/s',
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                      color: _muted,
                                    ),
                                  ),
                                ],
                              ),
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 44,
                                fontWeight: FontWeight.w800,
                                height: 1.25,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 10,
                            runSpacing: 4,
                            children: [
                              Text(
                                heading,
                                style: const TextStyle(
                                  color: _ink,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '돌풍 ${formatSpeedMps(weather.gustSpeed)}',
                                style: const TextStyle(color: _muted),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    WindCompass(
                      direction: weather.windDirection?.toDouble(),
                      size: compact ? 80 : 100,
                    ),
                  ],
                );
              },
            ),
            const Divider(height: 28, color: Color(0xFFDEEBE9)),
            Row(
              children: [
                StatusChip(status: site.assessment.status),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    site.assessment.reasons.isEmpty
                        ? site.assessment.summaryText
                        : site.assessment.reasons.join(' · '),
                    style: text.bodySmall?.copyWith(color: _muted, height: 1.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _green,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () {
                Navigator.pushNamed(
                  context,
                  AppRoutes.siteDetail,
                  arguments: SiteDetailArgs(
                    siteId: site.id,
                    pilotLevel: pilotLevel,
                  ),
                );
              },
              child: const Text('사이트 상세'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton({required this.selected, required this.onPressed});

  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: selected ? '즐겨찾기 해제' : '즐겨찾기 추가',
      onPressed: onPressed,
      icon: Icon(
        selected ? Icons.star_rounded : Icons.star_border_rounded,
        color: selected ? _orange : _muted,
        size: 29,
      ),
    );
  }
}

class _HomeBundle {
  _HomeBundle({
    required this.homeData,
    required this.registeredSites,
    required this.favorites,
    required this.importedSites,
  });

  final HomeData homeData;
  final List<SiteSummary> registeredSites;
  List<FavoriteSiteEntry> favorites;
  final List<ImportedParaglidingSite> importedSites;
}

class _FavoriteSiteCardData {
  const _FavoriteSiteCardData.registered(this.registeredSite)
      : importedSite = null;

  const _FavoriteSiteCardData.imported(this.importedSite)
      : registeredSite = null;

  final SiteSummary? registeredSite;
  final ImportedParaglidingSite? importedSite;

  bool get isRegistered => registeredSite != null;
}

class _FavoriteSiteCard extends StatelessWidget {
  const _FavoriteSiteCard({
    required this.data,
    required this.pilotLevel,
    required this.onRemove,
  });

  final _FavoriteSiteCardData data;
  final PilotLevel pilotLevel;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final registered = data.registeredSite;
    final imported = data.importedSite;
    final name = registered?.name ?? imported!.name;
    final region = registered?.region ?? imported!.regionLabel;
    final weather = registered?.weather;
    final String description;
    if (weather != null) {
      final source = AppConfig.useMockApi
          ? '시연 자료'
          : '${formatTime(weather.observedAt)} 기준';
      description = '${formatSpeedMps(weather.averageWindSpeed)}  ·  '
          '${_windText(weather.windDirection)}  ·  $source';
    } else {
      final site = imported!;
      description = '${site.siteTypeLabel}  ·  ${site.preferredWindLabel}';
    }
    return _HomeCard(
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
        onTap: () {
          Navigator.pushNamed(
            context,
            AppRoutes.siteDetail,
            arguments: SiteDetailArgs(
              siteId: registered?.id,
              importedSite: imported,
              pilotLevel: pilotLevel,
            ),
          );
        },
        title: Text(
          name,
          style: const TextStyle(color: _ink, fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          '$region  ·  $description',
          style: const TextStyle(color: _muted, fontSize: 13),
        ),
        trailing: _FavoriteButton(selected: true, onPressed: onRemove),
      ),
    );
  }
}
