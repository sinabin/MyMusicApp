import 'package:hive/hive.dart';

part 'lyrics_cache.g.dart';

/// 가사 캐시 모델.
///
/// LRCLIB API에서 조회한 일반·싱크 가사와 곡별 싱크 보정값을 Hive에 캐싱.
/// [LyricsDb]를 통해 영속 저장. [LyricsService]에서 캐시 우선 조회.
@HiveType(typeId: 4)
class LyricsCache extends HiveObject {
  /// 현재 캐시 스키마 버전.
  ///
  /// 1: 싱크 가사 도입 이전 → 1회 재조회.
  /// 2~3: 제목 정리·싱크 가사 우선 선택 개선 이전 → 싱크 가사를 못 찾은 항목만 1회 재조회.
  static const int currentSchemaVersion = 4;

  /// 재조회 없이 그대로 사용할 수 있는 캐시인지 여부.
  ///
  /// 이전 버전에서 싱크 가사를 확보한 항목은 그대로 사용하고,
  /// "가사 없음"·"일반 가사만" 항목은 개선된 검색으로 다시 시도.
  bool get isUsable =>
      schemaVersion >= currentSchemaVersion ||
      (schemaVersion >= 2 && (syncedLyrics?.isNotEmpty ?? false));

  /// 조회 키 (videoId).
  @HiveField(0)
  final String videoId;

  /// 곡 제목 (검색에 사용된 값).
  @HiveField(1)
  final String? trackName;

  /// 아티스트 이름 (검색에 사용된 값).
  @HiveField(2)
  final String? artistName;

  /// 가사 텍스트.
  @HiveField(3)
  final String? plainLyrics;

  /// 검색 실패 플래그 (재시도 방지).
  @HiveField(4)
  final bool notFound;

  /// 캐싱 일시.
  @HiveField(5)
  final DateTime cachedAt;

  /// LRC 형식 싱크 가사. 없으면 null.
  @HiveField(6)
  final String? syncedLyrics;

  /// 가사 출처 곡의 재생 길이(초). 영상 길이와 비교해 싱크 불일치 경고에 사용.
  @HiveField(7)
  final double? sourceDurationSec;

  /// 사용자가 보정한 곡별 싱크 오프셋(밀리초). 양수면 가사를 늦게 표시.
  @HiveField(8)
  int offsetMs;

  /// 캐시 스키마 버전. 싱크 가사 도입 이전 항목은 1.
  @HiveField(9)
  final int schemaVersion;

  /// 싱크 자동 보정 상태 ([AutoSyncStatus.index]). 미시도는 0.
  @HiveField(10)
  int autoSyncStatus;

  /// 자동 보정으로 적용한 오프셋(밀리초).
  @HiveField(11)
  int autoOffsetMs;

  LyricsCache({
    required this.videoId,
    this.trackName,
    this.artistName,
    this.plainLyrics,
    this.notFound = false,
    DateTime? cachedAt,
    this.syncedLyrics,
    this.sourceDurationSec,
    this.offsetMs = 0,
    this.schemaVersion = currentSchemaVersion,
    this.autoSyncStatus = 0,
    this.autoOffsetMs = 0,
  }) : cachedAt = cachedAt ?? DateTime.now();
}
