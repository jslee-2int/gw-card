import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'auth/session.dart';
import 'demo/demo.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'ui/theme.dart';
import 'ui/theme_settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ko_KR');
  await themeSettings.load();
  final session = Session(api: demoMode ? DemoApi() : null);
  runApp(CardApp(session: session));
  session.restore();
}

class CardApp extends StatelessWidget {
  const CardApp({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeSettings,
      builder: (context, mode, _) => MaterialApp(
        title: '법인카드',
        debugShowCheckedModeBanner: false,
        // 그룹웨어 웹과 같은 색상. 화면 모드는 메뉴에서 시스템/라이트/다크 선택
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: mode,
        locale: const Locale('ko', 'KR'),
        supportedLocales: const [Locale('ko', 'KR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: SessionGate(session: session),
      ),
    );
  }
}

/// 로그인 상태에 따라 로그인 화면 / 홈 화면을 보여준다.
class SessionGate extends StatelessWidget {
  const SessionGate({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => switch (session.status) {
        SessionStatus.loading => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
        SessionStatus.loggedOut => LoginScreen(session: session),
        SessionStatus.loggedIn => HomeScreen(
          session: session,
          capture: demoMode ? DemoCapture() : null,
        ),
      },
    );
  }
}
