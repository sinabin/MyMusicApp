import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicapp/utils/track_title_parser.dart';

void main() {
  group('TrackTitleParser.parse', () {
    test('괄호 별명에서 영문 아티스트를 우선 추출', () {
      final p = TrackTitleParser.parse('아이유(IU) - 좋은 날 [가사/Lyrics]')!;
      expect(p.artists.first, 'IU');
      expect(p.artists, contains('아이유'));
      expect(p.title, '좋은 날');
    });

    test('밑줄 구분자와 병기 곡명 처리', () {
      final p = TrackTitleParser.parse('IU (아이유) _ Good Day (좋은 날) MV')!;
      expect(p.artists.first, 'IU');
      expect(p.title, 'Good Day');
    });

    test('앞쪽 대괄호 태그와 따옴표 제거', () {
      final p = TrackTitleParser.parse(
        "【TVPP】IU - 'Good Day' | Show Music Core",
      )!;
      expect(p.artists, ['IU']);
      expect(p.title, 'Good Day');
    });

    test('구분자가 없으면 null', () {
      expect(TrackTitleParser.parse('BIGBANG STANDING OVATION'), isNull);
    });
  });

  group('TrackTitleParser.titleContains', () {
    test('병기된 곡명은 한쪽만 일치해도 인정', () {
      expect(
        TrackTitleParser.titleContains(
          '아이유(IU) - 좋은 날 [가사]',
          'Good day (좋은 날)',
        ),
        isTrue,
      );
      expect(
        TrackTitleParser.titleContains('IU _ Good Day MV', 'Good day (좋은 날)'),
        isTrue,
      );
    });

    test('버전 표기 곡명은 버전까지 일치해야 인정', () {
      expect(
        TrackTitleParser.titleContains(
          '아이유(IU) - Good Day [가사]',
          'Good Day (Japanese Version)',
        ),
        isFalse,
      );
      expect(
        TrackTitleParser.titleContains(
          'Good Day(Japanese Version) / IU',
          'Good Day (Japanese Version)',
        ),
        isTrue,
      );
    });

    test('띄어쓰기 차이 무시', () {
      expect(TrackTitleParser.titleContains('아이유 좋은날 라이브', '좋은 날'), isTrue);
    });

    test('다른 곡은 불일치', () {
      expect(
        TrackTitleParser.titleContains('아이유 - 밤편지', 'Good day (좋은 날)'),
        isFalse,
      );
    });
  });
}
