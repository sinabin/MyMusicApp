import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// 루트 [Navigator]에 쌓인 [PageRoute] 개수를 추적하는 옵저버.
///
/// 바텀시트·다이얼로그 같은 [PopupRoute]는 집계에서 제외.
/// [MiniPlayer]를 탭 루트에서는 [MainShell]의 탭 바 위에, 푸시된 화면에서는
/// [App] 하단에 배치하기 위한 기준값으로 사용.
class PageDepthObserver extends NavigatorObserver {
  /// 현재 쌓인 페이지 수. 탭 루트([MainShell])만 있을 때 1.
  final ValueNotifier<int> depth = ValueNotifier<int>(0);

  int _count = 0;

  /// 탭 루트 화면만 표시 중인지 여부.
  bool get isAtRoot => depth.value <= 1;

  void _publish() {
    final phase = SchedulerBinding.instance.schedulerPhase;
    // 빌드·레이아웃 도중 리스너를 깨우면 setState 예외가 발생하므로 프레임 이후로 지연.
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        depth.value = _count;
      });
    } else {
      depth.value = _count;
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) {
      _count++;
      _publish();
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) {
      _count = (_count - 1).clamp(0, 1 << 20);
      _publish();
    }
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) {
      _count = (_count - 1).clamp(0, 1 << 20);
      _publish();
    }
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final delta = (newRoute is PageRoute ? 1 : 0) - (oldRoute is PageRoute ? 1 : 0);
    if (delta == 0) return;
    _count = (_count + delta).clamp(0, 1 << 20);
    _publish();
  }
}

/// 앱 전역 페이지 깊이 옵저버 인스턴스.
final PageDepthObserver appPageDepthObserver = PageDepthObserver();
