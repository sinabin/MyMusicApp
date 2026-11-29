import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 앱 태스크 단위 내비게이션을 네이티브에 위임하는 유틸리티.
///
/// Android `MainActivity`의 `tunestash/app` 채널과 통신.
/// [MainShell]이 루트 화면 뒤로가기 처리에 사용.
class AppNavigator {
  AppNavigator._();

  static const MethodChannel _channel = MethodChannel('tunestash/app');

  /// 앱을 종료하지 않고 백그라운드로 이동.
  ///
  /// 액티비티를 파괴하지 않으므로 재생 큐·위치·화면 상태가 유지됨.
  /// 채널을 쓸 수 없는 플랫폼에서는 기본 동작([SystemNavigator.pop])으로 대체.
  static Future<void> moveToBackground() async {
    try {
      final moved = await _channel.invokeMethod<bool>('moveTaskToBack');
      if (moved == true) return;
    } on MissingPluginException {
      // 채널 미구현 플랫폼 — 기본 동작으로 대체
    } on PlatformException catch (e) {
      debugPrint('[AppNavigator] moveTaskToBack failed: $e');
    }
    await SystemNavigator.pop();
  }
}
