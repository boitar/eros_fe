import 'package:flutter/cupertino.dart';

/// 年度报告 4 套精选视觉主题。
enum AnnualReportThemePreset {
  /// 绯夜魅影（默认）。
  crimson,

  /// 暗房靛蓝。
  darkroom,

  /// 极夜金（纯黑 OLED）。
  oled,

  /// 晨光纸刊（浅色画报风）。
  paper,
}

/// 年度报告 3 档防社死隐私保护级别。
enum AnnualReportPrivacyLevel {
  /// 完整露骨：展示全部真实封面、画廊标题、画师与 XP 标签及露骨锐评。
  normal,

  /// 轻度打码：封面高斯模糊 + 敏感标题/画师模糊遮罩，保留数据与氛围。
  soft,

  /// 社死防护：隐藏全部封面、本子标题、画师名与敏感 XP 标签，全面替换为体面中性文案。
  strict,
}

/// 年度报告 3 套 3D 物理翻页动效风格。
enum AnnualReportMotionStyle {
  /// 立体叠卡（默认）。
  deck,

  /// 3D 翻书。
  flip,

  /// 幕帘视差。
  curtain,
}

extension AnnualReportThemePresetX on AnnualReportThemePreset {
  String get label => switch (this) {
        AnnualReportThemePreset.crimson => '绯夜魅影',
        AnnualReportThemePreset.darkroom => '暗房靛蓝',
        AnnualReportThemePreset.oled => '极夜金',
        AnnualReportThemePreset.paper => '晨光纸刊',
      };

  String get shortLabel => switch (this) {
        AnnualReportThemePreset.crimson => '绯夜',
        AnnualReportThemePreset.darkroom => '靛蓝',
        AnnualReportThemePreset.oled => '极夜金',
        AnnualReportThemePreset.paper => '纸刊',
      };

  AnnualReportPalette get palette => AnnualReportPalette.of(this);
}

extension AnnualReportPrivacyLevelX on AnnualReportPrivacyLevel {
  String get label => switch (this) {
        AnnualReportPrivacyLevel.normal => '完整露骨',
        AnnualReportPrivacyLevel.soft => '轻度打码',
        AnnualReportPrivacyLevel.strict => '社死防护',
      };

  String get shortLabel => switch (this) {
        AnnualReportPrivacyLevel.normal => '露骨',
        AnnualReportPrivacyLevel.soft => '打码',
        AnnualReportPrivacyLevel.strict => '防社死',
      };

  AnnualReportPrivacyLevel get next => switch (this) {
        AnnualReportPrivacyLevel.normal => AnnualReportPrivacyLevel.soft,
        AnnualReportPrivacyLevel.soft => AnnualReportPrivacyLevel.strict,
        AnnualReportPrivacyLevel.strict => AnnualReportPrivacyLevel.normal,
      };
}

extension AnnualReportMotionStyleX on AnnualReportMotionStyle {
  String get label => switch (this) {
        AnnualReportMotionStyle.deck => '立体叠卡',
        AnnualReportMotionStyle.flip => '3D 翻书',
        AnnualReportMotionStyle.curtain => '幕帘视差',
      };
}

/// 年度报告完整色板 Token（对齐 v8 视觉终稿）。
@immutable
class AnnualReportPalette {
  const AnnualReportPalette({
    required this.preset,
    required this.isLight,
    required this.stageOuter,
    required this.bg,
    required this.bgCard,
    required this.bgElev,
    required this.bgRaised,
    required this.glass,
    required this.glassBorder,
    required this.edgeLight,
    required this.hairline,
    required this.text1,
    required this.text2,
    required this.text3,
    required this.accent,
    required this.accentSoft,
    required this.amber,
    required this.amberSoft,
    required this.violet,
    required this.teal,
    required this.orbA,
    required this.orbB,
    required this.orbC,
    required this.posterBg,
    required this.posterBorder,
    required this.stampColor,
    required this.btnInk,
    required this.hingeTint,
    required this.particleColor,
  });

  final AnnualReportThemePreset preset;
  final bool isLight;
  final Color stageOuter;
  final Color bg;
  final Color bgCard;
  final Color bgElev;
  final Color bgRaised;
  final Color glass;
  final Color glassBorder;
  final Color edgeLight;
  final Color hairline;
  final Color text1;
  final Color text2;
  final Color text3;
  final Color accent;
  final Color accentSoft;
  final Color amber;
  final Color amberSoft;
  final Color violet;
  final Color teal;
  final Color orbA;
  final Color orbB;
  final Color orbC;
  final Color posterBg;
  final Color posterBorder;
  final Color stampColor;
  final Color btnInk;
  final Color hingeTint;
  final Color particleColor;

  Brightness get brightness => isLight ? Brightness.light : Brightness.dark;

  static const AnnualReportPalette crimson = AnnualReportPalette(
    preset: AnnualReportThemePreset.crimson,
    isLight: false,
    stageOuter: Color(0xFF070509),
    bg: Color(0xFF0B080E),
    bgCard: Color(0xFF120D17),
    bgElev: Color(0xFF17111E),
    bgRaised: Color(0xFF22192C),
    glass: Color(0xD115101A),
    glassBorder: Color(0x38FF6E94),
    edgeLight: Color(0x2EFFA0BC),
    hairline: Color(0x16FFFFFF),
    text1: Color(0xFFF5EFF4),
    text2: Color(0xFFB8A8B6),
    text3: Color(0xFF7F6F7F),
    accent: Color(0xFFFF4D79),
    accentSoft: Color(0x2BFF4D79),
    amber: Color(0xFFFF9F43),
    amberSoft: Color(0x2EFF9F43),
    violet: Color(0xFF9D7BFF),
    teal: Color(0xFF58C9B9),
    orbA: Color(0x5CFF386C),
    orbB: Color(0x38FF9442),
    orbC: Color(0x38925CFF),
    posterBg: Color(0xFF140F1A),
    posterBorder: Color(0x4DFF4D79),
    stampColor: Color(0xFFFF4D79),
    btnInk: Color(0xFFFFFFFF),
    hingeTint: Color(0x29FF4D79),
    particleColor: Color(0xFFFF5F8C),
  );

  static const AnnualReportPalette darkroom = AnnualReportPalette(
    preset: AnnualReportThemePreset.darkroom,
    isLight: false,
    stageOuter: Color(0xFF08090C),
    bg: Color(0xFF0E0F12),
    bgCard: Color(0xFF13151A),
    bgElev: Color(0xFF191B21),
    bgRaised: Color(0xFF22242C),
    glass: Color(0xCC17181C),
    glassBorder: Color(0x1FFFFFFF),
    edgeLight: Color(0x24FFFFFF),
    hairline: Color(0x16FFFFFF),
    text1: Color(0xFFECEDF0),
    text2: Color(0xFFA3A7AF),
    text3: Color(0xFF6C7079),
    accent: Color(0xFF8C9AFF),
    accentSoft: Color(0x298C9AFF),
    amber: Color(0xFFE8A54A),
    amberSoft: Color(0x2EE8A54A),
    violet: Color(0xFFB08CFF),
    teal: Color(0xFF58C9B9),
    orbA: Color(0x576E7EFF),
    orbB: Color(0x33E8A54A),
    orbC: Color(0x29E36891),
    posterBg: Color(0xFF14161C),
    posterBorder: Color(0x3D8C9AFF),
    stampColor: Color(0xFFE8A54A),
    btnInk: Color(0xFF0D0F14),
    hingeTint: Color(0x298C9AFF),
    particleColor: Color(0xFFA0AEFF),
  );

  static const AnnualReportPalette oled = AnnualReportPalette(
    preset: AnnualReportThemePreset.oled,
    isLight: false,
    stageOuter: Color(0xFF000000),
    bg: Color(0xFF000000),
    bgCard: Color(0xFF08080A),
    bgElev: Color(0xFF111216),
    bgRaised: Color(0xFF1A1B20),
    glass: Color(0xDB0E0F12),
    glassBorder: Color(0x38E8B86D),
    edgeLight: Color(0x38E8B86D),
    hairline: Color(0x16FFFFFF),
    text1: Color(0xFFF5F2EB),
    text2: Color(0xFFA6A095),
    text3: Color(0xFF6E6960),
    accent: Color(0xFFE8B86D),
    accentSoft: Color(0x29E8B86D),
    amber: Color(0xFFFF7B72),
    amberSoft: Color(0x29FF7B72),
    violet: Color(0xFFC59B6D),
    teal: Color(0xFF7DBBA8),
    orbA: Color(0x3DE8B86D),
    orbB: Color(0x29D95A70),
    orbC: Color(0x1F7882AA),
    posterBg: Color(0xFF0A0A0D),
    posterBorder: Color(0x4DE8B86D),
    stampColor: Color(0xFFE8B86D),
    btnInk: Color(0xFF0D0F14),
    hingeTint: Color(0x29E8B86D),
    particleColor: Color(0xFFE8B86D),
  );

  static const AnnualReportPalette paper = AnnualReportPalette(
    preset: AnnualReportThemePreset.paper,
    isLight: true,
    stageOuter: Color(0xFFE1E4EB),
    bg: Color(0xFFF4F2F4),
    bgCard: Color(0xFFFAF9FB),
    bgElev: Color(0xFFFFFFFF),
    bgRaised: Color(0xFFFFFFFF),
    glass: Color(0xE0FFFFFF),
    glassBorder: Color(0x1A14161C),
    edgeLight: Color(0xF2FFFFFF),
    hairline: Color(0x1614161C),
    text1: Color(0xFF161419),
    text2: Color(0xFF55505C),
    text3: Color(0xFF837C8C),
    accent: Color(0xFFD93860),
    accentSoft: Color(0x1CD93860),
    amber: Color(0xFFC97316),
    amberSoft: Color(0x21C97316),
    violet: Color(0xFF5852D6),
    teal: Color(0xFF1D8A7A),
    orbA: Color(0x24D93860),
    orbB: Color(0x21F09630),
    orbC: Color(0x175852D6),
    posterBg: Color(0xFFFFFFFF),
    posterBorder: Color(0x38D93860),
    stampColor: Color(0xFFD93860),
    btnInk: Color(0xFFFFFFFF),
    hingeTint: Color(0x1FD93860),
    particleColor: Color(0xFFD93860),
  );

  static AnnualReportPalette of(AnnualReportThemePreset preset) {
    return switch (preset) {
      AnnualReportThemePreset.crimson => crimson,
      AnnualReportThemePreset.darkroom => darkroom,
      AnnualReportThemePreset.oled => oled,
      AnnualReportThemePreset.paper => paper,
    };
  }

  /// 为画廊分类提供稳定的视觉主题色。
  Color categoryColor(String category) {
    return switch (category.toLowerCase()) {
      'doujinshi' => accent,
      'manga' => amber,
      'artist cg' => violet,
      'game cg' => teal,
      'image set' => const Color(0xFF4F8CFF),
      'cosplay' => const Color(0xFFE066FF),
      'non-h' => const Color(0xFF38BDF8),
      'western' => const Color(0xFF84CC16),
      'asian porn' => const Color(0xFFF472B6),
      _ => text3,
    };
  }
}
