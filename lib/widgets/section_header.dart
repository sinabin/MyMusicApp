import 'package:flutter/material.dart';

import '../theme/app_color_scheme.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// 화면 내 섹션 제목과 선택적 우측 액션을 표시하는 헤더.
///
/// "See All >"처럼 텍스트로 꺾쇠를 흉내 내던 패턴을 아이콘 기반 액션으로 통일.
/// [HomeScreen]·[LibraryScreen]·[DiscoverScreen]의 섹션 구분에 사용.
class SectionHeader extends StatelessWidget {
  /// 섹션 제목.
  final String title;

  /// 제목 옆 보조 정보(개수 등). null이면 생략.
  final String? meta;

  /// 우측 액션 라벨. null이면 액션 생략.
  final String? actionLabel;

  /// 우측 액션 아이콘. 기본값은 오른쪽 꺾쇠.
  final IconData actionIcon;

  /// 우측 액션 탭 콜백.
  final VoidCallback? onAction;

  /// 좌우 여백.
  final double horizontalPadding;

  const SectionHeader({
    super.key,
    required this.title,
    this.meta,
    this.actionLabel,
    this.actionIcon = Icons.chevron_right,
    this.onAction,
    this.horizontalPadding = AppSpacing.xxl,
  });

  @override
  Widget build(BuildContext context) {
    final cs = AppColorScheme.of(context);
    final hasAction = actionLabel != null && onAction != null;
    return Padding(
      padding: EdgeInsets.only(
        left: horizontalPadding,
        right: hasAction ? horizontalPadding - AppSpacing.sm : horizontalPadding,
      ),
      child: SizedBox(
        height: AppSizes.touchTarget,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.sectionHeader,
                ),
              ),
            ),
            if (meta != null) ...[
              const SizedBox(width: AppSpacing.sm),
              Text(
                meta!,
                style: AppTextStyles.bodySmall.copyWith(
                  color: cs.textTertiary,
                ),
              ),
            ],
            const Spacer(),
            if (hasAction)
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  minimumSize: const Size(0, AppSizes.touchTarget),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      actionLabel!,
                      style: AppTextStyles.bodySmall,
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                    Icon(actionIcon, size: AppSizes.iconMsl),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
