import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 앱 정보에 표시하는 만든이.
const appCredit = '만든이 jslee';

/// 그룹웨어 웹(Flexy 테마)과 Bright Quantum 로고 색상.
abstract final class Brand {
  static const navy = Color(0xFF2F318B); // 로고
  static const primary = Color(0xFF1E4DB7); // --bs-primary
  static const sky = Color(0xFF1A97F5); // --bs-secondary
  static const orange = Color(0xFFF39A12); // 로고 점
  static const green = Color(0xFF39CB7F); // --bs-success
  static const red = Color(0xFFFC4B6C); // --bs-danger
  static const yellow = Color(0xFFFDC90F); // --bs-warning
  static const ink = Color(0xFF11142D); // --bs-dark
  static const slate = Color(0xFF67757C); // --bs-body-color
  static const light = Color(0xFFF6F8FB); // --bs-light (본문 배경)
  static const line = Color(0xFFECF0F2); // --bs-border-color
}

/// 화면 곳곳에서 쓰는 색 (라이트/다크 각각).
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.card,
    required this.cardAlt,
    required this.muted,
    required this.faint,
    required this.accent,
    required this.onAccent,
    required this.line,
    required this.series,
  });

  /// 묶음 카드 배경
  final Color card;

  /// 카드 안 입력칸·선택된 날짜 배경
  final Color cardAlt;

  /// 보조 글자
  final Color muted;

  /// 큰 제목의 흐린 부분 ("12월에는")
  final Color faint;

  /// 촬영 버튼 같은 강조색 (로고 주황)
  final Color accent;
  final Color onAccent;
  final Color line;

  /// 법인카드별 점 색
  final List<Color> series;

  static const lightColors = AppColors(
    card: Colors.white,
    cardAlt: Color(0xFFEFF3F9),
    muted: Brand.slate,
    faint: Color(0xFFA3ACB9),
    accent: Brand.orange,
    onAccent: Colors.white,
    line: Brand.line,
    series: [
      Brand.sky,
      Brand.orange,
      Brand.green,
      Brand.red,
      Color(0xFF8E7CF0),
      Brand.navy,
    ],
  );

  static const darkColors = AppColors(
    card: Color(0xFF1A1D36),
    cardAlt: Color(0xFF262A4A),
    muted: Color(0xFF9097B0),
    faint: Color(0xFF5E6483),
    accent: Brand.orange,
    onAccent: Brand.ink,
    line: Color(0xFF2A2E50),
    series: [
      Color(0xFF5DB4F8),
      Color(0xFFF7B04A),
      Color(0xFF5ED89A),
      Color(0xFFFD7A93),
      Color(0xFFA899F5),
      Color(0xFF8C8FE0),
    ],
  );

  Color seriesAt(int i) => series[i % series.length];

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}

extension AppColorsX on BuildContext {
  AppColors get colors {
    final theme = Theme.of(this);
    return theme.extension<AppColors>() ??
        (theme.brightness == Brightness.dark
            ? AppColors.darkColors
            : AppColors.lightColors);
  }
}

/// 상태 표시줄·하단 내비게이션 바 아이콘 색을 화면 모드에 맞춘다 (내비게이션 바 배경은 투명).
SystemUiOverlayStyle overlayStyleFor(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
      .copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
      );
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final c = dark ? AppColors.darkColors : AppColors.lightColors;
  final background = dark ? const Color(0xFF0E1024) : Brand.light;
  final onSurface = dark ? const Color(0xFFF1F3FA) : Brand.ink;
  final primary = dark ? const Color(0xFF6F98F2) : Brand.primary;

  final scheme =
      ColorScheme.fromSeed(
        seedColor: Brand.primary,
        brightness: brightness,
      ).copyWith(
        primary: primary,
        onPrimary: dark ? Brand.ink : Colors.white, // 다크의 밝은 파랑 버튼 위 글자 대비
        secondary: Brand.sky,
        tertiary: Brand.orange,
        error: Brand.red,
        surface: background,
        onSurface: onSurface,
        onSurfaceVariant: c.muted,
        surfaceContainerHighest: c.cardAlt,
        outline: c.line,
        outlineVariant: c.line,
      );

  final base = ThemeData(colorScheme: scheme, brightness: brightness);
  final text = base.textTheme.apply(
    bodyColor: onSurface,
    displayColor: onSurface,
  );
  final radius = BorderRadius.circular(14);

  return base.copyWith(
    scaffoldBackgroundColor: background,
    extensions: [c],
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.8,
        height: 1.25,
      ),
      headlineSmall: text.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
        height: 1.3,
      ),
      titleLarge: text.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
      titleMedium: text.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle: overlayStyleFor(brightness),
      titleTextStyle: text.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        side: BorderSide(color: c.line),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: const StadiumBorder()),
    ),
    // 채운 둥근 칸 + 칸 안쪽 라벨 (Outline 테두리는 라벨이 칸 밖으로 떠올라 Underline 계열 사용)
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.cardAlt,
      contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      border: UnderlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      enabledBorder: UnderlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      focusedBorder: UnderlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      errorBorder: UnderlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      focusedErrorBorder: UnderlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      labelStyle: TextStyle(color: c.muted),
      floatingLabelStyle: TextStyle(color: primary),
      helperStyle: TextStyle(color: c.muted),
      counterStyle: TextStyle(color: c.faint, fontSize: 11),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: const StadiumBorder(),
      side: BorderSide.none,
      backgroundColor: c.card,
      selectedColor: onSurface,
      labelStyle: TextStyle(
        color: onSurface,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
      secondaryLabelStyle: TextStyle(
        color: background,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 6),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: c.cardAlt,
        selectedBackgroundColor: onSurface,
        selectedForegroundColor: background,
        foregroundColor: onSurface,
        side: BorderSide.none,
        visualDensity: VisualDensity.compact,
      ),
    ),
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.card,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: primary,
      linearTrackColor: c.cardAlt,
    ),
    expansionTileTheme: const ExpansionTileThemeData(
      shape: Border(),
      collapsedShape: Border(),
    ),
  );
}

/// 둥근 묶음 카드 (레퍼런스의 리스트 그룹).
class GroupCard extends StatelessWidget {
  const GroupCard({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    // Material 이어야 안쪽 ListTile·InkWell 물결 효과가 보인다
    return Material(
      color: context.colors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

/// 제목 문장 사이에 넣는 색 점 묶음 ("●●● 4건").
class DotRow extends StatelessWidget {
  const DotRow({
    super.key,
    required this.colors,
    this.size = 10,
    this.hollow = false,
  });

  final List<Color> colors;
  final double size;
  final bool hollow;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final c in colors)
          Container(
            width: size,
            height: size,
            margin: EdgeInsets.only(right: size * 0.3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: hollow ? null : c,
              border: hollow ? Border.all(color: c, width: 1.8) : null,
            ),
          ),
      ],
    );
  }
}

/// 회사 로고 (Bright Quantum). 다크 모드에서는 남색 글자를 흰색으로 바꾼 이미지.
class CompanyLogo extends StatelessWidget {
  const CompanyLogo({super.key, this.height = 24});

  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Image.asset(
      dark ? 'assets/brand/logo_dark.png' : 'assets/brand/logo_light.png',
      height: height,
      semanticLabel: 'Bright Quantum',
      filterQuality: FilterQuality.medium,
    );
  }
}
