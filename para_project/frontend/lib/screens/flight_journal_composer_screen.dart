import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app.dart';
import '../core/community_manager.dart';
import '../core/flight_analysis_summary.dart';
import '../core/flight_record_manager.dart';
import '../core/utils.dart';
import '../models/app_models.dart';
import '../repositories/app_repository.dart';

class FlightJournalComposerScreen extends StatefulWidget {
  const FlightJournalComposerScreen({
    super.key,
    required this.repository,
    required this.user,
    required this.flightRecordManager,
    required this.communityManager,
    required this.sessionId,
  });

  final AppRepository repository;
  final AppUser user;
  final FlightRecordManager flightRecordManager;
  final CommunityManager communityManager;
  final String sessionId;

  @override
  State<FlightJournalComposerScreen> createState() =>
      _FlightJournalComposerScreenState();
}

class _FlightJournalComposerScreenState
    extends State<FlightJournalComposerScreen> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();
  final TextEditingController _questionController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _errorMessage;
  FlightSessionDetail? _sessionDetail;
  FlightAnalysisSummary? _analysisSummary;
  FlightJournalPost? _existingPost;
  List<SiteSummary> _sites = [];
  List<FlightJournalMedia> _media = [];
  int? _selectedSiteId;
  bool _shareToCommunity = false;
  CommunityVisibility _visibility = CommunityVisibility.siteOnly;
  String _summaryText = '';
  String _weatherSummary = '';
  String _flyabilitySummary = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    _questionController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      await widget.communityManager.initialize(user: widget.user);
      await widget.flightRecordManager.initialize(userId: widget.user.id);
      final detail =
          await widget.flightRecordManager.getSessionDetail(widget.sessionId);
      if (detail == null) {
        throw Exception('연결된 비행 기록을 찾지 못했습니다.');
      }

      final sites =
          await widget.repository.getSites(pilotLevel: widget.user.pilotLevel);
      final analysis = FlightAnalysisSummary.fromDetail(detail);
      final existingPost =
          widget.communityManager.findPostBySessionId(widget.sessionId);

      final selectedSiteId =
          existingPost == null ? detail.session.siteId : existingPost.siteId;
      final selectedSite = _siteById(sites, selectedSiteId);
      final session = detail.session;
      final place = selectedSite?.name ?? session.siteName.trim();
      final date = session.startedAt;
      final title = existingPost?.title ??
          ['${date.month}월 ${date.day}일', if (place.isNotEmpty) place, '비행일지']
              .join(' ');
      // 작성 시점의 예보를 과거 비행의 날씨로 기록하지 않는다.
      final weatherSummary = existingPost?.weatherSummary ?? '';
      final flyabilitySummary = existingPost?.flyabilitySummary ?? '';
      final summaryText = existingPost?.summaryText ??
          '${formatDate(session.startedAt)} · ${analysis.overview}';
      final body = existingPost?.body ?? analysis.overview;

      if (!mounted) {
        return;
      }

      _titleController.text = title;
      _bodyController.text = body;
      _questionController.text = existingPost?.questionText ?? '';
      setState(() {
        _sessionDetail = detail;
        _analysisSummary = analysis;
        _existingPost = existingPost;
        _sites = sites;
        _selectedSiteId = selectedSiteId;
        _shareToCommunity =
            (existingPost?.visibility ?? CommunityVisibility.private) !=
                CommunityVisibility.private;
        _visibility = existingPost?.visibility == CommunityVisibility.private
            ? CommunityVisibility.siteOnly
            : existingPost?.visibility ?? CommunityVisibility.siteOnly;
        _summaryText = summaryText;
        _weatherSummary = weatherSummary;
        _flyabilitySummary = flyabilitySummary;
        _media = existingPost?.media.toList(growable: true) ?? [];
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _errorMessage = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  SiteSummary? _currentSelectedSite() => _siteById(_sites, _selectedSiteId);

  SiteSummary? _siteById(List<SiteSummary> sites, int? siteId) {
    if (siteId == null) {
      return null;
    }
    for (final site in sites) {
      if (site.id == siteId) {
        return site;
      }
    }
    return null;
  }

  void _insertMemo(String memo) {
    final body = _bodyController.text.trimRight();
    final text = [if (body.isNotEmpty) body, memo.trim()].join('\n\n');
    _bodyController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  Future<void> _pickPhotos() async {
    try {
      final currentImageCount = _media
          .where((item) => item.type == FlightJournalMediaType.image)
          .length;
      final remaining = 6 - currentImageCount;
      if (remaining <= 0) {
        _showMessage('사진은 최대 6장까지 첨부할 수 있습니다.');
        return;
      }

      final files = await _picker.pickMultiImage(
        imageQuality: 78,
        maxWidth: 1800,
      );
      if (files.isEmpty) {
        return;
      }

      final picked = files.take(remaining).map(_toImageMedia).toList();
      setState(() {
        _media = [..._media, ...picked];
      });
      if (files.length > remaining) {
        _showMessage('사진은 최대 6장까지만 첨부했습니다.');
      }
    } catch (_) {
      _showMessage('사진을 불러오지 못했습니다.');
    }
  }

  Future<void> _pickVideo() async {
    try {
      final currentVideoCount = _media
          .where((item) => item.type == FlightJournalMediaType.video)
          .length;
      if (currentVideoCount >= 1) {
        _showMessage('동영상은 현재 1개까지만 첨부할 수 있습니다.');
        return;
      }

      final file = await _picker.pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(minutes: 3),
      );
      if (file == null) {
        return;
      }

      setState(() {
        _media = [..._media, _toVideoMedia(file)];
      });
    } catch (_) {
      _showMessage('동영상을 불러오지 못했습니다.');
    }
  }

  FlightJournalMedia _toImageMedia(XFile file) {
    final now = DateTime.now();
    return FlightJournalMedia(
      id: 'media_${now.microsecondsSinceEpoch}',
      type: FlightJournalMediaType.image,
      localPath: file.path,
      fileName: file.name,
      createdAt: now,
    );
  }

  FlightJournalMedia _toVideoMedia(XFile file) {
    final now = DateTime.now();
    return FlightJournalMedia(
      id: 'media_${now.microsecondsSinceEpoch}',
      type: FlightJournalMediaType.video,
      localPath: file.path,
      fileName: file.name,
      createdAt: now,
    );
  }

  void _removeMedia(String mediaId) {
    setState(() {
      _media =
          _media.where((item) => item.id != mediaId).toList(growable: false);
    });
  }

  Future<void> _save() async {
    final detail = _sessionDetail;
    final analysis = _analysisSummary;
    if (detail == null || analysis == null) {
      return;
    }

    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();
    if (title.isEmpty) {
      _showMessage('제목을 입력해 주세요.');
      return;
    }
    if (body.isEmpty) {
      _showMessage('비행 후기를 입력해 주세요.');
      return;
    }

    final selectedSite = _currentSelectedSite();
    final visibility =
        _shareToCommunity ? _visibility : CommunityVisibility.private;
    if (visibility != CommunityVisibility.private && selectedSite == null) {
      _showMessage('커뮤니티에 공유하려면 연결할 이륙장을 선택해 주세요.');
      return;
    }

    setState(() {
      _saving = true;
    });

    final post = await widget.communityManager.saveJournal(
      FlightJournalDraft(
        postId: _existingPost?.id,
        userId: widget.user.id,
        authorName: widget.user.fullName,
        flightSessionId: detail.session.id,
        siteId: selectedSite?.id,
        siteName: selectedSite?.name ?? detail.session.displaySiteName,
        siteRegion: selectedSite?.region ?? detail.session.displayRegion,
        title: title,
        body: body,
        questionText: _questionController.text.trim(),
        visibility: visibility,
        flightDate: detail.session.startedAt,
        flightStartedAt: detail.session.startedAt,
        flightEndedAt: detail.session.endedAt,
        durationSeconds: detail.session.durationSeconds,
        totalDistanceMeters: detail.session.totalDistanceMeters,
        maxAltitudeMeters: detail.session.maxAltitudeMeters,
        weatherSummary: _weatherSummary,
        flyabilitySummary: _flyabilitySummary,
        summaryText: _summaryText,
        media: _media,
      ),
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _saving = false;
    });

    if (post == null) {
      _showMessage(
        widget.communityManager.errorMessage ?? '비행일지를 저장하지 못했습니다.',
      );
      return;
    }

    Navigator.pushReplacementNamed(
      context,
      AppRoutes.communityPostDetail,
      arguments: CommunityPostDetailArgs(postId: post.id),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('비행일지 작성')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_errorMessage != null ||
        _sessionDetail == null ||
        _analysisSummary == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('비행일지 작성')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_errorMessage ?? '비행일지를 준비하지 못했습니다.'),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _load,
                  child: const Text('다시 불러오기'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final detail = _sessionDetail!;
    final selectedSite = _currentSelectedSite();
    final memo = detail.session.memo.trim();

    return Scaffold(
      appBar: AppBar(
        title: const Text('비행일지 작성'),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: Theme.of(context)
                  .colorScheme
                  .outlineVariant
                  .withValues(alpha: 0.5),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x10000000),
                blurRadius: 18,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: Icon(_shareToCommunity
                  ? Icons.upload_rounded
                  : Icons.lock_outline_rounded),
              label: Text(
                _saving
                    ? '저장 중...'
                    : _shareToCommunity
                        ? selectedSite == null
                            ? '커뮤니티에 게시하기'
                            : '${selectedSite.name} 피드에 게시하기'
                        : '나만 보기로 저장하기',
              ),
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        children: [
          _JournalSummaryHero(session: detail.session),
          const SizedBox(height: 14),
          _SectionCard(
            title: _existingPost == null ? '비행일지 초안' : '비행일지 수정',
            subtitle: _existingPost == null
                ? '기록으로 채운 내용에 오늘 배운 점을 덧붙여 보세요.'
                : '기존에 저장한 내용을 불러왔습니다.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: '제목',
                    hintText: '오늘 비행 어땠나요?',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _bodyController,
                  style: const TextStyle(fontSize: 15, height: 1.55),
                  minLines: 4,
                  maxLines: 10,
                  decoration: const InputDecoration(
                    labelText: '비행 내용',
                    hintText: '비행 중 기억에 남은 장면이나 배운 점을 남겨보세요.',
                  ),
                ),
                if (memo.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _bodyController,
                      builder: (context, value, _) => TextButton.icon(
                        icon: const Icon(Icons.note_add_outlined, size: 18),
                        onPressed: value.text.contains(memo)
                            ? null
                            : () => _insertMemo(memo),
                        label: Text(value.text.contains(memo)
                            ? '현장 메모 추가됨'
                            : '현장 메모 가져오기'),
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: _questionController,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: '질문 (선택)',
                    hintText: '다음 비행에서 확인하고 싶은 점은 무엇인가요?',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionCard(
            title: '이륙장 연결',
            subtitle: '커뮤니티에 공유할 때는 연결할 이륙장을 선택해 주세요.',
            child: DropdownButtonFormField<int?>(
              initialValue: _selectedSiteId,
              decoration: const InputDecoration(
                labelText: '이륙장 커뮤니티',
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('이륙장 선택 안 함'),
                ),
                ..._sites.map(
                  (site) => DropdownMenuItem<int?>(
                    value: site.id,
                    child: Text('${site.region} · ${site.name}'),
                  ),
                ),
              ],
              onChanged: (value) {
                setState(() {
                  _selectedSiteId = value;
                });
              },
            ),
          ),
          const SizedBox(height: 16),
          _SectionCard(
            title: '사진 / 동영상',
            subtitle:
                '사진은 최대 6장, 동영상은 현재 1개까지 첨부할 수 있습니다. 게시 전에 현장 사진을 더하면 피드에서 더 읽기 쉬워집니다.',
            child: Column(
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final stacked = constraints.maxWidth < 380;
                    if (stacked) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _pickPhotos,
                            icon: const Icon(Icons.photo_library_outlined),
                            label: const Text('사진 추가'),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: _pickVideo,
                            icon: const Icon(Icons.videocam_outlined),
                            label: const Text('동영상 추가'),
                          ),
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickPhotos,
                            icon: const Icon(Icons.photo_library_outlined),
                            label: const Text('사진 추가'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickVideo,
                            icon: const Icon(Icons.videocam_outlined),
                            label: const Text('동영상 추가'),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                if (_media.isEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: const Text('아직 첨부한 사진이나 동영상이 없습니다.'),
                  ),
                ] else ...[
                  const SizedBox(height: 14),
                  ..._media.map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _MediaAttachmentTile(
                        media: item,
                        onRemove: () => _removeMedia(item.id),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionCard(
            title: '공유 설정',
            subtitle: '분석과 비행일지를 어떤 범위까지 보여줄지 선택할 수 있습니다.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _shareToCommunity,
                  onChanged: (value) {
                    setState(() {
                      _shareToCommunity = value;
                    });
                  },
                  title: const Text('이륙장 커뮤니티에 공유'),
                  subtitle: Text(
                    _shareToCommunity
                        ? selectedSite == null
                            ? '게시 전에 연결할 이륙장을 선택하면 해당 피드에 바로 올라갑니다.'
                            : '게시 후 ${selectedSite.name} 피드에서 다른 파일럿이 바로 볼 수 있습니다.'
                        : '지금은 나만 볼 수 있도록 저장합니다.',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final visibility in [
                      CommunityVisibility.public,
                      CommunityVisibility.siteOnly,
                    ])
                      ChoiceChip(
                        label: Text(visibility.label),
                        selected:
                            _shareToCommunity && _visibility == visibility,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        selectedColor: const Color(0xFFE0EFF4),
                        backgroundColor: const Color(0xFFF7F9FB),
                        side: BorderSide(
                          color: _shareToCommunity && _visibility == visibility
                              ? const Color(0xFF1F6E82).withValues(alpha: 0.24)
                              : const Color(0xFFE2E8F0),
                        ),
                        onSelected: _shareToCommunity
                            ? (_) {
                                setState(() {
                                  _visibility = visibility;
                                });
                              }
                            : null,
                      ),
                    ChoiceChip(
                      label: const Text('나만 보기'),
                      selected: !_shareToCommunity,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      selectedColor: const Color(0xFFE0EFF4),
                      backgroundColor: const Color(0xFFF7F9FB),
                      side: BorderSide(
                        color: !_shareToCommunity
                            ? const Color(0xFF1F6E82).withValues(alpha: 0.24)
                            : const Color(0xFFE2E8F0),
                      ),
                      onSelected: (_) {
                        setState(() {
                          _shareToCommunity = false;
                        });
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _JournalSummaryHero extends StatelessWidget {
  const _JournalSummaryHero({required this.session});
  final FlightSession session;

  @override
  Widget build(BuildContext context) {
    final date = formatDate(session.startedAt).replaceAll('-', '. ');
    final values = [
      ('비행 시간', formatDuration(session.duration)),
      ('이동 거리', formatDistanceMeters(session.totalDistanceMeters)),
      ('최고 고도', formatAltitudeMeters(session.maxAltitudeMeters)),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 19),
      decoration: BoxDecoration(
        color: const Color(0xFF0F363C),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.check_circle_rounded,
                size: 18, color: Color(0xff75e4ca)),
            const SizedBox(width: 6),
            const Expanded(
                child: Text('비행 기록에서 자동 입력',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xff90efd8)))),
            Text(date,
                style: const TextStyle(fontSize: 12, color: Colors.white)),
          ]),
          const Divider(height: 28, color: Color(0x304DE3C2)),
          Row(children: [
            for (var i = 0; i < values.length; i++) ...[
              if (i != 0) const SizedBox(width: 10),
              Expanded(
                  flex: i == 0 ? 12 : 10,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(values[i].$1,
                            style: const TextStyle(
                                fontSize: 13, color: Color(0xffc2dcde))),
                        const SizedBox(height: 4),
                        FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(values[i].$2,
                                style: const TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white))),
                      ])),
            ],
          ]),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: Theme.of(context)
              .colorScheme
              .outlineVariant
              .withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _MediaAttachmentTile extends StatelessWidget {
  const _MediaAttachmentTile({
    required this.media,
    required this.onRemove,
  });

  final FlightJournalMedia media;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final color = media.type == FlightJournalMediaType.image
        ? const Color(0xFF2A9D8F)
        : const Color(0xFF8B5CF6);
    final icon = media.type == FlightJournalMediaType.image
        ? Icons.photo_camera_back_rounded
        : Icons.play_circle_outline_rounded;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: color.withValues(alpha: 0.14),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  media.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  media.type.label,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onRemove,
            icon: const Icon(Icons.close_rounded),
            tooltip: '첨부 제거',
          ),
        ],
      ),
    );
  }
}
