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

  test('방송사 채널 업로드는 라이브', () {
    expect(
      k('[STAR ZOOM IN] IU - Good Day', 'Mnet K-POP'),
      TrackVersionKind.live,
    );
    expect(k('아이유 - 좋은 날', 'KBS Kpop'), TrackVersionKind.live);
    expect(k('IU (아이유) _ Good Day _ MV', '1theK (원더케이)'), TrackVersionKind.mv);
  });

  test('M2 채널·최초공개 무대와 밈 편곡 제외', () {
    expect(k('[최초공개] A2O LITE - NEON', 'M2'), TrackVersionKind.live);
    expect(k("A2O LITE 'NEON' but it's 8-bit"), TrackVersionKind.cover);
    expect(k('Nothing But You - Official Audio'), TrackVersionKind.audio);
  });

  test('음악방송 무대는 라이브', () {
    expect(k('[뮤뱅] 아이유 - 좋은날 20120831'), TrackVersionKind.live);
    expect(
      k('【TVPP】IU - Good Day @ Comeback Stage, Show Music Core'),
      TrackVersionKind.live,
    );
    expect(k('아이유 - 좋은 날 [유희열의 스케치북]'), TrackVersionKind.live);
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
