import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/app_exception.dart';
import '../models/video_info.dart' as app;
import 'auth_service.dart';
import 'youtube_search_client.dart';

/// YouTube 영상 메타데이터 조회·검색 및 오디오 스트림 다운로드 서비스.
///
/// [AuthService]의 쿠키를 [YoutubeHttpClient]에 주입하여
/// 연령 제한 콘텐츠 접근을 지원. 같은 HTTP 클라이언트로 [YouTubeSearchClient]를
/// 생성하여 검색 수행. [DownloadService]에서 오디오 다운로드 시 참조.
class YouTubeService {
  final AuthService _authService;
  YoutubeExplode? _yt;
  YouTubeSearchClient? _search;

  YouTubeService({required AuthService authService})
    : _authService = authService;

  /// 인증 쿠키가 포함된 [YoutubeExplode] 클라이언트 반환.
  Future<YoutubeExplode> get _client async {
    if (_yt == null) {
      await _initClient();
    }
    return _yt!;
  }

  /// [_client]와 같은 HTTP 클라이언트를 사용하는 [YouTubeSearchClient] 반환.
  Future<YouTubeSearchClient> get _searchClient async {
    await _client;
    return _search!;
  }

  /// [AuthService]에서 쿠키를 로드하여 클라이언트 초기화.
  Future<void> _initClient() async {
    final cookies = await _authService.loadCookies();
    final YoutubeHttpClient httpClient;
    if (cookies != null && cookies.isNotEmpty) {
      final cookieStr = cookies.entries
          .map((e) => '${e.key}=${e.value}')
          .join('; ');
      httpClient = _AuthedYoutubeHttpClient(cookieStr);
      debugPrint('[YouTubeService] Initialized with auth cookies');
    } else {
      httpClient = YoutubeHttpClient();
      debugPrint('[YouTubeService] Initialized without auth');
    }
    _yt = YoutubeExplode(httpClient: httpClient);
    _search = YouTubeSearchClient(httpClient);
  }

  /// 로그인/로그아웃 후 클라이언트를 재생성하여 인증 상태 반영.
  Future<void> refreshClient() async {
    dispose();
    await _initClient();
  }

  /// [videoId]에 해당하는 영상 메타데이터를 조회하여 [VideoInfo] 반환.
  Future<app.VideoInfo> fetchVideoInfo(String videoId) async {
    final client = await _client;
    final video = await client.videos.get(videoId);
    final thumbnailUrl = video.thumbnails.highResUrl;

    return app.VideoInfo(
      videoId: videoId,
      title: video.title,
      channelName: video.author,
      duration: video.duration ?? Duration.zero,
      thumbnailUrl: thumbnailUrl,
      channelId: video.channelId.value,
      keywords: video.keywords.toList(),
      artistName: video.musicData.isNotEmpty
          ? video.musicData.first.artist
          : null,
    );
  }

  /// [videoId]의 전체 메타데이터 반환 (keywords, musicData 포함).
  Future<Video> getVideo(String videoId) async {
    final client = await _client;
    return await client.videos.get(videoId);
  }

  /// [video]의 관련 영상 목록 반환.
  Future<RelatedVideosList?> getRelatedVideos(Video video) async {
    final client = await _client;
    return await client.videos.getRelatedVideos(video);
  }

  /// [channelId]의 업로드 영상 목록 반환 (페이지네이션).
  Future<ChannelUploadsList> getChannelUploads(
    String channelId, {
    VideoSorting videoSorting = VideoSorting.newest,
  }) async {
    final client = await _client;
    return await client.channels.getUploadsFromPage(
      channelId,
      videoSorting: videoSorting,
    );
  }

  /// [query]로 YouTube 동영상 검색 수행.
  Future<VideoSearchPage> searchVideos(String query) async {
    try {
      final search = await _searchClient;
      return await search.search(query);
    } catch (e) {
      if (e is AppException) rethrow;
      throw SearchException(
        message: 'Search failed for query="$query": $e',
        cause: e,
      );
    }
  }

  /// Apple Vision Pro로 식별되는 YouTube API 클라이언트.
  ///
  /// PO Token과 JS 서명 해독 없이 스트림 전체 구간 요청 가능.
  /// `youtube_explode_dart` 3.1.0에 없어 직접 정의하며, 라이브러리가 제공하게 되면
  /// 대체 대상.
  static const YoutubeApiClient _visionOsClient = YoutubeApiClient({
    'context': {
      'client': {
        'clientName': 'VISIONOS',
        'clientVersion': '1.02',
        'deviceMake': 'Apple',
        'deviceModel': 'RealityDevice17,1',
        'osName': 'visionOS',
        'osVersion': '26.5.23O471',
        'userAgent':
            'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 '
            '(KHTML, like Gecko) Version/26.0 Safari/605.1.15',
        'hl': 'en',
        'timeZone': 'UTC',
        'utcOffsetMinutes': 0,
      },
    },
  }, 'https://www.youtube.com/youtubei/v1/player?prettyPrint=false');

  /// 스트림 매니페스트 조회에 순서대로 시도할 YouTube API 클라이언트 목록.
  ///
  /// 앱에는 JS 서명 해독기(deno)가 없으므로 서명 해독이 필요한 WEB 계열
  /// 클라이언트(`safari`, `tv`)는 제외. `androidSdkless`는 일부 영상에서 첫 구간
  /// 이후 요청이 403으로 거부되므로 [_visionOsClient] 실패 시에만 사용.
  static const List<YoutubeApiClient> _streamClients = [
    _visionOsClient,
    YoutubeApiClient.androidSdkless,
  ];

  /// [videoId]의 가용 오디오 스트림 중 최고 비트레이트 스트림 반환.
  ///
  /// 실제 연결 오류만 [NetworkException]으로, 그 외 추출 실패는
  /// [StreamNotFoundException]으로 분류하여 사용자 안내 문구의 정확도 확보.
  Future<StreamInfo> getBestAudioStream(String videoId) async {
    try {
      final manifest = await _getManifest(videoId);

      final audioStreams = manifest.audioOnly.sortByBitrate();
      debugPrint(
        '[YouTubeService] Available audio streams: ${audioStreams.length}',
      );
      for (final s in audioStreams) {
        debugPrint('[YouTubeService]   - ${s.codec} ${s.bitrate} ${s.size}');
      }

      if (audioStreams.isEmpty) {
        throw StreamNotFoundException(videoId: videoId);
      }
      return audioStreams.first; // Highest bitrate (sortByBitrate는 내림차순)
    } catch (e) {
      debugPrint(
        '[YouTubeService] getBestAudioStream failed (videoId=$videoId): $e',
      );
      if (e is AppException) rethrow;
      if (_isConnectivityError(e)) {
        throw NetworkException(
          message: 'Failed to get audio stream for videoId=$videoId: $e',
          cause: e,
        );
      }
      throw StreamNotFoundException(videoId: videoId, cause: e);
    }
  }

  /// [_streamClients]를 순서대로 시도하여 처음 성공한 [StreamManifest] 반환.
  ///
  /// 라이브러리에 여러 클라이언트를 한 번에 전달하면 스트림이 병합되어
  /// 재생 불가 URL이 선택될 수 있으므로 하나씩 요청.
  /// 모두 실패하면 마지막 오류를 전달.
  Future<StreamManifest> _getManifest(String videoId) async {
    final client = await _client;
    for (final apiClient in _streamClients.take(_streamClients.length - 1)) {
      try {
        return await client.videos.streams.getManifest(
          videoId,
          ytClients: [apiClient],
        );
      } catch (e) {
        if (_isConnectivityError(e)) rethrow;
        debugPrint('[YouTubeService] Manifest failed, trying next client: $e');
      }
    }
    return client.videos.streams.getManifest(
      videoId,
      ytClients: [_streamClients.last],
    );
  }

  /// [error]가 기기 네트워크 연결 문제(소켓·타임아웃·HTTP 클라이언트 오류)인지 여부 반환.
  static bool _isConnectivityError(Object error) =>
      error is SocketException ||
      error is TimeoutException ||
      error is HandshakeException ||
      error is http.ClientException;

  /// [videoId]의 최고 비트레이트 오디오 스트림 URL 반환.
  Future<Uri> getAudioStreamUrl(String videoId) async {
    final streamInfo = await getBestAudioStream(videoId);
    return streamInfo.url;
  }

  /// [streamInfo]에 해당하는 오디오 바이트 스트림 반환.
  Future<Stream<List<int>>> getAudioStream(StreamInfo streamInfo) async {
    final client = await _client;
    return client.videos.streams.get(streamInfo);
  }

  /// [YoutubeExplode] 클라이언트와 [YouTubeSearchClient] 해제.
  void dispose() {
    _yt?.close();
    _yt = null;
    _search = null;
  }
}

/// 인증 쿠키를 요청 헤더에 주입하는 [YoutubeHttpClient] 확장.
class _AuthedYoutubeHttpClient extends YoutubeHttpClient {
  final String _cookie;

  _AuthedYoutubeHttpClient(this._cookie);

  @override
  Map<String, String> get headers => {
    ...YoutubeHttpClient.defaultHeaders,
    'cookie': _cookie,
  };
}
