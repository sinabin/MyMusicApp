import '../services/silence_analyzer.dart';

/// 영상 길이·가사 출처 길이·앞뒤 무음으로 싱크 보정값을 추정하는 유틸리티.
///
/// 가사 영상·음원 업로드는 같은 음원에 앞이나 뒤로 무음·타이틀 화면이 덧붙은 경우가 많음.
/// 늘어난 길이(영상 − 가사 출처)를 앞·뒤 무음과 대조해 어느 쪽에 붙었는지 판별.
/// 무음이 아닌 인트로(MV 드라마 등)는 판별 불가로 null 반환. [LyricsProvider]가 사용.
class AutoSyncEstimator {
  AutoSyncEstimator._();

  /// 이 값(초) 미만의 길이 차이는 보정 불필요로 간주.
  static const double _negligibleSec = 1.0;

  /// 덧붙은 길이와 무음 길이 비교 시 최소 허용 오차(초).
  static const double _minToleranceSec = 1.0;

  /// 보정값(밀리초) 추정. 양수면 가사를 그만큼 늦게 표시. 판별 불가 시 null.
  ///
  /// - 덧붙은 길이가 무시할 수준이면 0
  /// - 뒤에 붙음(뒤 무음 충분, 앞 무음 없음) → 0
  /// - 앞에 붙음(앞 무음 충분, 뒤 무음 없음) → 덧붙은 길이
  /// - 앞뒤로 나뉨(앞+뒤 무음 합이 충분) → 앞 무음 길이
  static int? estimate({
    required Duration videoDuration,
    required double sourceDurationSec,
    required SilenceProfile silence,
  }) {
    final extra = videoDuration.inMilliseconds / 1000 - sourceDurationSec;
    if (extra.abs() < _negligibleSec) return 0;
    // 영상이 더 짧으면(앞부분 잘림 등) 무음으로는 판별 불가
    if (extra < 0) return null;

    final tol = _minToleranceSec > extra * 0.3 ? _minToleranceSec : extra * 0.3;
    final lead = silence.leading.inMilliseconds / 1000;
    final trail = silence.trailing.inMilliseconds / 1000;

    final headHasRoom = lead >= extra - tol;
    final tailHasRoom = trail >= extra - tol;
    final headTight = lead < tol;
    final tailTight = trail < tol;

    if (tailHasRoom && headTight) return 0;
    if (headHasRoom && tailTight) return (extra * 1000).round();
    if (headHasRoom && tailHasRoom) {
      // 양쪽 모두 여유 — 앞 무음이 덧붙은 길이에 더 가까우면 앞쪽으로 판단
      return (lead - extra).abs() <= (trail - extra).abs()
          ? (extra * 1000).round()
          : 0;
    }
    if (lead + trail >= extra - tol) {
      return (lead.clamp(0, extra) * 1000).round();
    }
    return null;
  }
}
