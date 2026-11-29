import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 오디오 파일의 앞·뒤 무음 측정 결과.
///
/// [SilenceAnalyzer.measure]가 반환하며 [AutoSyncEstimator]의 입력으로 사용.
class SilenceProfile {
  /// 파일 시작부터 처음 소리가 나기까지의 길이.
  final Duration leading;

  /// 마지막 소리가 끝난 뒤 파일 끝까지의 길이.
  final Duration trailing;

  /// 파일 전체 길이.
  final Duration duration;

  const SilenceProfile({
    required this.leading,
    required this.trailing,
    required this.duration,
  });
}

/// Android 네이티브 디코더로 오디오 파일의 앞·뒤 무음을 측정하는 서비스.
///
/// `MainActivity`의 `tunestash/app` 채널 `measureSilence`를 호출하며,
/// 파일 전체가 아닌 처음·끝 [windowMs] 구간만 디코딩. [LyricsProvider]가 싱크 자동 보정에 사용.
class SilenceAnalyzer {
  SilenceAnalyzer._();

  static const MethodChannel _channel = MethodChannel('tunestash/app');

  /// [path] 파일의 앞·뒤 무음 측정. 실패하거나 지원하지 않는 플랫폼이면 null 반환.
  static Future<SilenceProfile?> measure(
    String path, {
    int windowMs = 15000,
  }) async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'measureSilence',
        {'path': path, 'windowMs': windowMs},
      );
      if (result == null) return null;
      return SilenceProfile(
        leading: Duration(milliseconds: (result['leadingMs'] as num).toInt()),
        trailing: Duration(milliseconds: (result['trailingMs'] as num).toInt()),
        duration: Duration(milliseconds: (result['durationMs'] as num).toInt()),
      );
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('[SilenceAnalyzer] measure failed: ${e.message}');
      return null;
    }
  }
}
