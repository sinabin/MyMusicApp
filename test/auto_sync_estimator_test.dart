import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicapp/services/silence_analyzer.dart';
import 'package:mymusicapp/utils/auto_sync_estimator.dart';

void main() {
  int? est(double video, double source, double lead, double trail) =>
      AutoSyncEstimator.estimate(
        videoDuration: Duration(milliseconds: (video * 1000).round()),
        sourceDurationSec: source,
        silence: SilenceProfile(
          leading: Duration(milliseconds: (lead * 1000).round()),
          trailing: Duration(milliseconds: (trail * 1000).round()),
          duration: Duration(milliseconds: (video * 1000).round()),
        ),
      );

  test('길이 차이가 1초 미만이면 보정 없음', () {
    expect(est(236.5, 236, 0.2, 0.3), 0);
  });

  test('앞에 4초 무음이 붙은 가사 영상은 +4초', () {
    expect(est(240, 236, 4.1, 0.4), 4000);
  });

  test('뒤에 4초 여백이 붙은 경우는 0', () {
    expect(est(240, 236, 0.1, 4.3), 0);
  });

  test('앞뒤로 나뉜 여백은 앞 무음 길이만큼', () {
    expect(est(240, 236, 2.5, 1.6), 2500);
  });

  test('무음이 아닌 인트로(MV 드라마)는 판별 불가', () {
    expect(est(358, 236, 0.3, 1.0), isNull);
  });

  test('영상이 더 짧으면 판별 불가', () {
    expect(est(230, 236, 0, 0), isNull);
  });
}
