import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/app_exception.dart';
import '../models/track_version.dart';
import '../models/video_info.dart';
import '../services/lyrics_service.dart';
import '../services/youtube_search_client.dart';
import '../services/youtube_service.dart';
import '../utils/track_title_parser.dart';

/// YouTube 검색 상태를 관리하는 Provider.
///
/// [YouTubeService]로 영상을 검색하고, 같은 검색어로 [LyricsService.searchCatalog]를
/// 조회해 싱크 가사가 맞는 버전(길이·제목 일치)을 판별. 해당 버전을 목록 앞으로 정렬하고
/// [SearchResultMeta]로 배지 정보를 [SearchScreen]에 제공. 페이지네이션 지원.
class SearchProvider extends ChangeNotifier {
  final YouTubeService _youtubeService;
  final LyricsService _lyricsService;

  /// 가사 카탈로그 응답을 기다리는 최대 시간. 초과 시 결과를 먼저 표시하고 배지만 나중에 반영.
  static const _catalogWait = Duration(milliseconds: 1500);

  /// 검색 결과 제목에서 만드는 추가 카탈로그 조회어 최대 개수.
  static const int _maxDerivedQueries = 3;

  /// 추가 조회어를 뽑을 상위 검색 결과 수.
  static const int _derivedSourceCount = 8;

  /// 영상과 가사 버전의 길이 허용 오차(초).
  /// LRCLIB `/api/get`의 길이 매칭 허용 범위와 동일하게 설정.
  static const double _durationToleranceSec = 2.0;

  VideoSearchPage? _searchList;
  List<VideoInfo> _results = [];
  final Map<String, SearchResultMeta> _meta = {};
  List<LrcCatalogEntry> _catalog = const [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  String? _error;
  String _query = '';

  /// 동시성 방어용 검색 세션 카운터. [search] 호출마다 증가.
  int _searchSession = 0;

  SearchProvider({
    required YouTubeService youtubeService,
    required LyricsService lyricsService,
  }) : _youtubeService = youtubeService,
       _lyricsService = lyricsService;

  /// 검색 결과 목록.
  List<VideoInfo> get results => _results;

  /// 검색 진행 중 여부.
  bool get isLoading => _isLoading;

  /// 추가 결과 로딩 중 여부.
  bool get isLoadingMore => _isLoadingMore;

  /// 검색 실패 시 에러 메시지.
  String? get error => _error;

  /// 현재 검색어.
  String get query => _query;

  /// 추가 결과 존재 여부.
  bool get hasMore => _searchList?.hasNextPage ?? false;

  /// [videoId] 결과의 버전·싱크 정보. 없으면 기본값.
  SearchResultMeta metaOf(String videoId) =>
      _meta[videoId] ?? const SearchResultMeta(kind: TrackVersionKind.other);

  /// [picked]와 같은 곡이면서 싱크 가사가 맞는 다른 버전 반환. 없거나 [picked]가 이미 맞으면 null.
  VideoInfo? syncedAlternativeFor(VideoInfo picked) {
    if (metaOf(picked.videoId).hasSyncedLyrics) return null;
    final keys = _catalog
        .where((e) => TrackTitleParser.titleContains(picked.title, e.trackName))
        .map((e) => LyricsService.normalize(e.trackName))
        .where((k) => k.isNotEmpty)
        .toSet();
    if (keys.isEmpty) return null;

    VideoInfo? best;
    for (final r in _results) {
      final m = metaOf(r.videoId);
      if (r.videoId == picked.videoId || !keys.contains(m.syncedTrackKey)) {
        continue;
      }
      if (best == null || m.kind.rank < metaOf(best.videoId).kind.rank) {
        best = r;
      }
    }
    return best;
  }

  /// [query]로 YouTube 검색 수행. 연속 호출 시 마지막 요청만 반영.
  Future<void> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    final session = ++_searchSession;
    _query = trimmed;
    _isLoading = true;
    _error = null;
    _results = [];
    _meta.clear();
    _catalog = const [];
    _searchList = null;
    notifyListeners();

    // 입력 검색어 조회는 YouTube 검색과 병렬로 시작
    final userCatalog = _lyricsService.searchCatalog(trimmed);

    try {
      final searchList = await _youtubeService.searchVideos(_query);
      if (session != _searchSession) return;
      _searchList = searchList;
      final videos = searchList.map<VideoInfo>(_toVideoInfo).toList();

      // 한글 아티스트명으로는 LRCLIB가 못 찾는 경우가 많아, 결과 제목에서
      // 영문 별명 + 곡명 조회어를 추가로 만들어 함께 조회
      final catalogFuture = Future.wait([
        userCatalog,
        for (final q in _derivedQueries(videos, trimmed))
          _lyricsService.searchCatalog(q),
      ]).then(_mergeCatalogs);

      // 카탈로그가 제때 오면 정렬까지 반영, 늦으면 결과 먼저 표시 후 배지만 갱신.
      final catalog = await catalogFuture.timeout(
        _catalogWait,
        onTimeout: () => const <LrcCatalogEntry>[],
      );
      if (session != _searchSession) return;
      _applyCatalog(catalog);
      _results = _rank(videos);

      if (catalog.isEmpty) {
        unawaited(
          catalogFuture.then((late) {
            if (session != _searchSession || late.isEmpty) return;
            _applyCatalog(late);
            notifyListeners();
          }),
        );
      }
    } catch (e) {
      if (session != _searchSession) return;
      _error = e is AppException ? e.userMessage : e.toString();
    } finally {
      if (session == _searchSession) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// 다음 페이지 검색 결과 로드. 이미 표시된 순서는 유지하고 새 결과만 정렬해 추가.
  Future<void> loadMore() async {
    if (_isLoadingMore || _isLoading || _searchList == null) return;

    _isLoadingMore = true;
    notifyListeners();

    try {
      final nextPage = await _searchList!.nextPage();
      if (nextPage != null && nextPage.isNotEmpty) {
        _searchList = nextPage;
        final more = nextPage.map<VideoInfo>(_toVideoInfo).toList();
        _computeMeta(more);
        _results = [..._results, ..._rank(more)];
      } else {
        _searchList = null;
      }
    } catch (e) {
      debugPrint('[SearchProvider] loadMore error: $e');
      _error = e is AppException ? e.userMessage : null;
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  /// 검색 상태 초기화.
  void clear() {
    if (_results.isEmpty && !_isLoading && _error == null) return;
    _searchSession++;
    _results = [];
    _meta.clear();
    _catalog = const [];
    _searchList = null;
    _isLoading = false;
    _isLoadingMore = false;
    _error = null;
    _query = '';
    notifyListeners();
  }

  /// 카탈로그 [catalog]를 저장하고 이미 표시 중인 결과의 메타 재계산.
  void _applyCatalog(List<LrcCatalogEntry> catalog) {
    _catalog = catalog;
    _computeMeta(_results);
  }

  /// [videos] 각각의 버전 종류와 싱크 가사 일치 여부 계산.
  ///
  /// 라이브·커버·리액션은 길이가 우연히 같아도 타이밍이 다르므로 싱크 판정에서 제외.
  void _computeMeta(List<VideoInfo> videos) {
    for (final v in videos) {
      final kind = TrackVersionKind.classify(v.title, v.channelName);
      _meta[v.videoId] = SearchResultMeta(
        kind: kind,
        syncedTrackKey: kind.canShareStudioTimeline
            ? _matchSyncedTrack(v)
            : null,
      );
    }
  }

  /// [video]와 길이·제목이 일치하는 싱크 가사 곡의 정규화 제목 반환. 없으면 null.
  ///
  /// 제목은 병기 곡명("Good day (좋은 날)")의 어느 한쪽만 일치해도 인정.
  String? _matchSyncedTrack(VideoInfo video) {
    if (video.duration == Duration.zero) return null;
    final seconds = video.duration.inMilliseconds / 1000;
    for (final entry in _catalog) {
      if ((entry.durationSec - seconds).abs() > _durationToleranceSec) continue;
      if (!TrackTitleParser.titleContains(video.title, entry.trackName)) {
        continue;
      }
      final key = LyricsService.normalize(entry.trackName);
      if (key.isNotEmpty) return key;
    }
    return null;
  }

  /// 상위 검색 결과 제목에서 "영문 아티스트 곡명" 형태의 추가 조회어 생성.
  ///
  /// 입력 검색어 [userQuery]와 같은 조회어는 제외하고 최대 [_maxDerivedQueries]개 반환.
  List<String> _derivedQueries(List<VideoInfo> videos, String userQuery) {
    final queries = <String>{};
    for (final v in videos.take(_derivedSourceCount)) {
      final parsed = TrackTitleParser.parse(v.title);
      if (parsed == null || parsed.artists.isEmpty) continue;
      final q = '${parsed.artists.first} ${parsed.title}';
      if (q.toLowerCase() == userQuery.toLowerCase()) continue;
      queries.add(q);
      if (queries.length >= _maxDerivedQueries) break;
    }
    return queries.toList();
  }

  /// 여러 조회 결과를 합치고 같은 곡·아티스트·길이 중복 제거.
  List<LrcCatalogEntry> _mergeCatalogs(List<List<LrcCatalogEntry>> lists) {
    final seen = <String>{};
    final merged = <LrcCatalogEntry>[];
    for (final e in lists.expand((l) => l)) {
      final key = '${e.trackName}|${e.artistName}|${e.durationSec.round()}';
      if (seen.add(key)) merged.add(e);
    }
    return merged;
  }

  /// 싱크 가사가 맞는 버전을 앞으로, 같은 그룹 안에서는 음원 > 가사 영상 > MV 순 정렬.
  ///
  /// 싱크 정보가 없는 결과끼리는 YouTube 원래 순서 유지.
  List<VideoInfo> _rank(List<VideoInfo> videos) {
    _computeMeta(videos);
    final indexed = videos.asMap().entries.toList();
    indexed.sort((a, b) {
      final ma = metaOf(a.value.videoId);
      final mb = metaOf(b.value.videoId);
      if (ma.hasSyncedLyrics != mb.hasSyncedLyrics) {
        return ma.hasSyncedLyrics ? -1 : 1;
      }
      if (ma.hasSyncedLyrics && ma.kind.rank != mb.kind.rank) {
        return ma.kind.rank.compareTo(mb.kind.rank);
      }
      return a.key.compareTo(b.key);
    });
    return indexed.map((e) => e.value).toList();
  }

  /// [Video]를 [VideoInfo]로 변환.
  VideoInfo _toVideoInfo(Video video) {
    return VideoInfo(
      videoId: video.id.value,
      title: video.title,
      channelName: video.author,
      duration: video.duration ?? Duration.zero,
      thumbnailUrl:
          'https://img.youtube.com/vi/${video.id.value}/hqdefault.jpg',
    );
  }
}
