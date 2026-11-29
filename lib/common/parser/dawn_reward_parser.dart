import 'package:eros_fe/common/parser/user_profile_parser.dart';
import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' show parse;
import 'package:intl/intl.dart';

/// Parsed daily login reward (`Dawn of a New Day`) from `e-hentai.org/news.php`.
@immutable
class DawnReward {
  const DawnReward({
    this.exp,
    this.credits,
    this.gp,
    this.hath,
  });

  factory DawnReward.fromJson(Map<String, dynamic> json) => DawnReward(
    exp: _asInt(json['exp']),
    credits: _asInt(json['credits']),
    gp: _asInt(json['gp']),
    hath: _asInt(json['hath']),
  );

  final int? exp;
  final int? credits;
  final int? gp;
  final int? hath;

  bool get hasAnyReward =>
      (exp ?? 0) > 0 ||
      (credits ?? 0) > 0 ||
      (gp ?? 0) > 0 ||
      (hath ?? 0) > 0;

  /// Returns non-zero reward tokens in canonical display order, e.g.
  /// `['+20 EXP', '+500 Credits', '+250 GP', '+1 Hath']`.
  List<String> formatItems() {
    final fmt = NumberFormat('#,###');
    final items = <String>[];
    if ((exp ?? 0) > 0) {
      items.add('+${fmt.format(exp!)} EXP');
    }
    if ((credits ?? 0) > 0) {
      items.add('+${fmt.format(credits!)} Credits');
    }
    if ((gp ?? 0) > 0) {
      items.add('+${fmt.format(gp!)} GP');
    }
    if ((hath ?? 0) > 0) {
      items.add('+${fmt.format(hath!)} Hath');
    }
    return items;
  }

  /// Single-line summary joined by ` · `, or empty string when no numeric
  /// amounts were present in the `#eventpane` notice.
  String get summary => formatItems().join(' · ');

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (exp != null) 'exp': exp,
    if (credits != null) 'credits': credits,
    if (gp != null) 'gp': gp,
    if (hath != null) 'hath': hath,
  };

  static int? _asInt(Object? raw) {
    if (raw == null) {
      return null;
    }
    if (raw is int) {
      return raw;
    }
    return int.tryParse('$raw');
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DawnReward &&
          exp == other.exp &&
          credits == other.credits &&
          gp == other.gp &&
          hath == other.hath;

  @override
  int get hashCode => Object.hash(exp, credits, gp, hath);
}

final RegExp _kExpPattern = RegExp(
  r'\+?(\d[\d,]*)\s*EXP\b',
  caseSensitive: false,
);
final RegExp _kCreditsPattern = RegExp(
  r'\+?(\d[\d,]*)\s*Credits?\b',
  caseSensitive: false,
);
final RegExp _kGpPattern = RegExp(
  r'\+?(\d[\d,]*)\s*GP\b',
  caseSensitive: false,
);
final RegExp _kHathPattern = RegExp(
  r'\+?(\d[\d,]*)\s*Hath\b',
  caseSensitive: false,
);

/// Verifies that [html] looks like a real E-Hentai `news.php` document rather
/// than a Cloudflare challenge, login redirect, or arbitrary error page.
bool isValidEhNewsHtml(String html) {
  if (html.trim().isEmpty || isCloudflareChallenge(html)) {
    return false;
  }
  final lower = html.toLowerCase();
  if (lower.contains('this page requires you to log on') ||
      lower.contains('you are not logged in') ||
      lower.contains('act=login')) {
    return false;
  }
  final document = parse(html);
  return document.querySelector('#newsouter') != null ||
      document.querySelector('#eventpane') != null;
}

/// Parses `e-hentai.org/news.php` HTML for a `Dawn of a New Day` reward banner.
///
/// Strictly requires `#eventpane` to contain `dawn of a new day`
/// (case-insensitive) so HentaiVerse Random Encounter panes
/// (`You have encountered a monster!`) are never mistaken for daily rewards.
///
/// Returns `null` when `#eventpane` is absent or is not a Dawn reward.
DawnReward? parseDawnRewardHtml(String html) {
  final document = parse(html);
  final pane = document.querySelector('#eventpane');
  if (pane == null) {
    return null;
  }

  final text = pane.text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (!text.toLowerCase().contains('dawn of a new day')) {
    return null;
  }

  return DawnReward(
    exp: _extractPositiveInt(_kExpPattern, text),
    credits: _extractPositiveInt(_kCreditsPattern, text),
    gp: _extractPositiveInt(_kGpPattern, text),
    hath: _extractPositiveInt(_kHathPattern, text),
  );
}

int? _extractPositiveInt(RegExp pattern, String text) {
  final match = pattern.firstMatch(text);
  if (match == null) {
    return null;
  }
  final parsed = int.tryParse((match.group(1) ?? '').replaceAll(',', ''));
  if (parsed == null || parsed <= 0) {
    return null;
  }
  return parsed;
}
