import '../models/lyric_line.dart';

/// LRC 형식 싱크 가사 파서.
///
/// 지원 형식:
/// - `[mm:ss.xx]`, `[mm:ss.xxx]`, `[mm:ss]` 타임스탬프
/// - 한 줄에 여러 타임스탬프 (`[00:12.00][00:45.00]후렴`)
/// - `[offset:+300]` 보정 태그 (양수면 가사가 그만큼 일찍 표시)
/// - `[ar:]`·`[ti:]` 등 메타데이터 태그 무시
/// - Enhanced LRC 단어 태그 `<mm:ss.xx>`
///
/// 결과는 시각 오름차순 [LyricLine] 목록. [LyricsProvider]에서 사용.
class LrcParser {
  LrcParser._();

  static final RegExp _timeTag = RegExp(
    r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]',
  );
  static final RegExp _offsetTag = RegExp(
    r'^\s*\[offset:\s*([+-]?\d+)\s*\]',
    caseSensitive: false,
  );
  static final RegExp _wordTag = RegExp(
    r'<(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?>',
  );

  /// [lrc] 문자열을 파싱하여 정렬된 줄 목록 반환. 유효한 줄이 없으면 빈 목록.
  static List<LyricLine> parse(String lrc) {
    var offsetMs = 0;
    final lines = <LyricLine>[];

    for (final rawLine in lrc.split(RegExp(r'\r?\n'))) {
      final offsetMatch = _offsetTag.firstMatch(rawLine);
      if (offsetMatch != null) {
        offsetMs = int.tryParse(offsetMatch.group(1)!) ?? 0;
        continue;
      }

      // 줄 앞쪽의 연속된 타임스탬프 수집
      final times = <Duration>[];
      var rest = rawLine;
      while (true) {
        final m = _timeTag.matchAsPrefix(rest.trimLeft());
        if (m == null) break;
        times.add(_toDuration(m.group(1)!, m.group(2)!, m.group(3)));
        rest = rest.trimLeft().substring(m.end);
      }
      if (times.isEmpty) continue; // 메타데이터·잘못된 줄

      final words = _parseWords(rest);
      final text = words != null
          ? words.map((w) => w.text).join().trim()
          : rest.trim();

      for (final t in times) {
        lines.add(LyricLine(time: t, text: text, words: words));
      }
    }

    if (offsetMs != 0) {
      final shift = Duration(milliseconds: offsetMs);
      for (var i = 0; i < lines.length; i++) {
        final l = lines[i];
        lines[i] = LyricLine(
          time: _clamp(l.time - shift),
          text: l.text,
          words: l.words
              ?.map(
                (w) => LyricWord(start: _clamp(w.start - shift), text: w.text),
              )
              .toList(),
        );
      }
    }

    lines.sort((a, b) => a.time.compareTo(b.time));
    return lines;
  }

  /// [lines]에서 [position] 시점에 해당하는 줄 인덱스 반환. 첫 줄 이전이면 -1.
  ///
  /// 이진 탐색으로 `time <= position`을 만족하는 마지막 줄 탐색.
  static int indexAt(List<LyricLine> lines, Duration position) {
    var lo = 0;
    var hi = lines.length - 1;
    var result = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (lines[mid].time <= position) {
        result = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return result;
  }

  /// Enhanced LRC 단어 태그 파싱. 태그가 없으면 null 반환.
  static List<LyricWord>? _parseWords(String body) {
    final matches = _wordTag.allMatches(body).toList();
    if (matches.isEmpty) return null;
    final words = <LyricWord>[];
    for (var i = 0; i < matches.length; i++) {
      final m = matches[i];
      final end = i + 1 < matches.length ? matches[i + 1].start : body.length;
      final text = body.substring(m.end, end);
      if (text.isEmpty) continue; // 줄 끝 종료 태그
      words.add(
        LyricWord(
          start: _toDuration(m.group(1)!, m.group(2)!, m.group(3)),
          text: text,
        ),
      );
    }
    return words.isEmpty ? null : words;
  }

  /// 분·초·소수부 문자열을 [Duration]으로 변환. 소수부 자릿수(1~3)에 맞춰 밀리초 환산.
  static Duration _toDuration(String min, String sec, String? frac) {
    var ms = 0;
    if (frac != null && frac.isNotEmpty) {
      ms = int.parse(frac.padRight(3, '0').substring(0, 3));
    }
    return Duration(
      minutes: int.parse(min),
      seconds: int.parse(sec),
      milliseconds: ms,
    );
  }

  static Duration _clamp(Duration d) => d.isNegative ? Duration.zero : d;
}
