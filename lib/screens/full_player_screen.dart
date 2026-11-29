import 'dart:io';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../models/download_item.dart';
import '../providers/history_provider.dart';
import '../services/file_service.dart';
import '../providers/lyrics_provider.dart';
import '../providers/player_provider.dart';
import '../theme/app_color_scheme.dart';
import '../theme/app_colors.dart';
import '../theme/app_durations.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import '../widgets/add_to_playlist_sheet.dart';
import '../widgets/lyrics_widget.dart';
import '../widgets/seek_bar.dart';
import 'car_mode_screen.dart';
import 'queue_screen.dart';

/// 전체 화면 플레이어.
///
/// 미니 플레이어에서 탭하여 진입. 앨범아트 기반 앰비언트 배경, 곡 정보·좋아요,
/// 시크바, 컨트롤(이전/재생/다음), 셔플/반복 토글을 제공.
/// 보조 기능(가사·플레이리스트 추가·재생 대기열)은 하단 액션 행으로 분리하고,
/// 화면 모드 전환인 [CarModeScreen]만 AppBar에 배치.
class FullPlayerScreen extends StatefulWidget {
  const FullPlayerScreen({super.key});

  @override
  State<FullPlayerScreen> createState() => _FullPlayerScreenState();
}

class _FullPlayerScreenState extends State<FullPlayerScreen> {
  bool _isLyricsVisible = false;

  /// 가사 확대 모드 여부. 가사 영역을 넓히고 플레이어를 컴팩트 바로 축소.
  bool _isLyricsExpanded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<PlayerProvider>().setFullPlayerOpen(true);
    });
  }

  @override
  void dispose() {
    final provider = _playerProvider;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      provider?.setFullPlayerOpen(false);
    });
    super.dispose();
  }

  PlayerProvider? _playerProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _playerProvider = context.read<PlayerProvider>();
  }

  /// 가사 표시 토글. 표시로 전환될 때 [track]의 가사 로드.
  void _toggleLyrics(DownloadItem track) {
    HapticFeedback.selectionClick();
    setState(() {
      _isLyricsVisible = !_isLyricsVisible;
      if (!_isLyricsVisible) _isLyricsExpanded = false;
    });
    if (_isLyricsVisible) _loadLyrics(track);
  }

  /// 가사 확대 모드 전환.
  void _toggleLyricsExpanded() {
    HapticFeedback.selectionClick();
    setState(() => _isLyricsExpanded = !_isLyricsExpanded);
  }

  /// [track] 가사 로드. 재생 길이를 함께 넘겨 길이가 맞는 가사 버전 선택.
  void _loadLyrics(DownloadItem track) {
    final duration = context.read<PlayerProvider>().duration;
    context.read<LyricsProvider>().loadLyrics(track, duration: duration);
  }

  /// 가사 표시 중 곡이 바뀌면 새 곡 가사로 교체.
  void _syncLyricsWithTrack(DownloadItem track) {
    if (!_isLyricsVisible) return;
    if (context.read<LyricsProvider>().currentVideoId == track.videoId) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadLyrics(track);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = AppColorScheme.of(context);

    return PopScope(
      canPop: !_isLyricsExpanded,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _toggleLyricsExpanded();
      },
      child: Scaffold(
        backgroundColor: cs.scaffoldBackground,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          centerTitle: true,
          leading: IconButton(
            tooltip: '플레이어 닫기',
            icon: const Icon(Icons.keyboard_arrow_down, size: AppSizes.iconXl),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            '지금 재생 중',
            style: AppTextStyles.overline.copyWith(
              color: cs.textSecondary,
              fontSize: 12,
              letterSpacing: 1.2,
            ),
          ),
          actions: [
            IconButton(
              tooltip: '차량 모드',
              icon: Icon(
                Icons.directions_car_outlined,
                color: cs.textSecondary,
              ),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CarModeScreen()),
              ),
            ),
          ],
        ),
        body: Selector<PlayerProvider, DownloadItem?>(
          selector: (_, p) => p.currentTrack,
          builder: (context, track, _) {
            if (track == null) {
              return Center(
                child: Text(
                  '재생 중인 곡이 없습니다',
                  style: TextStyle(color: cs.textTertiary),
                ),
              );
            }

            _syncLyricsWithTrack(track);

            final title = track.fileName.endsWith('.m4a')
                ? track.fileName.substring(0, track.fileName.length - 4)
                : track.fileName;
            final artist = track.artistName ?? track.channelName ?? '';

            final screenWidth = MediaQuery.of(context).size.width;
            final artPadding = screenWidth > 400
                ? AppSpacing.hero
                : AppSpacing.xxl;

            return Stack(
              children: [
                // 앰비언트 배경 — 앨범아트를 크게 블러 처리해 곡마다 다른 분위기 연출
                Positioned.fill(
                  child: _buildAmbientBackdrop(context, track, cs),
                ),
                SafeArea(
                  child: Column(
                    children: [
                      // extendBodyBehindAppBar로 SafeArea 상단 여백에 AppBar 높이가 이미 포함됨.
                      if (_isLyricsVisible) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Expanded(
                          child: AnimatedPadding(
                            duration: AppDurations.normal,
                            curve: Curves.easeOutCubic,
                            padding: EdgeInsets.symmetric(
                              horizontal: _isLyricsExpanded
                                  ? AppSpacing.md
                                  : AppSpacing.xxl,
                            ),
                            child: LyricsWidget(
                              expanded: _isLyricsExpanded,
                              onToggleExpand: _toggleLyricsExpanded,
                            ),
                          ),
                        ),
                        SizedBox(
                          height: _isLyricsExpanded
                              ? AppSpacing.sm
                              : AppSpacing.xl,
                        ),
                      ] else ...[
                        // 남은 높이 안에서 정사각형으로 축소 — 큰 글꼴·작은 화면에서도 오버플로 방지
                        Expanded(
                          child: Center(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                artPadding,
                                AppSpacing.lg,
                                artPadding,
                                AppSpacing.xxl,
                              ),
                              child: AspectRatio(
                                aspectRatio: 1,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                      AppTheme.radiusLg,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.35,
                                        ),
                                        blurRadius: 32,
                                        offset: const Offset(0, 16),
                                      ),
                                    ],
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      AppTheme.radiusLg,
                                    ),
                                    child: _buildAlbumArt(context, track, cs),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      AnimatedSize(
                        duration: AppDurations.normal,
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.bottomCenter,
                        child: _isLyricsExpanded
                            ? _buildCompactPlayer(
                                context,
                                track,
                                title,
                                artist,
                                cs,
                              )
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // 곡 정보 + 좋아요
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      left: AppSpacing.xxl,
                                      right: AppSpacing.md,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                title,
                                                // 가사 표시 중에는 가사 영역 확보를 위해 한 줄로 축소
                                                maxLines: _isLyricsVisible
                                                    ? 1
                                                    : 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTextStyles.titleLarge
                                                    .copyWith(
                                                      fontSize: _isLyricsVisible
                                                          ? 18
                                                          : 22,
                                                      letterSpacing: -0.3,
                                                    ),
                                              ),
                                              if (artist.isNotEmpty) ...[
                                                const SizedBox(
                                                  height: AppSpacing.xs,
                                                ),
                                                Text(
                                                  artist,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: AppTextStyles.subtitle
                                                      .copyWith(
                                                        color: cs.textSecondary,
                                                      ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        if (!track.isStreaming)
                                          _buildFavoriteButton(track),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.lg),
                                  const SeekBar(fullSize: true),
                                  const SizedBox(height: AppSpacing.sm),
                                  _buildControls(context),
                                  const SizedBox(height: AppSpacing.lg),
                                  _buildActionRow(context, track),
                                  const SizedBox(height: AppSpacing.lg),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// 가사 확대 모드에서 표시하는 컴팩트 플레이어 바.
  ///
  /// 썸네일·곡명·진행 시간·얇은 진행 바와 이전/재생/다음, 가사 축소 버튼만 남겨
  /// 가사 영역을 최대한 확보.
  Widget _buildCompactPlayer(
    BuildContext context,
    DownloadItem track,
    String title,
    String artist,
    AppColorScheme cs,
  ) {
    final player = context.read<PlayerProvider>();
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: cs.surfaceVariant.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: cs.border.withValues(alpha: 0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.xs,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                // 썸네일·곡 정보 탭 → 가사 축소 (버튼 영역과 탭 영역 분리)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggleLyricsExpanded,
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusSm,
                          ),
                          child: SizedBox.square(
                            dimension: 44,
                            child: _buildAlbumArt(context, track, cs),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.bodySmall.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Selector<PlayerProvider, (Duration, Duration)>(
                                selector: (_, p) => (p.position, p.duration),
                                builder: (context, d, _) => Text(
                                  '${FormatUtils.duration(d.$1)} / '
                                  '${FormatUtils.duration(d.$2)}'
                                  '${artist.isNotEmpty ? ' · $artist' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.caption.copyWith(
                                    color: cs.textTertiary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '이전 곡',
                  icon: const Icon(Icons.skip_previous_rounded),
                  color: cs.textPrimary,
                  onPressed: player.skipPrevious,
                ),
                Selector<PlayerProvider, bool>(
                  selector: (_, p) => p.isPlaying,
                  builder: (context, isPlaying, _) => IconButton.filled(
                    tooltip: isPlaying ? '일시정지' : '재생',
                    style: IconButton.styleFrom(
                      backgroundColor: cs.primary,
                      foregroundColor: Colors.white,
                    ),
                    icon: Icon(
                      isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      isPlaying ? player.pause() : player.resume();
                    },
                  ),
                ),
                IconButton(
                  tooltip: '다음 곡',
                  icon: const Icon(Icons.skip_next_rounded),
                  color: cs.textPrimary,
                  onPressed: player.skipNext,
                ),
              ],
            ),
          ),
          // 얇은 진행 바 (하단 가장자리)
          Selector<PlayerProvider, double>(
            selector: (_, p) => p.duration.inMilliseconds > 0
                ? (p.position.inMilliseconds / p.duration.inMilliseconds).clamp(
                    0.0,
                    1.0,
                  )
                : 0.0,
            builder: (context, progress, _) => LinearProgressIndicator(
              value: progress,
              minHeight: 3,
              backgroundColor: cs.border,
              valueColor: AlwaysStoppedAnimation(cs.primaryLight),
            ),
          ),
        ],
      ),
    );
  }

  /// 좋아요 토글 버튼. [HistoryProvider] 변경 시 재빌드.
  Widget _buildFavoriteButton(DownloadItem track) {
    return Selector<HistoryProvider, bool>(
      selector: (_, h) => track.isFavorite,
      builder: (context, isFav, _) {
        final cs = AppColorScheme.of(context);
        return IconButton(
          tooltip: isFav ? '좋아요 취소' : '좋아요',
          onPressed: () {
            HapticFeedback.lightImpact();
            context.read<HistoryProvider>().toggleFavorite(track);
          },
          icon: AnimatedSwitcher(
            duration: AppDurations.fast,
            transitionBuilder: (child, anim) =>
                ScaleTransition(scale: anim, child: child),
            child: Icon(
              isFav ? Icons.favorite : Icons.favorite_border,
              key: ValueKey(isFav),
              color: isFav ? cs.error : cs.textSecondary,
              size: AppSizes.iconXl,
            ),
          ),
        );
      },
    );
  }

  /// 하단 보조 액션 행 (가사·플레이리스트 담기·재생 대기열).
  Widget _buildActionRow(BuildContext context, DownloadItem track) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _ActionChip(
            icon: _isLyricsVisible ? Icons.lyrics : Icons.lyrics_outlined,
            label: '가사',
            isActive: _isLyricsVisible,
            onTap: () => _toggleLyrics(track),
          ),
          if (!track.isStreaming)
            _ActionChip(
              icon: Icons.playlist_add,
              label: '담기',
              onTap: () =>
                  AddToPlaylistSheet.show(context, videoId: track.videoId),
            ),
          _ActionChip(
            icon: Icons.queue_music,
            label: '대기열',
            onTap: () => QueueScreen.show(context),
          ),
        ],
      ),
    );
  }

  /// 현재 곡 앨범아트를 블러 처리한 앰비언트 배경.
  Widget _buildAmbientBackdrop(
    BuildContext context,
    DownloadItem track,
    AppColorScheme cs,
  ) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Opacity(
          opacity: 0.55,
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
            child: _buildAlbumArt(context, track, cs),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                cs.scaffoldBackground.withValues(alpha: 0.35),
                cs.scaffoldBackground.withValues(alpha: 0.8),
                cs.scaffoldBackground,
              ],
              stops: const [0.0, 0.55, 1.0],
            ),
          ),
        ),
      ],
    );
  }

  /// 셔플·반복 활성 시 아이콘 아래 표시하는 점 인디케이터.
  Widget _activeDot(AppColorScheme cs) {
    return Container(
      width: AppSpacing.xs,
      height: AppSpacing.xs,
      decoration: BoxDecoration(shape: BoxShape.circle, color: cs.primaryLight),
    );
  }

  Widget _buildControls(BuildContext context) {
    return Selector<PlayerProvider, (bool, bool, LoopMode)>(
      selector: (_, p) => (p.isPlaying, p.isShuffleEnabled, p.loopMode),
      builder: (context, data, _) {
        final (isPlaying, isShuffleActive, loopMode) = data;
        final isRepeatActive = loopMode != LoopMode.off;
        final player = context.read<PlayerProvider>();
        final cs = AppColorScheme.of(context);

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // 셔플
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: isShuffleActive ? '셔플 끄기' : '셔플',
                    icon: AnimatedSwitcher(
                      duration: AppDurations.fast,
                      child: Icon(
                        Icons.shuffle,
                        key: ValueKey(isShuffleActive),
                        color: isShuffleActive ? cs.primary : cs.textTertiary,
                      ),
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      player.toggleShuffle();
                    },
                  ),
                  if (isShuffleActive)
                    _activeDot(cs)
                  else
                    const SizedBox(height: AppSpacing.xs),
                ],
              ),
              // 이전
              IconButton(
                tooltip: '이전 곡',
                icon: const Icon(Icons.skip_previous, size: AppSizes.iconXxxl),
                color: cs.textPrimary,
                onPressed: () => player.skipPrevious(),
              ),
              // 재생/일시정지
              Container(
                width: AppSizes.playButtonSize,
                height: AppSizes.playButtonSize,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.primaryGradient,
                ),
                child: IconButton(
                  tooltip: isPlaying ? '일시정지' : '재생',
                  icon: AnimatedSwitcher(
                    duration: AppDurations.fast,
                    child: Icon(
                      isPlaying ? Icons.pause : Icons.play_arrow,
                      key: ValueKey(isPlaying),
                      size: AppSizes.iconXxl,
                      color: Colors.white,
                    ),
                  ),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    isPlaying ? player.pause() : player.resume();
                  },
                ),
              ),
              // 다음
              IconButton(
                tooltip: '다음 곡',
                icon: const Icon(Icons.skip_next, size: AppSizes.iconXxxl),
                color: cs.textPrimary,
                onPressed: () => player.skipNext(),
              ),
              // 반복
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: _loopModeLabel(loopMode),
                    icon: AnimatedSwitcher(
                      duration: AppDurations.fast,
                      child: Icon(
                        _loopModeIcon(loopMode),
                        key: ValueKey(loopMode),
                        color: isRepeatActive ? cs.primary : cs.textTertiary,
                      ),
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      player.cycleLoopMode();
                    },
                  ),
                  if (isRepeatActive)
                    _activeDot(cs)
                  else
                    const SizedBox(height: AppSpacing.xs),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  String _loopModeLabel(LoopMode mode) {
    return switch (mode) {
      LoopMode.off => '반복 끔',
      LoopMode.all => '전체 반복',
      LoopMode.one => '한 곡 반복',
    };
  }

  IconData _loopModeIcon(LoopMode mode) {
    return switch (mode) {
      LoopMode.one => Icons.repeat_one,
      _ => Icons.repeat,
    };
  }

  /// 로컬 파일 우선, 네트워크 URL 폴백으로 앨범아트 반환.
  Widget _buildAlbumArt(
    BuildContext context,
    DownloadItem track,
    AppColorScheme cs,
  ) {
    final url = track.thumbnailUrl;
    if (url == null) return _placeholderArt(cs);

    if (url.startsWith('/')) {
      return Image.file(
        File(url),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholderArt(cs),
      );
    }

    final localPath = context.read<FileService>().getLocalThumbnailPathSync(
      track.fileName,
    );
    if (localPath != null) {
      return Image.file(
        File(localPath),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholderArt(cs),
      );
    }

    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      placeholder: (context, url) => _placeholderArt(cs),
      errorWidget: (context, url, error) => _placeholderArt(cs),
    );
  }

  Widget _placeholderArt(AppColorScheme cs) {
    return Container(
      color: cs.surfaceVariant,
      child: Icon(
        Icons.music_note,
        color: cs.primaryLight,
        size: AppSizes.iconMega,
      ),
    );
  }
}

/// 전체 플레이어 하단 보조 액션 버튼.
///
/// 아이콘과 짧은 라벨을 세로로 배치해 아이콘만 있을 때의 의미 모호성 해소.
/// [FullPlayerScreen]의 하단 액션 행에서 사용.
class _ActionChip extends StatelessWidget {
  /// 표시 아이콘.
  final IconData icon;

  /// 아이콘 하단 라벨.
  final String label;

  /// 활성 상태 여부. true 시 강조 색상 적용.
  final bool isActive;

  /// 탭 콜백.
  final VoidCallback onTap;

  const _ActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isActive = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = AppColorScheme.of(context);
    final color = isActive ? cs.primaryLight : cs.textSecondary;
    return Semantics(
      button: true,
      toggled: isActive ? true : null,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: AppSizes.iconLg),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                label,
                style: AppTextStyles.caption.copyWith(
                  color: color,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
