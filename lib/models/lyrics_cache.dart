import 'package:hive/hive.dart';

part 'lyrics_cache.g.dart';

/// 가사 캐시 모델.
///
/// LRCLIB API에서 조회한 일반·싱크 가사와 곡별 싱크 보정값을 Hive에 캐싱.
/// [LyricsDb]를 통해 영속 저장. [LyricsService]에서 캐시 우선 조회.
@HiveType(typeId: 4)
class LyricsCache extends HiveObject {
  /// 현재 캐시 스키마 버전. 이보다 낮은 항목은 싱크 가사 확보를 위해 1회 재조회.
  static const int currentSchemaVersion = 2;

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
  }) : cachedAt = cachedAt ?? DateTime.now();
}
