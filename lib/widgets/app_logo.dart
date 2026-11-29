import 'package:flutter/material.dart';

/// 런처 아이콘과 동일한 앱 로고 마크.
///
/// `assets/icon/icon.png`(1024px, 여백 포함)를 Android 적응형 아이콘처럼
/// 중앙 위주로 확대·크롭해 작은 크기에서도 헤일로가 또렷하게 보이도록 표시.
/// 표시 크기에 맞춰 디코딩하여 메모리 사용 최소화. [HomeScreen] 헤더에서 사용.
class AppLogo extends StatelessWidget {
  /// 로고 한 변 크기(논리 픽셀).
  final double size;

  const AppLogo({super.key, this.size = 36});

  /// 원본 여백을 덜어내는 확대 배율. 적응형 아이콘 가시 영역(약 72/108)에 맞춤.
  static const double _cropScale = 1.3;

  static const String _asset = 'assets/icon/icon.png';

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ExcludeSemantics(
      child: ClipRRect(
        // 런처 아이콘의 둥근 사각형 비율(약 22%)과 맞춤
        borderRadius: BorderRadius.circular(size * 0.22),
        child: SizedBox.square(
          dimension: size,
          child: Transform.scale(
            scale: _cropScale,
            child: Image.asset(
              _asset,
              fit: BoxFit.cover,
              cacheWidth: (size * dpr * _cropScale).ceil(),
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),
      ),
    );
  }
}
