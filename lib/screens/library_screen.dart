import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../models/download_item.dart';
import '../providers/history_provider.dart';
import '../services/file_service.dart';
import '../providers/playback_history_provider.dart';
import '../providers/playlist_provider.dart';
import '../theme/app_color_scheme.dart';
import '../theme/app_durations.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import '../widgets/create_playlist_sheet.dart';
import '../widgets/auto_playlist_section.dart';
import '../widgets/empty_state_widget.dart';
import '../widgets/library_quick_card.dart';
import '../widgets/playlist_tile.dart';
import '../widgets/screen_header.dart';
import '../widgets/section_header.dart';
import 'all_songs_screen.dart';
import 'artist_explorer_screen.dart';
import 'favorites_screen.dart';
import 'playlist_detail_screen.dart';
import 'recent_plays_screen.dart';

/// 라이브러리 메인 화면.
///
/// 빠른 접근 카드(좋아요·최근 재생·전체 곡), 아티스트 탐색 진입점,
/// [AutoPlaylistSection] 스마트 믹스, 플레이리스트 목록을 표시.
/// 최근 재생 가로 목록은 [HomeScreen]과 중복되므로 이 화면에서는 생략.
/// [MainShell]의 3번째 탭으로 사용.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<PlaylistProvider>().loadPlaylists();
    });
  }

  void _push(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final cs = AppColorScheme.of(context);

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // 헤더 — 보관함 규모를 한 줄로 요약
            SliverToBoxAdapter(
              child: Selector2<HistoryProvider, PlaylistProvider, (int, int)>(
                selector: (_, h, p) => (h.count, p.count),
                builder: (context, counts, _) {
                  final (songCount, playlistCount) = counts;
                  return ScreenHeader(
                    title: '보관함',
                    subtitle: '$songCount곡 · 플레이리스트 $playlistCount개',
                    actions: [
                      IconButton(
                        tooltip: '플레이리스트 만들기',
                        icon: Icon(Icons.add, color: cs.textSecondary),
                        onPressed: () => CreatePlaylistSheet.show(context),
                      ),
                    ],
                  );
                },
              ).animate().fadeIn(duration: AppDurations.normal),
            ),

            // 빠른 접근 카드
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
                child: Consumer2<HistoryProvider, PlaybackHistoryProvider>(
                  builder: (context, history, playback, _) {
                    return Row(
                      children: [
                        LibraryQuickCard(
                          icon: Icons.favorite,
                          label: '좋아요',
                          count: history.favorites.length,
                          color: cs.error,
                          onTap: () => _push(const FavoritesScreen()),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        LibraryQuickCard(
                          icon: Icons.history,
                          label: '최근 재생',
                          count: playback.recentCount,
                          color: cs.secondary,
                          onTap: () => _push(const RecentPlaysScreen()),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        LibraryQuickCard(
                          icon: Icons.music_note,
                          label: '전체 곡',
                          count: history.count,
                          color: cs.primaryLight,
                          onTap: () => _push(const AllSongsScreen()),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),

            // 아티스트 탐색 진입점
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xxl,
                  AppSpacing.md,
                  AppSpacing.xxl,
                  0,
                ),
                child: _ArtistsEntryTile(
                  onTap: () => _push(const ArtistExplorerScreen()),
                ),
              ),
            ),

            // 스마트 믹스
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(top: AppSpacing.xl),
                child: AutoPlaylistSection(),
              ),
            ),

            // 플레이리스트 헤더
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xl),
                child: Selector<PlaylistProvider, int>(
                  selector: (_, p) => p.count,
                  builder: (context, count, _) {
                    return SectionHeader(
                      title: '플레이리스트',
                      meta: count > 0 ? '$count' : null,
                      actionLabel: '새로 만들기',
                      actionIcon: Icons.add,
                      onAction: () => CreatePlaylistSheet.show(context),
                    );
                  },
                ),
              ),
            ),

            // 플레이리스트 목록
            Consumer<PlaylistProvider>(
              builder: (context, provider, _) {
                if (provider.playlists.isEmpty) {
                  return const SliverToBoxAdapter(
                    child: EmptyStateWidget(
                      icon: Icons.queue_music,
                      title: '아직 플레이리스트가 없어요',
                      description: '좋아하는 곡을 모아 나만의 플레이리스트를 만들어 보세요',
                    ),
                  );
                }
                final fileService = context.read<FileService>();
                return SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final playlist = provider.playlists[index];
                        final tracks = provider.getTracksForPlaylist(playlist);
                        final urls = tracks
                            .take(4)
                            .map((t) => _resolveThumbUrl(t, fileService))
                            .toList();
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: PlaylistTile(
                            playlist: playlist,
                            thumbnailUrls: urls,
                            subtitle: FormatUtils.trackCount(tracks.length),
                            onTap: () => _push(
                              PlaylistDetailScreen(playlist: playlist),
                            ),
                            onDelete: () => provider.deletePlaylist(playlist),
                          ).animate().fadeIn(
                                duration: AppDurations.normal,
                                delay: Duration(
                                  milliseconds: (index * AppDurations.staggerMs)
                                      .clamp(0, AppDurations.staggerMaxLongMs),
                                ),
                              ),
                        );
                      },
                      childCount: provider.playlists.length,
                    ),
                  ),
                );
              },
            ),

            const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xxxl)),
          ],
        ),
      ),
    );
  }

  /// 로컬 썸네일 경로 우선 해결. 네트워크 URL 폴백.
  String? _resolveThumbUrl(DownloadItem t, FileService fileService) {
    final url = t.thumbnailUrl;
    if (url == null) return null;
    if (url.startsWith('/')) return url;
    return fileService.getLocalThumbnailPathSync(t.fileName) ?? url;
  }
}

/// 아티스트 탐색 화면 진입 타일.
///
/// [InkWell] 리플로 탭 피드백을 제공하며 [ArtistExplorerScreen]으로 이동.
class _ArtistsEntryTile extends StatelessWidget {
  /// 탭 콜백.
  final VoidCallback onTap;

  const _ArtistsEntryTile({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = AppColorScheme.of(context);
    return Material(
      color: cs.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        side: BorderSide(color: cs.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: cs.primarySurface,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.people_alt_outlined,
                    color: cs.primaryLight, size: AppSizes.iconMd),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '아티스트',
                      style: AppTextStyles.tileTitle
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '자주 듣는 아티스트의 인기곡과 비슷한 아티스트',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption
                          .copyWith(color: cs.textTertiary),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: cs.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}
