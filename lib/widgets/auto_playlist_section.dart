import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/auto_playlist.dart';
import '../providers/auto_playlist_provider.dart';
import '../providers/player_provider.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../theme/app_theme.dart';
import 'section_header.dart';

/// 자동 플레이리스트(스마트 믹스)를 수평 스크롤로 표시하는 섹션 위젯.
///
/// [AutoPlaylistProvider]를 구독하여 카테고리 카드 목록 렌더링.
/// 믹스는 묶음 단위로 듣는 콘텐츠이므로 탭 시 설정과 무관하게 항상 전체 재생.
class AutoPlaylistSection extends StatelessWidget {
  const AutoPlaylistSection({super.key});

  /// 카드별 순환 그라데이션 팔레트. 흰 텍스트 대비 4.5:1 이상 유지.
  static const List<List<Color>> _palettes = [
    [Color(0xFF6A2BE8), Color(0xFF3B1A99)],
    [Color(0xFF00897B), Color(0xFF00544C)],
    [Color(0xFFD0425E), Color(0xFF8A1F3D)],
    [Color(0xFF2F6FDE), Color(0xFF1B3F8F)],
    [Color(0xFFB8621B), Color(0xFF7A3A0C)],
  ];

  @override
  Widget build(BuildContext context) {
    return Consumer<AutoPlaylistProvider>(
      builder: (context, provider, _) {
        final playlists = provider.playlists
            .where((p) => p.tracks.isNotEmpty)
            .toList();
        if (playlists.isEmpty) return const SizedBox.shrink();

        // 상단 여백은 믹스가 있을 때만 차지하도록 섹션 내부에 포함.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: AppSpacing.xl),
            const SectionHeader(title: '스마트 믹스', meta: '보관함 기반 자동 생성'),
            SizedBox(
              height: 132,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
                itemCount: playlists.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: AppSpacing.sm),
                itemBuilder: (context, index) {
                  return _AutoPlaylistCard(
                    playlist: playlists[index],
                    colors: _palettes[index % _palettes.length],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 스마트 믹스 단일 카드.
///
/// 그라데이션 배경·카테고리 아이콘·곡 수·재생 어포던스를 표시.
class _AutoPlaylistCard extends StatelessWidget {
  /// 표시할 자동 플레이리스트.
  final AutoPlaylist playlist;

  /// 배경 그라데이션 색상 쌍.
  final List<Color> colors;

  const _AutoPlaylistCard({required this.playlist, required this.colors});

  void _play(BuildContext context) {
    HapticFeedback.lightImpact();
    context.read<PlayerProvider>().playAll(playlist.tracks);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${playlist.label} 믹스, ${playlist.tracks.length}곡, 재생',
      button: true,
      excludeSemantics: true,
      child: Material(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          width: 148,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: colors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: InkWell(
            onTap: () => _play(context),
            child: Stack(
              children: [
                // 배경 장식 아이콘
                Positioned(
                  right: -12,
                  top: -8,
                  child: Icon(
                    playlist.icon,
                    size: 84,
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(playlist.icon, color: Colors.white, size: 22),
                      const Spacer(),
                      Text(
                        playlist.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.subtitle.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${playlist.tracks.length}곡',
                              style: AppTextStyles.caption.copyWith(
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ),
                          Container(
                            width: 28,
                            height: 28,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.play_arrow_rounded,
                              size: 20,
                              color: colors.last,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
