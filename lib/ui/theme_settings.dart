import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

/// 화면 모드(시스템/라이트/다크) 설정. 기기에 저장해 다음 실행에도 유지.
class ThemeSettings extends ValueNotifier<ThemeMode> {
  ThemeSettings({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage(),
      super(ThemeMode.system);

  static const _key = 'theme_mode';
  final FlutterSecureStorage _storage;

  Future<void> load() async {
    try {
      // 앱 시작 전에 읽으므로, 저장소가 응답하지 않으면 기다리지 않는다
      final saved = await _storage
          .read(key: _key)
          .timeout(const Duration(seconds: 3));
      value = ThemeMode.values.firstWhere(
        (m) => m.name == saved,
        orElse: () => ThemeMode.system,
      );
    } catch (_) {
      value = ThemeMode.system; // 저장소를 못 읽어도 앱은 시스템 설정으로 동작
    }
  }

  Future<void> set(ThemeMode mode) async {
    value = mode;
    try {
      await _storage
          .write(key: _key, value: mode.name)
          .timeout(const Duration(seconds: 3));
    } catch (_) {}
  }
}

/// 앱 전체에서 쓰는 화면 모드 설정.
final themeSettings = ThemeSettings();

/// 메뉴에 넣는 화면 모드 선택 버튼.
class ThemeModeSelector extends StatelessWidget {
  const ThemeModeSelector({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeSettings,
      builder: (context, mode, _) => SegmentedButton<ThemeMode>(
        segments: const [
          ButtonSegment(
            value: ThemeMode.system,
            icon: Icon(Icons.brightness_auto_rounded),
            label: Text('시스템'),
          ),
          ButtonSegment(
            value: ThemeMode.light,
            icon: Icon(Icons.light_mode_rounded),
            label: Text('라이트'),
          ),
          ButtonSegment(
            value: ThemeMode.dark,
            icon: Icon(Icons.dark_mode_rounded),
            label: Text('다크'),
          ),
        ],
        selected: {mode},
        showSelectedIcon: false,
        onSelectionChanged: (s) => themeSettings.set(s.first),
      ),
    );
  }
}
