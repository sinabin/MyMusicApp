import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicapp/utils/lrc_parser.dart';

void main() {
  group('LrcParser.parse', () {
    test('2자리·3자리 소수부를 밀리초로 환산', () {
      final lines = LrcParser.parse('[00:01.31] a\n[01:02.005] b\n[00:03] c');
      expect(lines.map((l) => l.time.inMilliseconds), [1310, 3000, 62005]);
      expect(lines.map((l) => l.text), ['a', 'c', 'b']);
    });

    test('한 줄의 여러 타임스탬프를 각각 줄로 확장', () {
      final lines = LrcParser.parse('[00:12.00][00:45.00]후렴');
      expect(lines.length, 2);
      expect(lines[0].time, const Duration(seconds: 12));
      expect(lines[1].time, const Duration(seconds: 45));
      expect(lines.every((l) => l.text == '후렴'), isTrue);
    });

    test('메타데이터 태그와 잘못된 줄 무시, 빈 줄은 간주로 유지', () {
      final lines = LrcParser.parse(
        '[ar:G-DRAGON]\n[ti:POWER]\nno tag\n[00:05.00]\n[00:06.00]x',
      );
      expect(lines.length, 2);
      expect(lines[0].isInterlude, isTrue);
      expect(lines[1].text, 'x');
    });

    test('offset 태그 양수면 가사가 일찍 표시되고 0 미만은 0으로 고정', () {
      final lines = LrcParser.parse('[offset:+500]\n[00:00.20]a\n[00:02.00]b');
      expect(lines[0].time, Duration.zero);
      expect(lines[1].time, const Duration(milliseconds: 1500));
    });

    test('Enhanced LRC 단어 태그 파싱', () {
      final lines = LrcParser.parse(
        '[00:10.00]<00:10.00>Now <00:10.50>I <00:11.00>got<00:11.40>',
      );
      final words = lines.single.words!;
      expect(lines.single.text, 'Now I got');
      expect(words.map((w) => w.start.inMilliseconds), [10000, 10500, 11000]);
    });
  });

  group('LrcParser.indexAt', () {
    final lines = LrcParser.parse('[00:01.00]a\n[00:05.00]b\n[00:09.00]c');

    test('첫 줄 이전이면 -1', () {
      expect(LrcParser.indexAt(lines, const Duration(milliseconds: 999)), -1);
    });

    test('경계 시각에는 해당 줄 반환', () {
      expect(LrcParser.indexAt(lines, const Duration(seconds: 5)), 1);
      expect(LrcParser.indexAt(lines, const Duration(milliseconds: 4999)), 0);
    });

    test('마지막 줄 이후에는 마지막 인덱스', () {
      expect(LrcParser.indexAt(lines, const Duration(minutes: 9)), 2);
    });
  });
}
