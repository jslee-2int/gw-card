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
  final session = Session(api: demoMode ? DemoApi() : null);
  // 첫 화면을 먼저 띄운다. 기기 보안 저장소(화면 모드·로그인 정보)를 runApp 전에 기다리면
  // 저장소가 응답하지 않는 기기에서 안드로이드 시작 화면(흰 화면+아이콘)에 멈춘다.
  runApp(CardApp(session: session));
  themeSettings.load();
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
