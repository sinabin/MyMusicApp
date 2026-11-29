import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'l10n/app_localizations.dart';
import 'providers/settings_provider.dart';
import 'screens/main_shell.dart';
import 'theme/app_color_scheme.dart';
import 'theme/app_theme.dart';
import 'utils/page_depth_observer.dart';
import 'widgets/mini_player.dart';

/// 앱 전역 [NavigatorState] 접근용 키.
///
/// [MiniPlayer]처럼 [MaterialApp.builder] 내부(Navigator 바깥)에서
/// 라우트를 푸시할 때 사용.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// 앱의 루트 위젯.
///
/// [AppTheme.darkTheme]을 적용하고 [MainShell]을 초기 화면으로 표시.
/// 푸시된 화면에서는 [MaterialApp.builder]를 통해 [MiniPlayer]를 하단에 표시하고,
/// 탭 루트에서는 [MainShell]이 탭 바 위에 표시. 기준은 [PageDepthObserver].
/// [SafeArea]로 시스템 네비게이션 바 위에 배치.
class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return Selector<SettingsProvider, ThemeMode>(
      selector: (_, p) => p.settings.themeMode,
      builder: (context, themeMode, _) {
        return MaterialApp(
          title: 'Tunestash',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          locale: const Locale('ko'),
          navigatorKey: appNavigatorKey,
          navigatorObservers: [appPageDepthObserver],
          home: const MainShell(),
          builder: (context, child) {
            final cs = AppColorScheme.of(context);
            final isDark = Theme.of(context).brightness == Brightness.dark;
            SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness:
                  isDark ? Brightness.light : Brightness.dark,
              systemNavigationBarColor: cs.scaffoldBackground,
              systemNavigationBarIconBrightness:
                  isDark ? Brightness.light : Brightness.dark,
            ));
            return ColoredBox(
              color: cs.scaffoldBackground,
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    Expanded(child: child!),
                    // 탭 루트에서는 MainShell이 탭 바 위에 직접 표시하므로 푸시된 화면에서만 노출.
                    ValueListenableBuilder<int>(
                      valueListenable: appPageDepthObserver.depth,
                      builder: (context, depth, _) => depth > 1
                          ? const MiniPlayer()
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
