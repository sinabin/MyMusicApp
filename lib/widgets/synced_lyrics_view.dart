import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/lyric_line.dart';
import '../providers/lyrics_provider.dart';
import '../providers/player_provider.dart';
import '../theme/app_color_scheme.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/lrc_parser.dart';

/// 재생 위치에 맞춰 현재 줄을 강조하고 자동 스크롤하는 싱크 가사 뷰.
///
/// 매 프레임 [PlayerProvider.livePosition]을 읽어 [LyricsProvider.lyricTimeAt]으로
/// 가사 시각을 구한 뒤 [LrcParser.indexAt]으로 현재 줄 탐색.
/// [tapToSeek]이면 줄 탭 시 해당 위치로 이동, 아니면 탭을 확대 요청으로 전달.
/// 길게 누르면 그 줄 기준으로 싱크 보정.
/// 사용자가 직접 스크롤하면 자동 따라가기를 잠시 멈추고 복귀 버튼 표시.
/// [LyricsWidget]에서 싱크 가사가 있을 때 사용.
class SyncedLyricsView extends StatefulWidget {
  /// 표시할 싱크 가사 줄 목록.
  final List<LyricLine> lines;

  /// true면 줄 탭 시 해당 위치로 이동. false면 탭을 [onRequestExpand]로 전달.
  final bool tapToSeek;

  /// [tapToSeek]가 false일 때 가사 영역 탭 시 호출 (확대 모드 진입).
  final VoidCallback? onRequestExpand;

  const SyncedLyricsView({
    super.key,
    required this.lines,
    this.tapToSeek = true,
    this.onRequestExpand,
  });

  @override
  State<SyncedLyricsView> createState() => _SyncedLyricsViewState();
}

class _SyncedLyricsViewState extends State<SyncedLyricsView>
    with SingleTickerProviderStateMixin {
  /// 줄 전환보다 먼저 스크롤을 시작하는 리드 타임. 줄이 불릴 때 이미 중앙에 위치.
  static const _scrollLead = Duration(milliseconds: 350);

  /// 사용자 스크롤 종료 후 자동 따라가기 재개까지 대기 시간.
  static const _resumeDelay = Duration(seconds: 3);

  /// 첫 줄 이전 전주가 이 길이보다 길면 간주 표시를 앞에 추가.
  static const _introThreshold = Duration(seconds: 3);

  late List<LyricLine> _lines;
  late List<GlobalKey> _keys;
  late final Ticker _ticker;
  final ScrollController _scroll = ScrollController();
  final ValueNotifier<Duration> _lyricTime = ValueNotifier(Duration.zero);

  int _active = -1;
  int _scrollTarget = -2;
  bool _userScrolling = false;
  Timer? _resumeTimer;

  @override
  void initState() {
    super.initState();
    _setLines(widget.lines);
    _ticker = createTicker((_) => _onTick())..start();
  }

  @override
  void didUpdateWidget(covariant SyncedLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.lines, widget.lines)) {
      _setLines(widget.lines);
      _active = -1;
      _scrollTarget = -2;
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _resumeTimer?.cancel();
    _scroll.dispose();
    _lyricTime.dispose();
    super.dispose();
  }

  void _setLines(List<LyricLine> source) {
    _lines = [
      if (source.isNotEmpty && source.first.time > _introThreshold)
        const LyricLine(time: Duration.zero, text: ''),
      ...source,
    ];
    _keys = List.generate(_lines.length, (_) => GlobalKey());
  }

  void _onTick() {
    if (!mounted || _lines.isEmpty) return;
    final player = context.read<PlayerProvider>();
    final lyrics = context.read<LyricsProvider>();
    final t = lyrics.lyricTimeAt(player.livePosition);
    _lyricTime.value = t;

    final active = LrcParser.indexAt(_lines, t);
    if (active != _active) setState(() => _active = active);

    final target = LrcParser.indexAt(_lines, t + _scrollLead);
    if (target != _scrollTarget) {
      _scrollTarget = target;
      if (!_userScrolling) _scrollTo(target);
    }
  }

  void _scrollTo(int index, {bool animate = true}) {
    final ctx = _keys[index.clamp(0, _keys.length - 1)].currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.38,
      duration: animate ? const Duration(milliseconds: 500) : Duration.zero,
      curve: Curves.easeOutCubic,
    );
  }

  bool _onScrollNotification(ScrollNotification n) {
    // 사용자 드래그만 감지 (ensureVisible에 의한 프로그램 스크롤은 dragDetails 없음)
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _resumeTimer?.cancel();
      if (!_userScrolling) setState(() => _userScrolling = true);
    } else if (n is ScrollEndNotification && _userScrolling) {
      _resumeTimer?.cancel();
      _resumeTimer = Timer(_resumeDelay, _resumeFollow);
    }
    return false;
  }

  void _resumeFollow() {
    _resumeTimer?.cancel();
    if (!mounted) return;
    setState(() => _userScrolling = false);
    _scrollTo(_scrollTarget);
  }

  void _seekTo(LyricLine line) {
    HapticFeedback.selectionClick();
    final lyrics = context.read<LyricsProvider>();
    context.read<PlayerProvider>().seekTo(lyrics.seekPositionFor(line));
    _resumeFollow();
  }

  Future<void> _calibrate(LyricLine line) async {
    if (line.isInterlude) return;
    HapticFeedback.mediumImpact();
    final lyrics = context.read<LyricsProvider>();
    final position = context.read<PlayerProvider>().livePosition;
    final messenger = ScaffoldMessenger.of(context);
    final previous = await lyrics.calibrateTo(line, position);
    final seconds = (lyrics.offsetMs / 1000).toStringAsFixed(1);
    final sign = lyrics.offsetMs >= 0 ? '+' : '';
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('이 줄에 싱크를 맞췄어요 ($sign$seconds초)'),
          action: SnackBarAction(
            label: '되돌리기',
            onPressed: () => lyrics.setOffset(previous),
          ),
        ),
      );
    _resumeFollow();
  }

  @override
  Widget build(BuildContext context) {
    final cs = AppColorScheme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final edge = constraints.maxHeight * 0.38;
        return Stack(
          children: [
            ShaderMask(
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: [0.0, 0.12, 0.85, 1.0],
              ).createShader(rect),
              blendMode: BlendMode.dstIn,
              child: NotificationListener<ScrollNotification>(
                onNotification: _onScrollNotification,
                // 줄 사이 빈 공간 탭도 확대 요청으로 처리 (줄 탭은 각 타일이 우선 처리)
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: widget.tapToSeek ? null : widget.onRequestExpand,
                  child: SingleChildScrollView(
                    controller: _scroll,
                    physics: const BouncingScrollPhysics(),
                    padding: EdgeInsets.symmetric(
                      horizontal: AppSpacing.xl,
                      vertical: edge,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < _lines.length; i++)
                          _LyricLineTile(
                            key: _keys[i],
                            line: _lines[i],
                            state: i == _active
                                ? _LineState.active
                                : (i < _active
                                      ? _LineState.past
                                      : _LineState.upcoming),
                            lyricTime: _lyricTime,
                            nextTime: i + 1 < _lines.length
                                ? _lines[i + 1].time
                                : null,
                            tapHint: widget.tapToSeek
                                ? '탭하여 이 부분부터 재생'
                                : '탭하여 가사 크게 보기',
                            onTap: widget.tapToSeek
                                ? () => _seekTo(_lines[i])
                                : () => widget.onRequestExpand?.call(),
                            onLongPress: () => _calibrate(_lines[i]),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (_userScrolling)
              Positioned(
                left: 0,
                right: 0,
                bottom: AppSpacing.md,
                child: Center(
                  child: FilledButton.tonalIcon(
                    onPressed: _resumeFollow,
                    icon: const Icon(Icons.my_location, size: 18),
                    label: const Text('현재 가사로'),
                    style: FilledButton.styleFrom(
                      backgroundColor: cs.surfaceVariant,
                      foregroundColor: cs.textPrimary,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// 줄 표시 상태.
enum _LineState { past, active, upcoming }

/// 싱크 가사 한 줄.
///
/// 상태에 따라 크기·투명도를 애니메이션하고, 단어 타이밍이 있는 현재 줄은
/// 진행도만큼 색을 채움. 간주 줄은 점 3개로 표시.
class _LyricLineTile extends StatelessWidget {
  /// 표시할 줄.
  final LyricLine line;

  /// 현재 표시 상태.
  final _LineState state;

  /// 프레임마다 갱신되는 가사 시각. 단어 채우기와 간주 진행 표시에 사용.
  final ValueListenable<Duration> lyricTime;

  /// 다음 줄 시작 시각. 마지막 줄이면 null.
  final Duration? nextTime;

  /// 스크린 리더용 탭 동작 안내.
  final String tapHint;

  /// 탭 콜백 (해당 줄로 이동 또는 확대 요청).
  final VoidCallback onTap;

  /// 길게 누르기 콜백 (싱크 보정).
  final VoidCallback onLongPress;

  const _LyricLineTile({
    super.key,
    required this.line,
    required this.state,
    required this.lyricTime,
    required this.nextTime,
    required this.tapHint,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final cs = AppColorScheme.of(context);
    final isActive = state == _LineState.active;
    final baseStyle = AppTextStyles.titleLarge.copyWith(
      fontSize: 22,
      height: 1.35,
      letterSpacing: -0.3,
      fontWeight: FontWeight.w800,
      color: cs.textPrimary,
    );

    Widget content;
    if (line.isInterlude) {
      content = _InterludeDots(
        active: isActive,
        lyricTime: lyricTime,
        start: line.time,
        end: nextTime,
        color: cs.textPrimary,
      );
    } else if (isActive && line.words != null) {
      content = _WordFillText(
        line: line,
        lyricTime: lyricTime,
        style: baseStyle,
        dimColor: cs.textPrimary.withValues(alpha: 0.35),
      );
    } else {
      content = Text(line.text, style: baseStyle);
    }

    return Semantics(
      button: true,
      label: line.isInterlude ? '간주' : line.text,
      hint: '$tapHint, 길게 눌러 싱크 맞추기',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 250),
            opacity: switch (state) {
              _LineState.active => 1.0,
              _LineState.past => 0.28,
              _LineState.upcoming => 0.4,
            },
            child: AnimatedScale(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              alignment: Alignment.centerLeft,
              scale: isActive ? 1.0 : 0.94,
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

/// 단어 타이밍에 맞춰 왼쪽부터 색이 차오르는 현재 줄 텍스트.
class _WordFillText extends StatelessWidget {
  /// 표시할 줄 (단어 타이밍 보유).
  final LyricLine line;

  /// 프레임마다 갱신되는 가사 시각.
  final ValueListenable<Duration> lyricTime;

  /// 기본 텍스트 스타일 (채워진 색).
  final TextStyle style;

  /// 아직 불리지 않은 부분의 색.
  final Color dimColor;

  const _WordFillText({
    required this.line,
    required this.lyricTime,
    required this.style,
    required this.dimColor,
  });

  /// 가사 시각 [t]에서 줄 전체 대비 진행도(0~1) 계산.
  double _progress(Duration t) {
    final words = line.words!;
    final total = words.fold<int>(0, (sum, w) => sum + w.text.length);
    if (total == 0) return 1;
    var done = 0.0;
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      if (t < w.start) break;
      final end = i + 1 < words.length ? words[i + 1].start : null;
      if (end == null || t >= end) {
        done += w.text.length;
      } else {
        final span = (end - w.start).inMilliseconds;
        final frac = span <= 0 ? 1.0 : (t - w.start).inMilliseconds / span;
        done += w.text.length * frac.clamp(0.0, 1.0);
      }
    }
    return (done / total).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: lyricTime,
      builder: (context, t, _) {
        final p = _progress(t);
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (rect) => LinearGradient(
            colors: [style.color!, style.color!, dimColor, dimColor],
            stops: [0, p, p, 1],
          ).createShader(rect),
          child: Text(line.text, style: style),
        );
      },
    );
  }
}

/// 간주 구간 표시. 현재 구간이면 진행도에 따라 점이 하나씩 밝아짐.
class _InterludeDots extends StatelessWidget {
  /// 현재 간주 구간 여부.
  final bool active;

  /// 프레임마다 갱신되는 가사 시각.
  final ValueListenable<Duration> lyricTime;

  /// 간주 시작 시각.
  final Duration start;

  /// 간주 종료(다음 줄 시작) 시각.
  final Duration? end;

  /// 점 색상.
  final Color color;

  const _InterludeDots({
    required this.active,
    required this.lyricTime,
    required this.start,
    required this.end,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    Widget dots(double progress) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: progress > i / 3 ? 1.0 : 0.3,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ),
          ),
      ],
    );

    final e = end;
    if (!active || e == null || e <= start) return dots(active ? 1 : 0);
    return ValueListenableBuilder<Duration>(
      valueListenable: lyricTime,
      builder: (context, t, _) {
        final p = (t - start).inMilliseconds / (e - start).inMilliseconds;
        return dots(p.clamp(0.0, 1.0));
      },
    );
  }
}
