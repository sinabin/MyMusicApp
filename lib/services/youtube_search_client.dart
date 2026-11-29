import 'dart:collection';

import 'package:youtube_explode_dart/youtube_explode_dart.dart';

/// 동영상만 검색하는 필터(`TypeFilters.video`)의 InnerTube `params` 값.
const String _videoFilterParams = 'EgIQAQ==';

/// YouTube InnerTube 검색 API를 직접 호출하는 동영상 검색 클라이언트.
///
/// `youtube_explode_dart`의 검색 파서는 형식이 다른 항목 하나 때문에 검색 전체가
/// 실패하므로, 요청은 [YoutubeHttpClient]에 맡기고 응답 파싱만 직접 수행.
/// 해석할 수 없는 항목은 건너뜀. [YouTubeService]가 생성하며 결과는
/// [VideoSearchPage]로 반환.
class YouTubeSearchClient {
  final YoutubeHttpClient _http;

  YouTubeSearchClient(this._http);

  /// [query]로 동영상을 검색하여 첫 페이지 반환.
  Future<VideoSearchPage> search(String query) async {
    final data = await _http.sendPost('search', {
      'query': query,
      'params': _videoFilterParams,
    });
    return VideoSearchPage._parse(data, this);
  }

  /// 연속 토큰 [token]으로 다음 페이지 반환.
  Future<VideoSearchPage> _continue(String token) async {
    final data = await _http.sendContinuation('search', token);
    return VideoSearchPage._parse(data, this);
  }
}

/// 동영상 검색 결과 한 페이지.
///
/// [Video] 목록처럼 순회할 수 있으며 [nextPage]로 다음 페이지 조회.
/// [YouTubeSearchClient]가 생성.
class VideoSearchPage extends UnmodifiableListView<Video> {
  final YouTubeSearchClient _client;
  final String? _continuationToken;

  VideoSearchPage._(super.source, this._client, this._continuationToken);

  /// 검색 응답 [data]를 해석하여 페이지 생성.
  ///
  /// 첫 페이지와 연속 페이지는 응답 구조가 다르므로 두 경로 모두 탐색.
  factory VideoSearchPage._parse(
    Map<String, dynamic> data,
    YouTubeSearchClient client,
  ) {
    final sections = [
      ..._list(
        _at(data, const [
          'contents',
          'twoColumnSearchResultsRenderer',
          'primaryContents',
          'sectionListRenderer',
          'contents',
        ]),
      ),
      for (final command in _list(data['onResponseReceivedCommands']))
        ..._list(
          _at(command, const [
            'appendContinuationItemsAction',
            'continuationItems',
          ]),
        ),
    ];

    final videos = <Video>[];
    String? token;
    for (final section in sections) {
      for (final content in _list(
        _at(section, const ['itemSectionRenderer', 'contents']),
      )) {
        final video = _parseVideo(content);
        if (video != null) videos.add(video);
      }
      token ??= _string(
        _at(section, const [
          'continuationItemRenderer',
          'continuationEndpoint',
          'continuationCommand',
          'token',
        ]),
      );
    }
    return VideoSearchPage._(videos, client, token);
  }

  /// 다음 페이지 존재 여부.
  bool get hasNextPage => _continuationToken != null;

  /// 다음 페이지 반환. 더 이상 결과가 없으면 null 반환.
  Future<VideoSearchPage?> nextPage() async {
    final token = _continuationToken;
    if (token == null) return null;
    return _client._continue(token);
  }
}

/// 검색 결과 항목 [content]를 [Video]로 변환. 동영상이 아니거나 해석할 수 없으면 null 반환.
Video? _parseVideo(Object? content) {
  final renderer = _at(content, const ['videoRenderer']);
  if (renderer is! Map) return null;
  try {
    final id = _string(renderer['videoId']);
    final title = _text(renderer['title']);
    final owner = _at(renderer, const ['ownerText', 'runs', 0]);
    final author = _string(_at(owner, const ['text']));
    final channelId = _string(
      _at(owner, const ['navigationEndpoint', 'browseEndpoint', 'browseId']),
    );
    if (id == null || title.isEmpty || author == null || channelId == null) {
      return null;
    }

    final viewCount =
        int.tryParse(
          _text(renderer['viewCountText']).replaceAll(RegExp(r'\D'), ''),
        ) ??
        0;
    final isLive = _list(renderer['badges']).any(
      (badge) =>
          _at(badge, const ['metadataBadgeRenderer', 'style']) ==
          'BADGE_STYLE_TYPE_LIVE_NOW',
    );

    return Video(
      VideoId(id),
      title,
      author,
      ChannelId(channelId),
      null,
      _string(_at(renderer, const ['publishedTimeText', 'simpleText'])),
      null,
      '',
      _parseDuration(_text(renderer['lengthText'])),
      ThumbnailSet(id),
      null,
      Engagement(viewCount, null, null),
      isLive,
    );
  } catch (_) {
    return null;
  }
}

/// `3:45`, `1:02:03` 형식의 [text]를 [Duration]으로 변환. 형식이 다르면 null 반환.
Duration? _parseDuration(String text) {
  final parts = text.split(':').map(int.tryParse).toList();
  if (parts.isEmpty || parts.length > 3 || parts.contains(null)) return null;
  return Duration(
    seconds: parts.fold<int>(0, (total, part) => total * 60 + part!),
  );
}

/// [node]에서 [path]를 따라 찾은 값 반환. 경로가 없거나 타입이 맞지 않으면 null 반환.
Object? _at(Object? node, List<Object> path) {
  var current = node;
  for (final key in path) {
    if (key is String && current is Map) {
      current = current[key];
    } else if (key is int && current is List && key < current.length) {
      current = current[key];
    } else {
      return null;
    }
  }
  return current;
}

/// [value]가 문자열이면 그대로, 아니면 null 반환.
String? _string(Object? value) => value is String ? value : null;

/// [value]가 리스트이면 그대로, 아니면 빈 리스트 반환.
List<Object?> _list(Object? value) =>
    value is List ? value.cast<Object?>() : const [];

/// `simpleText` 또는 `runs` 형식의 텍스트 [node]를 문자열로 변환.
String _text(Object? node) {
  final simple = _string(_at(node, const ['simpleText']));
  if (simple != null) return simple;
  return _list(
    _at(node, const ['runs']),
  ).map((run) => _string(_at(run, const ['text'])) ?? '').join();
}
