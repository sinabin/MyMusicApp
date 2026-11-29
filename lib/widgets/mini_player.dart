import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/download_item.dart';
import '../providers/history_provider.dart';
import '../providers/player_provider.dart';
import '../screens/full_player_screen.dart';
import '../services/file_service.dart';
import '../app.dart';
import '../theme/app_color_scheme.dart';
import '../theme/app_durations.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../theme/app_theme.dart';

/// 하단 고정 미니 플레이어 위젯.
///
/// 진행 바·썸네일·곡명·아티스트와 좋아요·재생/일시정지·다음 곡 버튼 표시.
/// 탭 시 [FullPlayerScreen]으로 이동.
/// [MainShell]에서는 탭 바 위 플로팅 카드로, 푸시된 화면에서는 [App] 하단 바로 표시.
class MiniPlayer extends StatelessWidget {
  /// true 시 좌우 여백·라운드 모서리를 가진 플로팅 카드 형태로 표시.
  final bool floating;

  const MiniPlayer({super.key, this.floating = false});

  @override
  Widget build(BuildContext context) {
    final cs = AppColorScheme.of(context);
    return Consumer2<PlayerProvider, HistoryProvider>(
      builder: (context, player, history, _) {
        final track = player.currentTrack;
        if (track == null || !player.isMiniPlayerVisible) {
          return const SizedBox.shrink();
        }
        if (player.isFullPlayerOpen) return const SizedBox.shrink();

        final title = track.fileName.endsWith('.m4a')
            ? track.fileName.substring(0, track.fileName.length - 4)
            : track.fileName;
        final artist = track.artistName ?? track.channelName ?? '';
        final progress = player.duration.inMilliseconds > 0
            ? player.position.inMilliseconds / player.duration.inMilliseconds
            : 0.0;

        // App.builder(Navigator 바깥)에서도 렌더링되므로 Material 조상을 직접 제공.
        // Overlay가 없어 Tooltip은 사용할 수 없으며, 대신 Semantics 라벨로 접근성 확보.
        return Material(
          type: MaterialType.transparency,
          child: AnimatedSize(
            duration: AppDurations.normal,
            curve: Curves.easeInOut,
            child: Container(
              margin: floating
                  ? const EdgeInsets.fromLTRB(
                      AppSpacing.sm,
                      AppSpacing.xs,
                      AppSpacing.sm,
                      AppSpacing.xs,
                    )
                  : EdgeInsets.zero,
              clipBehavior: floating ? Clip.antiAlias : Clip.none,
              decoration: floating
                  ? BoxDecoration(
                      color: cs.surfaceVariant,
                      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    )
                  : BoxDecoration(
                      color: cs.surface,
                      border: Border(
                        top: BorderSide(color: cs.border, width: 1),
                      ),
                    ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                verticalDirection: floating
                    ? VerticalDirection.up
                    : VerticalDirection.down,
                children: [
                  // 진행 바 (플로팅 카드에서는 하단 가장자리)
                  LinearProgressIndicator(
                    value: progress.clamp(0.0, 1.0),
                    minHeight: AppSpacing.xxs,
                    backgroundColor: cs.border,
                    valueColor: AlwaysStoppedAnimation<Color>(cs.primaryLight),
                  ),
                  // 컨트롤 영역
                  SizedBox(
                    height: AppSizes.miniPlayerHeight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      child: Row(
                        children: [
                          // 썸네일 + 곡 정보 (탭 → FullPlayerScreen)
                          Expanded(
                            child: Semantics(
                              button: true,
                              label: '전체 플레이어 열기: $title',
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  appNavigatorKey.currentState?.push(
                                    MaterialPageRoute(
                                      builder: (_) => const FullPlayerScreen(),
                                    ),
                                  );
                                },
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                        AppTheme.radiusSm,
                                      ),
                                      child: SizedBox(
                                        width: AppSizes.miniPlayerArt,
                                        height: AppSizes.miniPlayerArt,
                                        child: _buildThumbnail(context, track),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTextStyles.bodySmall
                                                .copyWith(
                                                  color: cs.textPrimary,
                                                  decoration:
                                                      TextDecoration.none,
                                                ),
                                          ),
                                          if (artist.isNotEmpty) ...[
                                            const SizedBox(height: 1),
                                            Text(
                                              artist,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: cs.textTertiary,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (!track.isStreaming) ...[
                            // 즐겨찾기 토글
                            _controlButton(
                              context: context,
                              icon: track.isFavorite
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                              size: AppSizes.iconMd,
                              color: track.isFavorite
                                  ? cs.error
                                  : cs.textSecondary,
                              semanticLabel: track.isFavorite
                                  ? '좋아요 취소'
                                  : '좋아요',
                              onPressed: () => history.toggleFavorite(track),
                            ),
                          ],
                          // 재생/일시정지
                          Semantics(
                            button: true,
                            label: player.isPlaying ? '일시정지' : '재생',
                            excludeSemantics: true,
                            child: SizedBox(
                              width: AppSizes.touchTarget,
                              height: AppSizes.touchTarget,
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                icon: AnimatedSwitcher(
                                  duration: AppDurations.fast,
                                  child: Icon(
                                    player.isPlaying
                                        ? Icons.pause
                                        : Icons.play_arrow,
                                    key: ValueKey(player.isPlaying),
                                    size: AppSizes.iconXl,
                                    color: cs.textPrimary,
                                  ),
                                ),
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  player.isPlaying
                                      ? player.pause()
                                      : player.resume();
                                },
                                disabledColor: cs.textTertiary.withValues(
                                  alpha: 0.3,
                                ),
                              ),
                            ),
                          ),
                          // 다음 곡
                          _controlButton(
                            context: context,
                            icon: Icons.skip_next_rounded,
                            size: AppSizes.iconXl,
                            color: cs.textPrimary,
                            semanticLabel: '다음 곡',
                            onPressed: () => player.skipNext(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _controlButton({
    required BuildContext context,
    required IconData icon,
    required double size,
    required Color color,
    required String semanticLabel,
    VoidCallback? onPressed,
  }) {
    final cs = AppColorScheme.of(context);
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: SizedBox(
        width: AppSizes.touchTarget,
        height: AppSizes.touchTarget,
        child: IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          icon: Icon(icon, size: size, color: color),
          onPressed: onPressed,
          disabledColor: cs.textTertiary.withValues(alpha: 0.3),
        ),
      ),
    );
  }

  /// 로컬 파일 우선, 네트워크 URL 폴백으로 썸네일 반환.
  Widget _buildThumbnail(BuildContext context, DownloadItem track) {
    final url = track.thumbnailUrl;
    if (url == null) return _placeholderIcon(context);

    if (url.startsWith('/')) {
      return Image.file(
        File(url),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholderIcon(context),
      );
    }

    final localPath = context.read<FileService>().getLocalThumbnailPathSync(
      track.fileName,
    );
    if (localPath != null) {
      return Image.file(
        File(localPath),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholderIcon(context),
      );
    }

    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      placeholder: (_, _) => _placeholderIcon(context),
      errorWidget: (_, _, _) => _placeholderIcon(context),
    );
  }

  Widget _placeholderIcon(BuildContext context) {
    final cs = AppColorScheme.of(context);
    return Container(
      color: cs.primarySurface,
      child: Icon(
        Icons.music_note,
        color: cs.primaryLight,
        size: AppSizes.iconMl,
      ),
    );
  }
}
