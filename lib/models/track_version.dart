/// 검색 결과 영상의 음원 버전 종류.
///
/// [TrackVersionKind.classify]가 제목·채널명으로 판별하며,
/// [SearchResultTile]의 배지와 [SearchProvider]의 정렬 우선순위에 사용.
enum TrackVersionKind {
  /// 음원(오디오 마스터) — Official Audio, Topic 채널 등.
  audio('음원', 0),

  /// 가사 영상 — 대체로 음원과 같은 오디오.
  lyricVideo('가사 영상', 1),

  /// 뮤직비디오 — 인트로·스킷이 붙어 음원과 길이가 다를 수 있음.
  mv('MV', 2),

  /// 라이브·무대·직캠.
  live('라이브', 4),

  /// 커버·리믹스·스페드업·리액션 등 2차 버전.
  cover('커버', 5),

  /// 판별 불가.
  other('', 3);

  /// 배지에 표시할 라벨. 빈 문자열이면 배지 생략.
  final String label;

  /// 정렬 우선순위. 작을수록 앞.
  final int rank;

  const TrackVersionKind(this.label, this.rank);

  /// 스튜디오 음원과 같은 타임라인을 가질 수 있는 버전인지 여부.
  ///
  /// 라이브·커버·리액션은 길이가 우연히 같아도 가사 타이밍이 맞지 않으므로 제외.
  bool get canShareStudioTimeline =>
      this != TrackVersionKind.live && this != TrackVersionKind.cover;

  static final _live = RegExp(
    r'\b(live|concert|fancam|stage|performance|festival|inkigayo|music bank|mcountdown)\b'
    r'|직캠|무대|콘서트|라이브|공연|축하공연|방송|음악중심|뮤직뱅크|인기가요|엠카'
    r'|뮤뱅|음중|쇼챔|더쇼|음방|컴백|스케치북|최초공개|comeback|music core|show champion|the show|sketchbook',
    caseSensitive: false,
  );
  static final _cover = RegExp(
    r'\b(cover|remix|sped ?up|slowed|nightcore|instrumental|karaoke|inst|1 ?hour|reaction|reacts?)\b'
    r'|커버|리믹스|노래방|반주|리액션|반응'
    // "'NEON' but it's 8-bit" 같은 밈 편곡 형식
    // ("Nothing But You" 같은 실제 곡명과 겹치지 않도록 대상 단어를 제한)
    r"|['’]\s*but\b|\bbut (it'?s|played|8-?bit|lofi)\b",
    caseSensitive: false,
  );
  static final _audio = RegExp(
    r'official audio|\(audio\)|\[audio\]|audio only|art track|visualizer|음원',
    caseSensitive: false,
  );
  static final _lyric = RegExp(
    r'lyrics?|가사|color coded|lyric video',
    caseSensitive: false,
  );
  static final _mv = RegExp(
    r'\bm/?v\b|official (music )?video|music video|뮤직비디오|뮤비',
    caseSensitive: false,
  );

  /// 방송사 채널. 업로드 영상 대부분이 무대 영상이라 라이브로 분류.
  static final _broadcaster = RegExp(
    r'mnet|kbs|mbc|sbs|jtbc|tv-people|arirang|ebs|^m2$',
    caseSensitive: false,
  );

  /// [title]과 [channelName]으로 버전 종류 판별.
  ///
  /// 커버·라이브처럼 원곡과 확실히 다른 버전을 먼저 걸러낸 뒤 음원·가사·MV 순으로 판별.
  static TrackVersionKind classify(String title, String channelName) {
    if (channelName.endsWith(' - Topic')) return TrackVersionKind.audio;
    if (_cover.hasMatch(title)) return TrackVersionKind.cover;
    if (_live.hasMatch(title) || _broadcaster.hasMatch(channelName)) {
      return TrackVersionKind.live;
    }
    if (_audio.hasMatch(title)) return TrackVersionKind.audio;
    if (_lyric.hasMatch(title)) return TrackVersionKind.lyricVideo;
    if (_mv.hasMatch(title)) return TrackVersionKind.mv;
    return TrackVersionKind.other;
  }
}

/// 검색 결과 한 건의 부가 정보.
///
/// [SearchProvider]가 계산해 videoId별로 보관하며 [SearchResultTile]·
/// [DownloadConfirmSheet]가 배지와 대체 버전 제안에 사용.
class SearchResultMeta {
  /// 버전 종류.
  final TrackVersionKind kind;

  /// 길이·제목이 LRCLIB 싱크 가사 버전과 일치하면 그 곡의 정규화된 제목. 아니면 null.
  final String? syncedTrackKey;

  const SearchResultMeta({required this.kind, this.syncedTrackKey});

  /// 싱크 가사가 맞는 버전 여부.
  bool get hasSyncedLyrics => syncedTrackKey != null;
}
