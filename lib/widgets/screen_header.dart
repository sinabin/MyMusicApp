import 'package:flutter/material.dart';

import '../theme/app_color_scheme.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// 탭 루트 화면 상단의 대형 타이틀 헤더.
///
/// AppBar 타이틀·히어로 타이틀·서브타이틀이 중복되던 구조를 하나로 통합.
/// [LibraryScreen]·[DiscoverScreen] 등 탭 루트 화면에서 [CustomScrollView]의
/// 첫 슬리버 내부에 배치.
class ScreenHeader extends StatelessWidget {
  /// 화면 타이틀.
  final String title;

  /// 타이틀 아래 보조 설명. null이면 생략.
  final String? subtitle;

  /// 우측 액션 위젯 목록.
  final List<Widget> actions;

  const ScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final cs = AppColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xxl,
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: AppTextStyles.screenTitle.copyWith(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: cs.textTertiary,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}
