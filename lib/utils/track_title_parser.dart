/// YouTube 영상 제목에서 아티스트·곡명을 추출한 결과.
///
/// [TrackTitleParser.parse]가 생성하며 [SearchProvider]가 LRCLIB 카탈로그 조회어를
/// 만들 때 사용.
class ParsedTrackTitle {
  /// 아티스트 이름 후보. 괄호 별명(예: "아이유(IU)" → 아이유, IU) 포함, 영문 우선 정렬.
  final List<String> artists;

  /// 장식(괄호·대괄호·따옴표·태그)을 걷어낸 곡명.
  final String title;

  const ParsedTrackTitle({required this.artists, required this.title});
}

/// YouTube 제목 파서와 곡명 비교 유틸리티.
///
/// LRCLIB는 한국 아티스트를 영문명(IU, G-DRAGON 등)으로 저장하는 경우가 많아
/// 사용자가 입력한 한글 검색어만으로는 카탈로그를 찾지 못하므로, 검색 결과 제목에서
/// 아티스트 별명과 곡명을 뽑아 추가 조회어를 생성.
class TrackTitleParser {
  TrackTitleParser._();

  static final _separator = RegExp(r'\s+[-–—_|｜]\s+');
  static final _brackets = RegExp(r'\[[^\]]*\]|【[^】]*】|「[^」]*」');
  static final _parens = RegExp(r'\(([^)]*)\)');
  static final _quotes = RegExp('[\'"‘’“”]');
  static final _latin = RegExp(r'[A-Za-z]');

  /// "아티스트 - 곡명" 형식의 [title]을 해석. 구분자가 없으면 null 반환.
  static ParsedTrackTitle? parse(String title) {
    final cleaned = title.replaceAll(_brackets, ' ').trim();
    final m = _separator.firstMatch(cleaned);
    if (m == null) return null;

    final artistPart = cleaned.substring(0, m.start).trim();
    var songPart = cleaned.substring(m.end);
    // 곡명 뒤에 붙은 추가 구분 구간(예: "곡명 | 방송명") 제거
    final tail = _separator.firstMatch(songPart);
    if (tail != null) songPart = songPart.substring(0, tail.start);

    final song = songPart
        .replaceAll(_parens, ' ')
        .replaceAll(_quotes, '')
        .replaceAll(
          RegExp(
            r'\b(M/?V|MV|Lyrics?|Audio|Official|Video)\b',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (artistPart.isEmpty || song.isEmpty) return null;

    final aliases = <String>{
      artistPart
          .replaceAll(_parens, ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim(),
      for (final p in _parens.allMatches(artistPart)) p.group(1)!.trim(),
    }..removeWhere((a) => a.isEmpty);

    final ordered = aliases.toList()
      ..sort((a, b) {
        final la = _latin.hasMatch(a) ? 0 : 1;
        final lb = _latin.hasMatch(b) ? 0 : 1;
        return la.compareTo(lb);
      });
    return ParsedTrackTitle(artists: ordered, title: song);
  }

  /// 영상 제목 [videoTitle]에 곡명 [trackName]이 포함되는지 판정.
  ///
  /// "Good day (좋은 날)"처럼 병기된 곡명은 본 제목·괄호 안 제목 중 하나만 일치해도 인정.
  /// 띄어쓰기 차이("좋은날"·"좋은 날")는 무시. 너무 짧은 조각(2자 미만)은 오탐 방지를 위해 제외.
  static bool titleContains(String videoTitle, String trackName) {
    final haystack = _compact(videoTitle);
    for (final variant in variantsOf(trackName)) {
      final needle = _compact(variant);
      if (needle.length >= 2 && haystack.contains(needle)) return true;
    }
    return false;
  }

  /// 괄호 안이 다른 버전 표기인지 판정하는 패턴 (일본어 버전·리믹스·라이브 등).
  static final _versionTag = RegExp(
    r'version|ver\.?|remix|mix|live|acoustic|inst|instrumental|edit|sped|slowed'
    r'|japanese|english|chinese|버전|리믹스|라이브|어쿠스틱',
    caseSensitive: false,
  );

  /// [trackName]의 비교용 변형 목록 (전체, 괄호 앞 본 제목, 괄호 안 제목).
  ///
  /// 괄호 안이 버전 표기면("Good Day (Japanese Version)") 다른 버전과 혼동되지 않도록
  /// 전체 제목만 사용.
  static List<String> variantsOf(String trackName) {
    final inner = _parens.allMatches(trackName).map((p) => p.group(1)!.trim());
    if (inner.any(_versionTag.hasMatch)) return [trackName];
    final main = trackName.replaceAll(_parens, ' ').trim();
    return [
      trackName,
      if (main.isNotEmpty) main,
      for (final p in _parens.allMatches(trackName)) p.group(1)!.trim(),
    ];
  }

  /// 비교용 압축 문자열. 소문자화 후 문자·숫자·한글만 남김.
  static String _compact(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9가-힣]'), '');
}
