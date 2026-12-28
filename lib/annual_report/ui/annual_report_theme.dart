import 'package:flutter/cupertino.dart';

/// 年度报告 4 套「方向 A · 暗房杂志特刊」精选纸色皮肤。
enum AnnualReportThemePreset {
  /// 暗房赤箔（默认）：深炭黑底 + 绯红朱印 + 暖赤金箔。
  crimson,

  /// 深夜蓝调：午夜靛黑底 + 冰青 + 琥珀金。
  midnight,

  /// 和纸特刊：暖米特种纸 + 浓墨 + 朱红印章。
  washi,

  /// 画廊白册：纯净画廊白 + 纯黑墨字 + 绯红点睛。
  gallery,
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
        AnnualReportThemePreset.crimson => '暗房赤箔',
        AnnualReportThemePreset.midnight => '深夜蓝调',
        AnnualReportThemePreset.washi => '和纸特刊',
        AnnualReportThemePreset.gallery => '画廊白册',
      };

  String get shortLabel => switch (this) {
        AnnualReportThemePreset.crimson => '赤箔',
        AnnualReportThemePreset.midnight => '蓝调',
        AnnualReportThemePreset.washi => '和纸',
        AnnualReportThemePreset.gallery => '白册',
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
        AnnualReportPrivacyLevel.soft => '微糊',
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

/// 方向 A · 暗房杂志特刊完整色板 Token（对齐 `annual_report_ab_v10.html` Style A）。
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
    required this.primary,
    required this.onPrimary,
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
    required this.chartLocal,
    required this.chartLocalDim,
    required this.chartCloud,
    required this.chartCloudDim,
    required this.scrimStart,
    required this.scrimMid,
    required this.scrimEnd,
    required this.watermarkColor,
    required this.grainOpacity,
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
  final Color primary;
  final Color onPrimary;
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
  final Color chartLocal;
  final Color chartLocalDim;
  final Color chartCloud;
  final Color chartCloudDim;
  final Color scrimStart;
  final Color scrimMid;
  final Color scrimEnd;
  final Color watermarkColor;
  final double grainOpacity;

  Brightness get brightness => isLight ? Brightness.light : Brightness.dark;

  /// 1. 暗房赤箔（默认）：深炭黑 `#0C0A0C` / 表面 `#161317` / 副面 `#1F1A20` / 主墨 `#FAF6F2` / 绯红 `#E53D58` / 暖赤金 `#E5B769`
  static const AnnualReportPalette crimson = AnnualReportPalette(
    preset: AnnualReportThemePreset.crimson,
    isLight: false,
    stageOuter: Color(0xFF080608),
    bg: Color(0xFF0C0A0C),
    bgCard: Color(0xFF161317),
    bgElev: Color(0xFF161317),
    bgRaised: Color(0xFF1F1A20),
    glass: Color(0xB8100D11),
    glassBorder: Color(0x38FAF0E8),
    edgeLight: Color(0x14FFF5EE),
    hairline: Color(0x1CFAF0E8),
    text1: Color(0xFFFAF6F2),
    text2: Color(0xFFD8CFC8),
    text3: Color(0xFFA29793),
    primary: Color(0xFFFAF6F2),
    onPrimary: Color(0xFF0C0A0C),
    accent: Color(0xFFE53D58),
    accentSoft: Color(0x26E53D58),
    amber: Color(0xFFE5B769),
    amberSoft: Color(0x24E5B769),
    violet: Color(0xFFB5827A),
    teal: Color(0xFF38C9E8),
    orbA: Color(0x38E53D58),
    orbB: Color(0x1FE5B769),
    orbC: Color(0x14E53D58),
    posterBg: Color(0xFF141015),
    posterBorder: Color(0x73E5B769),
    stampColor: Color(0xFFE53D58),
    btnInk: Color(0xFFFFFFFF),
    hingeTint: Color(0x2EE5B769),
    particleColor: Color(0xFFE5B769),
    chartLocal: Color(0xFFFAF6F2),
    chartLocalDim: Color(0x57FAF6F2),
    chartCloud: Color(0xFFE5B769),
    chartCloudDim: Color(0x8FE5B769),
    scrimStart: Color(0x140C0A0C),
    scrimMid: Color(0xA30C0A0C),
    scrimEnd: Color(0xF50C0A0C),
    watermarkColor: Color(0x0CFAF6F2),
    grainOpacity: 0.055,
  );

  /// 2. 深夜蓝调：午夜靛黑 `#080C13` / 表面 `#111824` / 副面 `#182233` / 冰青 `#38C9E8` / 琥珀金 `#F4B64C`
  static const AnnualReportPalette midnight = AnnualReportPalette(
    preset: AnnualReportThemePreset.midnight,
    isLight: false,
    stageOuter: Color(0xFF05080D),
    bg: Color(0xFF080C13),
    bgCard: Color(0xFF111824),
    bgElev: Color(0xFF111824),
    bgRaised: Color(0xFF182233),
    glass: Color(0xBA0C121D),
    glassBorder: Color(0x38D2E6FF),
    edgeLight: Color(0x14D2E6FF),
    hairline: Color(0x1CD2E6FF),
    text1: Color(0xFFF2F7FC),
    text2: Color(0xFFC8D5E4),
    text3: Color(0xFF8B9CB2),
    primary: Color(0xFFF2F7FC),
    onPrimary: Color(0xFF080C13),
    accent: Color(0xFF38C9E8),
    accentSoft: Color(0x2638C9E8),
    amber: Color(0xFFF4B64C),
    amberSoft: Color(0x24F4B64C),
    violet: Color(0xFF7FA6E8),
    teal: Color(0xFF4AD9B8),
    orbA: Color(0x3338C9E8),
    orbB: Color(0x1CF4B64C),
    orbC: Color(0x1438C9E8),
    posterBg: Color(0xFF0F1622),
    posterBorder: Color(0x6B38C9E8),
    stampColor: Color(0xFF38C9E8),
    btnInk: Color(0xFF05131A),
    hingeTint: Color(0x2E38C9E8),
    particleColor: Color(0xFF38C9E8),
    chartLocal: Color(0xFF38C9E8),
    chartLocalDim: Color(0x5C38C9E8),
    chartCloud: Color(0xFFF4B64C),
    chartCloudDim: Color(0x8AF4B64C),
    scrimStart: Color(0x14080C13),
    scrimMid: Color(0xA3080C13),
    scrimEnd: Color(0xF5080C13),
    watermarkColor: Color(0x0CF2F7FC),
    grainOpacity: 0.05,
  );

  /// 3. 和纸特刊：暖米特种纸 `#F6F0E4` / 表面 `#FBF7EE` / 副面 `#EEE6D6` / 浓墨 `#171412` / 朱红印章 `#C52A3F`
  static const AnnualReportPalette washi = AnnualReportPalette(
    preset: AnnualReportThemePreset.washi,
    isLight: true,
    stageOuter: Color(0xFFE7DEC9),
    bg: Color(0xFFF6F0E4),
    bgCard: Color(0xFFFBF7EE),
    bgElev: Color(0xFFFBF7EE),
    bgRaised: Color(0xFFEEE6D6),
    glass: Color(0xE8FBF7EE),
    glassBorder: Color(0x3D171412),
    edgeLight: Color(0xCCFFFFFF),
    hairline: Color(0x1F171412),
    text1: Color(0xFF171412),
    text2: Color(0xFF3B3530),
    text3: Color(0xFF695F57),
    primary: Color(0xFF171412),
    onPrimary: Color(0xFFFBF7EE),
    accent: Color(0xFFC52A3F),
    accentSoft: Color(0x1AC52A3F),
    amber: Color(0xFFB57A21),
    amberSoft: Color(0x1FB57A21),
    violet: Color(0xFF7B5B53),
    teal: Color(0xFF1F7A70),
    orbA: Color(0x1CC52A3F),
    orbB: Color(0x1AB57A21),
    orbC: Color(0x0FC52A3F),
    posterBg: Color(0xFFFBF7EE),
    posterBorder: Color(0x5CC52A3F),
    stampColor: Color(0xFFC52A3F),
    btnInk: Color(0xFFFFFFFF),
    hingeTint: Color(0x26C52A3F),
    particleColor: Color(0xFFB57A21),
    chartLocal: Color(0xFF171412),
    chartLocalDim: Color(0x47171412),
    chartCloud: Color(0xFFC52A3F),
    chartCloudDim: Color(0x80C52A3F),
    scrimStart: Color(0x14171412),
    scrimMid: Color(0x9E171412),
    scrimEnd: Color(0xEB171412),
    watermarkColor: Color(0x0E171412),
    grainOpacity: 0.065,
  );

  /// 4. 画廊白册：纯净白 `#FFFFFF` / 副面 `#F4F4F6` / 纯黑 `#0A0A0D` / 绯红 `#D8294D`
  static const AnnualReportPalette gallery = AnnualReportPalette(
    preset: AnnualReportThemePreset.gallery,
    isLight: true,
    stageOuter: Color(0xFFE6E6EC),
    bg: Color(0xFFFFFFFF),
    bgCard: Color(0xFFFFFFFF),
    bgElev: Color(0xFFFFFFFF),
    bgRaised: Color(0xFFF4F4F6),
    glass: Color(0xEEFFFFFF),
    glassBorder: Color(0xFFC8C8D2),
    edgeLight: Color(0xFFFFFFFF),
    hairline: Color(0xFFE6E6EC),
    text1: Color(0xFF0A0A0D),
    text2: Color(0xFF34343C),
    text3: Color(0xFF5D5D68),
    primary: Color(0xFF0A0A0D),
    onPrimary: Color(0xFFFFFFFF),
    accent: Color(0xFFD8294D),
    accentSoft: Color(0xFFFFF0F3),
    amber: Color(0xFFCC7A00),
    amberSoft: Color(0x1FCC7A00),
    violet: Color(0xFF645C78),
    teal: Color(0xFF198290),
    orbA: Color(0x12D8294D),
    orbB: Color(0x0FCC7A00),
    orbC: Color(0x0AD8294D),
    posterBg: Color(0xFFFFFFFF),
    posterBorder: Color(0xFFF7B8C6),
    stampColor: Color(0xFFD8294D),
    btnInk: Color(0xFFFFFFFF),
    hingeTint: Color(0x24D8294D),
    particleColor: Color(0xFFD8294D),
    chartLocal: Color(0xFF0A0A0D),
    chartLocalDim: Color(0x400A0A0D),
    chartCloud: Color(0xFFD8294D),
    chartCloudDim: Color(0x80D8294D),
    scrimStart: Color(0x140A0A0D),
    scrimMid: Color(0x9E0A0A0D),
    scrimEnd: Color(0xEB0A0A0D),
    watermarkColor: Color(0x0C0A0A0D),
    grainOpacity: 0.025,
  );

  // 向后兼容旧静态常量别名
  static const AnnualReportPalette darkroom = midnight;
  static const AnnualReportPalette paper = washi;

  static AnnualReportPalette of(AnnualReportThemePreset preset) {
    return switch (preset) {
      AnnualReportThemePreset.crimson => crimson,
      AnnualReportThemePreset.midnight => midnight,
      AnnualReportThemePreset.washi => washi,
      AnnualReportThemePreset.gallery => gallery,
    };
  }

  /// 为画廊分类提供与暗房特刊协调的稳定视觉主题色。
  Color categoryColor(String category) {
    return switch (category.toLowerCase()) {
      'doujinshi' => accent,
      'manga' => amber,
      'artist cg' => teal,
      'game cg' => const Color(0xFF3AA685),
      'image set' => const Color(0xFF5A8DEE),
      'cosplay' => const Color(0xFFD96596),
      'non-h' => const Color(0xFF38BDF8),
      'western' => const Color(0xFF84A942),
      'asian porn' => const Color(0xFFE06D7E),
      _ => text3,
    };
  }
}
