import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';

import '../models/video_info.dart';
import '../providers/download_provider.dart';
import '../theme/app_color_scheme.dart';
import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../theme/app_theme.dart';

/// 다운로드·스트리밍 확인 바텀 시트.
///
/// 검색 결과의 미리보기 정보와 다운로드·스트리밍 버튼을 표시.
/// 선택한 영상이 싱크 가사와 맞지 않고 맞는 버전([syncedAlternative])이 있으면 제안 카드 표시.
/// [onStream]이 null이면 스트리밍 버튼을 숨김.
class DownloadConfirmSheet extends StatelessWidget {
  /// 선택한 영상 정보.
  final VideoInfo videoInfo;

  /// 다운로드 콜백.
  final VoidCallback onDownload;

  /// 스트리밍 재생 콜백. null이면 버튼 숨김.
  final VoidCallback? onStream;

  /// 선택한 영상이 싱크 가사 버전과 일치하는지 여부.
  final bool hasSyncedLyrics;

  /// 같은 곡이면서 싱크 가사가 맞는 다른 버전. 없으면 null.
  final VideoInfo? syncedAlternative;

  /// [syncedAlternative] 다운로드 콜백.
  final VoidCallback? onDownloadAlternative;

  const DownloadConfirmSheet({
    super.key,
    required this.videoInfo,
    required this.onDownload,
    this.onStream,
    this.hasSyncedLyrics = false,
    this.syncedAlternative,
    this.onDownloadAlternative,
  });

  /// 바텀 시트를 표시하는 헬퍼.
  static void show(
    BuildContext context, {
    required VideoInfo videoInfo,
    required VoidCallback onDownload,
    VoidCallback? onStream,
    bool hasSyncedLyrics = false,
    VideoInfo? syncedAlternative,
    VoidCallback? onDownloadAlternative,
  }) {
    final cs = AppColorScheme.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: cs.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.radiusXl),
        ),
      ),
      isScrollControlled: true,
      builder: (_) => DownloadConfirmSheet(
        videoInfo: videoInfo,
        onDownload: onDownload,
        onStream: onStream,
        hasSyncedLyrics: hasSyncedLyrics,
        syncedAlternative: syncedAlternative,
        onDownloadAlternative: onDownloadAlternative,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = AppColorScheme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        AppSpacing.xl + MediaQuery.of(context).padding.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 핸들 바
          Container(
            width: AppSizes.handleWidth,
            height: AppSizes.handleHeight,
            decoration: BoxDecoration(
              color: cs.textTertiary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),

          // 영상 정보
          _buildVideoInfo(context),
          const SizedBox(height: AppSpacing.lg),

          // 싱크 가사 상태 또는 맞는 버전 제안
          if (syncedAlternative != null && onDownloadAlternative != null) ...[
            _buildAlternativeCard(context, syncedAlternative!),
            const SizedBox(height: AppSpacing.lg),
          ] else if (hasSyncedLyrics) ...[
            _buildSyncedNote(context),
            const SizedBox(height: AppSpacing.lg),
          ] else
            const SizedBox(height: AppSpacing.sm),

          // 스트리밍 재생 버튼
          if (onStream != null) ...[
            _buildStreamButton(),
            const SizedBox(height: AppSpacing.md),
          ],

          // 다운로드 버튼
          _buildDownloadButton(context),
        ],
      ),
    );
  }

  /// 영상 썸네일·제목·채널·길이 표시.
  Widget _buildVideoInfo(BuildContext context) {
    final cs = AppColorScheme.of(context);
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          child: SizedBox(
            width: AppSizes.videoPreviewWidth,
            height: AppSizes.videoPreviewHeight,
            child: CachedNetworkImage(
              imageUrl: videoInfo.thumbnailUrl,
              fit: BoxFit.cover,
              placeholder: (_, _) => Shimmer.fromColors(
                baseColor: cs.surfaceVariant,
                highlightColor: cs.surfaceLight,
                child: Container(color: cs.surfaceVariant),
              ),
              errorWidget: (_, _, _) => Container(
                color: cs.surfaceVariant,
                child: Icon(Icons.music_note, color: cs.textTertiary),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                videoInfo.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.tileTitle.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                videoInfo.channelName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(color: cs.textSecondary),
              ),
              if (videoInfo.duration != Duration.zero) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  videoInfo.formattedDuration,
                  style: AppTextStyles.caption.copyWith(color: cs.textTertiary),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// 이 버전이 싱크 가사와 맞는다는 안내.
  Widget _buildSyncedNote(BuildContext context) {
    final cs = AppColorScheme.of(context);
    return Row(
      children: [
        Icon(Icons.graphic_eq, size: AppSizes.iconSm, color: cs.primaryLight),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            '이 버전은 가사가 실시간으로 맞춰져요',
            style: AppTextStyles.caption.copyWith(color: cs.primaryLight),
          ),
        ),
      ],
    );
  }

  /// 싱크 가사가 맞는 다른 버전 제안 카드.
  Widget _buildAlternativeCard(BuildContext context, VideoInfo alt) {
    final cs = AppColorScheme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: cs.primarySurface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: cs.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.graphic_eq,
                size: AppSizes.iconSm,
                color: cs.primaryLight,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  '가사 싱크가 맞는 버전이 있어요',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: cs.primaryLight,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            '이 영상은 음원과 길이가 달라 가사가 어긋날 수 있어요.',
            style: AppTextStyles.caption.copyWith(color: cs.textSecondary),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alt.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: cs.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${alt.channelName} · ${alt.formattedDuration}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: cs.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              FilledButton(
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  onDownloadAlternative?.call();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: cs.primary,
                  foregroundColor: Colors.white,
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('이 버전 받기'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 스트리밍 재생 버튼.
  Widget _buildStreamButton() {
    return Semantics(
      button: true,
      label: '바로 듣기',
      child: SizedBox(
        width: double.infinity,
        height: AppSizes.searchBarHeight,
        child: Material(
          borderRadius: BorderRadius.circular(AppSizes.searchBarHeight / 2),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppSizes.searchBarHeight / 2),
            onTap: () {
              HapticFeedback.mediumImpact();
              onStream?.call();
            },
            child: Ink(
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(
                  AppSizes.searchBarHeight / 2,
                ),
              ),
              child: const Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.play_circle_outline,
                      color: Colors.white,
                      size: AppSizes.iconMl,
                    ),
                    SizedBox(width: AppSpacing.sm),
                    Text(
                      '바로 듣기',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 다운로드 버튼 ([DownloadProvider] 상태에 따라 비활성화).
  Widget _buildDownloadButton(BuildContext context) {
    final cs = AppColorScheme.of(context);
    return Selector<DownloadProvider, bool>(
      selector: (_, p) => p.status.isActive,
      builder: (context, isActive, _) {
        return SizedBox(
          width: double.infinity,
          height: AppSizes.searchBarHeight,
          child: Material(
            borderRadius: BorderRadius.circular(AppSizes.searchBarHeight / 2),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppSizes.searchBarHeight / 2),
              onTap: isActive
                  ? null
                  : () {
                      HapticFeedback.mediumImpact();
                      onDownload();
                    },
              child: Ink(
                decoration: BoxDecoration(
                  border: isActive
                      ? null
                      : Border.all(color: cs.primary, width: 1.5),
                  color: isActive ? cs.surfaceVariant : null,
                  borderRadius: BorderRadius.circular(
                    AppSizes.searchBarHeight / 2,
                  ),
                ),
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.download_rounded,
                        color: isActive ? cs.textTertiary : cs.primary,
                        size: AppSizes.iconMl,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        isActive
                            ? '다운로드 진행 중...'
                            : syncedAlternative != null
                            ? '이 영상 그대로 받기'
                            : '다운로드',
                        style: TextStyle(
                          color: isActive ? cs.textTertiary : cs.primary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
