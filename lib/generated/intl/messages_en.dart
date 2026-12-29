// DO NOT EDIT. This is code generated via package:intl/generate_localized.dart
// This is a library that provides messages for a en locale. All the
// messages from the main program should be duplicated here with the same
// function name.

// Ignore issues from commonly used lints in this file.
// ignore_for_file:unnecessary_brace_in_string_interps, unnecessary_new
// ignore_for_file:prefer_single_quotes,comment_references, directives_ordering
// ignore_for_file:annotate_overrides,prefer_generic_function_type_aliases
// ignore_for_file:unused_import, file_names, avoid_escaping_inner_quotes
// ignore_for_file:unnecessary_string_interpolations, unnecessary_string_escapes

import 'package:intl/intl.dart';
import 'package:intl/message_lookup_by_library.dart';

final messages = new MessageLookup();

typedef String MessageIfAbsent(String messageStr, List<dynamic> args);

class MessageLookup extends MessageLookupByLibrary {
  String get localeName => 'en';

  static String m0(days) => "${days}d ago";

  static String m1(hours) => "${hours}h ago";

  static String m2(amount) => "${amount} kGP";

  static String m3(minutes) => "${minutes}m ago";

  static String m4(time) => "${time} · Refresh failed";

  static String m5(year) => "No reading records found for ${year}";

  static String m6(path) => "Saved to: ${path}";

  static String m7(year) => "${year} Annual Reading Zine · Archive";

  static String m8(count) => "${count} reading memories archived — tap to open";

  static String m9(year) => "Your ${year} Annual Reading Zine is Ready";

  static String m10(year) => "Preparing your ${year} annual archive…";

  static String m11(year) => "${year} Archive";

  static String m12(namespace) => "${namespace} · Tag";

  static String m13(count) => "All ${count}";

  static String m14(namespace) => "Try as ${namespace} tag";

  static String m15(count) => "${count} columns";

  static String m16(min, max) => "${min}–${max} columns";

  static String m17(count) => "${count} comments";

  static String m18(page) => "Continue · Page ${page}";

  static String m19(site) => "Current ${site}";

  static String m20(time) => "Claimed today at ${time}";

  static String m21(time, items) => "Claimed today at ${time}\n${items}";

  static String m22(time) => "Auto-claimed on first open after ${time}";

  static String m23(time) => "Auto-claims after ${time} · Tap to check now";

  static String m24(checked, total) => "Checking updates ${checked} / ${total}";

  static String m25(done, total) => "Downloading ${done} / ${total}";

  static String m26(reused) => "Paused · ${reused} reused";

  static String m27(reused) => "Updating · ${reused} reused";

  static String m28(count) => "${count} pages missing, node connection failed";

  static String m29(checked, found, failed) =>
      "Checked ${checked} · ${found} updates (${failed} failed)";

  static String m30(count) => "${count} failed";

  static String m31(count) => "${count} updates";

  static String m32(count) => "All up to date · ${count} checked";

  static String m33(favcat) => "Moved to \"${favcat}\"";

  static String m34(ok, fail) => "${ok} moved, ${fail} failed";

  static String m35(ok, fail) => "${ok} removed, ${fail} failed";

  static String m36(notes) =>
      "${notes} notes will also be deleted. This cannot be undone.";

  static String m37(count) => "Remove ${count} favorites?";

  static String m38(count) => "Removed ${count} favorites";

  static String m39(folder) => "Already in \"${folder}\"";

  static String m40(count) => "Used in ${count} rules";

  static String m41(count) => "${count}";

  static String m42(category) => "New rule for \"${category}\"";

  static String m43(count) => "${count} galleries";

  static String m44(count) => "${count} galleries matched in history";

  static String m45(count) => "${count} galleries match in history";

  static String m46(count) => "Matched ${count} times";

  static String m47(count, time) => "Matched ${count} times · Last ${time}";

  static String m48(count) => "${count} tags";

  static String m49(folder) => "Kept in \"${folder}\"";

  static String m50(folder) => "Move to \"${folder}\"";

  static String m51(from, to) => "Moved from \"${from}\" to \"${to}\"";

  static String m52(rules) => "Also matched \"${rules}\" (lower priority)";

  static String m53(rule) => "Rule \"${rule}\"";

  static String m54(rule, tag) => "Rule \"${rule}\" · ${tag}";

  static String m55(folder) => "Save to \"${folder}\"";

  static String m56(folder) => "Saved to \"${folder}\"";

  static String m57(count) => "On · ${count}";

  static String m58(fallback) => "Fallback action: ${fallback}";

  static String m59(count) => "${count} total";

  static String m60(favcat) => "Saved in ${favcat}";

  static String m61(count, scope) => "${count} results in ${scope}";

  static String m62(query, scope) => "No \"${query}\" in ${scope}";

  static String m63(favcat) => "Search in ${favcat}";

  static String m64(count) => "${count} selected";

  static String m65(favcat, total) => "${favcat} · ${total} items";

  static String m66(count) =>
      "${Intl.plural(count, one: '${count} rating', other: '${count} ratings')}";

  static String m67(count) => "${count} versions";

  static String m68(count) => "From parent · ${count} versions";

  static String m69(count) => "${count} newer versions";

  static String m70(gid) => "Current version #${gid}";

  static String m71(value) => "Peak ${value}";

  static String m72(value) => "Avg ${value}";

  static String m73(period, percent) => "${period} · ${percent}%";

  static String m74(value) => "Total ${value}";

  static String m75(score) => "Score ${score}";

  static String m76(date) => "Updated ${date}";

  static String m77(cost) => "Not enough GP (${cost} GP required)";

  static String m78(cost) =>
      "Your current IP is limited to standard resolution (1280x) and recovers over time. You can also spend ${cost} GP to unlock a 24-hour account quota.";

  static String m79(cost) =>
      "Optionally spend ${cost} GP to unlock a 24-hour account quota (reverts if cookies are cleared).";

  static String m80(remaining) => "${remaining} left";

  static String m81(hours) => "Updated ${hours}h ago";

  static String m82(minutes) => "Updated ${minutes}m ago";

  static String m83(cost) => "HD limited · ${cost} GP to unlock";

  static String m84(used, total) => "Used ${used} / ${total}";

  static String m85(cost) => "Estimated ~¥${cost} / page";

  static String m86(text) => "Original: ${text}";

  static String m87(version) => "Version ${version}";

  static String m88(current, total) => "Version history (${current}/${total})";

  static String m89(source, tier) => "Default: ${source} · ${tier}";

  static String m90(cost) =>
      "Retranslate the whole gallery with a paid API? Estimated cost: ${cost}";

  static String m91(source, cost) =>
      "Translate with paid source \"${source}\" (~${cost}/page)?";

  static String m92(source) => "Translate with paid source \"${source}\"?";

  static String m93(from, to) => "Language pack needed (${from} → ${to})";

  static String m94(size) =>
      "Download recognition models (${size}) to translate";

  static String m95(reason) => "Recognition failed: ${reason}";

  static String m96(source, reason) => "${source} failed: ${reason}";

  static String m97(source) => "Switch to ${source}";

  static String m98(source, reason) => "${source} failed: ${reason}";

  static String m99(source) => "Use ${source}";

  static String m100(percent) => "On · ${percent}%";

  static String m101(galleries, size) => "${galleries} galleries · ${size}";

  static String m102(count) => "${count} pages";

  static String m103(reason) => "Failed: ${reason}";

  static String m104(text) => "Success: ${text}";

  static String m105(seconds) => "${seconds}s";

  static String m106(count) => "Added ${count}";

  static String m107(gid, reused) =>
      "Updated to #${gid} locally (${reused} pages reused)";

  static String m108(count) => "${count} to download";

  static String m109(count) => "~${count} revised";

  static String m110(count) => "Reused ${count}";

  static String m111(reused, fetch) =>
      "Incremental update started (reused ${reused}, fetching ${fetch})";

  static String m112(count) => "${count} pages total";

  static String m113(count) => "${count} galleries finished downloading";

  static String m114(title) => "${title} finished downloading";

  static String m115(count) => "Downloading ${count} galleries";

  static String m116(completed, total) => "${completed}/${total} pages";

  static String m117(modelName) => "Model ${modelName}";

  static String m118(count) => "${count} pages";

  static String m119(seconds) => "${seconds} s";

  static String m120(page, total) => "Page ${page} of ${total}";

  static String m121(cost) => "Reset for ${cost} GP";

  static String m122(rating) => "${rating} ⭐";

  static String m123(keyword) => "Search \"${keyword}\" as keyword";

  static String m124(query) => "No galleries found for ${query}";

  static String m125(ok, total) => "${ok}/${total} reachable";

  static String m126(name) => "Active: ${name}";

  static String m127(time) => "· Synced ${time}";

  static String m128(tag) => "Add ${tag}";

  static String m129(count) => "${count} pages";

  static String m130(avg, count) => "Avg ${avg} · ${count} ratings";

  static String m131(text) => "Search “${text}”";

  static String m132(count) => "${count} added · separate with commas";

  static String m133(count, per) => "${count} pages · ${per} per page";

  static String m134(count) => "Torrents · ${count}";

  static String m135(tagNamespace) =>
      "${Intl.select(tagNamespace, {'reclass': 'reclass', 'language': 'language', 'parody': 'parody', 'character': 'character', 'group': 'group', 'artist': 'artist', 'male': 'male', 'female': 'female', 'mixed': 'mixed', 'cosplayer': 'cosplayer', 'other': 'other', 'temp': 'temp'})}";

  static String m136(version) => "Update available: ${version}";

  static String m137(version) => "Ignored ${version}";

  static String m138(date) => "Published ${date}";

  static String m139(date) => "${date} · View release notes";

  static String m140(version) => "Update to ${version}";

  final messages = _notInlinedMessages(_notInlinedMessages);
  static Map<String, Function> _notInlinedMessages(_) => <String, Function>{
    "KEEP_IT_SAFE": MessageLookupByLibrary.simpleMessage("KEEP IT SAFE"),
    "QR_code_block": MessageLookupByLibrary.simpleMessage(
      "Block images containing QR codes",
    ),
    "about": MessageLookupByLibrary.simpleMessage("About"),
    "about_github_releases": MessageLookupByLibrary.simpleMessage(
      "GitHub Releases",
    ),
    "about_section_project": MessageLookupByLibrary.simpleMessage(
      "Project & Licenses",
    ),
    "about_section_update": MessageLookupByLibrary.simpleMessage(
      "Software Update",
    ),
    "account_assets_available": MessageLookupByLibrary.simpleMessage(
      "Available",
    ),
    "account_assets_cached": MessageLookupByLibrary.simpleMessage("Cached"),
    "account_assets_days_ago": m0,
    "account_assets_hours_ago": m1,
    "account_assets_kgp_unit": m2,
    "account_assets_minutes_ago": m3,
    "account_assets_partial_error": MessageLookupByLibrary.simpleMessage(
      "Partially updated",
    ),
    "account_assets_refresh": MessageLookupByLibrary.simpleMessage(
      "Refresh assets & limits",
    ),
    "account_assets_refresh_failed": MessageLookupByLibrary.simpleMessage(
      "Refresh failed",
    ),
    "account_assets_section": MessageLookupByLibrary.simpleMessage(
      "Account Assets & Status",
    ),
    "account_assets_stale_failed": m4,
    "account_assets_unavailable": MessageLookupByLibrary.simpleMessage(
      "Unavailable",
    ),
    "account_moderation_power": MessageLookupByLibrary.simpleMessage(
      "Moderation Power",
    ),
    "add": MessageLookupByLibrary.simpleMessage("Add"),
    "add_quick_search": MessageLookupByLibrary.simpleMessage("Add to search"),
    "add_tag_placeholder": MessageLookupByLibrary.simpleMessage(
      "Enter new tags, separated with comma",
    ),
    "add_tags": MessageLookupByLibrary.simpleMessage("Add tags"),
    "add_to_favorites": MessageLookupByLibrary.simpleMessage(
      "Add to favorites",
    ),
    "add_to_phash_block_list": MessageLookupByLibrary.simpleMessage(
      "Add to Perceptual Hash Block List",
    ),
    "advanced": MessageLookupByLibrary.simpleMessage("Advanced"),
    "aggregate": MessageLookupByLibrary.simpleMessage("Aggregate"),
    "aggregate_groups": MessageLookupByLibrary.simpleMessage(
      "Aggregate groups",
    ),
    "all_Favorites": MessageLookupByLibrary.simpleMessage("All Favorites"),
    "all_comment": MessageLookupByLibrary.simpleMessage("All Comment"),
    "all_thumbnails": MessageLookupByLibrary.simpleMessage("All Thumbnails"),
    "allow_media_scan": MessageLookupByLibrary.simpleMessage(
      "Allow media scan",
    ),
    "always": MessageLookupByLibrary.simpleMessage("Always"),
    "annual_report_appearance": MessageLookupByLibrary.simpleMessage(
      "Appearance & Motion",
    ),
    "annual_report_empty_title": m5,
    "annual_report_export_certificate": MessageLookupByLibrary.simpleMessage(
      "Save Card",
    ),
    "annual_report_export_failed": MessageLookupByLibrary.simpleMessage(
      "Failed to export image. Please try again.",
    ),
    "annual_report_export_long": MessageLookupByLibrary.simpleMessage(
      "Export Long Sheet",
    ),
    "annual_report_export_permission_denied":
        MessageLookupByLibrary.simpleMessage(
          "Photo library permission denied. Please enable it in Settings.",
        ),
    "annual_report_export_saved_gallery": MessageLookupByLibrary.simpleMessage(
      "Saved to Photos",
    ),
    "annual_report_export_saved_path": m6,
    "annual_report_export_wide": MessageLookupByLibrary.simpleMessage(
      "Export Wide Board",
    ),
    "annual_report_exporting": MessageLookupByLibrary.simpleMessage(
      "Rendering high-res PNG…",
    ),
    "annual_report_history_banner_cta": MessageLookupByLibrary.simpleMessage(
      "Open Zine →",
    ),
    "annual_report_history_banner_subtitle":
        MessageLookupByLibrary.simpleMessage(
          "Explore midnight rhythms, top artists & signature tags",
        ),
    "annual_report_history_banner_title": m7,
    "annual_report_invite_open": MessageLookupByLibrary.simpleMessage("Open"),
    "annual_report_invite_subtitle": m8,
    "annual_report_invite_title": m9,
    "annual_report_loading": m10,
    "annual_report_motion": MessageLookupByLibrary.simpleMessage(
      "3D Page Motion",
    ),
    "annual_report_privacy": MessageLookupByLibrary.simpleMessage(
      "Privacy Shield",
    ),
    "annual_report_privacy_normal": MessageLookupByLibrary.simpleMessage(
      "Full Explicit",
    ),
    "annual_report_privacy_short_normal": MessageLookupByLibrary.simpleMessage(
      "Full",
    ),
    "annual_report_privacy_short_soft": MessageLookupByLibrary.simpleMessage(
      "Blur",
    ),
    "annual_report_privacy_short_strict": MessageLookupByLibrary.simpleMessage(
      "Safe",
    ),
    "annual_report_privacy_soft": MessageLookupByLibrary.simpleMessage(
      "Soft Blur",
    ),
    "annual_report_privacy_strict": MessageLookupByLibrary.simpleMessage(
      "Safe Share",
    ),
    "annual_report_replay": MessageLookupByLibrary.simpleMessage(
      "Back to Cover",
    ),
    "annual_report_retry": MessageLookupByLibrary.simpleMessage("Retry"),
    "annual_report_select_year": MessageLookupByLibrary.simpleMessage(
      "Select Report Year",
    ),
    "annual_report_share": MessageLookupByLibrary.simpleMessage("Share Image"),
    "annual_report_subtitle": MessageLookupByLibrary.simpleMessage(
      "Revisit your yearly gallery journey and favorites",
    ),
    "annual_report_theme": MessageLookupByLibrary.simpleMessage("Theme"),
    "annual_report_title": MessageLookupByLibrary.simpleMessage(
      "Annual Reading Report",
    ),
    "annual_report_view_full_summary": MessageLookupByLibrary.simpleMessage(
      "View Full Year Summary →",
    ),
    "annual_report_year_archive": m11,
    "app_title": MessageLookupByLibrary.simpleMessage("Eros-FE"),
    "appearance_and_layout": MessageLookupByLibrary.simpleMessage(
      "Appearance & Layout",
    ),
    "ask_me": MessageLookupByLibrary.simpleMessage("Ask for Me"),
    "auth_biometricHint": MessageLookupByLibrary.simpleMessage(
      "Verify Identity",
    ),
    "auth_signInTitle": MessageLookupByLibrary.simpleMessage(
      "Authentication Required",
    ),
    "author": MessageLookupByLibrary.simpleMessage("Author"),
    "autoLock": MessageLookupByLibrary.simpleMessage("Auto-lock"),
    "auto_scroll": MessageLookupByLibrary.simpleMessage("Auto Scroll"),
    "auto_select_profile": MessageLookupByLibrary.simpleMessage(
      "Auto select profile",
    ),
    "automatic": MessageLookupByLibrary.simpleMessage("Automatic"),
    "avatar": MessageLookupByLibrary.simpleMessage("Avatar"),
    "avatar_cf_verify_message": MessageLookupByLibrary.simpleMessage(
      "The forum is protected by Cloudflare. Complete the verification in the built-in browser; the upload will retry automatically afterwards.",
    ),
    "avatar_cf_verify_title": MessageLookupByLibrary.simpleMessage(
      "Cloudflare Verification Required",
    ),
    "avatar_from_album": MessageLookupByLibrary.simpleMessage("Photo Library"),
    "avatar_from_file": MessageLookupByLibrary.simpleMessage("Files"),
    "avatar_from_url": MessageLookupByLibrary.simpleMessage("Image URL"),
    "avatar_local_success": MessageLookupByLibrary.simpleMessage(
      "Avatar updated",
    ),
    "avatar_manage_title": MessageLookupByLibrary.simpleMessage(
      "Manage Avatar",
    ),
    "avatar_preview_desc_empty": MessageLookupByLibrary.simpleMessage(
      "No avatar set yet; reload from forum or choose a new image",
    ),
    "avatar_preview_desc_forum": MessageLookupByLibrary.simpleMessage(
      "Synced with your E-Hentai forum profile",
    ),
    "avatar_preview_desc_local": MessageLookupByLibrary.simpleMessage(
      "Saved on this device only; reloading switches back to your forum avatar",
    ),
    "avatar_reload_cf_message": MessageLookupByLibrary.simpleMessage(
      "The forum is protected by Cloudflare. Complete the verification in the built-in browser to retry loading automatically.",
    ),
    "avatar_reload_desc_forum": MessageLookupByLibrary.simpleMessage(
      "Fetch the latest avatar and clear local cache",
    ),
    "avatar_reload_desc_local": MessageLookupByLibrary.simpleMessage(
      "Switch back to your forum avatar",
    ),
    "avatar_reload_empty_cleared": MessageLookupByLibrary.simpleMessage(
      "No forum avatar is set; restored default avatar",
    ),
    "avatar_reload_empty_kept_local": MessageLookupByLibrary.simpleMessage(
      "No forum avatar is set; kept your local custom avatar",
    ),
    "avatar_reload_failed": MessageLookupByLibrary.simpleMessage(
      "Failed to reload forum avatar. Check your network or proxy and try again.",
    ),
    "avatar_reload_from_forum": MessageLookupByLibrary.simpleMessage(
      "Reload Avatar from Forum",
    ),
    "avatar_reload_success": MessageLookupByLibrary.simpleMessage(
      "Forum avatar reloaded",
    ),
    "avatar_reloading": MessageLookupByLibrary.simpleMessage(
      "Syncing avatar from forum…",
    ),
    "avatar_retry": MessageLookupByLibrary.simpleMessage("Retry"),
    "avatar_section_replace": MessageLookupByLibrary.simpleMessage(
      "Choose New Avatar",
    ),
    "avatar_section_sync": MessageLookupByLibrary.simpleMessage(
      "Sync from Forum",
    ),
    "avatar_source": MessageLookupByLibrary.simpleMessage(
      "Choose Image Source",
    ),
    "avatar_source_badge_empty": MessageLookupByLibrary.simpleMessage(
      "No Avatar",
    ),
    "avatar_source_badge_forum": MessageLookupByLibrary.simpleMessage(
      "Forum Avatar",
    ),
    "avatar_source_badge_local": MessageLookupByLibrary.simpleMessage(
      "Local Only",
    ),
    "avatar_target": MessageLookupByLibrary.simpleMessage(
      "Where to use this avatar?",
    ),
    "avatar_upload_success": MessageLookupByLibrary.simpleMessage(
      "Avatar uploaded",
    ),
    "avatar_use_forum": MessageLookupByLibrary.simpleMessage(
      "Upload to EH Forum",
    ),
    "avatar_use_local": MessageLookupByLibrary.simpleMessage(
      "Use on This Device Only",
    ),
    "avatar_verify_and_retry": MessageLookupByLibrary.simpleMessage(
      "Verify & Retry",
    ),
    "back": MessageLookupByLibrary.simpleMessage("Back"),
    "back_to_top": MessageLookupByLibrary.simpleMessage("Back to Top"),
    "block_rule": MessageLookupByLibrary.simpleMessage("Block Rule"),
    "block_rules": MessageLookupByLibrary.simpleMessage("Block Rules"),
    "blockers": MessageLookupByLibrary.simpleMessage("Blockers"),
    "blurring_cover_background": MessageLookupByLibrary.simpleMessage(
      "Blurring of cover background",
    ),
    "byline_badge_tag": m12,
    "byline_badge_title": MessageLookupByLibrary.simpleMessage("From title"),
    "byline_copy_name": MessageLookupByLibrary.simpleMessage("Copy name"),
    "byline_creators": MessageLookupByLibrary.simpleMessage("Creators"),
    "byline_keyword_label": MessageLookupByLibrary.simpleMessage("Keyword"),
    "byline_more_count": m13,
    "byline_search_by_keyword": MessageLookupByLibrary.simpleMessage(
      "Search by keyword",
    ),
    "byline_search_by_tag": MessageLookupByLibrary.simpleMessage(
      "Search by exact tag",
    ),
    "byline_search_by_title_keyword": MessageLookupByLibrary.simpleMessage(
      "Search by title keyword",
    ),
    "byline_tag_details": MessageLookupByLibrary.simpleMessage("Tag details"),
    "byline_tap_default": MessageLookupByLibrary.simpleMessage("Default tap"),
    "byline_try_as_tag": m14,
    "byline_untagged_hint": MessageLookupByLibrary.simpleMessage(
      "No matching tag on this gallery; defaults to keyword search",
    ),
    "cancel": MessageLookupByLibrary.simpleMessage("Cancel"),
    "card_size": MessageLookupByLibrary.simpleMessage("Card Size"),
    "card_size_footer": MessageLookupByLibrary.simpleMessage(
      "Columns are counted from the width of the pane the list is in, so they change when you switch displays, rotate or drag the divider. Standard matches the previous automatic columns.",
    ),
    "card_size_large": MessageLookupByLibrary.simpleMessage("Large"),
    "card_size_larger": MessageLookupByLibrary.simpleMessage("Larger"),
    "card_size_small": MessageLookupByLibrary.simpleMessage("Small"),
    "card_size_smaller": MessageLookupByLibrary.simpleMessage("Smaller"),
    "card_size_standard": MessageLookupByLibrary.simpleMessage("Standard"),
    "card_style": MessageLookupByLibrary.simpleMessage("Card Style"),
    "card_style_immersive": MessageLookupByLibrary.simpleMessage("Immersive"),
    "card_style_immersive_detail": MessageLookupByLibrary.simpleMessage(
      "Cover only, with the title and rating on it",
    ),
    "card_style_standard": MessageLookupByLibrary.simpleMessage("Standard"),
    "card_style_standard_detail": MessageLookupByLibrary.simpleMessage(
      "Cover, title, details and tags",
    ),
    "cf_verify_action": MessageLookupByLibrary.simpleMessage("Verify"),
    "cf_verify_prompt": MessageLookupByLibrary.simpleMessage(
      "Forum requests are blocked by Cloudflare. Complete the verification in the built-in browser now?",
    ),
    "cf_verify_required": MessageLookupByLibrary.simpleMessage(
      "Forum Verification Required",
    ),
    "cf_verify_still_blocked": MessageLookupByLibrary.simpleMessage(
      "Verification saved, but the forum is still blocked. Try again later or after switching networks.",
    ),
    "cf_verify_success": MessageLookupByLibrary.simpleMessage(
      "Verification complete",
    ),
    "cf_verify_summary": MessageLookupByLibrary.simpleMessage(
      "Complete the human check in-app when forum requests are blocked",
    ),
    "cf_verify_title": MessageLookupByLibrary.simpleMessage(
      "Cloudflare Verification",
    ),
    "change_to_favorites": MessageLookupByLibrary.simpleMessage(
      "Change to favorites",
    ),
    "chapter": MessageLookupByLibrary.simpleMessage("Chapter"),
    "check_download_files_and_continue": MessageLookupByLibrary.simpleMessage(
      "Check files and continue",
    ),
    "check_for_update": MessageLookupByLibrary.simpleMessage(
      "Check for Update",
    ),
    "choose_favcat": MessageLookupByLibrary.simpleMessage(
      "Choose Favorites Folder",
    ),
    "clear_cache": MessageLookupByLibrary.simpleMessage("Clear cache"),
    "clear_filter": MessageLookupByLibrary.simpleMessage("Clear"),
    "clear_search_history": MessageLookupByLibrary.simpleMessage(
      "Clear search history",
    ),
    "clipboard_detection": MessageLookupByLibrary.simpleMessage(
      "Clipboard detection",
    ),
    "clipboard_detection_desc": MessageLookupByLibrary.simpleMessage(
      "Automatically detect clipboard gallery links",
    ),
    "collapse": MessageLookupByLibrary.simpleMessage("Collapse"),
    "color_picker_primary": MessageLookupByLibrary.simpleMessage("Primary"),
    "color_picker_wheel": MessageLookupByLibrary.simpleMessage("Wheel"),
    "column_count": m15,
    "column_range": m16,
    "comment": MessageLookupByLibrary.simpleMessage("Comment"),
    "comment_count": m17,
    "commentator": MessageLookupByLibrary.simpleMessage("Commentator"),
    "concurrent_galleries": MessageLookupByLibrary.simpleMessage(
      "Max concurrent gallery downloads",
    ),
    "continue_reading_page": m18,
    "copied_to_clipboard": MessageLookupByLibrary.simpleMessage(
      "Copied to clipboard",
    ),
    "copy": MessageLookupByLibrary.simpleMessage("Copy"),
    "copy_link": MessageLookupByLibrary.simpleMessage("Copy Link"),
    "copy_title": MessageLookupByLibrary.simpleMessage("Copy Title"),
    "copy_version_info": MessageLookupByLibrary.simpleMessage("Copy"),
    "credits_balance": MessageLookupByLibrary.simpleMessage("Credits Balance"),
    "current_site": m19,
    "current_version": MessageLookupByLibrary.simpleMessage("Current Version"),
    "custom_hosts": MessageLookupByLibrary.simpleMessage("Custom Hosts"),
    "custom_width": MessageLookupByLibrary.simpleMessage("Custom Width"),
    "daily_reward": MessageLookupByLibrary.simpleMessage("Daily Login Reward"),
    "daily_reward_badge_checking": MessageLookupByLibrary.simpleMessage(
      "Checking…",
    ),
    "daily_reward_badge_claimed": MessageLookupByLibrary.simpleMessage(
      "Checked in",
    ),
    "daily_reward_badge_pending": MessageLookupByLibrary.simpleMessage(
      "Not checked in",
    ),
    "daily_reward_banner_title": MessageLookupByLibrary.simpleMessage(
      "Daily Login Reward Claimed",
    ),
    "daily_reward_checking": MessageLookupByLibrary.simpleMessage(
      "Checking today\'s check-in…",
    ),
    "daily_reward_claimed": m20,
    "daily_reward_claimed_with_items": m21,
    "daily_reward_elsewhere": MessageLookupByLibrary.simpleMessage(
      "Checked in today",
    ),
    "daily_reward_off": MessageLookupByLibrary.simpleMessage("Off"),
    "daily_reward_pending": m22,
    "daily_reward_pending_tap": m23,
    "dark": MessageLookupByLibrary.simpleMessage("Dark"),
    "dark_mode_effect": MessageLookupByLibrary.simpleMessage(
      "Dark mode effect",
    ),
    "date_or_offset": MessageLookupByLibrary.simpleMessage("Date or Offset"),
    "default_avatar_style": MessageLookupByLibrary.simpleMessage(
      "Default Avatar Style",
    ),
    "delete": MessageLookupByLibrary.simpleMessage("Delete"),
    "delete_task": MessageLookupByLibrary.simpleMessage("Delete Task"),
    "delete_task_and_content": MessageLookupByLibrary.simpleMessage(
      "Delete task and content",
    ),
    "delete_task_only": MessageLookupByLibrary.simpleMessage(
      "Delete task only",
    ),
    "desktop_all_history": MessageLookupByLibrary.simpleMessage(
      "View all history",
    ),
    "desktop_clear_history_detail": MessageLookupByLibrary.simpleMessage(
      "Clears browsing history and recently read works on this device. Reading progress and downloads are kept.",
    ),
    "desktop_current_group": MessageLookupByLibrary.simpleMessage(
      "Current group",
    ),
    "desktop_display_mode": MessageLookupByLibrary.simpleMessage(
      "Display mode",
    ),
    "desktop_follow_global": MessageLookupByLibrary.simpleMessage(
      "Follow global",
    ),
    "desktop_global_mode": MessageLookupByLibrary.simpleMessage(
      "Global display mode",
    ),
    "desktop_global_mode_hint": MessageLookupByLibrary.simpleMessage(
      "Also affects lists that follow global settings",
    ),
    "desktop_hide_sidebar": MessageLookupByLibrary.simpleMessage(
      "Hide sidebar",
    ),
    "desktop_mode_sync_failed": MessageLookupByLibrary.simpleMessage(
      "Display mode saved locally. Sync failed; check your connection.",
    ),
    "desktop_no_groups": MessageLookupByLibrary.simpleMessage("No groups"),
    "desktop_read_unavailable": MessageLookupByLibrary.simpleMessage(
      "Unable to open this work. Check its source and try again.",
    ),
    "desktop_recent_empty": MessageLookupByLibrary.simpleMessage(
      "Recently read works appear here after you start reading.",
    ),
    "desktop_recent_reading": MessageLookupByLibrary.simpleMessage(
      "Recently read",
    ),
    "desktop_refresh": MessageLookupByLibrary.simpleMessage(
      "Refresh current list",
    ),
    "desktop_refreshing": MessageLookupByLibrary.simpleMessage(
      "Refreshing current list",
    ),
    "desktop_resize_panes": MessageLookupByLibrary.simpleMessage(
      "Adjust gallery and detail widths",
    ),
    "desktop_show_sidebar": MessageLookupByLibrary.simpleMessage(
      "Show sidebar",
    ),
    "desktop_untitled": MessageLookupByLibrary.simpleMessage("Untitled work"),
    "desktop_view_details": MessageLookupByLibrary.simpleMessage(
      "View details",
    ),
    "detail_ambient_background": MessageLookupByLibrary.simpleMessage(
      "Ambient Background in Gallery",
    ),
    "direct": MessageLookupByLibrary.simpleMessage("Direct"),
    "disabled": MessageLookupByLibrary.simpleMessage("Disabled"),
    "domain_fronting": MessageLookupByLibrary.simpleMessage("Domain fronting"),
    "donate": MessageLookupByLibrary.simpleMessage("Donate"),
    "done": MessageLookupByLibrary.simpleMessage("Done"),
    "double_click_back": MessageLookupByLibrary.simpleMessage(
      "Press again to exit",
    ),
    "double_page_model": MessageLookupByLibrary.simpleMessage(
      "Double page model",
    ),
    "download": MessageLookupByLibrary.simpleMessage("Download"),
    "download_check_updates": MessageLookupByLibrary.simpleMessage(
      "Check updates",
    ),
    "download_checking_updates_progress": m24,
    "download_files_unavailable": MessageLookupByLibrary.simpleMessage(
      "Files temporarily unavailable",
    ),
    "download_filter_updatable": MessageLookupByLibrary.simpleMessage(
      "Updates only",
    ),
    "download_has_update_badge": MessageLookupByLibrary.simpleMessage("Update"),
    "download_incremental_download_progress": m25,
    "download_incremental_failed_status": MessageLookupByLibrary.simpleMessage(
      "Update failed",
    ),
    "download_incremental_paused_status": m26,
    "download_incremental_status": m27,
    "download_incremental_updating": MessageLookupByLibrary.simpleMessage(
      "Updating",
    ),
    "download_location": MessageLookupByLibrary.simpleMessage(
      "Download Location",
    ),
    "download_missing_pages_node_failed": m28,
    "download_ori_image": MessageLookupByLibrary.simpleMessage(
      "Download original image",
    ),
    "download_ori_image_summary": MessageLookupByLibrary.simpleMessage(
      "it is dangerous! You may get 509 error",
    ),
    "download_stop_check": MessageLookupByLibrary.simpleMessage("Stop"),
    "download_update_action": MessageLookupByLibrary.simpleMessage("Update"),
    "download_update_all": MessageLookupByLibrary.simpleMessage("Update all"),
    "download_updates_checked_with_errors": m29,
    "download_updates_failed_count": m30,
    "download_updates_found": m31,
    "download_updates_no_targets": MessageLookupByLibrary.simpleMessage(
      "No completed downloads to check",
    ),
    "download_updates_none": m32,
    "downloaded": MessageLookupByLibrary.simpleMessage("Downloaded"),
    "downloading": MessageLookupByLibrary.simpleMessage("Downloading"),
    "edit": MessageLookupByLibrary.simpleMessage("Edit"),
    "edit_block_rule": MessageLookupByLibrary.simpleMessage("Edit Block Rule"),
    "edit_comment": MessageLookupByLibrary.simpleMessage("Edit comment"),
    "eh": MessageLookupByLibrary.simpleMessage("E·H"),
    "ehentai_my_tags": MessageLookupByLibrary.simpleMessage("My Tags"),
    "ehentai_settings": MessageLookupByLibrary.simpleMessage(
      "EHentai Settings",
    ),
    "enable": MessageLookupByLibrary.simpleMessage("Enable"),
    "english_title": MessageLookupByLibrary.simpleMessage("English Title"),
    "enter_date_or_offset_or_gid": MessageLookupByLibrary.simpleMessage(
      "Enter date or offset or gid",
    ),
    "expand": MessageLookupByLibrary.simpleMessage("Expand"),
    "experimental_feature": MessageLookupByLibrary.simpleMessage(
      "Experimental feature",
    ),
    "export": MessageLookupByLibrary.simpleMessage("Export"),
    "export_app_data": MessageLookupByLibrary.simpleMessage("Export App Data"),
    "export_app_data_summary": MessageLookupByLibrary.simpleMessage(
      "Export App Data To File",
    ),
    "fav_batch_working": MessageLookupByLibrary.simpleMessage("Working…"),
    "fav_current": MessageLookupByLibrary.simpleMessage("Current"),
    "fav_deselect_all": MessageLookupByLibrary.simpleMessage("Deselect all"),
    "fav_move_to": MessageLookupByLibrary.simpleMessage("Move to…"),
    "fav_moved_to": m33,
    "fav_note_add": MessageLookupByLibrary.simpleMessage("Add note"),
    "fav_note_edit": MessageLookupByLibrary.simpleMessage("Edit note"),
    "fav_partial_failed": m34,
    "fav_partial_remove_failed": m35,
    "fav_remove_irreversible": MessageLookupByLibrary.simpleMessage(
      "This cannot be undone.",
    ),
    "fav_remove_note_warn": m36,
    "fav_remove_title": m37,
    "fav_removed_count": m38,
    "fav_rule_add_condition": MessageLookupByLibrary.simpleMessage(
      "Add Condition",
    ),
    "fav_rule_already_in_folder": m39,
    "fav_rule_category_badge": MessageLookupByLibrary.simpleMessage("Category"),
    "fav_rule_category_used_count": m40,
    "fav_rule_change_folder": MessageLookupByLibrary.simpleMessage("Change"),
    "fav_rule_clear_selection": MessageLookupByLibrary.simpleMessage("Clear"),
    "fav_rule_coexist_long_press_hint": MessageLookupByLibrary.simpleMessage(
      "When One-Step Favorite is also on, tapping uses One-Step Favorite and long-pressing triggers Rule Favorites.",
    ),
    "fav_rule_coexist_tap_hint": MessageLookupByLibrary.simpleMessage(
      "When One-Step Favorite is also on, tapping checks enabled rules first; with no enabled rules, it uses One-Step Favorite unless Fixed Folder fallback is set.",
    ),
    "fav_rule_conditions": MessageLookupByLibrary.simpleMessage("Conditions"),
    "fav_rule_count_items": m41,
    "fav_rule_create_by_category": m42,
    "fav_rule_create_from_gallery": MessageLookupByLibrary.simpleMessage(
      "New rule from this gallery",
    ),
    "fav_rule_create_from_tag_short": MessageLookupByLibrary.simpleMessage(
      "New Rule",
    ),
    "fav_rule_delete_condition": MessageLookupByLibrary.simpleMessage(
      "Delete Condition",
    ),
    "fav_rule_delete_confirm": MessageLookupByLibrary.simpleMessage(
      "Delete this favorite rule?",
    ),
    "fav_rule_delete_title": MessageLookupByLibrary.simpleMessage(
      "Delete Rule",
    ),
    "fav_rule_edit_condition": MessageLookupByLibrary.simpleMessage(
      "Edit Condition",
    ),
    "fav_rule_edit_title": MessageLookupByLibrary.simpleMessage("Edit Rule"),
    "fav_rule_enable": MessageLookupByLibrary.simpleMessage(
      "Enable Rule Favorites",
    ),
    "fav_rule_enable_desc": MessageLookupByLibrary.simpleMessage(
      "Save directly to the matching folder when a rule hits",
    ),
    "fav_rule_entry_desc": MessageLookupByLibrary.simpleMessage(
      "Sort into folders by tag or category when favoriting",
    ),
    "fav_rule_existing": MessageLookupByLibrary.simpleMessage(
      "If Already Favorited",
    ),
    "fav_rule_existing_keep": MessageLookupByLibrary.simpleMessage(
      "Keep Current Folder",
    ),
    "fav_rule_existing_move": MessageLookupByLibrary.simpleMessage(
      "Move to Target Folder",
    ),
    "fav_rule_fallback": MessageLookupByLibrary.simpleMessage(
      "When No Rule Matches",
    ),
    "fav_rule_fallback_fixed": MessageLookupByLibrary.simpleMessage(
      "Save to Fixed Folder",
    ),
    "fav_rule_fallback_folder": MessageLookupByLibrary.simpleMessage(
      "Fixed Folder",
    ),
    "fav_rule_fallback_last": MessageLookupByLibrary.simpleMessage(
      "Save to Last Used Folder",
    ),
    "fav_rule_fallback_picker": MessageLookupByLibrary.simpleMessage(
      "Open Folder Picker",
    ),
    "fav_rule_fetch_tags_failed": MessageLookupByLibrary.simpleMessage(
      "Could not fetch full tags",
    ),
    "fav_rule_gallery_count": m43,
    "fav_rule_history_empty_save_ok": MessageLookupByLibrary.simpleMessage(
      "No galleries in your history match yet; the rule will still take effect once saved.",
    ),
    "fav_rule_history_hits_count": m44,
    "fav_rule_history_hits_empty": MessageLookupByLibrary.simpleMessage(
      "No galleries in your history match this rule yet.",
    ),
    "fav_rule_history_hits_matched": m45,
    "fav_rule_hit_stats": m46,
    "fav_rule_hit_stats_with_time": m47,
    "fav_rule_hit_tag_count": m48,
    "fav_rule_invalid_condition": MessageLookupByLibrary.simpleMessage(
      "Invalid condition or regular expression",
    ),
    "fav_rule_invalid_regex": MessageLookupByLibrary.simpleMessage(
      "Invalid regular expression",
    ),
    "fav_rule_kept_in_folder": m49,
    "fav_rule_last_used_badge": MessageLookupByLibrary.simpleMessage("Last"),
    "fav_rule_list_footer": MessageLookupByLibrary.simpleMessage(
      "Long-press to reorder, swipe left to delete.",
    ),
    "fav_rule_list_menu_context": MessageLookupByLibrary.simpleMessage(
      "Floating Card Menu",
    ),
    "fav_rule_list_menu_sheet": MessageLookupByLibrary.simpleMessage(
      "Bottom Action Sheet",
    ),
    "fav_rule_list_menu_style": MessageLookupByLibrary.simpleMessage(
      "List Long-Press Menu",
    ),
    "fav_rule_match_all": MessageLookupByLibrary.simpleMessage("Match All"),
    "fav_rule_match_any": MessageLookupByLibrary.simpleMessage("Match Any"),
    "fav_rule_match_op": MessageLookupByLibrary.simpleMessage("Match Mode"),
    "fav_rule_match_translation_hint": MessageLookupByLibrary.simpleMessage(
      "Also match translated tag names",
    ),
    "fav_rule_matched_known_tags": MessageLookupByLibrary.simpleMessage(
      "Matching Known Tags",
    ),
    "fav_rule_matching_tags": MessageLookupByLibrary.simpleMessage(
      "Matching favorite rules…",
    ),
    "fav_rule_migrated_desc": MessageLookupByLibrary.simpleMessage(
      "Your previous tap-to-last-folder behavior has been preserved. Add tag or category rules anytime to choose folders when favoriting.",
    ),
    "fav_rule_migrated_title": MessageLookupByLibrary.simpleMessage(
      "One-Step Favorite upgraded to Rule Favorites",
    ),
    "fav_rule_miss_saved_fixed": MessageLookupByLibrary.simpleMessage(
      "No rule matched · Saved to fixed folder",
    ),
    "fav_rule_miss_saved_last": MessageLookupByLibrary.simpleMessage(
      "No rule matched · Saved to last folder",
    ),
    "fav_rule_miss_title": MessageLookupByLibrary.simpleMessage(
      "No rule matched",
    ),
    "fav_rule_mode_category": MessageLookupByLibrary.simpleMessage("Category"),
    "fav_rule_mode_tag": MessageLookupByLibrary.simpleMessage("Tag"),
    "fav_rule_move_to_folder": m50,
    "fav_rule_moved_folder": m51,
    "fav_rule_my_tags_short": MessageLookupByLibrary.simpleMessage("My Tags"),
    "fav_rule_name_placeholder": MessageLookupByLibrary.simpleMessage(
      "Rule name (generated from condition if empty)",
    ),
    "fav_rule_namespace_any": MessageLookupByLibrary.simpleMessage("Any"),
    "fav_rule_namespace_more": MessageLookupByLibrary.simpleMessage("More"),
    "fav_rule_need_condition": MessageLookupByLibrary.simpleMessage(
      "Add at least one condition",
    ),
    "fav_rule_new_subtitle": MessageLookupByLibrary.simpleMessage(
      "New rule · Name optional",
    ),
    "fav_rule_new_title": MessageLookupByLibrary.simpleMessage("New Rule"),
    "fav_rule_no_hits_yet": MessageLookupByLibrary.simpleMessage(
      "No galleries matched yet",
    ),
    "fav_rule_no_known_tag_matches": MessageLookupByLibrary.simpleMessage(
      "No known tags matched in the local database; you can still save this condition.",
    ),
    "fav_rule_no_tag_db_hint": MessageLookupByLibrary.simpleMessage(
      "Tag translation database is not downloaded yet; live preview is unavailable (rules still match normally).",
    ),
    "fav_rule_op_contains": MessageLookupByLibrary.simpleMessage("Contains"),
    "fav_rule_op_equals": MessageLookupByLibrary.simpleMessage("Exact"),
    "fav_rule_op_regex": MessageLookupByLibrary.simpleMessage("Regex"),
    "fav_rule_order_hint": MessageLookupByLibrary.simpleMessage(
      "Top to bottom, first match wins",
    ),
    "fav_rule_other_hits_note": m52,
    "fav_rule_pick_one_folder_hint": MessageLookupByLibrary.simpleMessage(
      "Select a folder",
    ),
    "fav_rule_picker_grid": MessageLookupByLibrary.simpleMessage("Color Grid"),
    "fav_rule_picker_list": MessageLookupByLibrary.simpleMessage(
      "Classic List",
    ),
    "fav_rule_picker_style": MessageLookupByLibrary.simpleMessage(
      "Folder Picker Style",
    ),
    "fav_rule_picker_switched": MessageLookupByLibrary.simpleMessage(
      "Picker style switched",
    ),
    "fav_rule_picker_wheel": MessageLookupByLibrary.simpleMessage(
      "Wheel Picker",
    ),
    "fav_rule_preview": MessageLookupByLibrary.simpleMessage("Preview"),
    "fav_rule_reason_only": m53,
    "fav_rule_reason_with_tag": m54,
    "fav_rule_regex_placeholder": MessageLookupByLibrary.simpleMessage(
      "Regular expression, e.g. ^foot.*",
    ),
    "fav_rule_remember_action": MessageLookupByLibrary.simpleMessage(
      "Remember",
    ),
    "fav_rule_remember_created_title": MessageLookupByLibrary.simpleMessage(
      "Rule created",
    ),
    "fav_rule_save_into_lead": MessageLookupByLibrary.simpleMessage("Save to"),
    "fav_rule_save_to_folder": m55,
    "fav_rule_saved_to_folder": m56,
    "fav_rule_search_this_category": MessageLookupByLibrary.simpleMessage(
      "Search Category",
    ),
    "fav_rule_section_rules": MessageLookupByLibrary.simpleMessage("Rules"),
    "fav_rule_section_trigger": MessageLookupByLibrary.simpleMessage(
      "Trigger & Fallback",
    ),
    "fav_rule_section_ui_style": MessageLookupByLibrary.simpleMessage(
      "Panel Styles",
    ),
    "fav_rule_select_category": MessageLookupByLibrary.simpleMessage(
      "Select Categories",
    ),
    "fav_rule_status_disabled": MessageLookupByLibrary.simpleMessage("Off"),
    "fav_rule_status_enabled": MessageLookupByLibrary.simpleMessage("On"),
    "fav_rule_status_enabled_count": m57,
    "fav_rule_tag_namespace": MessageLookupByLibrary.simpleMessage("Namespace"),
    "fav_rule_target_folder": MessageLookupByLibrary.simpleMessage("Save To"),
    "fav_rule_test_custom_tags": MessageLookupByLibrary.simpleMessage(
      "Custom Tags",
    ),
    "fav_rule_test_fallback_desc": m58,
    "fav_rule_test_from_history": MessageLookupByLibrary.simpleMessage(
      "From History",
    ),
    "fav_rule_test_input_label": MessageLookupByLibrary.simpleMessage(
      "Enter tags (comma or newline separated)",
    ),
    "fav_rule_test_input_placeholder": MessageLookupByLibrary.simpleMessage(
      "e.g. artist:mitsuki, female:foot focus",
    ),
    "fav_rule_test_no_history": MessageLookupByLibrary.simpleMessage(
      "No browsing history yet. Switch to Custom Tags to test.",
    ),
    "fav_rule_test_pick_gallery": MessageLookupByLibrary.simpleMessage(
      "Pick a gallery to test rule order",
    ),
    "fav_rule_test_title": MessageLookupByLibrary.simpleMessage("Test Rules"),
    "fav_rule_title": MessageLookupByLibrary.simpleMessage("Rule Favorites"),
    "fav_rule_total_count": m59,
    "fav_rule_trigger": MessageLookupByLibrary.simpleMessage("Trigger Gesture"),
    "fav_rule_trigger_long_press": MessageLookupByLibrary.simpleMessage(
      "Long-press Favorite",
    ),
    "fav_rule_trigger_tap": MessageLookupByLibrary.simpleMessage(
      "Tap Favorite",
    ),
    "fav_rule_type_to_preview_tags": MessageLookupByLibrary.simpleMessage(
      "Type a keyword to preview matching known tags.",
    ),
    "fav_rule_undo": MessageLookupByLibrary.simpleMessage("Undo"),
    "fav_rule_value_placeholder": MessageLookupByLibrary.simpleMessage(
      "Enter tag or keyword",
    ),
    "fav_saved_in": m60,
    "fav_scope_all": MessageLookupByLibrary.simpleMessage("All"),
    "fav_scope_note": MessageLookupByLibrary.simpleMessage("Note"),
    "fav_scope_tag": MessageLookupByLibrary.simpleMessage("Tag"),
    "fav_scope_title": MessageLookupByLibrary.simpleMessage("Title"),
    "fav_search_all_fields": MessageLookupByLibrary.simpleMessage(
      "Search all fields",
    ),
    "fav_search_all_folders": MessageLookupByLibrary.simpleMessage(
      "Search all folders",
    ),
    "fav_search_count": m61,
    "fav_search_empty": m62,
    "fav_search_in": m63,
    "fav_select": MessageLookupByLibrary.simpleMessage("Select"),
    "fav_selected_count": m64,
    "fav_selected_scope": m65,
    "favcat": MessageLookupByLibrary.simpleMessage("Favorites"),
    "favorite_note_hint": MessageLookupByLibrary.simpleMessage(
      "Note (optional)",
    ),
    "favorites_order": MessageLookupByLibrary.simpleMessage("Favorites Order"),
    "favorites_order_Use_favorited": MessageLookupByLibrary.simpleMessage(
      "Use Favorited",
    ),
    "favorites_order_Use_posted": MessageLookupByLibrary.simpleMessage(
      "Use Posted",
    ),
    "file_size": MessageLookupByLibrary.simpleMessage("Size"),
    "filter_by_uploader": MessageLookupByLibrary.simpleMessage(
      "Filter by uploader",
    ),
    "filter_comments_by_score": MessageLookupByLibrary.simpleMessage(
      "Filter Comments By Score",
    ),
    "filter_comments_by_score_summary": MessageLookupByLibrary.simpleMessage(
      "Comments below/equal to this score will be hidden",
    ),
    "fixed_height_of_list_items": MessageLookupByLibrary.simpleMessage(
      "Fixed height of list items",
    ),
    "follow_system": MessageLookupByLibrary.simpleMessage("Follow System"),
    "full_title": MessageLookupByLibrary.simpleMessage("Full Title"),
    "full_title_in_gallery": MessageLookupByLibrary.simpleMessage(
      "Show Full Title",
    ),
    "full_title_in_gallery_subtitle": MessageLookupByLibrary.simpleMessage(
      "Alternate title on its own line, in lists and gallery pages",
    ),
    "fullscreen": MessageLookupByLibrary.simpleMessage("Fullscreen"),
    "galery_site": MessageLookupByLibrary.simpleMessage("Gallery Site"),
    "gallery_comments": MessageLookupByLibrary.simpleMessage(
      "Gallery Comments",
    ),
    "gallery_downloaded_has_update": MessageLookupByLibrary.simpleMessage(
      "Downloaded, newer version available",
    ),
    "gallery_info": MessageLookupByLibrary.simpleMessage("Gallery info"),
    "gallery_info_category": MessageLookupByLibrary.simpleMessage("Category"),
    "gallery_info_cover_url": MessageLookupByLibrary.simpleMessage("Cover URL"),
    "gallery_info_expunged": MessageLookupByLibrary.simpleMessage("Expunged"),
    "gallery_info_favorite_status": MessageLookupByLibrary.simpleMessage(
      "Favorite",
    ),
    "gallery_info_gallery_url": MessageLookupByLibrary.simpleMessage(
      "Gallery URL",
    ),
    "gallery_info_open_browser": MessageLookupByLibrary.simpleMessage(
      "Open in browser",
    ),
    "gallery_info_open_browser_failed": MessageLookupByLibrary.simpleMessage(
      "Could not open link in browser",
    ),
    "gallery_info_posted": MessageLookupByLibrary.simpleMessage("Posted"),
    "gallery_info_rating_votes": m66,
    "gallery_info_section_details": MessageLookupByLibrary.simpleMessage(
      "Details",
    ),
    "gallery_info_section_identifiers": MessageLookupByLibrary.simpleMessage(
      "Identifiers & Links",
    ),
    "gallery_info_section_titles": MessageLookupByLibrary.simpleMessage(
      "Titles",
    ),
    "gallery_info_visible": MessageLookupByLibrary.simpleMessage("Visible"),
    "gallery_latest_version": MessageLookupByLibrary.simpleMessage("Latest"),
    "gallery_lineage": MessageLookupByLibrary.simpleMessage("Version Lineage"),
    "gallery_lineage_copy_hint": MessageLookupByLibrary.simpleMessage(
      "Tap to open gallery · Long press to copy link",
    ),
    "gallery_lineage_count": m67,
    "gallery_lineage_current": MessageLookupByLibrary.simpleMessage("Current"),
    "gallery_lineage_from_parent": m68,
    "gallery_lineage_newer": MessageLookupByLibrary.simpleMessage(
      "Newer version",
    ),
    "gallery_metadata": MessageLookupByLibrary.simpleMessage("Metadata"),
    "gallery_newer_version_count": m69,
    "gallery_newer_version_single": MessageLookupByLibrary.simpleMessage(
      "Newer version available",
    ),
    "gallery_newer_versions": MessageLookupByLibrary.simpleMessage(
      "Newer Versions",
    ),
    "gallery_open_latest_version": MessageLookupByLibrary.simpleMessage(
      "Open Latest Version",
    ),
    "gallery_open_parent": MessageLookupByLibrary.simpleMessage(
      "Open Parent Gallery",
    ),
    "gallery_parent": MessageLookupByLibrary.simpleMessage("Parent"),
    "gallery_parent_none": MessageLookupByLibrary.simpleMessage("None"),
    "gallery_parent_unavailable": MessageLookupByLibrary.simpleMessage(
      "Unavailable",
    ),
    "gallery_stats": MessageLookupByLibrary.simpleMessage("Gallery Stats"),
    "gallery_stats_all_time": MessageLookupByLibrary.simpleMessage("All-Time"),
    "gallery_stats_collapse": MessageLookupByLibrary.simpleMessage("Hide"),
    "gallery_stats_current_version": m70,
    "gallery_stats_daily": MessageLookupByLibrary.simpleMessage("Daily"),
    "gallery_stats_daily_avg": MessageLookupByLibrary.simpleMessage(
      "Daily Avg",
    ),
    "gallery_stats_empty_body": MessageLookupByLibrary.simpleMessage(
      "E-Hentai stats.php depends on account permissions (such as donor or uploader access) and gallery availability.",
    ),
    "gallery_stats_empty_title": MessageLookupByLibrary.simpleMessage(
      "Statistics unavailable",
    ),
    "gallery_stats_expand_action": MessageLookupByLibrary.simpleMessage(
      "Load gallery stats",
    ),
    "gallery_stats_expand_hint": MessageLookupByLibrary.simpleMessage(
      "Fetch stats.php on demand (subject to account access)",
    ),
    "gallery_stats_fav_rate": MessageLookupByLibrary.simpleMessage("Fav Rate"),
    "gallery_stats_hits": MessageLookupByLibrary.simpleMessage("Hits"),
    "gallery_stats_load_failed": MessageLookupByLibrary.simpleMessage(
      "Could not load gallery statistics",
    ),
    "gallery_stats_loading": MessageLookupByLibrary.simpleMessage(
      "Loading stats.php…",
    ),
    "gallery_stats_login_required": MessageLookupByLibrary.simpleMessage(
      "Sign in to E-Hentai to view gallery statistics",
    ),
    "gallery_stats_monthly": MessageLookupByLibrary.simpleMessage("Monthly"),
    "gallery_stats_no_rankings": MessageLookupByLibrary.simpleMessage(
      "Not ranked on any toplist period",
    ),
    "gallery_stats_no_series_data": MessageLookupByLibrary.simpleMessage(
      "No historical data for this period",
    ),
    "gallery_stats_open_web": MessageLookupByLibrary.simpleMessage(
      "Open stats.php",
    ),
    "gallery_stats_past_month": MessageLookupByLibrary.simpleMessage(
      "Past Month",
    ),
    "gallery_stats_past_year": MessageLookupByLibrary.simpleMessage(
      "Past Year",
    ),
    "gallery_stats_peak": m71,
    "gallery_stats_period_avg": m72,
    "gallery_stats_period_share": m73,
    "gallery_stats_period_total": m74,
    "gallery_stats_ranking": MessageLookupByLibrary.simpleMessage("Rankings"),
    "gallery_stats_refresh": MessageLookupByLibrary.simpleMessage(
      "Refresh stats",
    ),
    "gallery_stats_retry": MessageLookupByLibrary.simpleMessage("Retry"),
    "gallery_stats_score": m75,
    "gallery_stats_total_visits": MessageLookupByLibrary.simpleMessage(
      "Total Visits",
    ),
    "gallery_stats_unranked": MessageLookupByLibrary.simpleMessage("Unranked"),
    "gallery_stats_visits": MessageLookupByLibrary.simpleMessage("Visits"),
    "gallery_stats_yearly": MessageLookupByLibrary.simpleMessage("Yearly"),
    "gallery_stats_yesterday": MessageLookupByLibrary.simpleMessage(
      "Yesterday",
    ),
    "gallery_updatable_hint": MessageLookupByLibrary.simpleMessage("Updatable"),
    "gallery_updated_on": m76,
    "glass_effect": MessageLookupByLibrary.simpleMessage("Glass effect"),
    "glass_material": MessageLookupByLibrary.simpleMessage("Glass material"),
    "glass_material_frosted": MessageLookupByLibrary.simpleMessage(
      "Frosted glass",
    ),
    "glass_material_frosted_detail": MessageLookupByLibrary.simpleMessage(
      "Soft blur; better performance",
    ),
    "glass_material_liquid": MessageLookupByLibrary.simpleMessage(
      "Liquid glass",
    ),
    "glass_material_liquid_detail": MessageLookupByLibrary.simpleMessage(
      "Refraction and highlights; uses more power",
    ),
    "glass_system_bar_note": MessageLookupByLibrary.simpleMessage(
      "Vertical tab bars drawn by the system, such as the side bar on the iPhone Duo outer display, always use Liquid Glass.",
    ),
    "global_setting": MessageLookupByLibrary.simpleMessage("Global Setting"),
    "gp_balance": MessageLookupByLibrary.simpleMessage("GP Balance"),
    "gp_insufficient": m77,
    "gray_black": MessageLookupByLibrary.simpleMessage("Graphite"),
    "group": MessageLookupByLibrary.simpleMessage("Group"),
    "groupName": MessageLookupByLibrary.simpleMessage("Group Name"),
    "groupType": MessageLookupByLibrary.simpleMessage("Group Type"),
    "group_management": MessageLookupByLibrary.simpleMessage("Manage Groups"),
    "hide": MessageLookupByLibrary.simpleMessage("Hide"),
    "hide_gallery_thumbnails": MessageLookupByLibrary.simpleMessage(
      "Hide Gallery Thumbnails",
    ),
    "hide_thumbnails": MessageLookupByLibrary.simpleMessage("Hide Thumbnails"),
    "hide_top_bar_on_scroll": MessageLookupByLibrary.simpleMessage(
      "Hide top bar on scroll",
    ),
    "high_resolution_images_limited": MessageLookupByLibrary.simpleMessage(
      "High Resolution Images Limited",
    ),
    "horizontal_thumbnails": MessageLookupByLibrary.simpleMessage(
      "Horizontal Thumbnails",
    ),
    "host": MessageLookupByLibrary.simpleMessage("Host"),
    "hours": MessageLookupByLibrary.simpleMessage("hours"),
    "image_block": MessageLookupByLibrary.simpleMessage("Image Block"),
    "image_download_type": MessageLookupByLibrary.simpleMessage(
      "Download Type",
    ),
    "image_limit_hit_body": MessageLookupByLibrary.simpleMessage(
      "Recovers over time, or spend GP to reset now",
    ),
    "image_limit_hit_title": MessageLookupByLibrary.simpleMessage(
      "Image Limit Reached",
    ),
    "image_limits": MessageLookupByLibrary.simpleMessage("Image Limits"),
    "image_limits_browser_hint": MessageLookupByLibrary.simpleMessage(
      "Opens E-Hentai Home in your browser. Return here to refresh after resetting.",
    ),
    "image_limits_browser_view_hint": MessageLookupByLibrary.simpleMessage(
      "Opens E-Hentai Home in your browser and refreshes automatically when you return.",
    ),
    "image_limits_exhausted": MessageLookupByLibrary.simpleMessage("Exhausted"),
    "image_limits_exhausted_desc": MessageLookupByLibrary.simpleMessage(
      "Standard resolution only for now",
    ),
    "image_limits_hd_locked_caption": MessageLookupByLibrary.simpleMessage(
      "High-resolution images are restricted. Unlock to restore full quality.",
    ),
    "image_limits_hd_restricted_desc": m78,
    "image_limits_hd_restricted_desc_no_cost": MessageLookupByLibrary.simpleMessage(
      "Your current IP is limited to standard resolution (1280x) and recovers over time.",
    ),
    "image_limits_hd_restricted_title": MessageLookupByLibrary.simpleMessage(
      "HD images restricted",
    ),
    "image_limits_ip_unlock_optional": m79,
    "image_limits_ip_unrestricted": MessageLookupByLibrary.simpleMessage(
      "IP-based · Unrestricted",
    ),
    "image_limits_ip_unrestricted_desc": MessageLookupByLibrary.simpleMessage(
      "Your limits are tracked by IP address and shared with other users on the same IP. No restrictions are currently in effect.",
    ),
    "image_limits_near": MessageLookupByLibrary.simpleMessage("Near limit"),
    "image_limits_nothing_to_reset": MessageLookupByLibrary.simpleMessage(
      "Quota is still sufficient, no reset needed",
    ),
    "image_limits_remaining": m80,
    "image_limits_reset_done": MessageLookupByLibrary.simpleMessage(
      "Image limits reset",
    ),
    "image_limits_reset_done_reloading": MessageLookupByLibrary.simpleMessage(
      "Limits reset, reloading this page",
    ),
    "image_limits_reset_failed": MessageLookupByLibrary.simpleMessage(
      "Reset failed, please try again later",
    ),
    "image_limits_return_reading": MessageLookupByLibrary.simpleMessage(
      "Back to Reading",
    ),
    "image_limits_sheet_caption": MessageLookupByLibrary.simpleMessage(
      "Only standard resolution images load when exhausted. Limits recover over time.",
    ),
    "image_limits_submitting": MessageLookupByLibrary.simpleMessage(
      "Resetting…",
    ),
    "image_limits_sync_failed": MessageLookupByLibrary.simpleMessage(
      "Sync failed · Tap to retry",
    ),
    "image_limits_synced_hours_ago": m81,
    "image_limits_synced_just_now": MessageLookupByLibrary.simpleMessage(
      "Updated just now",
    ),
    "image_limits_synced_minutes_ago": m82,
    "image_limits_syncing": MessageLookupByLibrary.simpleMessage("Syncing…"),
    "image_limits_this_cost": MessageLookupByLibrary.simpleMessage(
      "Reset Cost",
    ),
    "image_limits_unlock_cost": m83,
    "image_limits_unlock_cost_label": MessageLookupByLibrary.simpleMessage(
      "Unlock Cost",
    ),
    "image_limits_used": m84,
    "image_limits_verifying": MessageLookupByLibrary.simpleMessage(
      "Verifying…",
    ),
    "image_save_busy": MessageLookupByLibrary.simpleMessage(
      "An image is already being saved.",
    ),
    "image_save_download": MessageLookupByLibrary.simpleMessage(
      "Could not download the image. Please try again.",
    ),
    "image_save_invalid": MessageLookupByLibrary.simpleMessage(
      "The image file is missing, incomplete or invalid.",
    ),
    "image_save_permission": MessageLookupByLibrary.simpleMessage(
      "Photo access was denied. Allow adding photos in system settings. If using LiveContainer, check its photo permission.",
    ),
    "image_save_unsupported": MessageLookupByLibrary.simpleMessage(
      "Photos does not support this image format.",
    ),
    "image_save_write": MessageLookupByLibrary.simpleMessage(
      "Could not write the image to Photos. Please try again.",
    ),
    "img_tr_action_retranslate_gallery": MessageLookupByLibrary.simpleMessage(
      "Retranslate gallery",
    ),
    "img_tr_action_retranslate_page": MessageLookupByLibrary.simpleMessage(
      "Retranslate page",
    ),
    "img_tr_action_settings": MessageLookupByLibrary.simpleMessage(
      "Translation Settings…",
    ),
    "img_tr_action_switch_source": MessageLookupByLibrary.simpleMessage(
      "Switch source",
    ),
    "img_tr_api_confirm_paid": MessageLookupByLibrary.simpleMessage(
      "Confirm before translating",
    ),
    "img_tr_api_confirm_paid_desc": MessageLookupByLibrary.simpleMessage(
      "When on, prompts once per gallery before translating with this paid source. When off, starts translating immediately.",
    ),
    "img_tr_api_edit_title": MessageLookupByLibrary.simpleMessage(
      "Edit Translate API",
    ),
    "img_tr_api_endpoint": MessageLookupByLibrary.simpleMessage("Endpoint URL"),
    "img_tr_api_estimate_per_page": m85,
    "img_tr_api_key": MessageLookupByLibrary.simpleMessage("API Key"),
    "img_tr_api_key_keep_hint": MessageLookupByLibrary.simpleMessage(
      "Leave blank to keep existing",
    ),
    "img_tr_api_key_optional_local_hint": MessageLookupByLibrary.simpleMessage(
      "Optional for local / LAN endpoints",
    ),
    "img_tr_api_kind_custom": MessageLookupByLibrary.simpleMessage("Custom"),
    "img_tr_api_kind_deepl": MessageLookupByLibrary.simpleMessage("DeepL"),
    "img_tr_api_kind_openai": MessageLookupByLibrary.simpleMessage(
      "OpenAI Compatible",
    ),
    "img_tr_api_model": MessageLookupByLibrary.simpleMessage("Model"),
    "img_tr_api_name": MessageLookupByLibrary.simpleMessage("Name"),
    "img_tr_api_price": MessageLookupByLibrary.simpleMessage(
      "Price (CNY / 1K tokens)",
    ),
    "img_tr_api_test": MessageLookupByLibrary.simpleMessage("Test connection"),
    "img_tr_api_test_fail": MessageLookupByLibrary.simpleMessage(
      "Connection failed",
    ),
    "img_tr_api_test_ok": MessageLookupByLibrary.simpleMessage(
      "Connection succeeded",
    ),
    "img_tr_api_testing": MessageLookupByLibrary.simpleMessage("Testing…"),
    "img_tr_api_title": MessageLookupByLibrary.simpleMessage("Add API Source"),
    "img_tr_bili_footer": MessageLookupByLibrary.simpleMessage(
      "Bilibili official free public translation API (no key required). Sends OCR text only and never uploads original images. Experimental service with no SLA; switch or fall back to Google or System Translate if rate-limited or experiencing 504 errors.",
    ),
    "img_tr_bili_model": MessageLookupByLibrary.simpleMessage("Model"),
    "img_tr_bili_model_35b": MessageLookupByLibrary.simpleMessage(
      "Index-Translate-35B-A3B (Larger · Occasional 504)",
    ),
    "img_tr_bili_model_9b": MessageLookupByLibrary.simpleMessage(
      "Index-Translate-9B (Recommended · Faster)",
    ),
    "img_tr_bubble_edit": MessageLookupByLibrary.simpleMessage(
      "Edit translation…",
    ),
    "img_tr_bubble_original_prefix": m86,
    "img_tr_bubble_rerecognize": MessageLookupByLibrary.simpleMessage(
      "Re-recognize text (OCR)",
    ),
    "img_tr_bubble_restore_page": MessageLookupByLibrary.simpleMessage(
      "Restore page source",
    ),
    "img_tr_bubble_retranslate": MessageLookupByLibrary.simpleMessage(
      "Retranslate this bubble",
    ),
    "img_tr_bubble_show_original": MessageLookupByLibrary.simpleMessage(
      "Show original",
    ),
    "img_tr_bubble_show_translation": MessageLookupByLibrary.simpleMessage(
      "Show translation",
    ),
    "img_tr_bubble_switch_source": MessageLookupByLibrary.simpleMessage(
      "Switch source for this bubble",
    ),
    "img_tr_bubble_version_item": m87,
    "img_tr_bubble_version_select": m88,
    "img_tr_button_label": MessageLookupByLibrary.simpleMessage("Translate"),
    "img_tr_coach_subtitle": MessageLookupByLibrary.simpleMessage(
      "Hold and slide onto an item, release to select",
    ),
    "img_tr_coach_title": MessageLookupByLibrary.simpleMessage(
      "Long-press Translate to switch source or retranslate",
    ),
    "img_tr_cost_free": MessageLookupByLibrary.simpleMessage("Free"),
    "img_tr_cost_offline": MessageLookupByLibrary.simpleMessage(
      "Offline · Free",
    ),
    "img_tr_cost_paid": MessageLookupByLibrary.simpleMessage("Paid API"),
    "img_tr_menu_default_source_subtitle": m89,
    "img_tr_menu_disable_gallery": MessageLookupByLibrary.simpleMessage(
      "Turn off translation for this gallery",
    ),
    "img_tr_menu_enable_gallery": MessageLookupByLibrary.simpleMessage(
      "Translate this gallery",
    ),
    "img_tr_menu_pick_source_start": MessageLookupByLibrary.simpleMessage(
      "Pick a source to start translating",
    ),
    "img_tr_menu_sources_header": MessageLookupByLibrary.simpleMessage(
      "Sources · Switch anytime, cached results stay",
    ),
    "img_tr_notice_cloud_ocr": MessageLookupByLibrary.simpleMessage(
      "On-device recognition is slow. Switch to Cloud Recognition in settings?",
    ),
    "img_tr_notice_confirm_paid": m90,
    "img_tr_notice_confirm_paid_enable": m91,
    "img_tr_notice_confirm_paid_enable_unknown": m92,
    "img_tr_notice_confirm_paid_unknown": MessageLookupByLibrary.simpleMessage(
      "Retranslate the whole gallery with a paid API?",
    ),
    "img_tr_notice_continue_translate": MessageLookupByLibrary.simpleMessage(
      "Continue",
    ),
    "img_tr_notice_download": MessageLookupByLibrary.simpleMessage("Download"),
    "img_tr_notice_lang_pack": m93,
    "img_tr_notice_model_required": m94,
    "img_tr_notice_recog_failed": m95,
    "img_tr_notice_retry": MessageLookupByLibrary.simpleMessage("Retry"),
    "img_tr_notice_source_failed": m96,
    "img_tr_notice_switch_action": m97,
    "img_tr_notice_switch_reason": m98,
    "img_tr_notice_switch_source": MessageLookupByLibrary.simpleMessage(
      "Source unavailable or rate-limited",
    ),
    "img_tr_notice_use_free_source": m99,
    "img_tr_off": MessageLookupByLibrary.simpleMessage("Off"),
    "img_tr_pack_downloading": MessageLookupByLibrary.simpleMessage(
      "Downloading language pack…",
    ),
    "img_tr_pack_missing": MessageLookupByLibrary.simpleMessage(
      "Download language pack",
    ),
    "img_tr_pack_ready": MessageLookupByLibrary.simpleMessage(
      "Language pack downloaded",
    ),
    "img_tr_pack_unsupported": MessageLookupByLibrary.simpleMessage(
      "Not supported on this device",
    ),
    "img_tr_phase_detecting": MessageLookupByLibrary.simpleMessage(
      "Detecting text",
    ),
    "img_tr_phase_failed": MessageLookupByLibrary.simpleMessage(
      "Translation failed",
    ),
    "img_tr_phase_model": MessageLookupByLibrary.simpleMessage(
      "Preparing models…",
    ),
    "img_tr_phase_queued": MessageLookupByLibrary.simpleMessage("Queued"),
    "img_tr_phase_ready": MessageLookupByLibrary.simpleMessage("Translated"),
    "img_tr_phase_recognizing": MessageLookupByLibrary.simpleMessage(
      "Recognizing text",
    ),
    "img_tr_phase_rendering": MessageLookupByLibrary.simpleMessage(
      "Typesetting",
    ),
    "img_tr_phase_translating": MessageLookupByLibrary.simpleMessage(
      "Translating…",
    ),
    "img_tr_semantic_off": MessageLookupByLibrary.simpleMessage("Off"),
    "img_tr_semantic_on": MessageLookupByLibrary.simpleMessage("On"),
    "img_tr_semantic_on_progress": m100,
    "img_tr_service_unavailable": MessageLookupByLibrary.simpleMessage(
      "Image translation service is not initialized yet.",
    ),
    "img_tr_set_add_api": MessageLookupByLibrary.simpleMessage(
      "Add API source…",
    ),
    "img_tr_set_cache": MessageLookupByLibrary.simpleMessage(
      "Translation cache",
    ),
    "img_tr_set_cache_30d": MessageLookupByLibrary.simpleMessage("30 days"),
    "img_tr_set_cache_7d": MessageLookupByLibrary.simpleMessage("7 days"),
    "img_tr_set_cache_clear": MessageLookupByLibrary.simpleMessage(
      "Clear all translation cache",
    ),
    "img_tr_set_cache_forever": MessageLookupByLibrary.simpleMessage("Forever"),
    "img_tr_set_cache_retention": MessageLookupByLibrary.simpleMessage(
      "Keep cache for",
    ),
    "img_tr_set_cache_summary": m101,
    "img_tr_set_default_badge": MessageLookupByLibrary.simpleMessage("Default"),
    "img_tr_set_fallback_on_timeout": MessageLookupByLibrary.simpleMessage(
      "Auto-switch fallback on timeout",
    ),
    "img_tr_set_font": MessageLookupByLibrary.simpleMessage("Font"),
    "img_tr_set_font_kai": MessageLookupByLibrary.simpleMessage("Kai / Script"),
    "img_tr_set_font_size": MessageLookupByLibrary.simpleMessage("Font size"),
    "img_tr_set_font_size_bubble": MessageLookupByLibrary.simpleMessage(
      "Adapt per bubble",
    ),
    "img_tr_set_font_size_page": MessageLookupByLibrary.simpleMessage(
      "Unify across page",
    ),
    "img_tr_set_font_song": MessageLookupByLibrary.simpleMessage(
      "Song / Serif",
    ),
    "img_tr_set_font_system": MessageLookupByLibrary.simpleMessage(
      "System Sans",
    ),
    "img_tr_set_free_text": MessageLookupByLibrary.simpleMessage(
      "Out-of-bubble Text",
    ),
    "img_tr_set_free_text_all": MessageLookupByLibrary.simpleMessage(
      "All (incl. SFX)",
    ),
    "img_tr_set_free_text_dialogue": MessageLookupByLibrary.simpleMessage(
      "Dialogue & narration",
    ),
    "img_tr_set_free_text_off": MessageLookupByLibrary.simpleMessage("Off"),
    "img_tr_set_horizontal": MessageLookupByLibrary.simpleMessage(
      "Horizontal text",
    ),
    "img_tr_set_horizontal_follow": MessageLookupByLibrary.simpleMessage(
      "Follow original",
    ),
    "img_tr_set_horizontal_h": MessageLookupByLibrary.simpleMessage(
      "Always horizontal",
    ),
    "img_tr_set_horizontal_v": MessageLookupByLibrary.simpleMessage(
      "Always vertical",
    ),
    "img_tr_set_low_power": MessageLookupByLibrary.simpleMessage(
      "Pause in Low Power Mode",
    ),
    "img_tr_set_models": MessageLookupByLibrary.simpleMessage(
      "Recognition models",
    ),
    "img_tr_set_models_delete": MessageLookupByLibrary.simpleMessage(
      "Delete models",
    ),
    "img_tr_set_models_desc": MessageLookupByLibrary.simpleMessage(
      "On-device bubble detection & Japanese OCR models. Required before using System or Google Translate.",
    ),
    "img_tr_set_models_details": MessageLookupByLibrary.simpleMessage(
      "Model Files & Licenses",
    ),
    "img_tr_set_models_download_now": MessageLookupByLibrary.simpleMessage(
      "Download Now",
    ),
    "img_tr_set_models_failed_badge": MessageLookupByLibrary.simpleMessage(
      "Download failed",
    ),
    "img_tr_set_models_not_downloaded": MessageLookupByLibrary.simpleMessage(
      "Not downloaded",
    ),
    "img_tr_set_models_ready": MessageLookupByLibrary.simpleMessage("Ready"),
    "img_tr_set_models_ready_badge": MessageLookupByLibrary.simpleMessage(
      "Ready · ~127 MB",
    ),
    "img_tr_set_models_required_badge": MessageLookupByLibrary.simpleMessage(
      "Not downloaded · Required",
    ),
    "img_tr_set_models_section_header": MessageLookupByLibrary.simpleMessage(
      "Recognition Models (Required · ~127 MB)",
    ),
    "img_tr_set_on_error": MessageLookupByLibrary.simpleMessage(
      "When a source fails",
    ),
    "img_tr_set_on_error_ask": MessageLookupByLibrary.simpleMessage(
      "Ask me to switch",
    ),
    "img_tr_set_on_error_free": MessageLookupByLibrary.simpleMessage(
      "Auto-switch to next free source",
    ),
    "img_tr_set_on_open": MessageLookupByLibrary.simpleMessage(
      "When opening a gallery",
    ),
    "img_tr_set_on_open_auto": MessageLookupByLibrary.simpleMessage(
      "Auto-translate non-target language",
    ),
    "img_tr_set_on_open_footer": MessageLookupByLibrary.simpleMessage(
      "Auto-translate only uses on-device or free sources and never invokes paid APIs automatically.",
    ),
    "img_tr_set_on_open_original": MessageLookupByLibrary.simpleMessage(
      "Always show original first",
    ),
    "img_tr_set_on_open_remember": MessageLookupByLibrary.simpleMessage(
      "Remember per gallery",
    ),
    "img_tr_set_prefetch_ahead": MessageLookupByLibrary.simpleMessage(
      "Pages ahead",
    ),
    "img_tr_set_prefetch_auto": MessageLookupByLibrary.simpleMessage("Auto"),
    "img_tr_set_prefetch_footer": MessageLookupByLibrary.simpleMessage(
      "When paused, only the currently visible page is translated.",
    ),
    "img_tr_set_prefetch_header": MessageLookupByLibrary.simpleMessage(
      "Pre-translation",
    ),
    "img_tr_set_prefetch_pages": m102,
    "img_tr_set_preview_hold": MessageLookupByLibrary.simpleMessage(
      "Hold to peek original",
    ),
    "img_tr_set_preview_original": MessageLookupByLibrary.simpleMessage(
      "Original",
    ),
    "img_tr_set_privacy_footer": MessageLookupByLibrary.simpleMessage(
      "On-device translation and recognition work completely offline. Online sources only receive recognized text, not images.",
    ),
    "img_tr_set_recog_cloud": MessageLookupByLibrary.simpleMessage(
      "Cloud recognition",
    ),
    "img_tr_set_recog_cloud_warning": MessageLookupByLibrary.simpleMessage(
      "Warning: Full-page images will be uploaded when Cloud recognition is selected.",
    ),
    "img_tr_set_recog_header": MessageLookupByLibrary.simpleMessage(
      "Recognition & Storage",
    ),
    "img_tr_set_recog_mode": MessageLookupByLibrary.simpleMessage(
      "Recognition mode",
    ),
    "img_tr_set_recog_on_device": MessageLookupByLibrary.simpleMessage(
      "On-device",
    ),
    "img_tr_set_sfx": MessageLookupByLibrary.simpleMessage(
      "Sound effects (SFX)",
    ),
    "img_tr_set_sfx_keep": MessageLookupByLibrary.simpleMessage(
      "Keep original",
    ),
    "img_tr_set_show_button": MessageLookupByLibrary.simpleMessage(
      "Show Translate button in reader",
    ),
    "img_tr_set_show_button_footer": MessageLookupByLibrary.simpleMessage(
      "When off, the Translate button is hidden and recognition models will not download.",
    ),
    "img_tr_set_sources_footer": MessageLookupByLibrary.simpleMessage(
      "Drag to reorder. The first source is the default (built-in sources cannot be deleted). Long-press Translate while reading to switch anytime.",
    ),
    "img_tr_set_sources_header": MessageLookupByLibrary.simpleMessage(
      "Translation Sources",
    ),
    "img_tr_set_storage_header": MessageLookupByLibrary.simpleMessage(
      "Storage",
    ),
    "img_tr_set_target_lang": MessageLookupByLibrary.simpleMessage(
      "Translate to",
    ),
    "img_tr_set_test_translate": MessageLookupByLibrary.simpleMessage(
      "Test Translation",
    ),
    "img_tr_set_test_translate_fail": m103,
    "img_tr_set_test_translate_ok": m104,
    "img_tr_set_timeout": MessageLookupByLibrary.simpleMessage(
      "Request timeout",
    ),
    "img_tr_set_timeout_footer": MessageLookupByLibrary.simpleMessage(
      "Increase the timeout or choose Unlimited for slower high-quality APIs. When auto-switch on timeout is off, timeouts only prompt to retry without leaving your chosen source.",
    ),
    "img_tr_set_timeout_seconds": m105,
    "img_tr_set_timeout_unlimited": MessageLookupByLibrary.simpleMessage(
      "Unlimited (wait forever)",
    ),
    "img_tr_set_timeout_unlimited_footer": MessageLookupByLibrary.simpleMessage(
      "Timeout is set to Unlimited; requests wait until the server responds and timeout fallback is disabled.",
    ),
    "img_tr_set_typeset_header": MessageLookupByLibrary.simpleMessage(
      "Typesetting",
    ),
    "img_tr_set_wifi_only": MessageLookupByLibrary.simpleMessage(
      "Pre-translate on Wi-Fi only",
    ),
    "img_tr_status_cached": MessageLookupByLibrary.simpleMessage(
      "Cached for this page · instant switch",
    ),
    "img_tr_status_current_default": MessageLookupByLibrary.simpleMessage(
      "Current default",
    ),
    "img_tr_status_failed_retry": MessageLookupByLibrary.simpleMessage(
      "Failed on this page · tap to retry",
    ),
    "img_tr_status_not_yet": MessageLookupByLibrary.simpleMessage(
      "Not translated yet",
    ),
    "img_tr_status_showing": MessageLookupByLibrary.simpleMessage("Showing"),
    "img_tr_status_translating_page": MessageLookupByLibrary.simpleMessage(
      "Translating this page…",
    ),
    "img_tr_title": MessageLookupByLibrary.simpleMessage("Image Translation"),
    "import_app_data": MessageLookupByLibrary.simpleMessage("Import App Data"),
    "import_app_data_summary": MessageLookupByLibrary.simpleMessage(
      "Import App Data From Backup File, need restart app",
    ),
    "import_export": MessageLookupByLibrary.simpleMessage("Import and export"),
    "incremental_update_added": MessageLookupByLibrary.simpleMessage("Added"),
    "incremental_update_added_pages": m106,
    "incremental_update_all_reused": MessageLookupByLibrary.simpleMessage(
      "All pages reused locally",
    ),
    "incremental_update_applying": MessageLookupByLibrary.simpleMessage(
      "Applying update…",
    ),
    "incremental_update_cannot_reuse": MessageLookupByLibrary.simpleMessage(
      "Cannot reuse",
    ),
    "incremental_update_compare_failed": MessageLookupByLibrary.simpleMessage(
      "Failed to compare newer version",
    ),
    "incremental_update_comparing": MessageLookupByLibrary.simpleMessage(
      "Comparing newer pages…",
    ),
    "incremental_update_completed_locally": m107,
    "incremental_update_entry": MessageLookupByLibrary.simpleMessage(
      "Incremental update downloaded gallery",
    ),
    "incremental_update_mode_inplace": MessageLookupByLibrary.simpleMessage(
      "Replace",
    ),
    "incremental_update_mode_inplace_desc": MessageLookupByLibrary.simpleMessage(
      "Replaces the old folder with the newer version and maps your reading position.",
    ),
    "incremental_update_mode_new": MessageLookupByLibrary.simpleMessage(
      "Keep as new task",
    ),
    "incremental_update_mode_new_desc": MessageLookupByLibrary.simpleMessage(
      "Creates a new task reusing unchanged pages while keeping the old version.",
    ),
    "incremental_update_mode_new_saf_desc": MessageLookupByLibrary.simpleMessage(
      "Downloads the newer version as a new task while keeping the old version.",
    ),
    "incremental_update_need_download": m108,
    "incremental_update_old_version": MessageLookupByLibrary.simpleMessage(
      "Old Version",
    ),
    "incremental_update_replaced_approx": m109,
    "incremental_update_reused": MessageLookupByLibrary.simpleMessage("Reused"),
    "incremental_update_reused_pages": m110,
    "incremental_update_saf_inplace_unsupported":
        MessageLookupByLibrary.simpleMessage(
          "SAF storage does not support local reuse or in-place upgrade; all pages will be downloaded as a new task.",
        ),
    "incremental_update_saf_short_note": MessageLookupByLibrary.simpleMessage(
      "Current SAF storage cannot reuse local files",
    ),
    "incremental_update_start": MessageLookupByLibrary.simpleMessage(
      "Start Update",
    ),
    "incremental_update_start_reuse_only": MessageLookupByLibrary.simpleMessage(
      "Complete Update Now",
    ),
    "incremental_update_start_saf_full": MessageLookupByLibrary.simpleMessage(
      "Download Full New Version",
    ),
    "incremental_update_started": m111,
    "incremental_update_subtitle": MessageLookupByLibrary.simpleMessage(
      "Reuse unchanged local pages",
    ),
    "incremental_update_target_version": MessageLookupByLibrary.simpleMessage(
      "Target version",
    ),
    "incremental_update_title": MessageLookupByLibrary.simpleMessage(
      "Update Downloaded Gallery",
    ),
    "incremental_update_to_latest": MessageLookupByLibrary.simpleMessage(
      "Update to Latest",
    ),
    "incremental_update_total_pages": m112,
    "incremental_update_view_newer": MessageLookupByLibrary.simpleMessage(
      "View Newer Details",
    ),
    "inner_display": MessageLookupByLibrary.simpleMessage("Inner Display"),
    "input_empty": MessageLookupByLibrary.simpleMessage("Input empty"),
    "input_error": MessageLookupByLibrary.simpleMessage("Input error"),
    "instantly": MessageLookupByLibrary.simpleMessage("Instantly"),
    "ios_bg_download": MessageLookupByLibrary.simpleMessage(
      "Background download",
    ),
    "ios_bg_download_complete_multi": m113,
    "ios_bg_download_complete_single": m114,
    "ios_bg_download_complete_title": MessageLookupByLibrary.simpleMessage(
      "Download complete",
    ),
    "ios_bg_download_multi_title": m115,
    "ios_bg_download_notify": MessageLookupByLibrary.simpleMessage(
      "Completion notification",
    ),
    "ios_bg_download_notify_subtitle": MessageLookupByLibrary.simpleMessage(
      "Send a local notification when background downloads finish",
    ),
    "ios_bg_download_progress_pages": m116,
    "ios_bg_download_subtitle": MessageLookupByLibrary.simpleMessage(
      "Keep gallery downloads running in the background without interrupting music playback",
    ),
    "japanese_title": MessageLookupByLibrary.simpleMessage("Japanese Title"),
    "japanese_title_in_gallery": MessageLookupByLibrary.simpleMessage(
      "Japanese Title in Gallery",
    ),
    "japanese_title_in_gallery_summary": MessageLookupByLibrary.simpleMessage(
      "Japanese title only applies to the gallery page",
    ),
    "jump_next": MessageLookupByLibrary.simpleMessage("Next"),
    "jump_or_seek": MessageLookupByLibrary.simpleMessage("Jump or Seek"),
    "jump_prev": MessageLookupByLibrary.simpleMessage("Prev"),
    "jump_to_page": MessageLookupByLibrary.simpleMessage("Jump to Page"),
    "landscape": MessageLookupByLibrary.simpleMessage("Landscape"),
    "language": MessageLookupByLibrary.simpleMessage("Language"),
    "last_favorites": MessageLookupByLibrary.simpleMessage(
      "Last Favorites, long press to manually select",
    ),
    "latest_version": MessageLookupByLibrary.simpleMessage("Latest version"),
    "layout": MessageLookupByLibrary.simpleMessage("Layout"),
    "left_to_right": MessageLookupByLibrary.simpleMessage("Left to right"),
    "license": MessageLookupByLibrary.simpleMessage("License"),
    "light": MessageLookupByLibrary.simpleMessage("Ligth"),
    "link_redirect": MessageLookupByLibrary.simpleMessage("Link redirect"),
    "link_redirect_summary": MessageLookupByLibrary.simpleMessage(
      "Redirecting gallery links to selected sites",
    ),
    "liquid_glass_description": MessageLookupByLibrary.simpleMessage(
      "Use glass for navigation bars, tab bars, buttons and menus. Frosted glass uses less power and scrolls more smoothly.",
    ),
    "liquid_glass_inline": MessageLookupByLibrary.simpleMessage("Compact row"),
    "liquid_glass_inline_detail": MessageLookupByLibrary.simpleMessage(
      "Actions and categories share one row",
    ),
    "liquid_glass_top_layout": MessageLookupByLibrary.simpleMessage(
      "Top category layout",
    ),
    "liquid_glass_two_row": MessageLookupByLibrary.simpleMessage(
      "Two rows (default)",
    ),
    "liquid_glass_two_row_detail": MessageLookupByLibrary.simpleMessage(
      "Actions and categories on separate rows",
    ),
    "list_load_more_fail": MessageLookupByLibrary.simpleMessage(
      "Load failed, tap to retry",
    ),
    "list_mode": MessageLookupByLibrary.simpleMessage("List Mode"),
    "listmode_grid": MessageLookupByLibrary.simpleMessage("Grid"),
    "listmode_grid_tags": MessageLookupByLibrary.simpleMessage("Grid - Tags"),
    "listmode_medium": MessageLookupByLibrary.simpleMessage("List - Medium"),
    "listmode_small": MessageLookupByLibrary.simpleMessage("List - Small"),
    "listmode_waterfall": MessageLookupByLibrary.simpleMessage("Waterfall"),
    "listmode_waterfall_large": MessageLookupByLibrary.simpleMessage(
      "WaterfallFlow - Large",
    ),
    "loading": MessageLookupByLibrary.simpleMessage("Loading"),
    "local_favorite": MessageLookupByLibrary.simpleMessage("Local Favorites"),
    "login": MessageLookupByLibrary.simpleMessage("Sign"),
    "login_web": MessageLookupByLibrary.simpleMessage("Sign in on the Web"),
    "max_history": MessageLookupByLibrary.simpleMessage("Maximum History"),
    "min": MessageLookupByLibrary.simpleMessage("min"),
    "model": m117,
    "more_actions": MessageLookupByLibrary.simpleMessage("More"),
    "more_thumbnails": MessageLookupByLibrary.simpleMessage("More Thumbnails"),
    "multi_download": MessageLookupByLibrary.simpleMessage("Multi download"),
    "mytags_on_website": MessageLookupByLibrary.simpleMessage(
      "My Tags on Website",
    ),
    "native_http_client_adapter": MessageLookupByLibrary.simpleMessage(
      "Native HTTP Client Adapter",
    ),
    "never": MessageLookupByLibrary.simpleMessage("Never"),
    "newGroup": MessageLookupByLibrary.simpleMessage("New Group"),
    "newText": MessageLookupByLibrary.simpleMessage("New Text"),
    "new_comment": MessageLookupByLibrary.simpleMessage("New comment"),
    "no": MessageLookupByLibrary.simpleMessage("No"),
    "no_limit": MessageLookupByLibrary.simpleMessage("No Limit"),
    "no_more_thumbnails": MessageLookupByLibrary.simpleMessage(
      "No more Thumbnails",
    ),
    "notFav": MessageLookupByLibrary.simpleMessage("Not Favorited"),
    "not_login": MessageLookupByLibrary.simpleMessage("Not Login"),
    "off": MessageLookupByLibrary.simpleMessage("Off"),
    "ok": MessageLookupByLibrary.simpleMessage("OK"),
    "on": MessageLookupByLibrary.simpleMessage("On"),
    "one_step_favorite": MessageLookupByLibrary.simpleMessage(
      "One Step Favorite",
    ),
    "one_step_favorite_desc": MessageLookupByLibrary.simpleMessage(
      "Quickly add gallery to favorite, short press to save to the last selected favorite, long press to display the favorite dialog.",
    ),
    "open_supported_links": MessageLookupByLibrary.simpleMessage(
      "Open supported links",
    ),
    "open_supported_links_summary": MessageLookupByLibrary.simpleMessage(
      "Starting with Android 12, apps can only be used as web link handling apps if they are approved. Otherwise it will be processed using the default browser. You can manually approve it here",
    ),
    "open_with_other_apps": MessageLookupByLibrary.simpleMessage(
      "Open with other apps",
    ),
    "orientation_auto": MessageLookupByLibrary.simpleMessage("Auto"),
    "orientation_landscapeLeft": MessageLookupByLibrary.simpleMessage(
      "Landscape left",
    ),
    "orientation_landscapeRight": MessageLookupByLibrary.simpleMessage(
      "Landscape right",
    ),
    "orientation_portraitUp": MessageLookupByLibrary.simpleMessage(
      "Portrait up",
    ),
    "orientation_system": MessageLookupByLibrary.simpleMessage("Follow system"),
    "original_image": MessageLookupByLibrary.simpleMessage("Original"),
    "outer_display": MessageLookupByLibrary.simpleMessage("Outer Display"),
    "p_Archiver": MessageLookupByLibrary.simpleMessage("Archiver"),
    "p_Download": MessageLookupByLibrary.simpleMessage("Download"),
    "p_Rate": MessageLookupByLibrary.simpleMessage("Rate"),
    "p_Similar": MessageLookupByLibrary.simpleMessage("Similar"),
    "p_Torrent": MessageLookupByLibrary.simpleMessage("Torrent"),
    "page_count": m118,
    "page_range": MessageLookupByLibrary.simpleMessage("Page range"),
    "page_range_error": MessageLookupByLibrary.simpleMessage(
      "Page range error",
    ),
    "page_view_type": MessageLookupByLibrary.simpleMessage("Page View Type"),
    "passwd": MessageLookupByLibrary.simpleMessage("Password"),
    "paused": MessageLookupByLibrary.simpleMessage("Paused"),
    "phash_block_list": MessageLookupByLibrary.simpleMessage(
      "Perceptual Hash Block List",
    ),
    "phash_check": MessageLookupByLibrary.simpleMessage(
      "Perceptual Hash Check (Block similar images)",
    ),
    "pls_i_passwd": MessageLookupByLibrary.simpleMessage(
      "Please enter your password",
    ),
    "pls_i_username": MessageLookupByLibrary.simpleMessage(
      "Please enter user name",
    ),
    "port": MessageLookupByLibrary.simpleMessage("Port"),
    "portrait": MessageLookupByLibrary.simpleMessage("Portrait"),
    "preload_image": MessageLookupByLibrary.simpleMessage("Preload Image"),
    "processing": MessageLookupByLibrary.simpleMessage("Processing"),
    "proxy": MessageLookupByLibrary.simpleMessage("Proxy"),
    "proxy_type": MessageLookupByLibrary.simpleMessage("Proxy Type"),
    "pure_black": MessageLookupByLibrary.simpleMessage("Pure black"),
    "quick_search": MessageLookupByLibrary.simpleMessage("Quick search"),
    "ranking_period": MessageLookupByLibrary.simpleMessage("Ranking Period"),
    "read": MessageLookupByLibrary.simpleMessage("Read"),
    "read_from_clipboard": MessageLookupByLibrary.simpleMessage(
      "Read from clipboard",
    ),
    "read_setting": MessageLookupByLibrary.simpleMessage("Read setting"),
    "read_view_compatible_mode": MessageLookupByLibrary.simpleMessage(
      "Compatible Mode",
    ),
    "reader_auto_read": MessageLookupByLibrary.simpleMessage("Auto Page Turn"),
    "reader_auto_read_interval": MessageLookupByLibrary.simpleMessage(
      "Page Interval",
    ),
    "reader_custom_interval": MessageLookupByLibrary.simpleMessage("Custom…"),
    "reader_double_even_left": MessageLookupByLibrary.simpleMessage(
      "Two Pages (Even on Left)",
    ),
    "reader_double_odd_left": MessageLookupByLibrary.simpleMessage(
      "Two Pages (Odd on Left)",
    ),
    "reader_double_page": MessageLookupByLibrary.simpleMessage("Double"),
    "reader_fill_footer": MessageLookupByLibrary.simpleMessage(
      "Hides the status bar and system symbols while reading in that orientation, and lets images ignore the safe area",
    ),
    "reader_fill_landscape": MessageLookupByLibrary.simpleMessage(
      "Fill screen in landscape",
    ),
    "reader_fill_portrait": MessageLookupByLibrary.simpleMessage(
      "Fill screen in portrait",
    ),
    "reader_interval_seconds": m119,
    "reader_next_page": MessageLookupByLibrary.simpleMessage("Next page"),
    "reader_page_layout": MessageLookupByLibrary.simpleMessage("Page Layout"),
    "reader_page_of": m120,
    "reader_previous_page": MessageLookupByLibrary.simpleMessage(
      "Previous page",
    ),
    "reader_single_page": MessageLookupByLibrary.simpleMessage("Single Page"),
    "reader_surface_standard": MessageLookupByLibrary.simpleMessage("Standard"),
    "reader_surface_tabletop": MessageLookupByLibrary.simpleMessage("Tabletop"),
    "reader_turn_page": MessageLookupByLibrary.simpleMessage("Turn page"),
    "reader_vertical": MessageLookupByLibrary.simpleMessage("Vertical"),
    "reading_direction": MessageLookupByLibrary.simpleMessage(
      "Reading direction",
    ),
    "rebuild_tasks_data": MessageLookupByLibrary.simpleMessage(
      "Rebuild tasks data",
    ),
    "redirect_thumb_link": MessageLookupByLibrary.simpleMessage(
      "Redirect Thumb Link",
    ),
    "redirect_thumb_link_summary": MessageLookupByLibrary.simpleMessage(
      "Redirect Thumb Link To ehgt.org",
    ),
    "redownload": MessageLookupByLibrary.simpleMessage("Redownload"),
    "refresh_igneous": MessageLookupByLibrary.simpleMessage("Refresh Igneous"),
    "regex": MessageLookupByLibrary.simpleMessage("Regex"),
    "regex_format_error": MessageLookupByLibrary.simpleMessage(
      "Regex format error",
    ),
    "reload": MessageLookupByLibrary.simpleMessage("Reload"),
    "reload_image": MessageLookupByLibrary.simpleMessage("Reload image"),
    "remove_all": MessageLookupByLibrary.simpleMessage("Remove all"),
    "remove_from_favorites": MessageLookupByLibrary.simpleMessage(
      "Remove from favorites",
    ),
    "reply_to_comment": MessageLookupByLibrary.simpleMessage("Reply"),
    "resample_image": MessageLookupByLibrary.simpleMessage("Resample"),
    "reset_cost": MessageLookupByLibrary.simpleMessage("Reset Cost"),
    "reset_image_limits_ellipsis": MessageLookupByLibrary.simpleMessage(
      "Reset Limits…",
    ),
    "reset_image_limits_for": m121,
    "reset_in_browser": MessageLookupByLibrary.simpleMessage(
      "Reset in Browser",
    ),
    "reset_irreversible": MessageLookupByLibrary.simpleMessage(
      "This action cannot be undone. The current page will reload immediately.",
    ),
    "restore_tasks_data": MessageLookupByLibrary.simpleMessage(
      "Restore tasks data",
    ),
    "retry": MessageLookupByLibrary.simpleMessage("Retry"),
    "right_to_left": MessageLookupByLibrary.simpleMessage("Right to left"),
    "s_Advanced_Options": MessageLookupByLibrary.simpleMessage(
      "Advanced Options",
    ),
    "s_Between": MessageLookupByLibrary.simpleMessage("Between"),
    "s_Disable_default_filters": MessageLookupByLibrary.simpleMessage(
      "Disable default filters",
    ),
    "s_Minimum_Rating": MessageLookupByLibrary.simpleMessage("Minimum Rating"),
    "s_Only_Show_Galleries_With_Torrents": MessageLookupByLibrary.simpleMessage(
      "Only Show Galleries With Torrents",
    ),
    "s_Search_Downvoted_Tags": MessageLookupByLibrary.simpleMessage(
      "Search Downvoted Tags",
    ),
    "s_Search_Fav_Name": MessageLookupByLibrary.simpleMessage("Search Name"),
    "s_Search_Fav_Note": MessageLookupByLibrary.simpleMessage("Search Note"),
    "s_Search_Fav_Tags": MessageLookupByLibrary.simpleMessage("Search Tags"),
    "s_Search_Gallery_Description": MessageLookupByLibrary.simpleMessage(
      "Search Gallery Description",
    ),
    "s_Search_Gallery_Name": MessageLookupByLibrary.simpleMessage(
      "Search Gallery Name",
    ),
    "s_Search_Gallery_Tags": MessageLookupByLibrary.simpleMessage(
      "Search Gallery Tags",
    ),
    "s_Search_Low_Power_Tags": MessageLookupByLibrary.simpleMessage(
      "Search Low-Power Tags",
    ),
    "s_Search_Torrent_Filenames": MessageLookupByLibrary.simpleMessage(
      "Search Torrent Filenames",
    ),
    "s_Show_Expunged_Galleries": MessageLookupByLibrary.simpleMessage(
      "Show Expunged Galleries",
    ),
    "s_and": MessageLookupByLibrary.simpleMessage("and"),
    "s_pages": MessageLookupByLibrary.simpleMessage("pages"),
    "s_stars": m122,
    "save": MessageLookupByLibrary.simpleMessage("Save"),
    "save_current_image": MessageLookupByLibrary.simpleMessage(
      "Save current image",
    ),
    "save_into_album": MessageLookupByLibrary.simpleMessage(
      "Save into the album",
    ),
    "save_original_image": MessageLookupByLibrary.simpleMessage(
      "Save original image",
    ),
    "saved_successfully": MessageLookupByLibrary.simpleMessage(
      "Saved successfully",
    ),
    "screen_orientation": MessageLookupByLibrary.simpleMessage(
      "Screen orientation",
    ),
    "search": MessageLookupByLibrary.simpleMessage("Search"),
    "searchTexts": MessageLookupByLibrary.simpleMessage("Search texts"),
    "search_by_image": MessageLookupByLibrary.simpleMessage("Search by image"),
    "search_fallback_keyword_action": m123,
    "search_fallback_keyword_hint": MessageLookupByLibrary.simpleMessage(
      "Replaces the search query and runs a new search",
    ),
    "search_history": MessageLookupByLibrary.simpleMessage("Search history"),
    "search_tag_empty_subtitle": m124,
    "search_tag_empty_title": MessageLookupByLibrary.simpleMessage(
      "No matching tag results",
    ),
    "search_title": MessageLookupByLibrary.simpleMessage("Search Title"),
    "search_type": MessageLookupByLibrary.simpleMessage("Search type"),
    "second": MessageLookupByLibrary.simpleMessage("second"),
    "security": MessageLookupByLibrary.simpleMessage("Security"),
    "security_blurredInRecentTasks": MessageLookupByLibrary.simpleMessage(
      "Blurring in recent tasks",
    ),
    "see_all": MessageLookupByLibrary.simpleMessage("See All"),
    "setting_group_browse": MessageLookupByLibrary.simpleMessage("Browsing"),
    "setting_group_content": MessageLookupByLibrary.simpleMessage("Content"),
    "setting_group_system": MessageLookupByLibrary.simpleMessage("System"),
    "setting_on_website": MessageLookupByLibrary.simpleMessage(
      "Setting on Website",
    ),
    "setting_site": MessageLookupByLibrary.simpleMessage("Site"),
    "share": MessageLookupByLibrary.simpleMessage("Share"),
    "share_image": MessageLookupByLibrary.simpleMessage("Share image"),
    "show_comment_avatar": MessageLookupByLibrary.simpleMessage(
      "Show comment avatar",
    ),
    "show_comments": MessageLookupByLibrary.simpleMessage("Show Comments"),
    "show_english_title": MessageLookupByLibrary.simpleMessage(
      "Show English Title",
    ),
    "show_filter": MessageLookupByLibrary.simpleMessage("Show filter"),
    "show_gallery_tags": MessageLookupByLibrary.simpleMessage(
      "Show Gallery Tags",
    ),
    "show_japanese_title": MessageLookupByLibrary.simpleMessage(
      "Show Japanese Title",
    ),
    "show_jpn_title": MessageLookupByLibrary.simpleMessage(
      "Show Japanese Title",
    ),
    "show_only_uploader_comment": MessageLookupByLibrary.simpleMessage(
      "Show Only Uploader Comment",
    ),
    "show_page_interval": MessageLookupByLibrary.simpleMessage(
      "Show page interval",
    ),
    "sidebar_library": MessageLookupByLibrary.simpleMessage("Library"),
    "skip": MessageLookupByLibrary.simpleMessage("Skip"),
    "slide_out_page": MessageLookupByLibrary.simpleMessage("Slide Out Page"),
    "sni_add_custom_doh": MessageLookupByLibrary.simpleMessage(
      "Add Custom DoH Server",
    ),
    "sni_add_custom_doh_bootstrap": MessageLookupByLibrary.simpleMessage(
      "Bootstrap IP (optional, comma-separated)",
    ),
    "sni_add_custom_doh_name": MessageLookupByLibrary.simpleMessage(
      "Name (optional)",
    ),
    "sni_add_custom_doh_url": MessageLookupByLibrary.simpleMessage(
      "DoH URL (https://...)",
    ),
    "sni_bypass": MessageLookupByLibrary.simpleMessage("Direct Connection"),
    "sni_conflict_desc": MessageLookupByLibrary.simpleMessage(
      "Your traffic appears routed by Surge / VPN. Direct bypass may conflict or fail.",
    ),
    "sni_conflict_title": MessageLookupByLibrary.simpleMessage(
      "System proxy or Fake-IP tunnel detected",
    ),
    "sni_custom_hosts_footer": MessageLookupByLibrary.simpleMessage(
      "Manual sync fetches the daily verified DoH server list and fallback IPs from the repository.",
    ),
    "sni_diag_eh_nodes": MessageLookupByLibrary.simpleMessage("E-Hentai Nodes"),
    "sni_diag_retest": MessageLookupByLibrary.simpleMessage("Retest"),
    "sni_diag_section": MessageLookupByLibrary.simpleMessage(
      "Connectivity Diagnostics",
    ),
    "sni_diag_summary_ok": m125,
    "sni_diag_tap_to_test": MessageLookupByLibrary.simpleMessage("Tap to test"),
    "sni_doh_auto": MessageLookupByLibrary.simpleMessage("Automatic"),
    "sni_doh_auto_selected": m126,
    "sni_doh_polluted": MessageLookupByLibrary.simpleMessage("Polluted"),
    "sni_doh_section": MessageLookupByLibrary.simpleMessage("DoH Servers"),
    "sni_doh_speed_test": MessageLookupByLibrary.simpleMessage("Test"),
    "sni_doh_sync": MessageLookupByLibrary.simpleMessage("Sync"),
    "sni_doh_sync_failed": MessageLookupByLibrary.simpleMessage(
      "Sync failed; using local server list",
    ),
    "sni_doh_sync_success": MessageLookupByLibrary.simpleMessage(
      "DoH server list updated",
    ),
    "sni_doh_synced_at": m127,
    "sni_doh_syncing": MessageLookupByLibrary.simpleMessage("Syncing…"),
    "sni_doh_testing": MessageLookupByLibrary.simpleMessage("Testing…"),
    "sni_mode_compat": MessageLookupByLibrary.simpleMessage("Compatibility"),
    "sni_mode_compat_desc": MessageLookupByLibrary.simpleMessage(
      "Resolves via DoH and splits TCP segments with full certificate verification",
    ),
    "sni_mode_enhanced": MessageLookupByLibrary.simpleMessage(
      "Enhanced Direct (Recommended)",
    ),
    "sni_mode_enhanced_desc": MessageLookupByLibrary.simpleMessage(
      "Resolves via DoH and fragments TLS ClientHello with full certificate verification",
    ),
    "sni_mode_enhanced_short": MessageLookupByLibrary.simpleMessage("Enhanced"),
    "sni_mode_section": MessageLookupByLibrary.simpleMessage("Connection Mode"),
    "sni_mode_standard": MessageLookupByLibrary.simpleMessage("Standard"),
    "sni_mode_standard_desc": MessageLookupByLibrary.simpleMessage(
      "Use system or proxy settings (recommended for Surge / VPN)",
    ),
    "sni_status_failed": MessageLookupByLibrary.simpleMessage("Failed"),
    "sni_status_timeout": MessageLookupByLibrary.simpleMessage("Timeout"),
    "sni_status_untested": MessageLookupByLibrary.simpleMessage("Idle"),
    "sni_switch_to_standard": MessageLookupByLibrary.simpleMessage(
      "Switch to Standard",
    ),
    "sp_add_quick_search": MessageLookupByLibrary.simpleMessage(
      "Add to quick searches",
    ),
    "sp_add_tag": m128,
    "sp_all": MessageLookupByLibrary.simpleMessage("All"),
    "sp_all_favcats": MessageLookupByLibrary.simpleMessage("All favorites"),
    "sp_archive_original": MessageLookupByLibrary.simpleMessage(
      "Original archive",
    ),
    "sp_archive_resample": MessageLookupByLibrary.simpleMessage(
      "Resample archive",
    ),
    "sp_archiver_error": MessageLookupByLibrary.simpleMessage("Failed to load"),
    "sp_archiver_hath": MessageLookupByLibrary.simpleMessage(
      "H@H remote download",
    ),
    "sp_archiver_loading": MessageLookupByLibrary.simpleMessage(
      "Loading archive info",
    ),
    "sp_archiver_local": MessageLookupByLibrary.simpleMessage(
      "Download to device",
    ),
    "sp_category": MessageLookupByLibrary.simpleMessage("Categories"),
    "sp_change_image": MessageLookupByLibrary.simpleMessage("Change"),
    "sp_clear": MessageLookupByLibrary.simpleMessage("Clear"),
    "sp_clear_text": MessageLookupByLibrary.simpleMessage("Clear text"),
    "sp_date": MessageLookupByLibrary.simpleMessage("Date"),
    "sp_done": MessageLookupByLibrary.simpleMessage("Done"),
    "sp_favcat": MessageLookupByLibrary.simpleMessage("Favorites"),
    "sp_filter": MessageLookupByLibrary.simpleMessage("Filter"),
    "sp_first_page": MessageLookupByLibrary.simpleMessage("First"),
    "sp_free": MessageLookupByLibrary.simpleMessage("Free"),
    "sp_go": MessageLookupByLibrary.simpleMessage("Go"),
    "sp_hide_keyboard": MessageLookupByLibrary.simpleMessage("Hide keyboard"),
    "sp_image_search": MessageLookupByLibrary.simpleMessage("Search by image"),
    "sp_image_search_options": MessageLookupByLibrary.simpleMessage(
      "Search options",
    ),
    "sp_include_expunged": MessageLookupByLibrary.simpleMessage(
      "Include expunged",
    ),
    "sp_invert_selection": MessageLookupByLibrary.simpleMessage("Invert"),
    "sp_last_page": MessageLookupByLibrary.simpleMessage("Last"),
    "sp_middle_page": MessageLookupByLibrary.simpleMessage("Middle"),
    "sp_more": MessageLookupByLibrary.simpleMessage("More"),
    "sp_only_covers": MessageLookupByLibrary.simpleMessage("Covers only"),
    "sp_open_link": MessageLookupByLibrary.simpleMessage("Open gallery link"),
    "sp_optional": MessageLookupByLibrary.simpleMessage("Optional"),
    "sp_original": MessageLookupByLibrary.simpleMessage("Original"),
    "sp_page_first": MessageLookupByLibrary.simpleMessage("First"),
    "sp_page_last": MessageLookupByLibrary.simpleMessage("Last"),
    "sp_page_next": MessageLookupByLibrary.simpleMessage("Next"),
    "sp_page_prev": MessageLookupByLibrary.simpleMessage("Prev"),
    "sp_page_total": m129,
    "sp_pick_image": MessageLookupByLibrary.simpleMessage(
      "Tap to choose an image",
    ),
    "sp_quick_search_list": MessageLookupByLibrary.simpleMessage(
      "Quick searches",
    ),
    "sp_rate_submit": MessageLookupByLibrary.simpleMessage("Submit rating"),
    "sp_rating_summary": m130,
    "sp_recent_searches": MessageLookupByLibrary.simpleMessage("Recent"),
    "sp_refresh": MessageLookupByLibrary.simpleMessage("Refresh"),
    "sp_reset": MessageLookupByLibrary.simpleMessage("Reset"),
    "sp_retry": MessageLookupByLibrary.simpleMessage("Retry"),
    "sp_search_for": m131,
    "sp_search_placeholder": MessageLookupByLibrary.simpleMessage(
      "Search titles, tags or paste a link",
    ),
    "sp_seek_hint": MessageLookupByLibrary.simpleMessage(
      "Date 2024-05-01 · offset 3d 2w 1y · or a GID",
    ),
    "sp_seek_newer": MessageLookupByLibrary.simpleMessage("Newer"),
    "sp_seek_older": MessageLookupByLibrary.simpleMessage("Older"),
    "sp_seek_section": MessageLookupByLibrary.simpleMessage(
      "Seek by date or GID",
    ),
    "sp_select_all": MessageLookupByLibrary.simpleMessage("All"),
    "sp_show_date_picker": MessageLookupByLibrary.simpleMessage("Choose date"),
    "sp_similar_scan": MessageLookupByLibrary.simpleMessage("Similarity scan"),
    "sp_start_search": MessageLookupByLibrary.simpleMessage("Search"),
    "sp_suggestions": MessageLookupByLibrary.simpleMessage("Suggestions"),
    "sp_tags_added": m132,
    "sp_tags_example": MessageLookupByLibrary.simpleMessage(
      "e.g. female:glasses, full color",
    ),
    "sp_thumbs_jump": MessageLookupByLibrary.simpleMessage(
      "Go to preview page",
    ),
    "sp_thumbs_per_page": m133,
    "sp_torrent_completed": MessageLookupByLibrary.simpleMessage("Done"),
    "sp_torrent_download": MessageLookupByLibrary.simpleMessage(
      "Download torrent",
    ),
    "sp_torrent_empty": MessageLookupByLibrary.simpleMessage(
      "No torrents available",
    ),
    "sp_torrent_magnet": MessageLookupByLibrary.simpleMessage("Share magnet"),
    "sp_torrent_peers": MessageLookupByLibrary.simpleMessage("Peers"),
    "sp_torrent_seeds": MessageLookupByLibrary.simpleMessage("Seeds"),
    "sp_torrent_title": m134,
    "sp_translate": MessageLookupByLibrary.simpleMessage("Translate"),
    "split_follows_divider": MessageLookupByLibrary.simpleMessage(
      "Split, set by divider",
    ),
    "sync_group": MessageLookupByLibrary.simpleMessage("Sync group"),
    "sync_history": MessageLookupByLibrary.simpleMessage("Sync history"),
    "sync_quick_search": MessageLookupByLibrary.simpleMessage(
      "Sync quick search",
    ),
    "sync_read_progress": MessageLookupByLibrary.simpleMessage(
      "Sync read progress",
    ),
    "system_proxy": MessageLookupByLibrary.simpleMessage("System Proxy"),
    "system_share": MessageLookupByLibrary.simpleMessage("System share"),
    "t_Clear_all_history": MessageLookupByLibrary.simpleMessage(
      "Clear All History",
    ),
    "tab_download": MessageLookupByLibrary.simpleMessage("Download"),
    "tab_favorite": MessageLookupByLibrary.simpleMessage("Favorites"),
    "tab_gallery": MessageLookupByLibrary.simpleMessage("Gallery"),
    "tab_history": MessageLookupByLibrary.simpleMessage("History"),
    "tab_history_duo_sidebar_note": MessageLookupByLibrary.simpleMessage(
      "The History tab is not shown in the iPhone Duo side bar; access History from the page action bar instead.",
    ),
    "tab_popular": MessageLookupByLibrary.simpleMessage("Popular"),
    "tab_setting": MessageLookupByLibrary.simpleMessage("Settings"),
    "tab_sort": MessageLookupByLibrary.simpleMessage(
      "Long press and drag to sort",
    ),
    "tab_toplist": MessageLookupByLibrary.simpleMessage("Toplists"),
    "tab_watched": MessageLookupByLibrary.simpleMessage("Watched"),
    "tabbar_setting": MessageLookupByLibrary.simpleMessage("Tabbar setting"),
    "tablet_layout": MessageLookupByLibrary.simpleMessage("Tablet layout"),
    "tagNamespace": m135,
    "tag_add_to_mytag": MessageLookupByLibrary.simpleMessage("Add to Mytags"),
    "tag_dialog_Default_color": MessageLookupByLibrary.simpleMessage(
      "Default Color",
    ),
    "tag_dialog_Hide": MessageLookupByLibrary.simpleMessage("Hide"),
    "tag_dialog_TagColor": MessageLookupByLibrary.simpleMessage("Color"),
    "tag_dialog_Watch": MessageLookupByLibrary.simpleMessage("Watch"),
    "tag_dialog_tagWeight": MessageLookupByLibrary.simpleMessage("Tag Weight"),
    "tag_limit": MessageLookupByLibrary.simpleMessage("Tag Limit"),
    "tag_vote_down": MessageLookupByLibrary.simpleMessage("Vote Down"),
    "tag_vote_up": MessageLookupByLibrary.simpleMessage("Vote Up"),
    "tag_withdraw_vote": MessageLookupByLibrary.simpleMessage("Withdraw Vote"),
    "tags": MessageLookupByLibrary.simpleMessage("Tags"),
    "tap_to_turn_page_anima": MessageLookupByLibrary.simpleMessage(
      "Tap to turn page animations",
    ),
    "theme": MessageLookupByLibrary.simpleMessage("Theme"),
    "thumbnails": MessageLookupByLibrary.simpleMessage("Thumbnails"),
    "title": MessageLookupByLibrary.simpleMessage("Title"),
    "title_showing": MessageLookupByLibrary.simpleMessage("Showing"),
    "tolist_alltime": MessageLookupByLibrary.simpleMessage("All-Time"),
    "tolist_past_month": MessageLookupByLibrary.simpleMessage("Past Month"),
    "tolist_past_year": MessageLookupByLibrary.simpleMessage("Past Year"),
    "tolist_yesterday": MessageLookupByLibrary.simpleMessage("Yesterday"),
    "top_to_bottom": MessageLookupByLibrary.simpleMessage("Top to bottom"),
    "turn_page_anima": MessageLookupByLibrary.simpleMessage(
      "Turn page animations",
    ),
    "uc_Chinese": MessageLookupByLibrary.simpleMessage("Chinese"),
    "uc_Dutch": MessageLookupByLibrary.simpleMessage("Dutch"),
    "uc_English": MessageLookupByLibrary.simpleMessage("English"),
    "uc_French": MessageLookupByLibrary.simpleMessage("French"),
    "uc_German": MessageLookupByLibrary.simpleMessage("German"),
    "uc_Hungarian": MessageLookupByLibrary.simpleMessage("Hungarian"),
    "uc_Italian": MessageLookupByLibrary.simpleMessage("Italian"),
    "uc_Japanese": MessageLookupByLibrary.simpleMessage("Japanese"),
    "uc_Korean": MessageLookupByLibrary.simpleMessage("Korean"),
    "uc_NA": MessageLookupByLibrary.simpleMessage("N/A"),
    "uc_Original": MessageLookupByLibrary.simpleMessage("Original"),
    "uc_Other": MessageLookupByLibrary.simpleMessage("Other"),
    "uc_Polish": MessageLookupByLibrary.simpleMessage("Polish"),
    "uc_Portuguese": MessageLookupByLibrary.simpleMessage("Portuguese"),
    "uc_Rewrite": MessageLookupByLibrary.simpleMessage("Rewrite"),
    "uc_Russian": MessageLookupByLibrary.simpleMessage("Russian"),
    "uc_Spanish": MessageLookupByLibrary.simpleMessage("Spanish"),
    "uc_Thai": MessageLookupByLibrary.simpleMessage("Thai"),
    "uc_Translated": MessageLookupByLibrary.simpleMessage("Translated"),
    "uc_Vietnamese": MessageLookupByLibrary.simpleMessage("Vietnamese"),
    "uc_ar_0": MessageLookupByLibrary.simpleMessage(
      "Manual Select, Manual Start (Default)",
    ),
    "uc_ar_1": MessageLookupByLibrary.simpleMessage(
      "Manual Select, Auto Start",
    ),
    "uc_ar_2": MessageLookupByLibrary.simpleMessage(
      "Auto Select Original, Manual Start",
    ),
    "uc_ar_3": MessageLookupByLibrary.simpleMessage(
      "Auto Select Original, Auto Start",
    ),
    "uc_ar_4": MessageLookupByLibrary.simpleMessage(
      "Auto Select Resample, Manual Start",
    ),
    "uc_ar_5": MessageLookupByLibrary.simpleMessage(
      "Auto Select Resample, Auto Start",
    ),
    "uc_archiver_desc": MessageLookupByLibrary.simpleMessage(
      "The default behavior for the Archiver is to confirm the cost and selection for original or resampled archive, then present a link that can be clicked or copied elsewhere. You can change this behavior here.",
    ),
    "uc_archiver_set": MessageLookupByLibrary.simpleMessage(
      "Archiver Settings",
    ),
    "uc_artist": MessageLookupByLibrary.simpleMessage("artist"),
    "uc_auto": MessageLookupByLibrary.simpleMessage("Auto"),
    "uc_character": MessageLookupByLibrary.simpleMessage("character"),
    "uc_comments_show_votes": MessageLookupByLibrary.simpleMessage(
      "Show votes",
    ),
    "uc_comments_sort_order": MessageLookupByLibrary.simpleMessage(
      "Sort order",
    ),
    "uc_crt_profile": MessageLookupByLibrary.simpleMessage("Create New"),
    "uc_cs_0": MessageLookupByLibrary.simpleMessage("Oldest comments first"),
    "uc_cs_1": MessageLookupByLibrary.simpleMessage("Recent comments first"),
    "uc_cs_2": MessageLookupByLibrary.simpleMessage("By highest score"),
    "uc_del_profile": MessageLookupByLibrary.simpleMessage("Delete Profile"),
    "uc_dm_0": MessageLookupByLibrary.simpleMessage("Compact"),
    "uc_dm_1": MessageLookupByLibrary.simpleMessage("Thumbnail"),
    "uc_dm_2": MessageLookupByLibrary.simpleMessage("Extended"),
    "uc_dm_3": MessageLookupByLibrary.simpleMessage("Minimal"),
    "uc_dm_4": MessageLookupByLibrary.simpleMessage("Minimal+"),
    "uc_exc_lang": MessageLookupByLibrary.simpleMessage("Excluded Languages"),
    "uc_exc_lang_desc": MessageLookupByLibrary.simpleMessage(
      "If you wish to hide galleries in certain languages from the gallery list and searches, select them from the list abover.\nNote that matching galleries will never appear regardless of your search query.",
    ),
    "uc_exc_up": MessageLookupByLibrary.simpleMessage("Excluded Uploaders"),
    "uc_exc_up_desc": MessageLookupByLibrary.simpleMessage(
      "If you wish to hide galleries from certain uploaders from the gallery list and searches, add them abover. Put one username per line.\nNote that galleries from these uploaders will never appear regardless of your search query.",
    ),
    "uc_fav": MessageLookupByLibrary.simpleMessage("Favorites"),
    "uc_fav_sort": MessageLookupByLibrary.simpleMessage("Default sort"),
    "uc_fav_sort_desc": MessageLookupByLibrary.simpleMessage(
      "You can also select your default sort order for galleries on your favorites page. Note that favorites added prior to the March 2016 revamp did not store a timestamp, and will use the gallery posted time regardless of this setting.",
    ),
    "uc_female": MessageLookupByLibrary.simpleMessage("female"),
    "uc_front_page": MessageLookupByLibrary.simpleMessage("Front Page"),
    "uc_front_page_dis_mode": MessageLookupByLibrary.simpleMessage(
      "Front Page Display mode",
    ),
    "uc_fs_0": MessageLookupByLibrary.simpleMessage(
      "By last gallery update time",
    ),
    "uc_fs_1": MessageLookupByLibrary.simpleMessage("By favorited time"),
    "uc_gallery_comments": MessageLookupByLibrary.simpleMessage(
      "Gallery Comments",
    ),
    "uc_group": MessageLookupByLibrary.simpleMessage("group"),
    "uc_hath_local_host": MessageLookupByLibrary.simpleMessage(
      "Hentai@Home Local Network Host",
    ),
    "uc_hath_local_host_desc": MessageLookupByLibrary.simpleMessage(
      "This setting can be used if you have a H@H client running on your local network with the same public IP you browse the site with. Some routers are buggy and cannot route requests back to its own IP; this allows you to work around this problem.\nIf you are running the client on the same PC you browse from, use the loopback address (127.0.0.1:port). If the client is running on another computer on your network, use its local network IP. Some browser configurations prevent external web sites from accessing URLs with local network IPs, the site must then be whitelisted for this to work.",
    ),
    "uc_img_cussize_desc": MessageLookupByLibrary.simpleMessage(
      "While the site will automatically scale down images to fit your screen width, you can also manually restrict the maximum display size of an image. Like the automatic scaling, this does not resample the image, as the resizing is done browser-side. (0 = no limit)",
    ),
    "uc_img_horiz": MessageLookupByLibrary.simpleMessage("Horizontal"),
    "uc_img_load_setting": MessageLookupByLibrary.simpleMessage(
      "Image Load Settings",
    ),
    "uc_img_size_setting": MessageLookupByLibrary.simpleMessage(
      "Image Size Settings",
    ),
    "uc_img_vert": MessageLookupByLibrary.simpleMessage("Vertical"),
    "uc_ip_addr_port": MessageLookupByLibrary.simpleMessage("IP Address:Port"),
    "uc_language": MessageLookupByLibrary.simpleMessage("language"),
    "uc_lt_0": MessageLookupByLibrary.simpleMessage(
      "On mouse-over (pages load faster, but there may be a slight delay before a thumb appears)",
    ),
    "uc_lt_0_s": MessageLookupByLibrary.simpleMessage("On mouse-over"),
    "uc_lt_1": MessageLookupByLibrary.simpleMessage(
      "On page load (pages take longer to load, but there is no delay for loading a thumb after the page has loaded)",
    ),
    "uc_lt_1_s": MessageLookupByLibrary.simpleMessage("On page load"),
    "uc_male": MessageLookupByLibrary.simpleMessage("male"),
    "uc_mose_over_thumb": MessageLookupByLibrary.simpleMessage(
      "mouse-over thumbnails",
    ),
    "uc_mpv": MessageLookupByLibrary.simpleMessage("Multi-Page Viewer"),
    "uc_mpv_always": MessageLookupByLibrary.simpleMessage("Always use"),
    "uc_mpv_stype": MessageLookupByLibrary.simpleMessage("Display Style"),
    "uc_mpv_thumb_pane": MessageLookupByLibrary.simpleMessage("Thumbnail Pane"),
    "uc_ms_0": MessageLookupByLibrary.simpleMessage(
      "Align left;\n Only scale if image is larger than browser width",
    ),
    "uc_ms_1": MessageLookupByLibrary.simpleMessage(
      "Align center;\n Only scale if image is larger than browser width",
    ),
    "uc_ms_2": MessageLookupByLibrary.simpleMessage(
      "Align center;\n Always scale images to fit browser width",
    ),
    "uc_mt_0": MessageLookupByLibrary.simpleMessage("Show"),
    "uc_mt_1": MessageLookupByLibrary.simpleMessage("Hide"),
    "uc_name_display": MessageLookupByLibrary.simpleMessage(
      "Gallery Name Display",
    ),
    "uc_name_display_desc": MessageLookupByLibrary.simpleMessage(
      "Many galleries have both an English/Romanized title and a title in Japanese script. Which gallery name would you like as default?",
    ),
    "uc_oi_0": MessageLookupByLibrary.simpleMessage("Prefer resampled images"),
    "uc_oi_1": MessageLookupByLibrary.simpleMessage("Prefer original images"),
    "uc_ori_image": MessageLookupByLibrary.simpleMessage("Original Images"),
    "uc_ori_image_desc": MessageLookupByLibrary.simpleMessage(
      "Use original images instead of the resampled versions? Resampled images will still be used if you select a horizonal resolution different than \"Auto\" above and the image in question is wider, or if the original image is larger than 10 MiB (or 4 MiB for galleries older than one year).",
    ),
    "uc_parody": MessageLookupByLibrary.simpleMessage("parody"),
    "uc_pixels": MessageLookupByLibrary.simpleMessage("pixels"),
    "uc_pn_0": MessageLookupByLibrary.simpleMessage("None"),
    "uc_pn_1": MessageLookupByLibrary.simpleMessage("Page Number Only"),
    "uc_pn_2": MessageLookupByLibrary.simpleMessage("Page Number + Name"),
    "uc_profile": MessageLookupByLibrary.simpleMessage("Profile"),
    "uc_qb_0": MessageLookupByLibrary.simpleMessage("Nope"),
    "uc_qb_1": MessageLookupByLibrary.simpleMessage("Yup"),
    "uc_rating": MessageLookupByLibrary.simpleMessage("Ratings Colors"),
    "uc_rating_desc": MessageLookupByLibrary.simpleMessage(
      "By default, galleries that you have rated will appear with red stars for ratings of 2 stars and below, green for ratings between 2.5 and 4 stars, and blue for ratings of 4.5 or 5 stars. You can customize this by entering your desired color combination below.\n Each letter represents one star. The default RRGGB means R(ed) for the first and second star, G(reen) for the third and fourth, and B(lue) for the fifth. You can also use (Y)ellow for the normal stars. Any five-letter R/G/B/Y combo works.",
    ),
    "uc_reclass": MessageLookupByLibrary.simpleMessage("reclass"),
    "uc_rename": MessageLookupByLibrary.simpleMessage("Rename"),
    "uc_res_res": MessageLookupByLibrary.simpleMessage("Resample Resolution"),
    "uc_res_res_desc": MessageLookupByLibrary.simpleMessage(
      "Images are normally resampled to 1280 pixels of horizontal resolution for online viewing. You can select one of the above alternative resolutions.",
    ),
    "uc_sc_0": MessageLookupByLibrary.simpleMessage("On score hover or click"),
    "uc_sc_1": MessageLookupByLibrary.simpleMessage("Always"),
    "uc_search_r_count": MessageLookupByLibrary.simpleMessage(
      "Search Result Count",
    ),
    "uc_search_r_count_desc": MessageLookupByLibrary.simpleMessage(
      "How many results would you like per page for the index/search page and torrent search pages? (Hath Perk: Paging Enlargement Required)",
    ),
    "uc_selected": MessageLookupByLibrary.simpleMessage("Selected"),
    "uc_set_as_def": MessageLookupByLibrary.simpleMessage("Set as Default"),
    "uc_show_page_num": MessageLookupByLibrary.simpleMessage(
      "Thumbnail Labeling",
    ),
    "uc_tag": MessageLookupByLibrary.simpleMessage("Gallery Tags"),
    "uc_tag_ft": MessageLookupByLibrary.simpleMessage(
      "Tag Filtering Threshold",
    ),
    "uc_tag_ft_desc": MessageLookupByLibrary.simpleMessage(
      "You can soft filter tags by adding them to My Tags with a negative weight. If a gallery has tags that add up to weight abover this value, it is filtered from view. This threshold can be set between 0 and -9999.",
    ),
    "uc_tag_namesp": MessageLookupByLibrary.simpleMessage("Tag Namespaces"),
    "uc_tag_short_order": MessageLookupByLibrary.simpleMessage(
      "Gallery Tags Sort order",
    ),
    "uc_tag_wt": MessageLookupByLibrary.simpleMessage("Tag Watching Threshold"),
    "uc_tag_wt_desc": MessageLookupByLibrary.simpleMessage(
      "Recently uploaded galleries will be included on the watched screen if it has at least one watched tag with positive weight, and the sum of weights on its watched tags add up to this value or higher. This threshold can be set between 0 and 9999.",
    ),
    "uc_tb_0": MessageLookupByLibrary.simpleMessage("Alphabetical"),
    "uc_tb_1": MessageLookupByLibrary.simpleMessage("By tag power"),
    "uc_thor_hath": MessageLookupByLibrary.simpleMessage("Through the H@H"),
    "uc_thumb_row": MessageLookupByLibrary.simpleMessage("Row"),
    "uc_thumb_scaling": MessageLookupByLibrary.simpleMessage(
      "Thumbnail Scaling",
    ),
    "uc_thumb_scaling_desc": MessageLookupByLibrary.simpleMessage(
      "Thumbnails on the thumbnail and extended gallery list views can be scaled to a custom value between 75% and 150%.",
    ),
    "uc_thumb_setting": MessageLookupByLibrary.simpleMessage(
      "Thumbnail Settings",
    ),
    "uc_thumb_size": MessageLookupByLibrary.simpleMessage("Size"),
    "uc_tl_0": MessageLookupByLibrary.simpleMessage("Default Title"),
    "uc_tl_1": MessageLookupByLibrary.simpleMessage(
      "Japanese Title (if available)",
    ),
    "uc_ts_0": MessageLookupByLibrary.simpleMessage("Auto"),
    "uc_ts_1": MessageLookupByLibrary.simpleMessage("Normal"),
    "uc_ts_2": MessageLookupByLibrary.simpleMessage("Small"),
    "uc_uh_0": MessageLookupByLibrary.simpleMessage("Any client (Recommended)"),
    "uc_uh_0_s": MessageLookupByLibrary.simpleMessage("Any client"),
    "uc_uh_1": MessageLookupByLibrary.simpleMessage(
      "Default port clients only (Can be slower. Enable if behind firewall/proxy that blocks outgoing non-standard ports.)",
    ),
    "uc_uh_1_s": MessageLookupByLibrary.simpleMessage(
      "Default port clients only",
    ),
    "uc_uh_2": MessageLookupByLibrary.simpleMessage(
      "No [Modern/HTTPS] (Donator only. You will not be able to browse as many pages. Recommended only if having severe problems.)",
    ),
    "uc_uh_2_s": MessageLookupByLibrary.simpleMessage("No [Modern/HTTPS]"),
    "uc_uh_3": MessageLookupByLibrary.simpleMessage(
      "No [Legacy/HTTP] (Donator only. May not work by default in modern browsers. Recommended for legacy/outdated browsers only.)",
    ),
    "uc_uh_3_s": MessageLookupByLibrary.simpleMessage("No [Legacy/HTTP]"),
    "uc_viewport_or": MessageLookupByLibrary.simpleMessage("Viewport Override"),
    "uc_viewport_or_desc": MessageLookupByLibrary.simpleMessage(
      "Allows you to override the virtual width of the site for mobile devices. This is normally determined automatically by your device based on its DPI. Sensible values at 100% thumbnail scale are between 640 and 1400.",
    ),
    "uc_xt_desc": MessageLookupByLibrary.simpleMessage(
      "If you want to exclude certain namespaces from a default tag search, you can check those abover. Note that this does not prevent galleries with tags in these namespaces from appearing, it just makes it so that when searching tags, it will forego those namespaces.",
    ),
    "undo": MessageLookupByLibrary.simpleMessage("Undo"),
    "unlimited": MessageLookupByLibrary.simpleMessage("Unlimited"),
    "unlock_in_browser": MessageLookupByLibrary.simpleMessage(
      "Unlock in Browser",
    ),
    "update_available_badge": MessageLookupByLibrary.simpleMessage("Update"),
    "update_available_title": m136,
    "update_banner_subtitle": MessageLookupByLibrary.simpleMessage(
      "Tap to view release notes · Swipe up to dismiss",
    ),
    "update_check_failed": MessageLookupByLibrary.simpleMessage(
      "Update check failed",
    ),
    "update_check_idle_subtitle": MessageLookupByLibrary.simpleMessage(
      "Tap to check boitar/eros_fe releases",
    ),
    "update_checking": MessageLookupByLibrary.simpleMessage(
      "Checking for updates…",
    ),
    "update_checking_subtitle": MessageLookupByLibrary.simpleMessage(
      "Connecting to GitHub Releases",
    ),
    "update_download_github": MessageLookupByLibrary.simpleMessage(
      "Download on GitHub Release",
    ),
    "update_failed": MessageLookupByLibrary.simpleMessage(
      "The update failed. Please try again.",
    ),
    "update_ignore_this_version": MessageLookupByLibrary.simpleMessage(
      "Ignore This Version",
    ),
    "update_ignored_subtitle": MessageLookupByLibrary.simpleMessage(
      "Muted · Tap to view or restore",
    ),
    "update_ignored_version": m137,
    "update_install": MessageLookupByLibrary.simpleMessage("Open installer"),
    "update_installer_opened": MessageLookupByLibrary.simpleMessage(
      "The system installer has been opened.",
    ),
    "update_installing": MessageLookupByLibrary.simpleMessage(
      "Preparing installation…",
    ),
    "update_later": MessageLookupByLibrary.simpleMessage("Later"),
    "update_manual_required": MessageLookupByLibrary.simpleMessage(
      "Download this release from GitHub to update manually.",
    ),
    "update_no_release_notes": MessageLookupByLibrary.simpleMessage(
      "No release notes provided. Open GitHub Release to inspect details.",
    ),
    "update_on_exit": MessageLookupByLibrary.simpleMessage(
      "The update will be applied when you quit the app.",
    ),
    "update_published_on": m138,
    "update_receive_nightly": MessageLookupByLibrary.simpleMessage(
      "Receive Nightly Updates",
    ),
    "update_receive_nightly_off_desc": MessageLookupByLibrary.simpleMessage(
      "Checks stable releases only",
    ),
    "update_receive_nightly_on_default_desc":
        MessageLookupByLibrary.simpleMessage(
          "Enabled by default on Nightly builds · Checks Nightly & stable",
        ),
    "update_receive_nightly_on_desc": MessageLookupByLibrary.simpleMessage(
      "Checks latest Nightly pre-releases and stable releases",
    ),
    "update_recheck": MessageLookupByLibrary.simpleMessage("Recheck"),
    "update_release_notes": MessageLookupByLibrary.simpleMessage(
      "Release Notes",
    ),
    "update_released_subtitle": m139,
    "update_restart_later": MessageLookupByLibrary.simpleMessage(
      "Restart later",
    ),
    "update_restart_now": MessageLookupByLibrary.simpleMessage("Restart now"),
    "update_restarting": MessageLookupByLibrary.simpleMessage("Restarting…"),
    "update_retry": MessageLookupByLibrary.simpleMessage("Retry"),
    "update_sheet_ignored_title": MessageLookupByLibrary.simpleMessage(
      "Ignored Update",
    ),
    "update_sheet_title": MessageLookupByLibrary.simpleMessage(
      "Update Available",
    ),
    "update_tap_to_retry": MessageLookupByLibrary.simpleMessage(
      "Could not reach GitHub · Tap to retry",
    ),
    "update_to_version": m140,
    "update_unignore_version": MessageLookupByLibrary.simpleMessage("Unignore"),
    "update_up_to_date": MessageLookupByLibrary.simpleMessage("Up to date"),
    "update_up_to_date_nightly_subtitle": MessageLookupByLibrary.simpleMessage(
      "Nightly & stable · Tap to recheck",
    ),
    "update_up_to_date_stable_subtitle": MessageLookupByLibrary.simpleMessage(
      "Stable releases only · Tap to recheck",
    ),
    "update_view_details": MessageLookupByLibrary.simpleMessage("View Details"),
    "update_view_short": MessageLookupByLibrary.simpleMessage("View"),
    "upload_avatar": MessageLookupByLibrary.simpleMessage("Upload Avatar"),
    "uploader": MessageLookupByLibrary.simpleMessage("Uploader"),
    "user_login": MessageLookupByLibrary.simpleMessage("User Sign"),
    "user_name": MessageLookupByLibrary.simpleMessage("Username"),
    "version": MessageLookupByLibrary.simpleMessage("Version"),
    "version_channel_dev": MessageLookupByLibrary.simpleMessage("Dev"),
    "version_channel_nightly": MessageLookupByLibrary.simpleMessage("Nightly"),
    "version_channel_stable": MessageLookupByLibrary.simpleMessage("Stable"),
    "version_copied_short": MessageLookupByLibrary.simpleMessage("Copied"),
    "version_info_copied": MessageLookupByLibrary.simpleMessage(
      "Version info copied",
    ),
    "vibrate_feedback": MessageLookupByLibrary.simpleMessage(
      "Vibrate feedback",
    ),
    "view_in_browser": MessageLookupByLibrary.simpleMessage("View in Browser"),
    "volume_key_turn_page": MessageLookupByLibrary.simpleMessage(
      "Volume key to turn page",
    ),
    "vote_down_successfully": MessageLookupByLibrary.simpleMessage(
      "Vote down successfully",
    ),
    "vote_successfully": MessageLookupByLibrary.simpleMessage(
      "Vote successfully",
    ),
    "vote_up_successfully": MessageLookupByLibrary.simpleMessage(
      "Vote up successfully",
    ),
    "webdav_Account": MessageLookupByLibrary.simpleMessage("WebDAV Account"),
    "webdav_max_connections": MessageLookupByLibrary.simpleMessage(
      "WebDAV Max Connections",
    ),
    "welcome_text": MessageLookupByLibrary.simpleMessage("~oh~ oh~ oh~~~"),
  };
}
