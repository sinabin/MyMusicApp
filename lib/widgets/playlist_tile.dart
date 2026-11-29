import 'package:flutter/material.dart';

import '../models/playlist_item.dart';
import '../theme/app_color_scheme.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../theme/app_theme.dart';
import 'playlist_mosaic_art.dart';

/// 플레이리스트 목록의 개별 타일 위젯.
///
/// 모자이크 아트·이름·부제를 표시하며, 스와이프로 삭제 지원.
/// [LibraryScreen]의 플레이리스트 섹션에서 사용.
class PlaylistTile extends StatelessWidget {
  /// 플레이리스트 데이터.
  final PlaylistItem playlist;

  /// 곡 썸네일 URL 목록.
  final List<String?> thumbnailUrls;

  /// 부제 (곡 수 등).
  final String subtitle;

  /// 탭 콜백.
  final VoidCallback onTap;

  /// 삭제 콜백.
  final VoidCallback onDelete;

  const PlaylistTile({
    super.key,
    required this.playlist,
    required this.thumbnailUrls,
    required this.subtitle,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final cs = AppColorScheme.of(context);
    return Dismissible(
      key: ValueKey(playlist.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: AppSpacing.xl),
        decoration: BoxDecoration(
          color: cs.error.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
        child: Icon(Icons.delete, color: cs.error),
      ),
      confirmDismiss: (direction) async {
        return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('플레이리스트 삭제'),
            content: Text(
              '"${playlist.name}" 플레이리스트를 삭제할까요?\n'
              '담긴 곡 파일은 보관함에 그대로 남습니다.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('취소'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(
                  '삭제',
                  style: TextStyle(color: cs.error),
                ),
              ),
            ],
          ),
        ) ?? false;
      },
      onDismissed: (_) => onDelete(),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            border: Border.all(color: cs.border, width: 1),
          ),
          child: Row(
            children: [
              PlaylistMosaicArt(
                thumbnailUrls: thumbnailUrls,
                size: AppSizes.thumbnailLg,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      playlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.tileTitle,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      subtitle,
                      style: AppTextStyles.caption.copyWith(color: cs.textTertiary),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: cs.textTertiary,
                size: AppSizes.iconMd,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
