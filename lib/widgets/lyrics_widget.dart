import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';

import '../providers/lyrics_provider.dart';
import '../providers/player_provider.dart';
import '../theme/app_color_scheme.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../theme/app_theme.dart';
import 'synced_lyrics_view.dart';

/// 가사 패널 위젯.
///
/// [LyricsProvider]를 구독하여 로딩/미발견/싱크/일반 상태별 UI 표시.
/// 싱크 가사가 있으면 [SyncedLyricsView]와 싱크 보정 도구를, 없으면 일반 가사를 표시.
/// [FullPlayerScreen]에서 앨범아트 대신 조건부로 표시.
///
/// [expanded]가 false면 가사 탭 시 [onToggleExpand]로 확대 모드를 요청하고,
/// true면 줄 탭 시 해당 위치부터 재생.
class LyricsWidget extends StatefulWidget {
  /// 확대 모드 여부.
  final bool expanded;

  /// 확대·축소 전환 콜백. null이면 전환 UI를 숨기고 줄 탭은 항상 재생 위치 이동.
  final VoidCallback? onToggleExpand;

  const LyricsWidget({super.key, this.expanded = false, this.onToggleExpand});

  @override
  State<LyricsWidget> createState() => _LyricsWidgetState();
}

class _LyricsWidgetState extends State<LyricsWidget> {
  /// 싱크 미세 조정 바 표시 여부.
  bool _showAdjust = false;

  @override
  Widget build(BuildContext context) {
    final cs = AppColorScheme.of(context);

    return Consumer<LyricsProvider>(
      builder: (context, provider, _) {
        if (provider.isLoading) return _buildShimmer(cs);
        if (provider.notFound) return _buildNotFound(context, cs, provider);

        final lines = provider.lines;
        if (lines != null) {
          return _panel(
            cs,
            child: Column(
              children: [
                _buildSyncHeader(cs, provider),
                if (_showAdjust) _buildAdjustBar(cs, provider),
                ?_buildSyncBanner(cs, provider),
                Expanded(
                  child: SyncedLyricsView(
                    lines: lines,
                    tapToSeek: _seekOnTap,
                    onRequestExpand: widget.onToggleExpand,
                  ),
                ),
              ],
            ),
          );
        }

        final plain = provider.lyrics;
        if (plain != null) {
          return _panel(
            cs,
            child: Column(
              children: [
                Padding(
                  // 싱크 가사 헤더와 같은 여백 — 확대 버튼 위치 일치
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.xs,
                    AppSpacing.xs,
                    0,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.notes,
                        size: AppSizes.iconSm,
                        color: cs.textTertiary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      // 큰 글꼴에서도 버튼을 밀어내지 않도록 남은 폭 안에서 말줄임
                      Expanded(
                        child: Text(
                          '일반 가사 · 이 곡은 싱크 정보가 없어요',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.caption.copyWith(
                            color: cs.textTertiary,
                          ),
                        ),
                      ),
                      if (widget.onToggleExpand != null) _buildExpandButton(cs),
                    ],
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: widget.expanded ? null : widget.onToggleExpand,
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.all(AppSpacing.xxl),
                      child: Text(
                        plain,
                        style: TextStyle(
                          color: cs.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          height: 1.8,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return Center(
          child: Text(
            '가사를 불러오는 중입니다',
            style: TextStyle(color: cs.textTertiary, fontSize: 14),
          ),
        );
      },
    );
  }

  /// 반투명 가사 패널 컨테이너.
  Widget _panel(AppColorScheme cs, {required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: cs.border.withValues(alpha: 0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  /// 싱크 상태·보정값·조정 토글을 표시하는 헤더.
  Widget _buildSyncHeader(AppColorScheme cs, LyricsProvider provider) {
    final hasOffset = provider.offsetMs != 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.xs,
        0,
      ),
      child: Row(
        children: [
          Icon(Icons.graphic_eq, size: AppSizes.iconSm, color: cs.primaryLight),
          const SizedBox(width: AppSpacing.xs),
          // 상태 표시 묶음은 남은 폭만 사용 (큰 글꼴에서 오른쪽 버튼 보호)
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    '싱크 가사',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      color: cs.primaryLight,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (hasOffset) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      _formatOffset(provider.offsetMs),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: cs.textTertiary,
                      ),
                    ),
                  ),
                ],
                if (provider.outputLatencyMs > 0) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Icon(
                    Icons.bluetooth_audio,
                    size: AppSizes.iconXs,
                    color: cs.textTertiary,
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: _showAdjust ? '싱크 조정 닫기' : '싱크 조정',
            icon: Icon(
              Icons.tune,
              size: AppSizes.iconMd,
              color: _showAdjust ? cs.primaryLight : cs.textSecondary,
            ),
            onPressed: () => setState(() => _showAdjust = !_showAdjust),
          ),
          if (widget.onToggleExpand != null) _buildExpandButton(cs),
        ],
      ),
    );
  }

  /// 줄 탭 시 재생 위치 이동 여부. 확대 모드이거나 전환 기능이 없으면 이동.
  bool get _seekOnTap => widget.expanded || widget.onToggleExpand == null;

  /// 가사 확대·축소 전환 버튼.
  Widget _buildExpandButton(AppColorScheme cs) {
    return IconButton(
      tooltip: widget.expanded ? '가사 작게 보기' : '가사 크게 보기',
      icon: Icon(
        widget.expanded ? Icons.close_fullscreen : Icons.open_in_full,
        size: AppSizes.iconMd,
        color: cs.textSecondary,
      ),
      onPressed: widget.onToggleExpand,
    );
  }

  /// ±0.5초 미세 조정 바.
  Widget _buildAdjustBar(AppColorScheme cs, LyricsProvider provider) {
    void nudge(int deltaMs) {
      HapticFeedback.selectionClick();
      provider.setOffset(provider.offsetMs + deltaMs);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Column(
        children: [
          Row(
            children: [
              _AdjustButton(label: '−0.5초', onTap: () => nudge(-500)),
              Expanded(
                child: Center(
                  child: provider.offsetMs == 0
                      ? Text(
                          '보정 없음',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: cs.textTertiary,
                          ),
                        )
                      : TextButton.icon(
                          onPressed: () => provider.setOffset(0),
                          icon: const Icon(Icons.restart_alt, size: 18),
                          label: Text(_formatOffset(provider.offsetMs)),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                ),
              ),
              _AdjustButton(label: '+0.5초', onTap: () => nudge(500)),
            ],
          ),
          Text(
            '가사가 빠르면 +, 느리면 −. 지금 불리는 줄을 길게 눌러도 맞출 수 있어요.',
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(color: cs.textTertiary),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
      ),
    );
  }

  /// 싱크 자동 보정 상태·길이 불일치 안내 배너. 표시할 내용이 없으면 null.
  ///
  /// 분석 중 → 진행 표시, 자동 보정 적용 → 결과와 되돌리기,
  /// 길이 불일치(보정 없음) → 안내와 "자동 맞추기" 버튼(판별 실패 시 수동 보정 안내).
  Widget? _buildSyncBanner(AppColorScheme cs, LyricsProvider provider) {
    final status = provider.autoSyncStatus;

    if (status == AutoSyncStatus.running) {
      return _banner(
        cs,
        color: cs.primaryLight,
        leading: SizedBox.square(
          dimension: AppSizes.iconSm,
          child: CircularProgressIndicator(
            strokeWidth: AppSizes.strokeWidth,
            color: cs.primaryLight,
          ),
        ),
        message: '음원 앞뒤 여백을 분석해 싱크를 맞추는 중…',
      );
    }

    // 자동 보정이 적용된 상태 (사용자가 이후 직접 바꾸지 않은 경우만)
    if (status == AutoSyncStatus.applied &&
        provider.autoOffsetMs != 0 &&
        provider.offsetMs == provider.autoOffsetMs) {
      return _banner(
        cs,
        color: cs.success,
        icon: Icons.auto_fix_high,
        message:
            '앞부분 여백 ${(provider.autoOffsetMs / 1000).toStringAsFixed(1)}초를 '
            '자동으로 보정했어요',
        action: TextButton(
          onPressed: provider.undoAutoSync,
          style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
          child: const Text('되돌리기'),
        ),
      );
    }

    final unresolved =
        provider.mayBeOutOfSync &&
        provider.offsetMs == 0 &&
        status != AutoSyncStatus.applied;
    if (!unresolved) return null;

    final failed = status == AutoSyncStatus.failed;
    return _banner(
      cs,
      color: cs.warning,
      icon: Icons.info_outline,
      message: failed
          ? '여백이 무음이 아니라 자동으로 맞추지 못했어요. 지금 불리는 줄을 길게 눌러 맞추세요.'
          : '영상과 가사 기준 음원의 길이가 달라요. 어긋나면 지금 불리는 줄을 길게 눌러 맞추세요.',
      action: !failed && provider.canAutoSync
          ? TextButton(
              onPressed: provider.runAutoSync,
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              child: const Text('자동 맞추기'),
            )
          : null,
    );
  }

  /// 가사 패널 상단 안내 배너 공통 레이아웃.
  Widget _banner(
    AppColorScheme cs, {
    required Color color,
    required String message,
    IconData? icon,
    Widget? leading,
    Widget? action,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        action == null ? AppSpacing.md : AppSpacing.xs,
        AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: Row(
        children: [
          leading ?? Icon(icon, size: AppSizes.iconSm, color: color),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: AppTextStyles.caption.copyWith(color: cs.textSecondary),
            ),
          ),
          ?action,
        ],
      ),
    );
  }

  String _formatOffset(int ms) {
    final sign = ms >= 0 ? '+' : '−';
    return '$sign${(ms.abs() / 1000).toStringAsFixed(1)}초';
  }

  /// 가사 미발견 상태 UI.
  Widget _buildNotFound(
    BuildContext context,
    AppColorScheme cs,
    LyricsProvider provider,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lyrics_outlined,
              color: cs.textTertiary,
              size: AppSizes.iconHero,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              '가사를 찾을 수 없습니다',
              style: TextStyle(color: cs.textSecondary, fontSize: 15),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '이 곡의 가사 정보가 아직 등록되지 않았습니다',
              style: TextStyle(color: cs.textTertiary, fontSize: 13),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.lg),
            TextButton.icon(
              onPressed: () {
                final player = context.read<PlayerProvider>();
                final track = player.currentTrack;
                if (track != null) {
                  provider.retryLyrics(track, duration: player.duration);
                }
              },
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('다시 검색'),
              style: TextButton.styleFrom(foregroundColor: cs.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  /// 로딩 중 시머 효과 표시.
  Widget _buildShimmer(AppColorScheme cs) {
    return Shimmer.fromColors(
      baseColor: cs.surface,
      highlightColor: cs.surfaceVariant,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: List.generate(
            8,
            (i) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Container(
                height: 16,
                width: i % 3 == 0 ? 180 : (i % 2 == 0 ? 240 : 200),
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 싱크 미세 조정 버튼.
class _AdjustButton extends StatelessWidget {
  /// 버튼 라벨.
  final String label;

  /// 탭 콜백.
  final VoidCallback onTap;

  const _AdjustButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = AppColorScheme.of(context);
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: cs.textPrimary,
        side: BorderSide(color: cs.border),
        minimumSize: const Size(72, AppSizes.touchTarget - 8),
        visualDensity: VisualDensity.compact,
      ),
      child: Text(label),
    );
  }
}
