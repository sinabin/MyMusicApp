import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicapp/models/track_version.dart';

void main() {
  TrackVersionKind k(String title, [String channel = 'Some Channel']) =>
      TrackVersionKind.classify(title, channel);

  test('Topic 채널과 Audio 표기는 음원', () {
    expect(k('POWER', 'G-DRAGON - Topic'), TrackVersionKind.audio);
    expect(
      k('Elley Duhé & Whethan - MONEY ON THE DASH (Audio)'),
      TrackVersionKind.audio,
    );
  });

  test('가사 영상과 MV 구분', () {
    expect(
      k('G-DRAGON - POWER [POWER]ㅣLyrics/가사'),
      TrackVersionKind.lyricVideo,
    );
    expect(k("화사 (HWASA) - 'Good Goodbye' MV"), TrackVersionKind.mv);
    expect(k('G-DRAGON - POWER (Official Video)'), TrackVersionKind.mv);
  });

  test('라이브·커버는 원곡보다 먼저 걸러짐', () {
    expect(k("G-DRAGON CONCERT 'POWER' 4K Fancam 직캠"), TrackVersionKind.live);
    expect(k('MONEY ON THE DASH - SPED UP (Audio)'), TrackVersionKind.cover);
    expect(k('G-DRAGON - POWER (Instrumental)'), TrackVersionKind.cover);
    expect(k("G-DRAGON - 'POWER' MV REACTION"), TrackVersionKind.cover);
  });

  test('라이브·커버는 스튜디오 타임라인 공유 불가', () {
    expect(TrackVersionKind.live.canShareStudioTimeline, isFalse);
    expect(TrackVersionKind.cover.canShareStudioTimeline, isFalse);
    expect(TrackVersionKind.mv.canShareStudioTimeline, isTrue);
  });

  test('판별 불가 제목은 other', () {
    expect(k('BIGBANG - STANDING OVATION'), TrackVersionKind.other);
  });
}
