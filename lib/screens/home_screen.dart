import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../models/download_item.dart';
import '../providers/history_provider.dart';
import '../services/file_service.dart';
import '../providers/playback_history_provider.dart';
import '../providers/player_provider.dart';
import '../providers/settings_provider.dart';
import '../theme/app_color_scheme.dart';
import '../theme/app_colors.dart';
import '../theme/app_durations.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../theme/app_theme.dart';
import '../widgets/add_to_playlist_sheet.dart';
import '../widgets/download_history_tile.dart';
import '../widgets/empty_state_widget.dart';
import '../widgets/recent_play_horizontal_list.dart';
import '../widgets/section_header.dart';
import '../widgets/settings_bottom_sheet.dart';
import 'recent_plays_screen.dart';
import 'search_screen.dart';

/// 앱의 메인 화면 — 최근 활동 허브.
///
/// 최근 재생(가로 스크롤)과 최근 다운로드(세로 리스트)를 표시.
/// 검색은 AppBar의 검색 아이콘을 통해 [SearchScreen]으로 이동.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<HistoryProvider>().loadHistory();
    });
  }

  /// 삭제 대상 [item]이 재생 큐에 있으면 큐에서 제거(또는 정지).
  Future<void> _removeFromPlayerIfNeeded(DownloadItem item) async {
    final player = context.read<PlayerProvider>();
    final queue = player.queue;
    final idx = queue.indexWhere((q) => q.filePath == item.filePath);
    if (idx < 0) return;
    if (queue.length <= 1) {
      await player.stop();
    } else {
      await player.removeFromQueue(idx);
    }
  }

  void _playFromHistory(List<DownloadItem> items, int index) {
    final player = context.read<PlayerProvider>();
    final playAll = context.read<SettingsProvider>().settings.playAllOnTap;
    if (playAll) {
      player.playAll(items, startIndex: index);
    } else {
      player.playTrack(items[index]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = AppColorScheme.of(context);

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // AppBar
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg, AppSpacing.sm, AppSpacing.sm, 0),
                child: Row(
                  children: [
                    Container(
                      width: AppSizes.headerIconBox,
                      height: AppSizes.headerIconBox,
                      decoration: BoxDecoration(
                        gradient: AppColors.primaryGradient,
                        borderRadius:
                            BorderRadius.circular(AppTheme.radiusSm),
                      ),
                      child: const Icon(Icons.music_note,
                          color: Colors.white, size: AppSizes.iconMd),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Tunestash',
                      style: AppTextStyles.sectionHeader,
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: '검색',
                      icon: Icon(Icons.search,
                          color: cs.textSecondary),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const SearchScreen()),
                      ),
                    ),
                    IconButton(
                      tooltip: '설정',
                      icon: Icon(Icons.settings_outlined,
                          color: cs.textSecondary),
                      onPressed: () => SettingsBottomSheet.show(context),
                    ),
                  ],
                ),
              ),
            ),

            // 최근 재생
            _buildRecentlyPlayed(),

            // 최근 다운로드 헤더
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
              sliver: SliverToBoxAdapter(
                child: Selector<HistoryProvider, int>(
                  selector: (_, h) => h.recentCount,
                  builder: (context, count, _) {
                    return Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.md),
                      child: SectionHeader(
                        title: '최근 다운로드',
                        meta: count > 0 ? '$count' : null,
                        horizontalPadding: 0,
                      ),
                    );
                  },
                ),
              ),
            ),

            // 최근 다운로드 목록
            _buildRecentDownloads(),

            const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xxxl)),
          ],
        ),
      ),
    );
  }

  /// 최근 재생 섹션 (가로 스크롤).
  Widget _buildRecentlyPlayed() {
    return Consumer<PlaybackHistoryProvider>(
      builder: (context, playback, _) {
        final recentTracks = playback.getRecentTracks(10);
        if (recentTracks.isEmpty) {
          return const SliverToBoxAdapter(child: SizedBox.shrink());
        }
        return SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(
                    top: AppSpacing.sm, bottom: AppSpacing.xs),
                child: SectionHeader(
                  title: '최근 재생',
                  actionLabel: '모두 보기',
                  onAction: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const RecentPlaysScreen()),
                  ),
                ),
              ),
              Selector<PlayerProvider, DownloadItem?>(
                selector: (_, p) => p.currentTrack,
                builder: (context, currentTrack, _) {
                  return RecentPlayHorizontalList(
                    tracks: recentTracks,
                    currentTrack: currentTrack,
                    fileService: context.read<FileService>(),
                    onTap: (item) {
                      final player = context.read<PlayerProvider>();
                      final playAll = context
                          .read<SettingsProvider>()
                          .settings
                          .playAllOnTap;
                      if (playAll) {
                        final idx = recentTracks.indexOf(item);
                        player.playAll(recentTracks, startIndex: idx);
                      } else {
                        player.playTrack(item);
                      }
                    },
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  /// 최근 다운로드 목록 (세로 리스트).
  Widget _buildRecentDownloads() {
    return Consumer<HistoryProvider>(
      builder: (context, history, _) {
        final recent = history.recentItems;

        if (recent.isEmpty) {
          return const SliverToBoxAdapter(child: EmptyStateWidget());
        }

        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final item = recent[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: DownloadHistoryTile(
                    item: item,
                    fileService: context.read<FileService>(),
                    onDelete: () async {
                      await _removeFromPlayerIfNeeded(item);
                      history.removeItem(item);
                    },
                    onTap: () => _playFromHistory(recent, index),
                    onAddToQueue: () {
                      HapticFeedback.lightImpact();
                      context.read<PlayerProvider>().addToQueue(item);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('재생 대기열에 추가했어요')),
                      );
                    },
                    isFavorite: item.isFavorite,
                    onToggleFavorite: () =>
                        context.read<HistoryProvider>().toggleFavorite(item),
                    onAddToPlaylist: () => AddToPlaylistSheet.show(context,
                        videoId: item.videoId),
                  ).animate().fadeIn(
                      duration: AppDurations.normal,
                      delay: Duration(
                          milliseconds: index * AppDurations.staggerMs)),
                );
              },
              childCount: recent.length,
            ),
          ),
        );
      },
    );
  }
}
