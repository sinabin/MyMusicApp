import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';

import '../models/download_item.dart';
import '../models/lyric_line.dart';
import '../services/lyrics_service.dart';
import '../utils/lrc_parser.dart';

/// 가사 상태와 싱크 보정을 관리하는 Provider.
///
/// [LyricsService]에 조회를 위임하고, 싱크 가사를 [LrcParser]로 파싱해 [lines]로 노출.
/// 곡별 사용자 보정값과 블루투스 출력 지연을 합산해 [lyricTimeAt]으로
/// 재생 위치를 가사 시각으로 변환. [SyncedLyricsView]가 구독.
class LyricsProvider extends ChangeNotifier {
  final LyricsService _service;

  /// 블루투스(A2DP·BLE) 출력 시 기본 지연 보정값(밀리초).
  static const int bluetoothLatencyMs = 180;

  /// 영상과 가사 출처 곡의 길이 차이가 이 값(초)을 넘으면 싱크 불일치 경고.
  static const double mismatchThresholdSec = 3;

  String? _plain;
  List<LyricLine>? _lines;
  double? _sourceDurationSec;
  Duration? _trackDuration;
  int _offsetMs = 0;
  int _outputLatencyMs = 0;
  bool _isLoading = false;
  bool _notFound = false;
  String? _currentVideoId;
  StreamSubscription<AudioDevicesChangedEvent>? _devicesSub;
  bool _disposed = false;

  LyricsProvider({required LyricsService service}) : _service = service {
    _initOutputLatency();
  }

  /// 일반 가사 텍스트. 일반 가사가 없으면 싱크 가사 본문으로 대체.
  String? get lyrics =>
      _plain ??
      _lines?.where((l) => !l.isInterlude).map((l) => l.text).join('\n');

  /// 싱크 가사 줄 목록. 싱크 가사가 없으면 null.
  List<LyricLine>? get lines => _lines;

  /// 싱크 가사 보유 여부.
  bool get isSynced => _lines != null && _lines!.isNotEmpty;

  /// 로딩 상태.
  bool get isLoading => _isLoading;

  /// 가사 미발견 상태.
  bool get notFound => _notFound;

  /// 현재 가사를 불러온 곡의 videoId.
  String? get currentVideoId => _currentVideoId;

  /// 곡별 사용자 싱크 보정값(밀리초). 양수면 가사를 늦게 표시.
  int get offsetMs => _offsetMs;

  /// 현재 적용 중인 출력 장치 지연 보정값(밀리초).
  int get outputLatencyMs => _outputLatencyMs;

  /// 영상 길이와 가사 출처 곡 길이가 달라 싱크가 어긋날 가능성 여부.
  bool get mayBeOutOfSync {
    final src = _sourceDurationSec;
    final track = _trackDuration;
    if (!isSynced || src == null || track == null || track == Duration.zero) {
      return false;
    }
    return (src - track.inMilliseconds / 1000).abs() > mismatchThresholdSec;
  }

  /// 재생 위치 [position]을 가사 타임라인 시각으로 변환.
  ///
  /// 사용자가 실제로 듣는 시점은 출력 지연만큼 늦으므로 지연과 보정값을 차감.
  Duration lyricTimeAt(Duration position) =>
      position - Duration(milliseconds: _outputLatencyMs + _offsetMs);

  /// [line]으로 이동할 때 사용할 재생 위치 반환.
  Duration seekPositionFor(LyricLine line) {
    final target = line.time + Duration(milliseconds: _offsetMs);
    return target.isNegative ? Duration.zero : target;
  }

  /// 사용자가 [line]을 듣는 순간 [position]에서 길게 눌렀을 때 보정값 계산·저장.
  ///
  /// 이전 보정값을 반환하여 되돌리기에 사용.
  Future<int> calibrateTo(LyricLine line, Duration position) async {
    final previous = _offsetMs;
    final heard = position - Duration(milliseconds: _outputLatencyMs);
    await setOffset((heard - line.time).inMilliseconds);
    return previous;
  }

  /// 싱크 보정값을 [ms]로 설정하고 영속 저장. ±60초 범위로 제한.
  Future<void> setOffset(int ms) async {
    final clamped = ms.clamp(-60000, 60000);
    if (clamped == _offsetMs) return;
    _offsetMs = clamped;
    notifyListeners();
    final videoId = _currentVideoId;
    if (videoId != null) await _service.saveOffset(videoId, clamped);
  }

  /// [track]의 가사 로드. [duration]은 재생 중인 곡 길이로 버전 매칭에 사용.
  Future<void> loadLyrics(DownloadItem track, {Duration? duration}) async {
    // 동일 곡 중복 로딩 방지
    if (_currentVideoId == track.videoId &&
        !_notFound &&
        (_plain != null || _lines != null)) {
      return;
    }
    await _load(track, duration: duration, forceRefresh: false);
  }

  /// 캐시를 무시하고 가사 재검색. 사용자 보정값은 유지.
  Future<void> retryLyrics(DownloadItem track, {Duration? duration}) =>
      _load(track, duration: duration, forceRefresh: true);

  Future<void> _load(
    DownloadItem track, {
    Duration? duration,
    required bool forceRefresh,
  }) async {
    _currentVideoId = track.videoId;
    _trackDuration = _validDuration(duration) ?? track.duration;
    _isLoading = true;
    _notFound = false;
    _plain = null;
    _lines = null;
    _sourceDurationSec = null;
    _offsetMs = 0;
    notifyListeners();

    try {
      final title = track.fileName.endsWith('.m4a')
          ? track.fileName.substring(0, track.fileName.length - 4)
          : track.fileName;

      final result = await _service.getLyrics(
        videoId: track.videoId,
        trackName: title,
        artistName: track.artistName,
        duration: _trackDuration,
        forceRefresh: forceRefresh,
      );

      // 비동기 응답이 돌아온 시점에 곡이 바뀌었으면 무시
      if (_currentVideoId != track.videoId) return;

      if (result == null) {
        _notFound = true;
      } else {
        _plain = (result.plain?.isNotEmpty ?? false) ? result.plain : null;
        final parsed = result.hasSynced
            ? LrcParser.parse(result.synced!)
            : null;
        _lines = (parsed?.isNotEmpty ?? false) ? parsed : null;
        _sourceDurationSec = result.sourceDurationSec;
        _offsetMs = result.offsetMs;
        _notFound = _plain == null && _lines == null;
      }
    } catch (e) {
      debugPrint('[LyricsProvider] Load error: $e');
      if (_currentVideoId == track.videoId) _notFound = true;
    } finally {
      if (_currentVideoId == track.videoId) {
        _isLoading = false;
        if (!_disposed) notifyListeners();
      }
    }
  }

  /// 가사 상태 초기화.
  void clear() {
    _currentVideoId = null;
    _plain = null;
    _lines = null;
    _sourceDurationSec = null;
    _trackDuration = null;
    _offsetMs = 0;
    _isLoading = false;
    _notFound = false;
    notifyListeners();
  }

  Duration? _validDuration(Duration? d) =>
      d != null && d > Duration.zero ? d : null;

  /// 출력 장치를 확인해 블루투스 지연 보정값 설정 및 장치 변경 구독.
  Future<void> _initOutputLatency() async {
    try {
      final session = await AudioSession.instance;
      await _refreshOutputLatency(session);
      _devicesSub = session.devicesChangedEventStream.listen(
        (_) => _refreshOutputLatency(session),
      );
    } catch (e) {
      debugPrint('[LyricsProvider] Output device check failed: $e');
    }
  }

  Future<void> _refreshOutputLatency(AudioSession session) async {
    final devices = await session.getDevices(includeInputs: false);
    final isBluetooth = devices.any(
      (d) =>
          d.isOutput &&
          // audio_session의 장치 타입 API는 실험적이나, 실패해도 지연 보정만 빠지므로 허용.
          // ignore: experimental_member_use
          d.type == AudioDeviceType.bluetoothA2dp,
    );
    final latency = isBluetooth ? bluetoothLatencyMs : 0;
    if (latency != _outputLatencyMs && !_disposed) {
      _outputLatencyMs = latency;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _devicesSub?.cancel();
    super.dispose();
  }
}
