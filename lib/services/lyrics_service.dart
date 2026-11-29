import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/lyrics_db.dart';
import '../models/lyrics_cache.dart';

/// [LyricsService.getLyrics] 결과.
///
/// 일반 가사와 LRC 싱크 가사, 출처 곡 길이, 곡별 싱크 보정값을 묶어 [LyricsProvider]에 전달.
class LyricsResult {
  /// 일반 가사 텍스트.
  final String? plain;

  /// LRC 형식 싱크 가사. 없으면 null.
  final String? synced;

  /// 가사 출처 곡의 재생 길이(초).
  final double? sourceDurationSec;

  /// 곡별 사용자 싱크 보정값(밀리초).
  final int offsetMs;

  /// 싱크 자동 보정 상태 인덱스. 미시도는 0.
  final int autoSyncStatus;

  /// 자동 보정으로 적용한 오프셋(밀리초).
  final int autoOffsetMs;

  const LyricsResult({
    this.plain,
    this.synced,
    this.sourceDurationSec,
    this.offsetMs = 0,
    this.autoSyncStatus = 0,
    this.autoOffsetMs = 0,
  });

  /// 싱크 가사 보유 여부.
  bool get hasSynced => synced != null && synced!.trim().isNotEmpty;
}

/// LRCLIB 카탈로그의 싱크 가사 보유 곡 한 건.
///
/// [LyricsService.searchCatalog]가 반환하며 [SearchProvider]가 검색 결과 중
/// 길이·제목이 일치하는 영상을 "가사 싱크" 버전으로 판별하는 기준으로 사용.
class LrcCatalogEntry {
  /// 곡 제목.
  final String trackName;

  /// 아티스트 이름.
  final String artistName;

  /// 곡 재생 길이(초).
  final double durationSec;

  const LrcCatalogEntry({
    required this.trackName,
    required this.artistName,
    required this.durationSec,
  });
}

/// LRCLIB API를 통해 일반·싱크 가사를 조회하는 서비스.
///
/// 캐시 우선 조회 후, 미캐싱 시 재생 길이 기반 정확 매칭(`/api/get`) →
/// 다단계 폴백 검색 순으로 API 호출. 결과를 [LyricsDb]에 캐싱.
class LyricsService {
  final LyricsDb _db;
  final http.Client _httpClient;

  static const _headers = {'User-Agent': 'Tunestash/1.0'};

  /// 싱크 가사 후보를 일반 가사 후보보다 우선하는 최대 점수 차.
  static const double _syncedPreferenceMargin = 2;

  LyricsService({required LyricsDb db, http.Client? httpClient})
    : _db = db,
      _httpClient = httpClient ?? http.Client();

  /// 가사 조회. 캐시 우선, 미캐싱 시 API 호출. 찾지 못하면 null 반환.
  ///
  /// [duration]은 재생 중인 곡의 길이로, 같은 곡의 여러 버전 중 길이가 맞는
  /// 싱크 가사를 고르는 데 사용. [forceRefresh]가 true이면 캐시를 무시하고 재검색하되
  /// 사용자가 맞춘 싱크 보정값은 유지.
  Future<LyricsResult?> getLyrics({
    required String videoId,
    required String trackName,
    String? artistName,
    Duration? duration,
    bool forceRefresh = false,
  }) async {
    final cached = _db.getByVideoId(videoId);
    final isCurrent = cached != null && cached.isUsable;
    if (!forceRefresh && isCurrent) {
      if (cached.notFound) return null;
      return LyricsResult(
        plain: cached.plainLyrics,
        synced: cached.syncedLyrics,
        sourceDurationSec: cached.sourceDurationSec,
        offsetMs: cached.offsetMs,
        autoSyncStatus: cached.autoSyncStatus,
        autoOffsetMs: cached.autoOffsetMs,
      );
    }

    final keptOffset = cached?.offsetMs ?? 0;
    if (cached != null) await _db.deleteByVideoId(videoId);

    final cleanedTitle = _cleanTitle(trackName);
    final record = await _fetchWithFallback(cleanedTitle, artistName, duration);

    final plain = record?['plainLyrics'] as String?;
    final synced = record?['syncedLyrics'] as String?;
    final sourceDuration = (record?['duration'] as num?)?.toDouble();
    final found =
        (plain != null && plain.isNotEmpty) ||
        (synced != null && synced.isNotEmpty);

    await _db.save(
      LyricsCache(
        videoId: videoId,
        trackName: cleanedTitle,
        artistName: artistName,
        plainLyrics: plain,
        syncedLyrics: synced,
        sourceDurationSec: sourceDuration,
        offsetMs: keptOffset,
        notFound: !found,
      ),
    );

    if (!found) return null;
    return LyricsResult(
      plain: plain,
      synced: synced,
      sourceDurationSec: sourceDuration,
      offsetMs: keptOffset,
    );
  }

  /// [videoId]의 싱크 보정값 [offsetMs] 영속 저장.
  Future<void> saveOffset(String videoId, int offsetMs) =>
      _db.updateOffset(videoId, offsetMs);

  /// [videoId]의 자동 보정 상태 [status]와 적용값 [autoOffsetMs] 영속 저장.
  Future<void> saveAutoSync(
    String videoId, {
    required int status,
    required int autoOffsetMs,
  }) => _db.updateAutoSync(videoId, status: status, autoOffsetMs: autoOffsetMs);

  /// 검색어 [query]로 LRCLIB 카탈로그를 조회하여 싱크 가사가 있는 곡 목록 반환.
  ///
  /// 실패 시 빈 목록 반환. 검색 결과 중 가사 싱크가 맞는 버전 판별에 사용.
  Future<List<LrcCatalogEntry>> searchCatalog(String query) async {
    try {
      final uri = Uri.https('lrclib.net', '/api/search', {'q': query});
      final response = await _httpClient
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return const [];
      final List<dynamic> results = json.decode(response.body);
      return [
        for (final r in results)
          if ((r['syncedLyrics'] as String?)?.isNotEmpty == true &&
              r['duration'] is num)
            LrcCatalogEntry(
              trackName: (r['trackName'] as String?) ?? '',
              artistName: (r['artistName'] as String?) ?? '',
              durationSec: (r['duration'] as num).toDouble(),
            ),
      ];
    } catch (e) {
      debugPrint('[LyricsService] Catalog search failed: $e');
      return const [];
    }
  }

  /// 재생 길이 기반 정확 매칭 시도. 일치하는 레코드가 없으면 null 반환.
  ///
  /// LRCLIB `/api/get`은 제목·아티스트가 같고 길이가 ±2초 이내인 레코드를 반환.
  Future<Map<String, dynamic>?> _getExact(
    String trackName,
    String artistName,
    Duration duration,
  ) async {
    try {
      final uri = Uri.https('lrclib.net', '/api/get', {
        'track_name': trackName,
        'artist_name': artistName,
        'duration': '${(duration.inMilliseconds / 1000).round()}',
      });
      final response = await _httpClient
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final record = json.decode(response.body) as Map<String, dynamic>;
      final hasAny =
          (record['syncedLyrics'] as String?)?.isNotEmpty == true ||
          (record['plainLyrics'] as String?)?.isNotEmpty == true;
      return hasAny ? record : null;
    } catch (e) {
      debugPrint('[LyricsService] Exact match failed: $e');
      return null;
    }
  }

  /// 다단계 폴백 전략으로 가사 레코드 검색.
  ///
  /// 0차: [duration]이 있으면 제목·아티스트 후보별 길이 기반 정확 매칭 →
  /// 1차: 정제된 제목 + 아티스트 → 2차: "아티스트 - 제목" 분리 →
  /// 3차: 제목만 (아티스트 검증 유지) → 4차: 괄호 제거 후 검색.
  Future<Map<String, dynamic>?> _fetchWithFallback(
    String cleanedTitle,
    String? artistName,
    Duration? duration,
  ) async {
    final hasArtist = artistName != null && artistName.isNotEmpty;
    // 아티스트 후보 목록 (검증용)
    final knownArtists = <String>{if (hasArtist) artistName};
    final separated = _separateArtistTitle(cleanedTitle);

    // 일반 가사만 있는 결과는 보류하고 싱크 가사를 계속 탐색. 끝까지 없으면 보류분 반환.
    Map<String, dynamic>? plainFallback;
    bool accept(Map<String, dynamic>? record) {
      if (record == null) return false;
      if (_hasSynced(record)) return true;
      plainFallback ??= record;
      return false;
    }

    // 0차: 길이 기반 정확 매칭 (같은 곡의 MV·음원·리믹스 버전 구분)
    if (duration != null && duration > Duration.zero) {
      final pairs = <(String, String)>{
        if (hasArtist) (cleanedTitle, artistName),
        if (separated != null && hasArtist) (separated.$2, artistName),
        if (separated != null) (separated.$2, separated.$1),
      };
      for (final (title, artist) in pairs) {
        final exact = await _getExact(title, artist, duration);
        if (accept(exact)) return exact;
      }
    }

    // 1차: 정제된 제목 + 아티스트
    var result = await _searchApi(
      cleanedTitle,
      queryArtist: artistName,
      knownArtists: knownArtists,
      duration: duration,
    );
    if (accept(result)) return result;

    // 2차: "아티스트 - 제목" 패턴 분리 후 검색
    if (separated != null) {
      final (extractedArtist, extractedTitle) = separated;
      knownArtists.add(extractedArtist);

      // 분리된 제목 + 기존 아티스트
      result = await _searchApi(
        extractedTitle,
        queryArtist: artistName,
        knownArtists: knownArtists,
        duration: duration,
      );
      if (accept(result)) return result;

      // 분리된 제목 + 분리된 아티스트
      if (extractedArtist != artistName) {
        result = await _searchApi(
          extractedTitle,
          queryArtist: extractedArtist,
          knownArtists: knownArtists,
          duration: duration,
        );
        if (accept(result)) return result;
      }
    }

    // 3차: 제목만 (API에 아티스트 미포함, 검증은 유지)
    final titleOnly = separated?.$2 ?? cleanedTitle;
    if (hasArtist) {
      result = await _searchApi(
        titleOnly,
        knownArtists: knownArtists,
        duration: duration,
      );
      if (accept(result)) return result;
    }

    // 4차: 괄호 내용 전부 제거 후 검색
    final stripped = titleOnly
        .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
        .replaceAll(RegExp(r'\s*\[[^\]]*\]'), '')
        .trim();
    if (stripped != titleOnly && stripped.isNotEmpty) {
      result = await _searchApi(
        stripped,
        knownArtists: knownArtists,
        duration: duration,
      );
      if (accept(result)) return result;
    }

    return plainFallback;
  }

  /// [record]가 싱크 가사를 포함하는지 여부.
  static bool _hasSynced(Map<String, dynamic> record) =>
      (record['syncedLyrics'] as String?)?.isNotEmpty == true;

  /// LRCLIB API 단건 검색.
  ///
  /// [queryArtist]는 API 쿼리에 포함할 아티스트명.
  /// [knownArtists]는 결과 검증용 아티스트 후보 집합.
  /// API 쿼리에 아티스트를 생략해도 결과 검증은 수행.
  Future<Map<String, dynamic>?> _searchApi(
    String trackName, {
    String? queryArtist,
    Set<String> knownArtists = const {},
    Duration? duration,
  }) async {
    try {
      final queryParams = <String, String>{'track_name': trackName};
      if (queryArtist != null && queryArtist.isNotEmpty) {
        queryParams['artist_name'] = queryArtist;
      }

      final uri = Uri.https('lrclib.net', '/api/search', queryParams);
      debugPrint('[LyricsService] Searching: $queryParams');
      final response = await _httpClient
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        debugPrint('[LyricsService] API returned ${response.statusCode}');
        return null;
      }

      final List<dynamic> results = json.decode(response.body);
      if (results.isEmpty) return null;

      return _pickBest(results, trackName, knownArtists, duration);
    } catch (e) {
      debugPrint('[LyricsService] API fetch failed: $e');
      return null;
    }
  }

  /// 검색 결과 중 가장 일치하는 가사 레코드 선택.
  ///
  /// [knownArtists] 후보 중 하나라도 매칭되는 결과 우선.
  /// [duration]과 길이가 가까울수록, 싱크 가사가 있을수록 가산.
  /// 아티스트가 전혀 안 맞으면 null 반환하여 엉뚱한 곡 방지.
  Map<String, dynamic>? _pickBest(
    List<dynamic> results,
    String trackName,
    Set<String> knownArtists,
    Duration? duration,
  ) {
    Map<String, dynamic>? best;
    double bestScore = -1;
    Map<String, dynamic>? bestSynced;
    double bestSyncedScore = -1;
    final hasArtistHint = knownArtists.isNotEmpty;

    for (final result in results) {
      final plain = result['plainLyrics'] as String?;
      final synced = result['syncedLyrics'] as String?;
      final hasSynced = synced != null && synced.isNotEmpty;
      if ((plain == null || plain.isEmpty) && !hasSynced) continue;

      final resultArtist = (result['artistName'] as String?) ?? '';
      final resultTrack = (result['trackName'] as String?) ?? '';

      double score = 0;

      // 트랙명 유사도
      score += _similarity(resultTrack, trackName) * 2;

      // 아티스트명 유사도 — 후보 중 최고 점수 사용
      if (hasArtistHint) {
        double bestArtistSim = 0;
        for (final known in knownArtists) {
          final sim = _similarity(resultArtist, known);
          if (sim > bestArtistSim) bestArtistSim = sim;
        }
        score += bestArtistSim * 3;

        // 아티스트가 전혀 안 맞으면 강한 감점
        if (bestArtistSim == 0) score -= 5;
      }

      // 길이 근접도 — 같은 곡의 다른 버전(MV·라디오 편집 등) 구분
      final resultDuration = (result['duration'] as num?)?.toDouble();
      if (duration != null && resultDuration != null) {
        final diff = (resultDuration - duration.inMilliseconds / 1000).abs();
        if (diff <= 2) {
          score += 3;
        } else if (diff <= 5) {
          score += 1;
        } else if (diff > 15) {
          score -= 1;
        }
      }

      // 싱크 가사 보유 가산
      if (hasSynced) score += 1;

      if (score > bestScore) {
        bestScore = score;
        best = Map<String, dynamic>.from(result as Map);
      }
      if (hasSynced && score > bestSyncedScore) {
        bestSyncedScore = score;
        bestSynced = Map<String, dynamic>.from(result as Map);
      }
    }

    // 아티스트 표기 차이("A2O, A2O LITE" vs "A2O") 정도의 근소한 점수 차라면
    // 일반 가사보다 싱크 가사 후보 선택
    if (bestSynced != null &&
        bestSyncedScore >= 0 &&
        bestSyncedScore >= bestScore - _syncedPreferenceMargin) {
      return bestSynced;
    }

    // 최소 점수 미달 시 null (엉뚱한 가사 방지)
    if (bestScore < 0) {
      debugPrint('[LyricsService] No matching result (bestScore=$bestScore)');
      return null;
    }

    return best;
  }

  /// 두 문자열 간 유사도 (0.0 ~ 1.0).
  double _similarity(String a, String b) {
    final na = normalize(a);
    final nb = normalize(b);

    if (na.isEmpty || nb.isEmpty) return 0;
    if (na == nb) return 1.0;
    if (na.contains(nb) || nb.contains(na)) return 0.8;

    // 단어 겹침 비율 (Jaccard)
    final wordsA = na.split(RegExp(r'\s+')).toSet();
    final wordsB = nb.split(RegExp(r'\s+')).toSet();
    final intersection = wordsA.intersection(wordsB);
    final union = wordsA.union(wordsB);

    if (union.isEmpty) return 0;
    return intersection.length / union.length;
  }

  /// 비교용 문자열 정규화. 소문자화 후 문자·숫자·한글·공백 외 제거.
  static String normalize(String s) {
    return s
        .toLowerCase()
        .replaceAll(RegExp(r'[^\w\s가-힣]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// "아티스트 - 제목" 패턴 분리.
  ///
  /// " - " 구분자로 분리하여 (아티스트, 제목) 튜플 반환.
  /// 분리 불가 시 null 반환.
  (String, String)? _separateArtistTitle(String title) {
    final idx = title.indexOf(' - ');
    if (idx < 0) return null;

    final artistPart = title.substring(0, idx).trim();
    final titlePart = title.substring(idx + 3).trim();

    if (artistPart.isEmpty || titlePart.isEmpty) return null;

    // 아티스트에서 괄호 별명 제거 (예: "화사 (HWASA)" → "화사")
    final cleanArtist = artistPart
        .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
        .trim();

    return (cleanArtist.isNotEmpty ? cleanArtist : artistPart, titlePart);
  }

  /// YouTube 제목에서 불필요한 접미사·장식 제거.
  String _cleanTitle(String raw) {
    return raw
        // Official 태그 (괄호)
        .replaceAll(
          RegExp(
            r'\(Official\s*(MV|Music\s*Video|Video|Audio|Lyric\s*Video|Visualizer)\)',
            caseSensitive: false,
          ),
          '',
        )
        // Official 태그 (대괄호)
        .replaceAll(
          RegExp(
            r'\[Official\s*(MV|Music\s*Video|Video|Audio|Lyric\s*Video|Visualizer)\]',
            caseSensitive: false,
          ),
          '',
        )
        // 품질·형식 태그 (대괄호)
        .replaceAll(
          RegExp(r'\[(4K|HD|HQ|MV|M/V|Lyrics?|가사)\]', caseSensitive: false),
          '',
        )
        // 품질·형식 태그 (괄호)
        .replaceAll(
          RegExp(
            r'\((4K|HD|HQ|MV|M/V|Lyrics?|가사|Audio)\)',
            caseSensitive: false,
          ),
          '',
        )
        // 중국어 괄호
        .replaceAll(RegExp(r'【.*?】'), '')
        // 나머지 대괄호 태그 전부 — 파일명 저장 시 "/"가 "_"로 바뀐
        // "[Han_Rom_Eng_가사]" 같은 변형 태그까지 제거
        .replaceAll(RegExp(r'\[[^\]]*\]'), '')
        // 단독 Lyrics·Lyric Video 표기
        .replaceAll(
          RegExp(r'\b(lyric video|lyrics?)\b', caseSensitive: false),
          '',
        )
        // 단독 MV/M/V (괄호 없이 단어 끝에 위치)
        .replaceAll(RegExp(r'\s+(?:MV|M/V)\s*$', caseSensitive: false), '')
        // feat./ft. 구문 제거
        .replaceAll(
          RegExp(
            r'\s*[\(\[]*\s*(?:feat\.?|ft\.?)\s+[^\)\]]*[\)\]]*',
            caseSensitive: false,
          ),
          '',
        )
        // 따옴표 제거 (작은·큰·유니코드)
        .replaceAll(RegExp(r'''['"''""“”‘’]'''), '')
        // 후행 구분자
        .replaceAll(RegExp(r'\s*[-|·]\s*$'), '')
        // 공백 정규화
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// 리소스 해제.
  void dispose() {
    _httpClient.close();
  }
}
