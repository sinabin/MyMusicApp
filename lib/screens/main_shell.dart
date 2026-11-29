import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../utils/app_navigator.dart';
import '../utils/page_depth_observer.dart';
import '../widgets/mini_player.dart';
import 'discover_screen.dart';
import 'home_screen.dart';
import 'library_screen.dart';

/// 탭 네비게이션 셸.
///
/// [NavigationBar] (Material 3)로 홈 / 추천 / 보관함 3개 탭을 제공.
/// [IndexedStack]으로 탭 상태 보존. 홈 탭에서 뒤로가기 시 [AppNavigator]로 백그라운드 이동.
/// 탭 루트에서는 [MiniPlayer]를 탭 바 바로 위에 플로팅 카드로 표시하고,
/// 다른 화면이 푸시되면 [PageDepthObserver] 기준으로 [App] 하단 표시로 위임.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context)!;
    // 루트 뒤로가기는 시스템에 넘기지 않음: 다른 탭이면 홈 탭으로, 홈 탭이면 앱을 백그라운드로.
    // 시스템 pop은 액티비티를 파괴해 일시정지 상태에서 재생 큐까지 사라지게 함.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_currentIndex != 0) {
          setState(() => _currentIndex = 0);
        } else {
          AppNavigator.moveToBackground();
        }
      },
      child: Scaffold(
        body: IndexedStack(
          index: _currentIndex,
          children: const [
            HomeScreen(),
            DiscoverScreen(),
            LibraryScreen(),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ValueListenableBuilder<int>(
              valueListenable: appPageDepthObserver.depth,
              builder: (context, depth, _) => depth <= 1
                  ? const MiniPlayer(floating: true)
                  : const SizedBox.shrink(),
            ),
            NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: (index) {
                if (index != _currentIndex) {
                  HapticFeedback.selectionClick();
                }
                setState(() => _currentIndex = index);
              },
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.home_outlined),
                  selectedIcon: const Icon(Icons.home_rounded),
                  label: l.tabHome,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.auto_awesome_outlined),
                  selectedIcon: const Icon(Icons.auto_awesome),
                  label: l.tabDiscover,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.library_music_outlined),
                  selectedIcon: const Icon(Icons.library_music),
                  label: l.tabLibrary,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
