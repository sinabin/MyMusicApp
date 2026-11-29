/// 싱크 가사의 단어 단위 타이밍.
///
/// Enhanced LRC의 `<mm:ss.xx>` 태그에서 생성되며 [LyricLine.words]에 포함.
class LyricWord {
  /// 단어 시작 시각.
  final Duration start;

  /// 단어 텍스트 (앞뒤 공백 포함 가능).
  final String text;

  const LyricWord({required this.start, required this.text});
}

/// 싱크 가사의 한 줄.
///
/// [LrcParser]가 생성하며 [LyricsProvider]가 보관,
/// [SyncedLyricsView]가 재생 위치와 비교해 강조 표시.
class LyricLine {
  /// 줄 시작 시각.
  final Duration time;

  /// 줄 텍스트. 빈 문자열이면 간주(연주) 구간.
  final String text;

  /// 단어 단위 타이밍. 없으면 null.
  final List<LyricWord>? words;

  const LyricLine({required this.time, required this.text, this.words});

  /// 간주(가사 없는 연주) 구간 여부.
  bool get isInterlude => text.trim().isEmpty;
}
