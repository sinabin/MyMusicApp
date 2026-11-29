import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';
import '../models/app_exception.dart';
import '../models/download_item.dart';
import '../models/recommendation.dart';
import '../models/video_info.dart';
import '../providers/download_provider.dart';
import '../providers/history_provider.dart';
import '../providers/player_provider.dart';
import '../providers/recommendation_provider.dart';
import '../providers/settings_provider.dart';
import '../services/youtube_service.dart';
import '../theme/app_color_scheme.dart';
import '../theme/app_durations.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../theme/app_theme.dart';
import '../widgets/download_failure_snack_bar.dart';
import '../widgets/recommendation_card.dart';
import '../widgets/recommendation_detail_sheet.dart';
import '../widgets/screen_header.dart';
import '../widgets/section_header.dart';

/// 음악 추천 화면.
///
/// [RecommendationProvider]를 구독하여 섹션별 추천 목록을 표시.
/// 상태별 UI: 로딩(shimmer), 에러(재시도), 빈 결과, 섹션별 결과 목록.
/// 섹션당 [_collapsedCount]건을 먼저 보여주고 "더 보기"로 펼치는 점진적 공개 방식 사용.
class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  /// 접힌 상태에서 섹션당 노출하는 항목 수.
  static const _collapsedCount = 4;

  /// 사용자가 펼친 섹션 키 집합.
  final Set<String> _expandedSections = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<RecommendationProvider>().loadSectioned();
    });
  }

  /// 스트리밍 재생 시작.
  Future<void> _onStream(Recommendation rec) async {
    final yt = context.read<YouTubeService>();
    final Uri streamUrl;
    try {
      streamUrl = await yt.getAudioStreamUrl(rec.videoId);
    } catch (e) {
      if (mounted) {
        final msg = e is AppException ? e.userMessage : 'Streaming failed';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      }
      return;
    }

    if (!mounted) return;

    final streamItem = DownloadItem.streaming(
      videoId: rec.videoId,
      title: rec.title,
      streamUrl: streamUrl.toString(),
      thumbnailUrl: rec.thumbnailUrl,
      channelName: rec.channelName,
      channelId: rec.channelId,
      durationInMs: rec.duration?.inMilliseconds,
    );

    context.read<PlayerProvider>().playTrack(streamItem);
  }

  Future<void> _onDownload(Recommendation rec) async {
    final downloadProvider = context.read<DownloadProvider>();

    if (downloadProvider.status.isActive) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('다운로드가 이미 진행 중입니다')),
        );
      }
      return;
    }

    final videoInfo = VideoInfo(
      videoId: rec.videoId,
      title: rec.title,
      channelName: rec.channelName,
      duration: rec.duration ?? Duration.zero,
      thumbnailUrl: rec.thumbnailUrl,
      channelId: rec.channelId,
    );

    final settings = context.read<SettingsProvider>().settings;
    final historyProvider = context.read<HistoryProvider>();
    final recProvider = context.read<RecommendationProvider>();

    final item = await downloadProvider.startDownload(
      videoInfo: videoInfo,
      savePath: settings.savePath,
    );

    if (item == null) {
      // startDownload는 실패 시에도 예외 없이 null 반환 → 상태로 실패 여부 판별.
      final errorMsg = downloadProvider.lastErrorMessage;
      if (errorMsg != null && mounted) {
        DownloadFailureSnackBar.show(context,
            title: rec.title, message: errorMsg);
      }
      return;
    }

    historyProvider.addItem(item);
    recProvider.removeFromCurrent(rec.videoId);
    recProvider.markCacheStale();
    if (mounted) {
      final cs = AppColorScheme.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(Icons.check_circle, color: cs.success, size: AppSizes.iconMd),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${rec.title} 다운로드 완료',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = AppColorScheme.of(context);

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // 헤더
            SliverToBoxAdapter(
              child: Consumer<RecommendationProvider>(
                builder: (context, provider, _) {
                  return ScreenHeader(
                    title: '추천',
                    subtitle: '보관함과 청취 기록을 바탕으로 골랐어요',
                    actions: [
                      IconButton(
                        tooltip: '추천 새로고침',
                        icon: Icon(Icons.refresh, color: cs.textSecondary),
                        onPressed: provider.isLoading
                            ? null
                            : () {
                                _expandedSections.clear();
                                provider.loadSectioned(force: true);
                              },
                      ),
                    ],
                  );
                },
              ).animate().fadeIn(duration: AppDurations.normal),
            ),

            // 섹션별 추천 목록
            Consumer<RecommendationProvider>(
              builder: (context, recProvider, _) {
                // 로딩
                if (recProvider.isLoading) {
                  return _buildShimmer(cs);
                }

                // 에러
                if (recProvider.error != null) {
                  return _buildError(recProvider, cs);
                }

                // 빈 결과
                final sectioned = recProvider.sectioned;
                if (sectioned == null || sectioned.isEmpty) {
                  return _buildEmpty(cs);
                }

                // 섹션별 결과 목록
                return _buildSections(recProvider, cs);
              },
            ),

            // Bottom padding
            const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xxxl)),
          ],
        ),
      ),
    );
  }

  /// 섹션별 추천 목록 위젯 생성.
  Widget _buildSections(RecommendationProvider recProvider, AppColorScheme cs) {
    final sections = <(String, String, List<Recommendation>)>[
      ('forYou', '맞춤 추천', recProvider.forYouItems),
      ('trending', '지금 뜨는 곡', recProvider.trendingItems),
      ('similar', '비슷한 곡', recProvider.similarItems),
    ].where((s) => s.$3.isNotEmpty).toList();

    return Selector<DownloadProvider, (bool, String?)>(
      selector: (_, dp) => (dp.status.isActive, dp.currentVideoId),
      builder: (context, data, _) {
        final (isActive, currentVideoId) = data;
        final children = <Widget>[];
        for (final (key, title, items) in sections) {
          if (children.isNotEmpty) {
            children.add(const SizedBox(height: AppSpacing.xl));
          }
          children.add(SectionHeader(
            title: title,
            meta: '${items.length}',
          ));
          children.add(Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
            child: _buildSectionItems(
              key,
              items,
              isActive,
              currentVideoId,
              recProvider,
              cs,
            ),
          ));
        }
        return SliverList(delegate: SliverChildListDelegate(children));
      },
    );
  }

  /// 섹션별 아이템 목록 위젯 (접기·펼치기 포함).
  Widget _buildSectionItems(
    String sectionKey,
    List<Recommendation> items,
    bool isDownloadActive,
    String? currentVideoId,
    RecommendationProvider recProvider,
    AppColorScheme cs,
  ) {
    final isExpanded = _expandedSections.contains(sectionKey);
    final canExpand = items.length > _collapsedCount;
    final visibleItems =
        isExpanded || !canExpand ? items : items.take(_collapsedCount).toList();

    return AnimatedSize(
      duration: AppDurations.normal,
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Column(
        children: [
          for (int i = 0; i < visibleItems.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _buildCard(
                visibleItems[i],
                isDownloadActive,
                currentVideoId,
                recProvider,
              ).animate().fadeIn(
                    duration: AppDurations.normal,
                    delay: Duration(
                      milliseconds: ((i % _collapsedCount) * AppDurations.staggerMs)
                          .clamp(0, AppDurations.staggerMaxLongMs),
                    ),
                  ),
            ),
          if (canExpand)
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => setState(() {
                  isExpanded
                      ? _expandedSections.remove(sectionKey)
                      : _expandedSections.add(sectionKey);
                }),
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(AppSizes.touchTarget),
                  backgroundColor: cs.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                    side: BorderSide(color: cs.border),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isExpanded
                          ? '접기'
                          : '${items.length - _collapsedCount}곡 더 보기',
                      style: AppTextStyles.bodySmall,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Icon(
                      isExpanded ? Icons.expand_less : Icons.expand_more,
                      size: AppSizes.iconMd,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 개별 추천 카드 위젯 생성.
  Widget _buildCard(
    Recommendation rec,
    bool isDownloadActive,
    String? currentVideoId,
    RecommendationProvider recProvider,
  ) {
    final isThis = isDownloadActive && currentVideoId == rec.videoId;
    return RecommendationCard(
      recommendation: rec,
      isDownloading: isThis,
      onDownload: () => _onDownload(rec),
      onDismiss: () => recProvider.dismiss(rec.videoId),
      onTap: () => RecommendationDetailSheet.show(
        context,
        recommendation: rec,
        onDownload: () => _onDownload(rec),
        onStream: () => _onStream(rec),
        isDownloading: isThis,
      ),
    );
  }

  /// 로딩 shimmer 위젯.
  Widget _buildShimmer(AppColorScheme cs) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Shimmer.fromColors(
                baseColor: cs.surface,
                highlightColor: cs.surfaceVariant,
                child: Container(
                  height: AppSizes.thumbnailXl,
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  ),
                ),
              ),
            );
          },
          childCount: 6,
        ),
      ),
    );
  }

  /// 에러 상태 위젯.
  Widget _buildError(RecommendationProvider provider, AppColorScheme cs) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      sliver: SliverToBoxAdapter(
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            border: Border.all(color: cs.border),
          ),
          child: Column(
            children: [
              Icon(
                Icons.cloud_off,
                color: cs.textTertiary,
                size: AppSizes.iconHero,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                provider.error!,
                style: AppTextStyles.body.copyWith(color: cs.textSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              TextButton.icon(
                onPressed: () => provider.loadSectioned(force: true),
                icon: const Icon(Icons.refresh, size: AppSizes.iconMsl),
                label: const Text('다시 시도'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 빈 결과 상태 위젯.
  Widget _buildEmpty(AppColorScheme cs) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      sliver: SliverToBoxAdapter(
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            border: Border.all(color: cs.border),
          ),
          child: Column(
            children: [
              Icon(
                Icons.music_note_outlined,
                color: cs.textTertiary,
                size: AppSizes.iconHero,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                '새로운 추천을 준비 중입니다',
                style: AppTextStyles.body.copyWith(color: cs.textSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '더 많은 곡을 다운로드하면 정확한 추천이 가능해요',
                style: AppTextStyles.caption.copyWith(color: cs.textTertiary),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
