// GENERATED CODE - DO NOT MODIFY BY HAND
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'intl/messages_all.dart';

// **************************************************************************
// Generator: Flutter Intl IDE plugin
// Made by Localizely
// **************************************************************************

// ignore_for_file: non_constant_identifier_names, lines_longer_than_80_chars
// ignore_for_file: join_return_with_assignment, prefer_final_in_for_each
// ignore_for_file: avoid_redundant_argument_values, avoid_escaping_inner_quotes

class L10n {
  L10n();

  static L10n? _current;

  static L10n get current {
    assert(
      _current != null,
      'No instance of L10n was loaded. Try to initialize the L10n delegate before accessing L10n.current.',
    );
    return _current!;
  }

  static const AppLocalizationDelegate delegate = AppLocalizationDelegate();

  static Future<L10n> load(Locale locale) {
    final name = (locale.countryCode?.isEmpty ?? false)
        ? locale.languageCode
        : locale.toString();
    final localeName = Intl.canonicalizedLocale(name);
    return initializeMessages(localeName).then((_) {
      Intl.defaultLocale = localeName;
      final instance = L10n();
      L10n._current = instance;

      return instance;
    });
  }

  static L10n of(BuildContext context) {
    final instance = L10n.maybeOf(context);
    assert(
      instance != null,
      'No instance of L10n present in the widget tree. Did you add L10n.delegate in localizationsDelegates?',
    );
    return instance!;
  }

  static L10n? maybeOf(BuildContext context) {
    return Localizations.of<L10n>(context, L10n);
  }

  /// `Eros-FE`
  String get app_title {
    return Intl.message('Eros-FE', name: 'app_title', desc: '', args: []);
  }

  /// `~oh~ oh~ oh~~~`
  String get welcome_text {
    return Intl.message(
      '~oh~ oh~ oh~~~',
      name: 'welcome_text',
      desc: '',
      args: [],
    );
  }

  /// `Popular`
  String get tab_popular {
    return Intl.message('Popular', name: 'tab_popular', desc: '', args: []);
  }

  /// `Watched`
  String get tab_watched {
    return Intl.message('Watched', name: 'tab_watched', desc: '', args: []);
  }

  /// `Gallery`
  String get tab_gallery {
    return Intl.message('Gallery', name: 'tab_gallery', desc: '', args: []);
  }

  /// `Favorites`
  String get tab_favorite {
    return Intl.message('Favorites', name: 'tab_favorite', desc: '', args: []);
  }

  /// `Toplists`
  String get tab_toplist {
    return Intl.message('Toplists', name: 'tab_toplist', desc: '', args: []);
  }

  /// `History`
  String get tab_history {
    return Intl.message('History', name: 'tab_history', desc: '', args: []);
  }

  /// `Settings`
  String get tab_setting {
    return Intl.message('Settings', name: 'tab_setting', desc: '', args: []);
  }

  /// `Download`
  String get tab_download {
    return Intl.message('Download', name: 'tab_download', desc: '', args: []);
  }

  /// `Favorites`
  String get favcat {
    return Intl.message('Favorites', name: 'favcat', desc: '', args: []);
  }

  /// `Not Favorited`
  String get notFav {
    return Intl.message('Not Favorited', name: 'notFav', desc: '', args: []);
  }

  /// `All Favorites`
  String get all_Favorites {
    return Intl.message(
      'All Favorites',
      name: 'all_Favorites',
      desc: '',
      args: [],
    );
  }

  /// `Local Favorites`
  String get local_favorite {
    return Intl.message(
      'Local Favorites',
      name: 'local_favorite',
      desc: '',
      args: [],
    );
  }

  /// `Processing`
  String get processing {
    return Intl.message('Processing', name: 'processing', desc: '', args: []);
  }

  /// `User Sign`
  String get user_login {
    return Intl.message('User Sign', name: 'user_login', desc: '', args: []);
  }

  /// `Please enter user name`
  String get pls_i_username {
    return Intl.message(
      'Please enter user name',
      name: 'pls_i_username',
      desc: '',
      args: [],
    );
  }

  /// `Please enter your password`
  String get pls_i_passwd {
    return Intl.message(
      'Please enter your password',
      name: 'pls_i_passwd',
      desc: '',
      args: [],
    );
  }

  /// `Username`
  String get user_name {
    return Intl.message('Username', name: 'user_name', desc: '', args: []);
  }

  /// `Password`
  String get passwd {
    return Intl.message('Password', name: 'passwd', desc: '', args: []);
  }

  /// `Sign`
  String get login {
    return Intl.message('Sign', name: 'login', desc: '', args: []);
  }

  /// `Not Login`
  String get not_login {
    return Intl.message('Not Login', name: 'not_login', desc: '', args: []);
  }

  /// `Sign in on the Web`
  String get login_web {
    return Intl.message(
      'Sign in on the Web',
      name: 'login_web',
      desc: '',
      args: [],
    );
  }

  /// `Press again to exit`
  String get double_click_back {
    return Intl.message(
      'Press again to exit',
      name: 'double_click_back',
      desc: '',
      args: [],
    );
  }

  /// `Read`
  String get read {
    return Intl.message('Read', name: 'read', desc: '', args: []);
  }

  /// `Gallery Comments`
  String get gallery_comments {
    return Intl.message(
      'Gallery Comments',
      name: 'gallery_comments',
      desc: '',
      args: [],
    );
  }

  /// `All Comment`
  String get all_comment {
    return Intl.message('All Comment', name: 'all_comment', desc: '', args: []);
  }

  /// `All Thumbnails`
  String get all_thumbnails {
    return Intl.message(
      'All Thumbnails',
      name: 'all_thumbnails',
      desc: '',
      args: [],
    );
  }

  /// `More Thumbnails`
  String get more_thumbnails {
    return Intl.message(
      'More Thumbnails',
      name: 'more_thumbnails',
      desc: '',
      args: [],
    );
  }

  /// `No more Thumbnails`
  String get no_more_thumbnails {
    return Intl.message(
      'No more Thumbnails',
      name: 'no_more_thumbnails',
      desc: '',
      args: [],
    );
  }

  /// `Thumbnails`
  String get thumbnails {
    return Intl.message('Thumbnails', name: 'thumbnails', desc: '', args: []);
  }

  /// `E·H`
  String get eh {
    return Intl.message('E·H', name: 'eh', desc: '', args: []);
  }

  /// `Download`
  String get download {
    return Intl.message('Download', name: 'download', desc: '', args: []);
  }

  /// `Advanced`
  String get advanced {
    return Intl.message('Advanced', name: 'advanced', desc: '', args: []);
  }

  /// `About`
  String get about {
    return Intl.message('About', name: 'about', desc: '', args: []);
  }

  /// `Preload Image`
  String get preload_image {
    return Intl.message(
      'Preload Image',
      name: 'preload_image',
      desc: '',
      args: [],
    );
  }

  /// `Language`
  String get language {
    return Intl.message('Language', name: 'language', desc: '', args: []);
  }

  /// `Theme`
  String get theme {
    return Intl.message('Theme', name: 'theme', desc: '', args: []);
  }

  /// `Follow System`
  String get follow_system {
    return Intl.message(
      'Follow System',
      name: 'follow_system',
      desc: '',
      args: [],
    );
  }

  /// `Ligth`
  String get light {
    return Intl.message('Ligth', name: 'light', desc: '', args: []);
  }

  /// `Dark`
  String get dark {
    return Intl.message('Dark', name: 'dark', desc: '', args: []);
  }

  /// `Custom Hosts`
  String get custom_hosts {
    return Intl.message(
      'Custom Hosts',
      name: 'custom_hosts',
      desc: '',
      args: [],
    );
  }

  /// `Cancel`
  String get cancel {
    return Intl.message('Cancel', name: 'cancel', desc: '', args: []);
  }

  /// `OK`
  String get ok {
    return Intl.message('OK', name: 'ok', desc: '', args: []);
  }

  /// `Back`
  String get back {
    return Intl.message('Back', name: 'back', desc: '', args: []);
  }

  /// `Done`
  String get done {
    return Intl.message('Done', name: 'done', desc: '', args: []);
  }

  /// `Delete`
  String get delete {
    return Intl.message('Delete', name: 'delete', desc: '', args: []);
  }

  /// `On`
  String get on {
    return Intl.message('On', name: 'on', desc: '', args: []);
  }

  /// `Off`
  String get off {
    return Intl.message('Off', name: 'off', desc: '', args: []);
  }

  /// `Dark mode effect`
  String get dark_mode_effect {
    return Intl.message(
      'Dark mode effect',
      name: 'dark_mode_effect',
      desc: '',
      args: [],
    );
  }

  /// `Graphite`
  String get gray_black {
    return Intl.message('Graphite', name: 'gray_black', desc: '', args: []);
  }

  /// `Pure black`
  String get pure_black {
    return Intl.message('Pure black', name: 'pure_black', desc: '', args: []);
  }

  /// `Domain fronting`
  String get domain_fronting {
    return Intl.message(
      'Domain fronting',
      name: 'domain_fronting',
      desc: '',
      args: [],
    );
  }

  /// `Clear cache`
  String get clear_cache {
    return Intl.message('Clear cache', name: 'clear_cache', desc: '', args: []);
  }

  /// `Search`
  String get search {
    return Intl.message('Search', name: 'search', desc: '', args: []);
  }

  /// `Advanced Options`
  String get s_Advanced_Options {
    return Intl.message(
      'Advanced Options',
      name: 's_Advanced_Options',
      desc: '',
      args: [],
    );
  }

  /// `Search Gallery Name`
  String get s_Search_Gallery_Name {
    return Intl.message(
      'Search Gallery Name',
      name: 's_Search_Gallery_Name',
      desc: '',
      args: [],
    );
  }

  /// `Search Gallery Tags`
  String get s_Search_Gallery_Tags {
    return Intl.message(
      'Search Gallery Tags',
      name: 's_Search_Gallery_Tags',
      desc: '',
      args: [],
    );
  }

  /// `Search Gallery Description`
  String get s_Search_Gallery_Description {
    return Intl.message(
      'Search Gallery Description',
      name: 's_Search_Gallery_Description',
      desc: '',
      args: [],
    );
  }

  /// `Search Torrent Filenames`
  String get s_Search_Torrent_Filenames {
    return Intl.message(
      'Search Torrent Filenames',
      name: 's_Search_Torrent_Filenames',
      desc: '',
      args: [],
    );
  }

  /// `Only Show Galleries With Torrents`
  String get s_Only_Show_Galleries_With_Torrents {
    return Intl.message(
      'Only Show Galleries With Torrents',
      name: 's_Only_Show_Galleries_With_Torrents',
      desc: '',
      args: [],
    );
  }

  /// `Search Low-Power Tags`
  String get s_Search_Low_Power_Tags {
    return Intl.message(
      'Search Low-Power Tags',
      name: 's_Search_Low_Power_Tags',
      desc: '',
      args: [],
    );
  }

  /// `Search Downvoted Tags`
  String get s_Search_Downvoted_Tags {
    return Intl.message(
      'Search Downvoted Tags',
      name: 's_Search_Downvoted_Tags',
      desc: '',
      args: [],
    );
  }

  /// `Show Expunged Galleries`
  String get s_Show_Expunged_Galleries {
    return Intl.message(
      'Show Expunged Galleries',
      name: 's_Show_Expunged_Galleries',
      desc: '',
      args: [],
    );
  }

  /// `Minimum Rating`
  String get s_Minimum_Rating {
    return Intl.message(
      'Minimum Rating',
      name: 's_Minimum_Rating',
      desc: '',
      args: [],
    );
  }

  /// `{rating} ⭐`
  String s_stars(Object rating) {
    return Intl.message('$rating ⭐', name: 's_stars', desc: '', args: [rating]);
  }

  /// `Between`
  String get s_Between {
    return Intl.message('Between', name: 's_Between', desc: '', args: []);
  }

  /// `and`
  String get s_and {
    return Intl.message('and', name: 's_and', desc: '', args: []);
  }

  /// `pages`
  String get s_pages {
    return Intl.message('pages', name: 's_pages', desc: '', args: []);
  }

  /// `Disable default filters`
  String get s_Disable_default_filters {
    return Intl.message(
      'Disable default filters',
      name: 's_Disable_default_filters',
      desc: '',
      args: [],
    );
  }

  /// `Search Name`
  String get s_Search_Fav_Name {
    return Intl.message(
      'Search Name',
      name: 's_Search_Fav_Name',
      desc: '',
      args: [],
    );
  }

  /// `Search Tags`
  String get s_Search_Fav_Tags {
    return Intl.message(
      'Search Tags',
      name: 's_Search_Fav_Tags',
      desc: '',
      args: [],
    );
  }

  /// `Search Note`
  String get s_Search_Fav_Note {
    return Intl.message(
      'Search Note',
      name: 's_Search_Fav_Note',
      desc: '',
      args: [],
    );
  }

  /// `Uploader`
  String get uploader {
    return Intl.message('Uploader', name: 'uploader', desc: '', args: []);
  }

  /// `Tags`
  String get tags {
    return Intl.message('Tags', name: 'tags', desc: '', args: []);
  }

  /// `Clear`
  String get clear_filter {
    return Intl.message('Clear', name: 'clear_filter', desc: '', args: []);
  }

  /// `Clear All History`
  String get t_Clear_all_history {
    return Intl.message(
      'Clear All History',
      name: 't_Clear_all_history',
      desc: '',
      args: [],
    );
  }

  /// `Gallery Site`
  String get galery_site {
    return Intl.message(
      'Gallery Site',
      name: 'galery_site',
      desc: '',
      args: [],
    );
  }

  /// `Current {site}`
  String current_site(Object site) {
    return Intl.message(
      'Current $site',
      name: 'current_site',
      desc: '',
      args: [site],
    );
  }

  /// `EHentai Settings`
  String get ehentai_settings {
    return Intl.message(
      'EHentai Settings',
      name: 'ehentai_settings',
      desc: '',
      args: [],
    );
  }

  /// `Setting on Website`
  String get setting_on_website {
    return Intl.message(
      'Setting on Website',
      name: 'setting_on_website',
      desc: '',
      args: [],
    );
  }

  /// `My Tags`
  String get ehentai_my_tags {
    return Intl.message('My Tags', name: 'ehentai_my_tags', desc: '', args: []);
  }

  /// `My Tags on Website`
  String get mytags_on_website {
    return Intl.message(
      'My Tags on Website',
      name: 'mytags_on_website',
      desc: '',
      args: [],
    );
  }

  /// `List Mode`
  String get list_mode {
    return Intl.message('List Mode', name: 'list_mode', desc: '', args: []);
  }

  /// `List - Medium`
  String get listmode_medium {
    return Intl.message(
      'List - Medium',
      name: 'listmode_medium',
      desc: '',
      args: [],
    );
  }

  /// `List - Small`
  String get listmode_small {
    return Intl.message(
      'List - Small',
      name: 'listmode_small',
      desc: '',
      args: [],
    );
  }

  /// `Waterfall`
  String get listmode_waterfall {
    return Intl.message(
      'Waterfall',
      name: 'listmode_waterfall',
      desc: '',
      args: [],
    );
  }

  /// `WaterfallFlow - Large`
  String get listmode_waterfall_large {
    return Intl.message(
      'WaterfallFlow - Large',
      name: 'listmode_waterfall_large',
      desc: '',
      args: [],
    );
  }

  /// `Grid`
  String get listmode_grid {
    return Intl.message('Grid', name: 'listmode_grid', desc: '', args: []);
  }

  /// `Grid - Tags`
  String get listmode_grid_tags {
    return Intl.message(
      'Grid - Tags',
      name: 'listmode_grid_tags',
      desc: '',
      args: [],
    );
  }

  /// `Favorites Order`
  String get favorites_order {
    return Intl.message(
      'Favorites Order',
      name: 'favorites_order',
      desc: '',
      args: [],
    );
  }

  /// `Use Posted`
  String get favorites_order_Use_posted {
    return Intl.message(
      'Use Posted',
      name: 'favorites_order_Use_posted',
      desc: '',
      args: [],
    );
  }

  /// `Use Favorited`
  String get favorites_order_Use_favorited {
    return Intl.message(
      'Use Favorited',
      name: 'favorites_order_Use_favorited',
      desc: '',
      args: [],
    );
  }

  /// `Show Japanese Title`
  String get show_jpn_title {
    return Intl.message(
      'Show Japanese Title',
      name: 'show_jpn_title',
      desc: '',
      args: [],
    );
  }

  /// `Current Version`
  String get current_version {
    return Intl.message(
      'Current Version',
      name: 'current_version',
      desc: '',
      args: [],
    );
  }

  /// `Maximum History`
  String get max_history {
    return Intl.message(
      'Maximum History',
      name: 'max_history',
      desc: '',
      args: [],
    );
  }

  /// `Unlimited`
  String get unlimited {
    return Intl.message('Unlimited', name: 'unlimited', desc: '', args: []);
  }

  /// `Archiver`
  String get p_Archiver {
    return Intl.message('Archiver', name: 'p_Archiver', desc: '', args: []);
  }

  /// `Download`
  String get p_Download {
    return Intl.message('Download', name: 'p_Download', desc: '', args: []);
  }

  /// `Similar`
  String get p_Similar {
    return Intl.message('Similar', name: 'p_Similar', desc: '', args: []);
  }

  /// `Torrent`
  String get p_Torrent {
    return Intl.message('Torrent', name: 'p_Torrent', desc: '', args: []);
  }

  /// `Rate`
  String get p_Rate {
    return Intl.message('Rate', name: 'p_Rate', desc: '', args: []);
  }

  /// `Read setting`
  String get read_setting {
    return Intl.message(
      'Read setting',
      name: 'read_setting',
      desc: '',
      args: [],
    );
  }

  /// `Reading direction`
  String get reading_direction {
    return Intl.message(
      'Reading direction',
      name: 'reading_direction',
      desc: '',
      args: [],
    );
  }

  /// `Screen orientation`
  String get screen_orientation {
    return Intl.message(
      'Screen orientation',
      name: 'screen_orientation',
      desc: '',
      args: [],
    );
  }

  /// `Follow system`
  String get orientation_system {
    return Intl.message(
      'Follow system',
      name: 'orientation_system',
      desc: '',
      args: [],
    );
  }

  /// `Portrait up`
  String get orientation_portraitUp {
    return Intl.message(
      'Portrait up',
      name: 'orientation_portraitUp',
      desc: '',
      args: [],
    );
  }

  /// `Landscape left`
  String get orientation_landscapeLeft {
    return Intl.message(
      'Landscape left',
      name: 'orientation_landscapeLeft',
      desc: '',
      args: [],
    );
  }

  /// `Landscape right`
  String get orientation_landscapeRight {
    return Intl.message(
      'Landscape right',
      name: 'orientation_landscapeRight',
      desc: '',
      args: [],
    );
  }

  /// `Auto`
  String get orientation_auto {
    return Intl.message('Auto', name: 'orientation_auto', desc: '', args: []);
  }

  /// `Show page interval`
  String get show_page_interval {
    return Intl.message(
      'Show page interval',
      name: 'show_page_interval',
      desc: '',
      args: [],
    );
  }

  /// `Left to right`
  String get left_to_right {
    return Intl.message(
      'Left to right',
      name: 'left_to_right',
      desc: '',
      args: [],
    );
  }

  /// `Right to left`
  String get right_to_left {
    return Intl.message(
      'Right to left',
      name: 'right_to_left',
      desc: '',
      args: [],
    );
  }

  /// `Top to bottom`
  String get top_to_bottom {
    return Intl.message(
      'Top to bottom',
      name: 'top_to_bottom',
      desc: '',
      args: [],
    );
  }

  /// `Tabbar setting`
  String get tabbar_setting {
    return Intl.message(
      'Tabbar setting',
      name: 'tabbar_setting',
      desc: '',
      args: [],
    );
  }

  /// `Long press and drag to sort`
  String get tab_sort {
    return Intl.message(
      'Long press and drag to sort',
      name: 'tab_sort',
      desc: '',
      args: [],
    );
  }

  /// `Add to favorites`
  String get add_to_favorites {
    return Intl.message(
      'Add to favorites',
      name: 'add_to_favorites',
      desc: '',
      args: [],
    );
  }

  /// `Remove from favorites`
  String get remove_from_favorites {
    return Intl.message(
      'Remove from favorites',
      name: 'remove_from_favorites',
      desc: '',
      args: [],
    );
  }

  /// `Change to favorites`
  String get change_to_favorites {
    return Intl.message(
      'Change to favorites',
      name: 'change_to_favorites',
      desc: '',
      args: [],
    );
  }

  /// `Quick search`
  String get quick_search {
    return Intl.message(
      'Quick search',
      name: 'quick_search',
      desc: '',
      args: [],
    );
  }

  /// `Add to search`
  String get add_quick_search {
    return Intl.message(
      'Add to search',
      name: 'add_quick_search',
      desc: '',
      args: [],
    );
  }

  /// `Show filter`
  String get show_filter {
    return Intl.message('Show filter', name: 'show_filter', desc: '', args: []);
  }

  /// `Search type`
  String get search_type {
    return Intl.message('Search type', name: 'search_type', desc: '', args: []);
  }

  /// `Reload image`
  String get reload_image {
    return Intl.message(
      'Reload image',
      name: 'reload_image',
      desc: '',
      args: [],
    );
  }

  /// `Share image`
  String get share_image {
    return Intl.message('Share image', name: 'share_image', desc: '', args: []);
  }

  /// `Saved successfully`
  String get saved_successfully {
    return Intl.message(
      'Saved successfully',
      name: 'saved_successfully',
      desc: '',
      args: [],
    );
  }

  /// `Save into the album`
  String get save_into_album {
    return Intl.message(
      'Save into the album',
      name: 'save_into_album',
      desc: '',
      args: [],
    );
  }

  /// `System share`
  String get system_share {
    return Intl.message(
      'System share',
      name: 'system_share',
      desc: '',
      args: [],
    );
  }

  /// `Load failed, tap to retry`
  String get list_load_more_fail {
    return Intl.message(
      'Load failed, tap to retry',
      name: 'list_load_more_fail',
      desc: '',
      args: [],
    );
  }

  /// `Copy`
  String get copy {
    return Intl.message('Copy', name: 'copy', desc: '', args: []);
  }

  /// `Copied to clipboard`
  String get copied_to_clipboard {
    return Intl.message(
      'Copied to clipboard',
      name: 'copied_to_clipboard',
      desc: '',
      args: [],
    );
  }

  /// `KEEP IT SAFE`
  String get KEEP_IT_SAFE {
    return Intl.message(
      'KEEP IT SAFE',
      name: 'KEEP_IT_SAFE',
      desc: '',
      args: [],
    );
  }

  /// `Share`
  String get share {
    return Intl.message('Share', name: 'share', desc: '', args: []);
  }

  /// `Security`
  String get security {
    return Intl.message('Security', name: 'security', desc: '', args: []);
  }

  /// `Blurring in recent tasks`
  String get security_blurredInRecentTasks {
    return Intl.message(
      'Blurring in recent tasks',
      name: 'security_blurredInRecentTasks',
      desc: '',
      args: [],
    );
  }

  /// `Auto-lock`
  String get autoLock {
    return Intl.message('Auto-lock', name: 'autoLock', desc: '', args: []);
  }

  /// `Disabled`
  String get disabled {
    return Intl.message('Disabled', name: 'disabled', desc: '', args: []);
  }

  /// `Instantly`
  String get instantly {
    return Intl.message('Instantly', name: 'instantly', desc: '', args: []);
  }

  /// `hours`
  String get hours {
    return Intl.message('hours', name: 'hours', desc: '', args: []);
  }

  /// `min`
  String get min {
    return Intl.message('min', name: 'min', desc: '', args: []);
  }

  /// `second`
  String get second {
    return Intl.message('second', name: 'second', desc: '', args: []);
  }

  /// `Loading`
  String get loading {
    return Intl.message('Loading', name: 'loading', desc: '', args: []);
  }

  /// `Search history`
  String get search_history {
    return Intl.message(
      'Search history',
      name: 'search_history',
      desc: '',
      args: [],
    );
  }

  /// `Clear search history`
  String get clear_search_history {
    return Intl.message(
      'Clear search history',
      name: 'clear_search_history',
      desc: '',
      args: [],
    );
  }

  /// `Vote Up`
  String get tag_vote_up {
    return Intl.message('Vote Up', name: 'tag_vote_up', desc: '', args: []);
  }

  /// `Vote Down`
  String get tag_vote_down {
    return Intl.message('Vote Down', name: 'tag_vote_down', desc: '', args: []);
  }

  /// `Withdraw Vote`
  String get tag_withdraw_vote {
    return Intl.message(
      'Withdraw Vote',
      name: 'tag_withdraw_vote',
      desc: '',
      args: [],
    );
  }

  /// `Add tags`
  String get add_tags {
    return Intl.message('Add tags', name: 'add_tags', desc: '', args: []);
  }

  /// `Enter new tags, separated with comma`
  String get add_tag_placeholder {
    return Intl.message(
      'Enter new tags, separated with comma',
      name: 'add_tag_placeholder',
      desc: '',
      args: [],
    );
  }

  /// `Vote successfully`
  String get vote_successfully {
    return Intl.message(
      'Vote successfully',
      name: 'vote_successfully',
      desc: '',
      args: [],
    );
  }

  /// `Vote up successfully`
  String get vote_up_successfully {
    return Intl.message(
      'Vote up successfully',
      name: 'vote_up_successfully',
      desc: '',
      args: [],
    );
  }

  /// `Vote down successfully`
  String get vote_down_successfully {
    return Intl.message(
      'Vote down successfully',
      name: 'vote_down_successfully',
      desc: '',
      args: [],
    );
  }

  /// `Vibrate feedback`
  String get vibrate_feedback {
    return Intl.message(
      'Vibrate feedback',
      name: 'vibrate_feedback',
      desc: '',
      args: [],
    );
  }

  /// `Expand`
  String get expand {
    return Intl.message('Expand', name: 'expand', desc: '', args: []);
  }

  /// `Collapse`
  String get collapse {
    return Intl.message('Collapse', name: 'collapse', desc: '', args: []);
  }

  /// `Download Location`
  String get download_location {
    return Intl.message(
      'Download Location',
      name: 'download_location',
      desc: '',
      args: [],
    );
  }

  /// `One Step Favorite`
  String get one_step_favorite {
    return Intl.message(
      'One Step Favorite',
      name: 'one_step_favorite',
      desc: '',
      args: [],
    );
  }

  /// `Quickly add gallery to favorite, short press to save to the last selected favorite, long press to display the favorite dialog.`
  String get one_step_favorite_desc {
    return Intl.message(
      'Quickly add gallery to favorite, short press to save to the last selected favorite, long press to display the favorite dialog.',
      name: 'one_step_favorite_desc',
      desc: '',
      args: [],
    );
  }

  /// `Last Favorites, long press to manually select`
  String get last_favorites {
    return Intl.message(
      'Last Favorites, long press to manually select',
      name: 'last_favorites',
      desc: '',
      args: [],
    );
  }

  /// `Clipboard detection`
  String get clipboard_detection {
    return Intl.message(
      'Clipboard detection',
      name: 'clipboard_detection',
      desc: '',
      args: [],
    );
  }

  /// `Automatically detect clipboard gallery links`
  String get clipboard_detection_desc {
    return Intl.message(
      'Automatically detect clipboard gallery links',
      name: 'clipboard_detection_desc',
      desc: '',
      args: [],
    );
  }

  /// `Jump to Page`
  String get jump_to_page {
    return Intl.message(
      'Jump to Page',
      name: 'jump_to_page',
      desc: '',
      args: [],
    );
  }

  /// `Page range`
  String get page_range {
    return Intl.message('Page range', name: 'page_range', desc: '', args: []);
  }

  /// `Page range error`
  String get page_range_error {
    return Intl.message(
      'Page range error',
      name: 'page_range_error',
      desc: '',
      args: [],
    );
  }

  /// `Input error`
  String get input_error {
    return Intl.message('Input error', name: 'input_error', desc: '', args: []);
  }

  /// `Input empty`
  String get input_empty {
    return Intl.message('Input empty', name: 'input_empty', desc: '', args: []);
  }

  /// `Allow media scan`
  String get allow_media_scan {
    return Intl.message(
      'Allow media scan',
      name: 'allow_media_scan',
      desc: '',
      args: [],
    );
  }

  /// `Multi download`
  String get multi_download {
    return Intl.message(
      'Multi download',
      name: 'multi_download',
      desc: '',
      args: [],
    );
  }

  /// `Max concurrent gallery downloads`
  String get concurrent_galleries {
    return Intl.message(
      'Max concurrent gallery downloads',
      name: 'concurrent_galleries',
      desc: '',
      args: [],
    );
  }

  /// `Downloaded`
  String get downloaded {
    return Intl.message('Downloaded', name: 'downloaded', desc: '', args: []);
  }

  /// `Downloading`
  String get downloading {
    return Intl.message('Downloading', name: 'downloading', desc: '', args: []);
  }

  /// `Paused`
  String get paused {
    return Intl.message('Paused', name: 'paused', desc: '', args: []);
  }

  /// `All-Time`
  String get tolist_alltime {
    return Intl.message('All-Time', name: 'tolist_alltime', desc: '', args: []);
  }

  /// `Past Year`
  String get tolist_past_year {
    return Intl.message(
      'Past Year',
      name: 'tolist_past_year',
      desc: '',
      args: [],
    );
  }

  /// `Past Month`
  String get tolist_past_month {
    return Intl.message(
      'Past Month',
      name: 'tolist_past_month',
      desc: '',
      args: [],
    );
  }

  /// `Yesterday`
  String get tolist_yesterday {
    return Intl.message(
      'Yesterday',
      name: 'tolist_yesterday',
      desc: '',
      args: [],
    );
  }

  /// `Tablet layout`
  String get tablet_layout {
    return Intl.message(
      'Tablet layout',
      name: 'tablet_layout',
      desc: '',
      args: [],
    );
  }

  /// `WebDAV Account`
  String get webdav_Account {
    return Intl.message(
      'WebDAV Account',
      name: 'webdav_Account',
      desc: '',
      args: [],
    );
  }

  /// `Sync history`
  String get sync_history {
    return Intl.message(
      'Sync history',
      name: 'sync_history',
      desc: '',
      args: [],
    );
  }

  /// `Sync read progress`
  String get sync_read_progress {
    return Intl.message(
      'Sync read progress',
      name: 'sync_read_progress',
      desc: '',
      args: [],
    );
  }

  /// `Sync group`
  String get sync_group {
    return Intl.message('Sync group', name: 'sync_group', desc: '', args: []);
  }

  /// `Sync quick search`
  String get sync_quick_search {
    return Intl.message(
      'Sync quick search',
      name: 'sync_quick_search',
      desc: '',
      args: [],
    );
  }

  /// `Skip`
  String get skip {
    return Intl.message('Skip', name: 'skip', desc: '', args: []);
  }

  /// `Export`
  String get export {
    return Intl.message('Export', name: 'export', desc: '', args: []);
  }

  /// `Read from clipboard`
  String get read_from_clipboard {
    return Intl.message(
      'Read from clipboard',
      name: 'read_from_clipboard',
      desc: '',
      args: [],
    );
  }

  /// `Delete Task`
  String get delete_task {
    return Intl.message('Delete Task', name: 'delete_task', desc: '', args: []);
  }

  /// `Delete task only`
  String get delete_task_only {
    return Intl.message(
      'Delete task only',
      name: 'delete_task_only',
      desc: '',
      args: [],
    );
  }

  /// `Delete task and content`
  String get delete_task_and_content {
    return Intl.message(
      'Delete task and content',
      name: 'delete_task_and_content',
      desc: '',
      args: [],
    );
  }

  /// `Profile`
  String get uc_profile {
    return Intl.message('Profile', name: 'uc_profile', desc: '', args: []);
  }

  /// `Selected`
  String get uc_selected {
    return Intl.message('Selected', name: 'uc_selected', desc: '', args: []);
  }

  /// `Rename`
  String get uc_rename {
    return Intl.message('Rename', name: 'uc_rename', desc: '', args: []);
  }

  /// `Create New`
  String get uc_crt_profile {
    return Intl.message(
      'Create New',
      name: 'uc_crt_profile',
      desc: '',
      args: [],
    );
  }

  /// `Delete Profile`
  String get uc_del_profile {
    return Intl.message(
      'Delete Profile',
      name: 'uc_del_profile',
      desc: '',
      args: [],
    );
  }

  /// `Set as Default`
  String get uc_set_as_def {
    return Intl.message(
      'Set as Default',
      name: 'uc_set_as_def',
      desc: '',
      args: [],
    );
  }

  /// `Image Load Settings`
  String get uc_img_load_setting {
    return Intl.message(
      'Image Load Settings',
      name: 'uc_img_load_setting',
      desc: '',
      args: [],
    );
  }

  /// `Through the H@H`
  String get uc_thor_hath {
    return Intl.message(
      'Through the H@H',
      name: 'uc_thor_hath',
      desc: '',
      args: [],
    );
  }

  /// `Image Size Settings`
  String get uc_img_size_setting {
    return Intl.message(
      'Image Size Settings',
      name: 'uc_img_size_setting',
      desc: '',
      args: [],
    );
  }

  /// `Resample Resolution`
  String get uc_res_res {
    return Intl.message(
      'Resample Resolution',
      name: 'uc_res_res',
      desc: '',
      args: [],
    );
  }

  /// `Images are normally resampled to 1280 pixels of horizontal resolution for online viewing. You can select one of the above alternative resolutions.`
  String get uc_res_res_desc {
    return Intl.message(
      'Images are normally resampled to 1280 pixels of horizontal resolution for online viewing. You can select one of the above alternative resolutions.',
      name: 'uc_res_res_desc',
      desc: '',
      args: [],
    );
  }

  /// `Horizontal`
  String get uc_img_horiz {
    return Intl.message('Horizontal', name: 'uc_img_horiz', desc: '', args: []);
  }

  /// `Vertical`
  String get uc_img_vert {
    return Intl.message('Vertical', name: 'uc_img_vert', desc: '', args: []);
  }

  /// `While the site will automatically scale down images to fit your screen width, you can also manually restrict the maximum display size of an image. Like the automatic scaling, this does not resample the image, as the resizing is done browser-side. (0 = no limit)`
  String get uc_img_cussize_desc {
    return Intl.message(
      'While the site will automatically scale down images to fit your screen width, you can also manually restrict the maximum display size of an image. Like the automatic scaling, this does not resample the image, as the resizing is done browser-side. (0 = no limit)',
      name: 'uc_img_cussize_desc',
      desc: '',
      args: [],
    );
  }

  /// `Gallery Name Display`
  String get uc_name_display {
    return Intl.message(
      'Gallery Name Display',
      name: 'uc_name_display',
      desc: '',
      args: [],
    );
  }

  /// `Many galleries have both an English/Romanized title and a title in Japanese script. Which gallery name would you like as default?`
  String get uc_name_display_desc {
    return Intl.message(
      'Many galleries have both an English/Romanized title and a title in Japanese script. Which gallery name would you like as default?',
      name: 'uc_name_display_desc',
      desc: '',
      args: [],
    );
  }

  /// `Archiver Settings`
  String get uc_archiver_set {
    return Intl.message(
      'Archiver Settings',
      name: 'uc_archiver_set',
      desc: '',
      args: [],
    );
  }

  /// `The default behavior for the Archiver is to confirm the cost and selection for original or resampled archive, then present a link that can be clicked or copied elsewhere. You can change this behavior here.`
  String get uc_archiver_desc {
    return Intl.message(
      'The default behavior for the Archiver is to confirm the cost and selection for original or resampled archive, then present a link that can be clicked or copied elsewhere. You can change this behavior here.',
      name: 'uc_archiver_desc',
      desc: '',
      args: [],
    );
  }

  /// `Front Page`
  String get uc_front_page {
    return Intl.message(
      'Front Page',
      name: 'uc_front_page',
      desc: '',
      args: [],
    );
  }

  /// `Front Page Display mode`
  String get uc_front_page_dis_mode {
    return Intl.message(
      'Front Page Display mode',
      name: 'uc_front_page_dis_mode',
      desc: '',
      args: [],
    );
  }

  /// `Favorites`
  String get uc_fav {
    return Intl.message('Favorites', name: 'uc_fav', desc: '', args: []);
  }

  /// `Default sort`
  String get uc_fav_sort {
    return Intl.message(
      'Default sort',
      name: 'uc_fav_sort',
      desc: '',
      args: [],
    );
  }

  /// `You can also select your default sort order for galleries on your favorites page. Note that favorites added prior to the March 2016 revamp did not store a timestamp, and will use the gallery posted time regardless of this setting.`
  String get uc_fav_sort_desc {
    return Intl.message(
      'You can also select your default sort order for galleries on your favorites page. Note that favorites added prior to the March 2016 revamp did not store a timestamp, and will use the gallery posted time regardless of this setting.',
      name: 'uc_fav_sort_desc',
      desc: '',
      args: [],
    );
  }

  /// `Ratings Colors`
  String get uc_rating {
    return Intl.message(
      'Ratings Colors',
      name: 'uc_rating',
      desc: '',
      args: [],
    );
  }

  /// `By default, galleries that you have rated will appear with red stars for ratings of 2 stars and below, green for ratings between 2.5 and 4 stars, and blue for ratings of 4.5 or 5 stars. You can customize this by entering your desired color combination below.\n Each letter represents one star. The default RRGGB means R(ed) for the first and second star, G(reen) for the third and fourth, and B(lue) for the fifth. You can also use (Y)ellow for the normal stars. Any five-letter R/G/B/Y combo works.`
  String get uc_rating_desc {
    return Intl.message(
      'By default, galleries that you have rated will appear with red stars for ratings of 2 stars and below, green for ratings between 2.5 and 4 stars, and blue for ratings of 4.5 or 5 stars. You can customize this by entering your desired color combination below.\n Each letter represents one star. The default RRGGB means R(ed) for the first and second star, G(reen) for the third and fourth, and B(lue) for the fifth. You can also use (Y)ellow for the normal stars. Any five-letter R/G/B/Y combo works.',
      name: 'uc_rating_desc',
      desc: '',
      args: [],
    );
  }

  /// `Tag Namespaces`
  String get uc_tag_namesp {
    return Intl.message(
      'Tag Namespaces',
      name: 'uc_tag_namesp',
      desc: '',
      args: [],
    );
  }

  /// `reclass`
  String get uc_reclass {
    return Intl.message('reclass', name: 'uc_reclass', desc: '', args: []);
  }

  /// `language`
  String get uc_language {
    return Intl.message('language', name: 'uc_language', desc: '', args: []);
  }

  /// `parody`
  String get uc_parody {
    return Intl.message('parody', name: 'uc_parody', desc: '', args: []);
  }

  /// `character`
  String get uc_character {
    return Intl.message('character', name: 'uc_character', desc: '', args: []);
  }

  /// `group`
  String get uc_group {
    return Intl.message('group', name: 'uc_group', desc: '', args: []);
  }

  /// `artist`
  String get uc_artist {
    return Intl.message('artist', name: 'uc_artist', desc: '', args: []);
  }

  /// `male`
  String get uc_male {
    return Intl.message('male', name: 'uc_male', desc: '', args: []);
  }

  /// `female`
  String get uc_female {
    return Intl.message('female', name: 'uc_female', desc: '', args: []);
  }

  /// `If you want to exclude certain namespaces from a default tag search, you can check those abover. Note that this does not prevent galleries with tags in these namespaces from appearing, it just makes it so that when searching tags, it will forego those namespaces.`
  String get uc_xt_desc {
    return Intl.message(
      'If you want to exclude certain namespaces from a default tag search, you can check those abover. Note that this does not prevent galleries with tags in these namespaces from appearing, it just makes it so that when searching tags, it will forego those namespaces.',
      name: 'uc_xt_desc',
      desc: '',
      args: [],
    );
  }

  /// `Tag Filtering Threshold`
  String get uc_tag_ft {
    return Intl.message(
      'Tag Filtering Threshold',
      name: 'uc_tag_ft',
      desc: '',
      args: [],
    );
  }

  /// `You can soft filter tags by adding them to My Tags with a negative weight. If a gallery has tags that add up to weight abover this value, it is filtered from view. This threshold can be set between 0 and -9999.`
  String get uc_tag_ft_desc {
    return Intl.message(
      'You can soft filter tags by adding them to My Tags with a negative weight. If a gallery has tags that add up to weight abover this value, it is filtered from view. This threshold can be set between 0 and -9999.',
      name: 'uc_tag_ft_desc',
      desc: '',
      args: [],
    );
  }

  /// `Tag Watching Threshold`
  String get uc_tag_wt {
    return Intl.message(
      'Tag Watching Threshold',
      name: 'uc_tag_wt',
      desc: '',
      args: [],
    );
  }

  /// `Recently uploaded galleries will be included on the watched screen if it has at least one watched tag with positive weight, and the sum of weights on its watched tags add up to this value or higher. This threshold can be set between 0 and 9999.`
  String get uc_tag_wt_desc {
    return Intl.message(
      'Recently uploaded galleries will be included on the watched screen if it has at least one watched tag with positive weight, and the sum of weights on its watched tags add up to this value or higher. This threshold can be set between 0 and 9999.',
      name: 'uc_tag_wt_desc',
      desc: '',
      args: [],
    );
  }

  /// `Excluded Languages`
  String get uc_exc_lang {
    return Intl.message(
      'Excluded Languages',
      name: 'uc_exc_lang',
      desc: '',
      args: [],
    );
  }

  /// `If you wish to hide galleries in certain languages from the gallery list and searches, select them from the list abover.\nNote that matching galleries will never appear regardless of your search query.`
  String get uc_exc_lang_desc {
    return Intl.message(
      'If you wish to hide galleries in certain languages from the gallery list and searches, select them from the list abover.\nNote that matching galleries will never appear regardless of your search query.',
      name: 'uc_exc_lang_desc',
      desc: '',
      args: [],
    );
  }

  /// `Excluded Uploaders`
  String get uc_exc_up {
    return Intl.message(
      'Excluded Uploaders',
      name: 'uc_exc_up',
      desc: '',
      args: [],
    );
  }

  /// `If you wish to hide galleries from certain uploaders from the gallery list and searches, add them abover. Put one username per line.\nNote that galleries from these uploaders will never appear regardless of your search query.`
  String get uc_exc_up_desc {
    return Intl.message(
      'If you wish to hide galleries from certain uploaders from the gallery list and searches, add them abover. Put one username per line.\nNote that galleries from these uploaders will never appear regardless of your search query.',
      name: 'uc_exc_up_desc',
      desc: '',
      args: [],
    );
  }

  /// `Search Result Count`
  String get uc_search_r_count {
    return Intl.message(
      'Search Result Count',
      name: 'uc_search_r_count',
      desc: '',
      args: [],
    );
  }

  /// `How many results would you like per page for the index/search page and torrent search pages? (Hath Perk: Paging Enlargement Required)`
  String get uc_search_r_count_desc {
    return Intl.message(
      'How many results would you like per page for the index/search page and torrent search pages? (Hath Perk: Paging Enlargement Required)',
      name: 'uc_search_r_count_desc',
      desc: '',
      args: [],
    );
  }

  /// `Thumbnail Settings`
  String get uc_thumb_setting {
    return Intl.message(
      'Thumbnail Settings',
      name: 'uc_thumb_setting',
      desc: '',
      args: [],
    );
  }

  /// `mouse-over thumbnails`
  String get uc_mose_over_thumb {
    return Intl.message(
      'mouse-over thumbnails',
      name: 'uc_mose_over_thumb',
      desc: '',
      args: [],
    );
  }

  /// `Size`
  String get uc_thumb_size {
    return Intl.message('Size', name: 'uc_thumb_size', desc: '', args: []);
  }

  /// `Row`
  String get uc_thumb_row {
    return Intl.message('Row', name: 'uc_thumb_row', desc: '', args: []);
  }

  /// `Thumbnail Scaling`
  String get uc_thumb_scaling {
    return Intl.message(
      'Thumbnail Scaling',
      name: 'uc_thumb_scaling',
      desc: '',
      args: [],
    );
  }

  /// `Thumbnails on the thumbnail and extended gallery list views can be scaled to a custom value between 75% and 150%.`
  String get uc_thumb_scaling_desc {
    return Intl.message(
      'Thumbnails on the thumbnail and extended gallery list views can be scaled to a custom value between 75% and 150%.',
      name: 'uc_thumb_scaling_desc',
      desc: '',
      args: [],
    );
  }

  /// `Viewport Override`
  String get uc_viewport_or {
    return Intl.message(
      'Viewport Override',
      name: 'uc_viewport_or',
      desc: '',
      args: [],
    );
  }

  /// `Allows you to override the virtual width of the site for mobile devices. This is normally determined automatically by your device based on its DPI. Sensible values at 100% thumbnail scale are between 640 and 1400.`
  String get uc_viewport_or_desc {
    return Intl.message(
      'Allows you to override the virtual width of the site for mobile devices. This is normally determined automatically by your device based on its DPI. Sensible values at 100% thumbnail scale are between 640 and 1400.',
      name: 'uc_viewport_or_desc',
      desc: '',
      args: [],
    );
  }

  /// `Gallery Comments`
  String get uc_gallery_comments {
    return Intl.message(
      'Gallery Comments',
      name: 'uc_gallery_comments',
      desc: '',
      args: [],
    );
  }

  /// `Sort order`
  String get uc_comments_sort_order {
    return Intl.message(
      'Sort order',
      name: 'uc_comments_sort_order',
      desc: '',
      args: [],
    );
  }

  /// `Show votes`
  String get uc_comments_show_votes {
    return Intl.message(
      'Show votes',
      name: 'uc_comments_show_votes',
      desc: '',
      args: [],
    );
  }

  /// `Gallery Tags`
  String get uc_tag {
    return Intl.message('Gallery Tags', name: 'uc_tag', desc: '', args: []);
  }

  /// `Gallery Tags Sort order`
  String get uc_tag_short_order {
    return Intl.message(
      'Gallery Tags Sort order',
      name: 'uc_tag_short_order',
      desc: '',
      args: [],
    );
  }

  /// `Thumbnail Labeling`
  String get uc_show_page_num {
    return Intl.message(
      'Thumbnail Labeling',
      name: 'uc_show_page_num',
      desc: '',
      args: [],
    );
  }

  /// `Hentai@Home Local Network Host`
  String get uc_hath_local_host {
    return Intl.message(
      'Hentai@Home Local Network Host',
      name: 'uc_hath_local_host',
      desc: '',
      args: [],
    );
  }

  /// `IP Address:Port`
  String get uc_ip_addr_port {
    return Intl.message(
      'IP Address:Port',
      name: 'uc_ip_addr_port',
      desc: '',
      args: [],
    );
  }

  /// `This setting can be used if you have a H@H client running on your local network with the same public IP you browse the site with. Some routers are buggy and cannot route requests back to its own IP; this allows you to work around this problem.\nIf you are running the client on the same PC you browse from, use the loopback address (127.0.0.1:port). If the client is running on another computer on your network, use its local network IP. Some browser configurations prevent external web sites from accessing URLs with local network IPs, the site must then be whitelisted for this to work.`
  String get uc_hath_local_host_desc {
    return Intl.message(
      'This setting can be used if you have a H@H client running on your local network with the same public IP you browse the site with. Some routers are buggy and cannot route requests back to its own IP; this allows you to work around this problem.\nIf you are running the client on the same PC you browse from, use the loopback address (127.0.0.1:port). If the client is running on another computer on your network, use its local network IP. Some browser configurations prevent external web sites from accessing URLs with local network IPs, the site must then be whitelisted for this to work.',
      name: 'uc_hath_local_host_desc',
      desc: '',
      args: [],
    );
  }

  /// `Original Images`
  String get uc_ori_image {
    return Intl.message(
      'Original Images',
      name: 'uc_ori_image',
      desc: '',
      args: [],
    );
  }

  /// `Use original images instead of the resampled versions? Resampled images will still be used if you select a horizonal resolution different than "Auto" above and the image in question is wider, or if the original image is larger than 10 MiB (or 4 MiB for galleries older than one year).`
  String get uc_ori_image_desc {
    return Intl.message(
      'Use original images instead of the resampled versions? Resampled images will still be used if you select a horizonal resolution different than "Auto" above and the image in question is wider, or if the original image is larger than 10 MiB (or 4 MiB for galleries older than one year).',
      name: 'uc_ori_image_desc',
      desc: '',
      args: [],
    );
  }

  /// `Multi-Page Viewer`
  String get uc_mpv {
    return Intl.message(
      'Multi-Page Viewer',
      name: 'uc_mpv',
      desc: '',
      args: [],
    );
  }

  /// `Always use`
  String get uc_mpv_always {
    return Intl.message(
      'Always use',
      name: 'uc_mpv_always',
      desc: '',
      args: [],
    );
  }

  /// `Display Style`
  String get uc_mpv_stype {
    return Intl.message(
      'Display Style',
      name: 'uc_mpv_stype',
      desc: '',
      args: [],
    );
  }

  /// `Thumbnail Pane`
  String get uc_mpv_thumb_pane {
    return Intl.message(
      'Thumbnail Pane',
      name: 'uc_mpv_thumb_pane',
      desc: '',
      args: [],
    );
  }

  /// `pixels`
  String get uc_pixels {
    return Intl.message('pixels', name: 'uc_pixels', desc: '', args: []);
  }

  /// `Original`
  String get uc_Original {
    return Intl.message('Original', name: 'uc_Original', desc: '', args: []);
  }

  /// `Translated`
  String get uc_Translated {
    return Intl.message(
      'Translated',
      name: 'uc_Translated',
      desc: '',
      args: [],
    );
  }

  /// `Rewrite`
  String get uc_Rewrite {
    return Intl.message('Rewrite', name: 'uc_Rewrite', desc: '', args: []);
  }

  /// `Japanese`
  String get uc_Japanese {
    return Intl.message('Japanese', name: 'uc_Japanese', desc: '', args: []);
  }

  /// `English`
  String get uc_English {
    return Intl.message('English', name: 'uc_English', desc: '', args: []);
  }

  /// `Chinese`
  String get uc_Chinese {
    return Intl.message('Chinese', name: 'uc_Chinese', desc: '', args: []);
  }

  /// `Dutch`
  String get uc_Dutch {
    return Intl.message('Dutch', name: 'uc_Dutch', desc: '', args: []);
  }

  /// `French`
  String get uc_French {
    return Intl.message('French', name: 'uc_French', desc: '', args: []);
  }

  /// `German`
  String get uc_German {
    return Intl.message('German', name: 'uc_German', desc: '', args: []);
  }

  /// `Hungarian`
  String get uc_Hungarian {
    return Intl.message('Hungarian', name: 'uc_Hungarian', desc: '', args: []);
  }

  /// `Italian`
  String get uc_Italian {
    return Intl.message('Italian', name: 'uc_Italian', desc: '', args: []);
  }

  /// `Korean`
  String get uc_Korean {
    return Intl.message('Korean', name: 'uc_Korean', desc: '', args: []);
  }

  /// `Polish`
  String get uc_Polish {
    return Intl.message('Polish', name: 'uc_Polish', desc: '', args: []);
  }

  /// `Portuguese`
  String get uc_Portuguese {
    return Intl.message(
      'Portuguese',
      name: 'uc_Portuguese',
      desc: '',
      args: [],
    );
  }

  /// `Russian`
  String get uc_Russian {
    return Intl.message('Russian', name: 'uc_Russian', desc: '', args: []);
  }

  /// `Spanish`
  String get uc_Spanish {
    return Intl.message('Spanish', name: 'uc_Spanish', desc: '', args: []);
  }

  /// `Thai`
  String get uc_Thai {
    return Intl.message('Thai', name: 'uc_Thai', desc: '', args: []);
  }

  /// `Vietnamese`
  String get uc_Vietnamese {
    return Intl.message(
      'Vietnamese',
      name: 'uc_Vietnamese',
      desc: '',
      args: [],
    );
  }

  /// `N/A`
  String get uc_NA {
    return Intl.message('N/A', name: 'uc_NA', desc: '', args: []);
  }

  /// `Other`
  String get uc_Other {
    return Intl.message('Other', name: 'uc_Other', desc: '', args: []);
  }

  /// `Any client (Recommended)`
  String get uc_uh_0 {
    return Intl.message(
      'Any client (Recommended)',
      name: 'uc_uh_0',
      desc: '',
      args: [],
    );
  }

  /// `Default port clients only (Can be slower. Enable if behind firewall/proxy that blocks outgoing non-standard ports.)`
  String get uc_uh_1 {
    return Intl.message(
      'Default port clients only (Can be slower. Enable if behind firewall/proxy that blocks outgoing non-standard ports.)',
      name: 'uc_uh_1',
      desc: '',
      args: [],
    );
  }

  /// `No [Modern/HTTPS] (Donator only. You will not be able to browse as many pages. Recommended only if having severe problems.)`
  String get uc_uh_2 {
    return Intl.message(
      'No [Modern/HTTPS] (Donator only. You will not be able to browse as many pages. Recommended only if having severe problems.)',
      name: 'uc_uh_2',
      desc: '',
      args: [],
    );
  }

  /// `No [Legacy/HTTP] (Donator only. May not work by default in modern browsers. Recommended for legacy/outdated browsers only.)`
  String get uc_uh_3 {
    return Intl.message(
      'No [Legacy/HTTP] (Donator only. May not work by default in modern browsers. Recommended for legacy/outdated browsers only.)',
      name: 'uc_uh_3',
      desc: '',
      args: [],
    );
  }

  /// `Any client`
  String get uc_uh_0_s {
    return Intl.message('Any client', name: 'uc_uh_0_s', desc: '', args: []);
  }

  /// `Default port clients only`
  String get uc_uh_1_s {
    return Intl.message(
      'Default port clients only',
      name: 'uc_uh_1_s',
      desc: '',
      args: [],
    );
  }

  /// `No [Modern/HTTPS]`
  String get uc_uh_2_s {
    return Intl.message(
      'No [Modern/HTTPS]',
      name: 'uc_uh_2_s',
      desc: '',
      args: [],
    );
  }

  /// `No [Legacy/HTTP]`
  String get uc_uh_3_s {
    return Intl.message(
      'No [Legacy/HTTP]',
      name: 'uc_uh_3_s',
      desc: '',
      args: [],
    );
  }

  /// `Auto`
  String get uc_auto {
    return Intl.message('Auto', name: 'uc_auto', desc: '', args: []);
  }

  /// `Default Title`
  String get uc_tl_0 {
    return Intl.message('Default Title', name: 'uc_tl_0', desc: '', args: []);
  }

  /// `Japanese Title (if available)`
  String get uc_tl_1 {
    return Intl.message(
      'Japanese Title (if available)',
      name: 'uc_tl_1',
      desc: '',
      args: [],
    );
  }

  /// `Manual Select, Manual Start (Default)`
  String get uc_ar_0 {
    return Intl.message(
      'Manual Select, Manual Start (Default)',
      name: 'uc_ar_0',
      desc: '',
      args: [],
    );
  }

  /// `Manual Select, Auto Start`
  String get uc_ar_1 {
    return Intl.message(
      'Manual Select, Auto Start',
      name: 'uc_ar_1',
      desc: '',
      args: [],
    );
  }

  /// `Auto Select Original, Manual Start`
  String get uc_ar_2 {
    return Intl.message(
      'Auto Select Original, Manual Start',
      name: 'uc_ar_2',
      desc: '',
      args: [],
    );
  }

  /// `Auto Select Original, Auto Start`
  String get uc_ar_3 {
    return Intl.message(
      'Auto Select Original, Auto Start',
      name: 'uc_ar_3',
      desc: '',
      args: [],
    );
  }

  /// `Auto Select Resample, Manual Start`
  String get uc_ar_4 {
    return Intl.message(
      'Auto Select Resample, Manual Start',
      name: 'uc_ar_4',
      desc: '',
      args: [],
    );
  }

  /// `Auto Select Resample, Auto Start`
  String get uc_ar_5 {
    return Intl.message(
      'Auto Select Resample, Auto Start',
      name: 'uc_ar_5',
      desc: '',
      args: [],
    );
  }

  /// `Compact`
  String get uc_dm_0 {
    return Intl.message('Compact', name: 'uc_dm_0', desc: '', args: []);
  }

  /// `Thumbnail`
  String get uc_dm_1 {
    return Intl.message('Thumbnail', name: 'uc_dm_1', desc: '', args: []);
  }

  /// `Extended`
  String get uc_dm_2 {
    return Intl.message('Extended', name: 'uc_dm_2', desc: '', args: []);
  }

  /// `Minimal`
  String get uc_dm_3 {
    return Intl.message('Minimal', name: 'uc_dm_3', desc: '', args: []);
  }

  /// `Minimal+`
  String get uc_dm_4 {
    return Intl.message('Minimal+', name: 'uc_dm_4', desc: '', args: []);
  }

  /// `By last gallery update time`
  String get uc_fs_0 {
    return Intl.message(
      'By last gallery update time',
      name: 'uc_fs_0',
      desc: '',
      args: [],
    );
  }

  /// `By favorited time`
  String get uc_fs_1 {
    return Intl.message(
      'By favorited time',
      name: 'uc_fs_1',
      desc: '',
      args: [],
    );
  }

  /// `On mouse-over (pages load faster, but there may be a slight delay before a thumb appears)`
  String get uc_lt_0 {
    return Intl.message(
      'On mouse-over (pages load faster, but there may be a slight delay before a thumb appears)',
      name: 'uc_lt_0',
      desc: '',
      args: [],
    );
  }

  /// `On page load (pages take longer to load, but there is no delay for loading a thumb after the page has loaded)`
  String get uc_lt_1 {
    return Intl.message(
      'On page load (pages take longer to load, but there is no delay for loading a thumb after the page has loaded)',
      name: 'uc_lt_1',
      desc: '',
      args: [],
    );
  }

  /// `On mouse-over`
  String get uc_lt_0_s {
    return Intl.message('On mouse-over', name: 'uc_lt_0_s', desc: '', args: []);
  }

  /// `On page load`
  String get uc_lt_1_s {
    return Intl.message('On page load', name: 'uc_lt_1_s', desc: '', args: []);
  }

  /// `Auto`
  String get uc_ts_0 {
    return Intl.message('Auto', name: 'uc_ts_0', desc: '', args: []);
  }

  /// `Normal`
  String get uc_ts_1 {
    return Intl.message('Normal', name: 'uc_ts_1', desc: '', args: []);
  }

  /// `Small`
  String get uc_ts_2 {
    return Intl.message('Small', name: 'uc_ts_2', desc: '', args: []);
  }

  /// `Oldest comments first`
  String get uc_cs_0 {
    return Intl.message(
      'Oldest comments first',
      name: 'uc_cs_0',
      desc: '',
      args: [],
    );
  }

  /// `Recent comments first`
  String get uc_cs_1 {
    return Intl.message(
      'Recent comments first',
      name: 'uc_cs_1',
      desc: '',
      args: [],
    );
  }

  /// `By highest score`
  String get uc_cs_2 {
    return Intl.message(
      'By highest score',
      name: 'uc_cs_2',
      desc: '',
      args: [],
    );
  }

  /// `On score hover or click`
  String get uc_sc_0 {
    return Intl.message(
      'On score hover or click',
      name: 'uc_sc_0',
      desc: '',
      args: [],
    );
  }

  /// `Always`
  String get uc_sc_1 {
    return Intl.message('Always', name: 'uc_sc_1', desc: '', args: []);
  }

  /// `Alphabetical`
  String get uc_tb_0 {
    return Intl.message('Alphabetical', name: 'uc_tb_0', desc: '', args: []);
  }

  /// `By tag power`
  String get uc_tb_1 {
    return Intl.message('By tag power', name: 'uc_tb_1', desc: '', args: []);
  }

  /// `None`
  String get uc_pn_0 {
    return Intl.message('None', name: 'uc_pn_0', desc: '', args: []);
  }

  /// `Page Number Only`
  String get uc_pn_1 {
    return Intl.message(
      'Page Number Only',
      name: 'uc_pn_1',
      desc: '',
      args: [],
    );
  }

  /// `Page Number + Name`
  String get uc_pn_2 {
    return Intl.message(
      'Page Number + Name',
      name: 'uc_pn_2',
      desc: '',
      args: [],
    );
  }

  /// `Prefer resampled images`
  String get uc_oi_0 {
    return Intl.message(
      'Prefer resampled images',
      name: 'uc_oi_0',
      desc: '',
      args: [],
    );
  }

  /// `Prefer original images`
  String get uc_oi_1 {
    return Intl.message(
      'Prefer original images',
      name: 'uc_oi_1',
      desc: '',
      args: [],
    );
  }

  /// `Nope`
  String get uc_qb_0 {
    return Intl.message('Nope', name: 'uc_qb_0', desc: '', args: []);
  }

  /// `Yup`
  String get uc_qb_1 {
    return Intl.message('Yup', name: 'uc_qb_1', desc: '', args: []);
  }

  /// `Align left;\n Only scale if image is larger than browser width`
  String get uc_ms_0 {
    return Intl.message(
      'Align left;\n Only scale if image is larger than browser width',
      name: 'uc_ms_0',
      desc: '',
      args: [],
    );
  }

  /// `Align center;\n Only scale if image is larger than browser width`
  String get uc_ms_1 {
    return Intl.message(
      'Align center;\n Only scale if image is larger than browser width',
      name: 'uc_ms_1',
      desc: '',
      args: [],
    );
  }

  /// `Align center;\n Always scale images to fit browser width`
  String get uc_ms_2 {
    return Intl.message(
      'Align center;\n Always scale images to fit browser width',
      name: 'uc_ms_2',
      desc: '',
      args: [],
    );
  }

  /// `Show`
  String get uc_mt_0 {
    return Intl.message('Show', name: 'uc_mt_0', desc: '', args: []);
  }

  /// `Hide`
  String get uc_mt_1 {
    return Intl.message('Hide', name: 'uc_mt_1', desc: '', args: []);
  }

  /// `Auto select profile`
  String get auto_select_profile {
    return Intl.message(
      'Auto select profile',
      name: 'auto_select_profile',
      desc: '',
      args: [],
    );
  }

  /// `Tap to turn page animations`
  String get tap_to_turn_page_anima {
    return Intl.message(
      'Tap to turn page animations',
      name: 'tap_to_turn_page_anima',
      desc: '',
      args: [],
    );
  }

  /// `Turn page animations`
  String get turn_page_anima {
    return Intl.message(
      'Turn page animations',
      name: 'turn_page_anima',
      desc: '',
      args: [],
    );
  }

  /// `Download original image`
  String get download_ori_image {
    return Intl.message(
      'Download original image',
      name: 'download_ori_image',
      desc: '',
      args: [],
    );
  }

  /// `it is dangerous! You may get 509 error`
  String get download_ori_image_summary {
    return Intl.message(
      'it is dangerous! You may get 509 error',
      name: 'download_ori_image_summary',
      desc: '',
      args: [],
    );
  }

  /// `Redownload`
  String get redownload {
    return Intl.message('Redownload', name: 'redownload', desc: '', args: []);
  }

  /// `Open with other apps`
  String get open_with_other_apps {
    return Intl.message(
      'Open with other apps',
      name: 'open_with_other_apps',
      desc: '',
      args: [],
    );
  }

  /// `{tagNamespace, select, reclass{reclass} language{language} parody{parody} character{character} group{group} artist{artist} male{male} female{female} mixed{mixed} cosplayer{cosplayer} other{other} temp{temp}}`
  String tagNamespace(Object tagNamespace) {
    return Intl.select(
      tagNamespace,
      {
        'reclass': 'reclass',
        'language': 'language',
        'parody': 'parody',
        'character': 'character',
        'group': 'group',
        'artist': 'artist',
        'male': 'male',
        'female': 'female',
        'mixed': 'mixed',
        'cosplayer': 'cosplayer',
        'other': 'other',
        'temp': 'temp',
      },
      name: 'tagNamespace',
      desc: '',
      args: [tagNamespace],
    );
  }

  /// `Link redirect`
  String get link_redirect {
    return Intl.message(
      'Link redirect',
      name: 'link_redirect',
      desc: '',
      args: [],
    );
  }

  /// `Redirecting gallery links to selected sites`
  String get link_redirect_summary {
    return Intl.message(
      'Redirecting gallery links to selected sites',
      name: 'link_redirect_summary',
      desc: '',
      args: [],
    );
  }

  /// `Fixed height of list items`
  String get fixed_height_of_list_items {
    return Intl.message(
      'Fixed height of list items',
      name: 'fixed_height_of_list_items',
      desc: '',
      args: [],
    );
  }

  /// `Edit comment`
  String get edit_comment {
    return Intl.message(
      'Edit comment',
      name: 'edit_comment',
      desc: '',
      args: [],
    );
  }

  /// `New comment`
  String get new_comment {
    return Intl.message('New comment', name: 'new_comment', desc: '', args: []);
  }

  /// `Group`
  String get group {
    return Intl.message('Group', name: 'group', desc: '', args: []);
  }

  /// `Edit`
  String get edit {
    return Intl.message('Edit', name: 'edit', desc: '', args: []);
  }

  /// `New Group`
  String get newGroup {
    return Intl.message('New Group', name: 'newGroup', desc: '', args: []);
  }

  /// `Group Name`
  String get groupName {
    return Intl.message('Group Name', name: 'groupName', desc: '', args: []);
  }

  /// `Group Type`
  String get groupType {
    return Intl.message('Group Type', name: 'groupType', desc: '', args: []);
  }

  /// `Search texts`
  String get searchTexts {
    return Intl.message(
      'Search texts',
      name: 'searchTexts',
      desc: '',
      args: [],
    );
  }

  /// `New Text`
  String get newText {
    return Intl.message('New Text', name: 'newText', desc: '', args: []);
  }

  /// `Global Setting`
  String get global_setting {
    return Intl.message(
      'Global Setting',
      name: 'global_setting',
      desc: '',
      args: [],
    );
  }

  /// `Open supported links`
  String get open_supported_links {
    return Intl.message(
      'Open supported links',
      name: 'open_supported_links',
      desc: '',
      args: [],
    );
  }

  /// `Starting with Android 12, apps can only be used as web link handling apps if they are approved. Otherwise it will be processed using the default browser. You can manually approve it here`
  String get open_supported_links_summary {
    return Intl.message(
      'Starting with Android 12, apps can only be used as web link handling apps if they are approved. Otherwise it will be processed using the default browser. You can manually approve it here',
      name: 'open_supported_links_summary',
      desc: '',
      args: [],
    );
  }

  /// `Download Type`
  String get image_download_type {
    return Intl.message(
      'Download Type',
      name: 'image_download_type',
      desc: '',
      args: [],
    );
  }

  /// `Resample`
  String get resample_image {
    return Intl.message('Resample', name: 'resample_image', desc: '', args: []);
  }

  /// `Original`
  String get original_image {
    return Intl.message('Original', name: 'original_image', desc: '', args: []);
  }

  /// `No`
  String get no {
    return Intl.message('No', name: 'no', desc: '', args: []);
  }

  /// `Ask for Me`
  String get ask_me {
    return Intl.message('Ask for Me', name: 'ask_me', desc: '', args: []);
  }

  /// `Always`
  String get always {
    return Intl.message('Always', name: 'always', desc: '', args: []);
  }

  /// `Add to Mytags`
  String get tag_add_to_mytag {
    return Intl.message(
      'Add to Mytags',
      name: 'tag_add_to_mytag',
      desc: '',
      args: [],
    );
  }

  /// `Watch`
  String get tag_dialog_Watch {
    return Intl.message('Watch', name: 'tag_dialog_Watch', desc: '', args: []);
  }

  /// `Hide`
  String get tag_dialog_Hide {
    return Intl.message('Hide', name: 'tag_dialog_Hide', desc: '', args: []);
  }

  /// `Tag Weight`
  String get tag_dialog_tagWeight {
    return Intl.message(
      'Tag Weight',
      name: 'tag_dialog_tagWeight',
      desc: '',
      args: [],
    );
  }

  /// `Color`
  String get tag_dialog_TagColor {
    return Intl.message(
      'Color',
      name: 'tag_dialog_TagColor',
      desc: '',
      args: [],
    );
  }

  /// `Default Color`
  String get tag_dialog_Default_color {
    return Intl.message(
      'Default Color',
      name: 'tag_dialog_Default_color',
      desc: '',
      args: [],
    );
  }

  /// `Primary`
  String get color_picker_primary {
    return Intl.message(
      'Primary',
      name: 'color_picker_primary',
      desc: '',
      args: [],
    );
  }

  /// `Wheel`
  String get color_picker_wheel {
    return Intl.message(
      'Wheel',
      name: 'color_picker_wheel',
      desc: '',
      args: [],
    );
  }

  /// `Restore tasks data`
  String get restore_tasks_data {
    return Intl.message(
      'Restore tasks data',
      name: 'restore_tasks_data',
      desc: '',
      args: [],
    );
  }

  /// `Rebuild tasks data`
  String get rebuild_tasks_data {
    return Intl.message(
      'Rebuild tasks data',
      name: 'rebuild_tasks_data',
      desc: '',
      args: [],
    );
  }

  /// `Aggregate`
  String get aggregate {
    return Intl.message('Aggregate', name: 'aggregate', desc: '', args: []);
  }

  /// `Aggregate groups`
  String get aggregate_groups {
    return Intl.message(
      'Aggregate groups',
      name: 'aggregate_groups',
      desc: '',
      args: [],
    );
  }

  /// `Hide`
  String get hide {
    return Intl.message('Hide', name: 'hide', desc: '', args: []);
  }

  /// `Double page model`
  String get double_page_model {
    return Intl.message(
      'Double page model',
      name: 'double_page_model',
      desc: '',
      args: [],
    );
  }

  /// `Model {modelName}`
  String model(Object modelName) {
    return Intl.message(
      'Model $modelName',
      name: 'model',
      desc: '',
      args: [modelName],
    );
  }

  /// `Reply`
  String get reply_to_comment {
    return Intl.message('Reply', name: 'reply_to_comment', desc: '', args: []);
  }

  /// `Show comment avatar`
  String get show_comment_avatar {
    return Intl.message(
      'Show comment avatar',
      name: 'show_comment_avatar',
      desc: '',
      args: [],
    );
  }

  /// `Avatar`
  String get avatar {
    return Intl.message('Avatar', name: 'avatar', desc: '', args: []);
  }

  /// `Default Avatar Style`
  String get default_avatar_style {
    return Intl.message(
      'Default Avatar Style',
      name: 'default_avatar_style',
      desc: '',
      args: [],
    );
  }

  /// `Upload Avatar`
  String get upload_avatar {
    return Intl.message(
      'Upload Avatar',
      name: 'upload_avatar',
      desc: '',
      args: [],
    );
  }

  /// `Choose Image Source`
  String get avatar_source {
    return Intl.message(
      'Choose Image Source',
      name: 'avatar_source',
      desc: '',
      args: [],
    );
  }

  /// `Photo Library`
  String get avatar_from_album {
    return Intl.message(
      'Photo Library',
      name: 'avatar_from_album',
      desc: '',
      args: [],
    );
  }

  /// `Files`
  String get avatar_from_file {
    return Intl.message('Files', name: 'avatar_from_file', desc: '', args: []);
  }

  /// `Image URL`
  String get avatar_from_url {
    return Intl.message(
      'Image URL',
      name: 'avatar_from_url',
      desc: '',
      args: [],
    );
  }

  /// `Where to use this avatar?`
  String get avatar_target {
    return Intl.message(
      'Where to use this avatar?',
      name: 'avatar_target',
      desc: '',
      args: [],
    );
  }

  /// `Upload to EH Forum`
  String get avatar_use_forum {
    return Intl.message(
      'Upload to EH Forum',
      name: 'avatar_use_forum',
      desc: '',
      args: [],
    );
  }

  /// `Use on This Device Only`
  String get avatar_use_local {
    return Intl.message(
      'Use on This Device Only',
      name: 'avatar_use_local',
      desc: '',
      args: [],
    );
  }

  /// `Avatar uploaded`
  String get avatar_upload_success {
    return Intl.message(
      'Avatar uploaded',
      name: 'avatar_upload_success',
      desc: '',
      args: [],
    );
  }

  /// `Avatar updated`
  String get avatar_local_success {
    return Intl.message(
      'Avatar updated',
      name: 'avatar_local_success',
      desc: '',
      args: [],
    );
  }

  /// `Cloudflare Verification Required`
  String get avatar_cf_verify_title {
    return Intl.message(
      'Cloudflare Verification Required',
      name: 'avatar_cf_verify_title',
      desc: '',
      args: [],
    );
  }

  /// `The forum is protected by Cloudflare. Complete the verification in the built-in browser; the upload will retry automatically afterwards.`
  String get avatar_cf_verify_message {
    return Intl.message(
      'The forum is protected by Cloudflare. Complete the verification in the built-in browser; the upload will retry automatically afterwards.',
      name: 'avatar_cf_verify_message',
      desc: '',
      args: [],
    );
  }

  /// `Manage Avatar`
  String get avatar_manage_title {
    return Intl.message(
      'Manage Avatar',
      name: 'avatar_manage_title',
      desc: '',
      args: [],
    );
  }

  /// `Sync from Forum`
  String get avatar_section_sync {
    return Intl.message(
      'Sync from Forum',
      name: 'avatar_section_sync',
      desc: '',
      args: [],
    );
  }

  /// `Choose New Avatar`
  String get avatar_section_replace {
    return Intl.message(
      'Choose New Avatar',
      name: 'avatar_section_replace',
      desc: '',
      args: [],
    );
  }

  /// `Reload Avatar from Forum`
  String get avatar_reload_from_forum {
    return Intl.message(
      'Reload Avatar from Forum',
      name: 'avatar_reload_from_forum',
      desc: '',
      args: [],
    );
  }

  /// `Fetch the latest avatar and clear local cache`
  String get avatar_reload_desc_forum {
    return Intl.message(
      'Fetch the latest avatar and clear local cache',
      name: 'avatar_reload_desc_forum',
      desc: '',
      args: [],
    );
  }

  /// `Switch back to your forum avatar`
  String get avatar_reload_desc_local {
    return Intl.message(
      'Switch back to your forum avatar',
      name: 'avatar_reload_desc_local',
      desc: '',
      args: [],
    );
  }

  /// `Syncing avatar from forum…`
  String get avatar_reloading {
    return Intl.message(
      'Syncing avatar from forum…',
      name: 'avatar_reloading',
      desc: '',
      args: [],
    );
  }

  /// `Forum avatar reloaded`
  String get avatar_reload_success {
    return Intl.message(
      'Forum avatar reloaded',
      name: 'avatar_reload_success',
      desc: '',
      args: [],
    );
  }

  /// `No forum avatar is set; restored default avatar`
  String get avatar_reload_empty_cleared {
    return Intl.message(
      'No forum avatar is set; restored default avatar',
      name: 'avatar_reload_empty_cleared',
      desc: '',
      args: [],
    );
  }

  /// `No forum avatar is set; kept your local custom avatar`
  String get avatar_reload_empty_kept_local {
    return Intl.message(
      'No forum avatar is set; kept your local custom avatar',
      name: 'avatar_reload_empty_kept_local',
      desc: '',
      args: [],
    );
  }

  /// `Failed to reload forum avatar. Check your network or proxy and try again.`
  String get avatar_reload_failed {
    return Intl.message(
      'Failed to reload forum avatar. Check your network or proxy and try again.',
      name: 'avatar_reload_failed',
      desc: '',
      args: [],
    );
  }

  /// `The forum is protected by Cloudflare. Complete the verification in the built-in browser to retry loading automatically.`
  String get avatar_reload_cf_message {
    return Intl.message(
      'The forum is protected by Cloudflare. Complete the verification in the built-in browser to retry loading automatically.',
      name: 'avatar_reload_cf_message',
      desc: '',
      args: [],
    );
  }

  /// `Forum Avatar`
  String get avatar_source_badge_forum {
    return Intl.message(
      'Forum Avatar',
      name: 'avatar_source_badge_forum',
      desc: '',
      args: [],
    );
  }

  /// `Local Only`
  String get avatar_source_badge_local {
    return Intl.message(
      'Local Only',
      name: 'avatar_source_badge_local',
      desc: '',
      args: [],
    );
  }

  /// `No Avatar`
  String get avatar_source_badge_empty {
    return Intl.message(
      'No Avatar',
      name: 'avatar_source_badge_empty',
      desc: '',
      args: [],
    );
  }

  /// `Synced with your E-Hentai forum profile`
  String get avatar_preview_desc_forum {
    return Intl.message(
      'Synced with your E-Hentai forum profile',
      name: 'avatar_preview_desc_forum',
      desc: '',
      args: [],
    );
  }

  /// `Saved on this device only; reloading switches back to your forum avatar`
  String get avatar_preview_desc_local {
    return Intl.message(
      'Saved on this device only; reloading switches back to your forum avatar',
      name: 'avatar_preview_desc_local',
      desc: '',
      args: [],
    );
  }

  /// `No avatar set yet; reload from forum or choose a new image`
  String get avatar_preview_desc_empty {
    return Intl.message(
      'No avatar set yet; reload from forum or choose a new image',
      name: 'avatar_preview_desc_empty',
      desc: '',
      args: [],
    );
  }

  /// `Retry`
  String get avatar_retry {
    return Intl.message('Retry', name: 'avatar_retry', desc: '', args: []);
  }

  /// `Verify & Retry`
  String get avatar_verify_and_retry {
    return Intl.message(
      'Verify & Retry',
      name: 'avatar_verify_and_retry',
      desc: '',
      args: [],
    );
  }

  /// `Cloudflare Verification`
  String get cf_verify_title {
    return Intl.message(
      'Cloudflare Verification',
      name: 'cf_verify_title',
      desc: '',
      args: [],
    );
  }

  /// `Complete the human check in-app when forum requests are blocked`
  String get cf_verify_summary {
    return Intl.message(
      'Complete the human check in-app when forum requests are blocked',
      name: 'cf_verify_summary',
      desc: '',
      args: [],
    );
  }

  /// `Forum Verification Required`
  String get cf_verify_required {
    return Intl.message(
      'Forum Verification Required',
      name: 'cf_verify_required',
      desc: '',
      args: [],
    );
  }

  /// `Forum requests are blocked by Cloudflare. Complete the verification in the built-in browser now?`
  String get cf_verify_prompt {
    return Intl.message(
      'Forum requests are blocked by Cloudflare. Complete the verification in the built-in browser now?',
      name: 'cf_verify_prompt',
      desc: '',
      args: [],
    );
  }

  /// `Verify`
  String get cf_verify_action {
    return Intl.message('Verify', name: 'cf_verify_action', desc: '', args: []);
  }

  /// `Verification complete`
  String get cf_verify_success {
    return Intl.message(
      'Verification complete',
      name: 'cf_verify_success',
      desc: '',
      args: [],
    );
  }

  /// `Verification saved, but the forum is still blocked. Try again later or after switching networks.`
  String get cf_verify_still_blocked {
    return Intl.message(
      'Verification saved, but the forum is still blocked. Try again later or after switching networks.',
      name: 'cf_verify_still_blocked',
      desc: '',
      args: [],
    );
  }

  /// `Authentication Required`
  String get auth_signInTitle {
    return Intl.message(
      'Authentication Required',
      name: 'auth_signInTitle',
      desc: '',
      args: [],
    );
  }

  /// `Verify Identity`
  String get auth_biometricHint {
    return Intl.message(
      'Verify Identity',
      name: 'auth_biometricHint',
      desc: '',
      args: [],
    );
  }

  /// `Chapter`
  String get chapter {
    return Intl.message('Chapter', name: 'chapter', desc: '', args: []);
  }

  /// `Image Limits`
  String get image_limits {
    return Intl.message(
      'Image Limits',
      name: 'image_limits',
      desc: '',
      args: [],
    );
  }

  /// `Reset Cost`
  String get reset_cost {
    return Intl.message('Reset Cost', name: 'reset_cost', desc: '', args: []);
  }

  /// `Image Block`
  String get image_block {
    return Intl.message('Image Block', name: 'image_block', desc: '', args: []);
  }

  /// `Block images containing QR codes`
  String get QR_code_block {
    return Intl.message(
      'Block images containing QR codes',
      name: 'QR_code_block',
      desc: '',
      args: [],
    );
  }

  /// `Perceptual Hash Check (Block similar images)`
  String get phash_check {
    return Intl.message(
      'Perceptual Hash Check (Block similar images)',
      name: 'phash_check',
      desc: '',
      args: [],
    );
  }

  /// `Perceptual Hash Block List`
  String get phash_block_list {
    return Intl.message(
      'Perceptual Hash Block List',
      name: 'phash_block_list',
      desc: '',
      args: [],
    );
  }

  /// `Add to Perceptual Hash Block List`
  String get add_to_phash_block_list {
    return Intl.message(
      'Add to Perceptual Hash Block List',
      name: 'add_to_phash_block_list',
      desc: '',
      args: [],
    );
  }

  /// `Author`
  String get author {
    return Intl.message('Author', name: 'author', desc: '', args: []);
  }

  /// `Version`
  String get version {
    return Intl.message('Version', name: 'version', desc: '', args: []);
  }

  /// `Donate`
  String get donate {
    return Intl.message('Donate', name: 'donate', desc: '', args: []);
  }

  /// `License`
  String get license {
    return Intl.message('License', name: 'license', desc: '', args: []);
  }

  /// `Fullscreen`
  String get fullscreen {
    return Intl.message('Fullscreen', name: 'fullscreen', desc: '', args: []);
  }

  /// `Layout`
  String get layout {
    return Intl.message('Layout', name: 'layout', desc: '', args: []);
  }

  /// `Blurring of cover background`
  String get blurring_cover_background {
    return Intl.message(
      'Blurring of cover background',
      name: 'blurring_cover_background',
      desc: '',
      args: [],
    );
  }

  /// `Tag Limit`
  String get tag_limit {
    return Intl.message('Tag Limit', name: 'tag_limit', desc: '', args: []);
  }

  /// `No Limit`
  String get no_limit {
    return Intl.message('No Limit', name: 'no_limit', desc: '', args: []);
  }

  /// `Redirect Thumb Link`
  String get redirect_thumb_link {
    return Intl.message(
      'Redirect Thumb Link',
      name: 'redirect_thumb_link',
      desc: '',
      args: [],
    );
  }

  /// `Redirect Thumb Link To ehgt.org`
  String get redirect_thumb_link_summary {
    return Intl.message(
      'Redirect Thumb Link To ehgt.org',
      name: 'redirect_thumb_link_summary',
      desc: '',
      args: [],
    );
  }

  /// `Check for Update`
  String get check_for_update {
    return Intl.message(
      'Check for Update',
      name: 'check_for_update',
      desc: '',
      args: [],
    );
  }

  /// `Latest version`
  String get latest_version {
    return Intl.message(
      'Latest version',
      name: 'latest_version',
      desc: '',
      args: [],
    );
  }

  /// `Update to {version}`
  String update_to_version(Object version) {
    return Intl.message(
      'Update to $version',
      name: 'update_to_version',
      desc: '',
      args: [version],
    );
  }

  /// `Volume key to turn page`
  String get volume_key_turn_page {
    return Intl.message(
      'Volume key to turn page',
      name: 'volume_key_turn_page',
      desc: '',
      args: [],
    );
  }

  /// `Landscape`
  String get landscape {
    return Intl.message('Landscape', name: 'landscape', desc: '', args: []);
  }

  /// `Automatic`
  String get automatic {
    return Intl.message('Automatic', name: 'automatic', desc: '', args: []);
  }

  /// `Never`
  String get never {
    return Intl.message('Never', name: 'never', desc: '', args: []);
  }

  /// `Proxy`
  String get proxy {
    return Intl.message('Proxy', name: 'proxy', desc: '', args: []);
  }

  /// `System Proxy`
  String get system_proxy {
    return Intl.message(
      'System Proxy',
      name: 'system_proxy',
      desc: '',
      args: [],
    );
  }

  /// `Proxy Type`
  String get proxy_type {
    return Intl.message('Proxy Type', name: 'proxy_type', desc: '', args: []);
  }

  /// `Host`
  String get host {
    return Intl.message('Host', name: 'host', desc: '', args: []);
  }

  /// `Port`
  String get port {
    return Intl.message('Port', name: 'port', desc: '', args: []);
  }

  /// `Direct`
  String get direct {
    return Intl.message('Direct', name: 'direct', desc: '', args: []);
  }

  /// `Save`
  String get save {
    return Intl.message('Save', name: 'save', desc: '', args: []);
  }

  /// `Hide top bar on scroll`
  String get hide_top_bar_on_scroll {
    return Intl.message(
      'Hide top bar on scroll',
      name: 'hide_top_bar_on_scroll',
      desc: '',
      args: [],
    );
  }

  /// `Jump or Seek`
  String get jump_or_seek {
    return Intl.message(
      'Jump or Seek',
      name: 'jump_or_seek',
      desc: '',
      args: [],
    );
  }

  /// `Enter date or offset or gid`
  String get enter_date_or_offset_or_gid {
    return Intl.message(
      'Enter date or offset or gid',
      name: 'enter_date_or_offset_or_gid',
      desc: '',
      args: [],
    );
  }

  /// `Date or Offset`
  String get date_or_offset {
    return Intl.message(
      'Date or Offset',
      name: 'date_or_offset',
      desc: '',
      args: [],
    );
  }

  /// `Next`
  String get jump_next {
    return Intl.message('Next', name: 'jump_next', desc: '', args: []);
  }

  /// `Prev`
  String get jump_prev {
    return Intl.message('Prev', name: 'jump_prev', desc: '', args: []);
  }

  /// `Custom Width`
  String get custom_width {
    return Intl.message(
      'Custom Width',
      name: 'custom_width',
      desc: '',
      args: [],
    );
  }

  /// `Compatible Mode`
  String get read_view_compatible_mode {
    return Intl.message(
      'Compatible Mode',
      name: 'read_view_compatible_mode',
      desc: '',
      args: [],
    );
  }

  /// `Export App Data`
  String get export_app_data {
    return Intl.message(
      'Export App Data',
      name: 'export_app_data',
      desc: '',
      args: [],
    );
  }

  /// `Export App Data To File`
  String get export_app_data_summary {
    return Intl.message(
      'Export App Data To File',
      name: 'export_app_data_summary',
      desc: '',
      args: [],
    );
  }

  /// `Import App Data`
  String get import_app_data {
    return Intl.message(
      'Import App Data',
      name: 'import_app_data',
      desc: '',
      args: [],
    );
  }

  /// `Import App Data From Backup File, need restart app`
  String get import_app_data_summary {
    return Intl.message(
      'Import App Data From Backup File, need restart app',
      name: 'import_app_data_summary',
      desc: '',
      args: [],
    );
  }

  /// `WebDAV Max Connections`
  String get webdav_max_connections {
    return Intl.message(
      'WebDAV Max Connections',
      name: 'webdav_max_connections',
      desc: '',
      args: [],
    );
  }

  /// `Native HTTP Client Adapter`
  String get native_http_client_adapter {
    return Intl.message(
      'Native HTTP Client Adapter',
      name: 'native_http_client_adapter',
      desc: '',
      args: [],
    );
  }

  /// `Japanese Title in Gallery`
  String get japanese_title_in_gallery {
    return Intl.message(
      'Japanese Title in Gallery',
      name: 'japanese_title_in_gallery',
      desc: '',
      args: [],
    );
  }

  /// `Japanese title only applies to the gallery page`
  String get japanese_title_in_gallery_summary {
    return Intl.message(
      'Japanese title only applies to the gallery page',
      name: 'japanese_title_in_gallery_summary',
      desc: '',
      args: [],
    );
  }

  /// `Blockers`
  String get blockers {
    return Intl.message('Blockers', name: 'blockers', desc: '', args: []);
  }

  /// `Filter Comments By Score`
  String get filter_comments_by_score {
    return Intl.message(
      'Filter Comments By Score',
      name: 'filter_comments_by_score',
      desc: '',
      args: [],
    );
  }

  /// `Comments below/equal to this score will be hidden`
  String get filter_comments_by_score_summary {
    return Intl.message(
      'Comments below/equal to this score will be hidden',
      name: 'filter_comments_by_score_summary',
      desc: '',
      args: [],
    );
  }

  /// `Show Comments`
  String get show_comments {
    return Intl.message(
      'Show Comments',
      name: 'show_comments',
      desc: '',
      args: [],
    );
  }

  /// `Show Only Uploader Comment`
  String get show_only_uploader_comment {
    return Intl.message(
      'Show Only Uploader Comment',
      name: 'show_only_uploader_comment',
      desc: '',
      args: [],
    );
  }

  /// `Show Gallery Tags`
  String get show_gallery_tags {
    return Intl.message(
      'Show Gallery Tags',
      name: 'show_gallery_tags',
      desc: '',
      args: [],
    );
  }

  /// `Hide Thumbnails`
  String get hide_thumbnails {
    return Intl.message(
      'Hide Thumbnails',
      name: 'hide_thumbnails',
      desc: '',
      args: [],
    );
  }

  /// `Hide Gallery Thumbnails`
  String get hide_gallery_thumbnails {
    return Intl.message(
      'Hide Gallery Thumbnails',
      name: 'hide_gallery_thumbnails',
      desc: '',
      args: [],
    );
  }

  /// `Horizontal Thumbnails`
  String get horizontal_thumbnails {
    return Intl.message(
      'Horizontal Thumbnails',
      name: 'horizontal_thumbnails',
      desc: '',
      args: [],
    );
  }

  /// `Block Rules`
  String get block_rules {
    return Intl.message('Block Rules', name: 'block_rules', desc: '', args: []);
  }

  /// `Edit Block Rule`
  String get edit_block_rule {
    return Intl.message(
      'Edit Block Rule',
      name: 'edit_block_rule',
      desc: '',
      args: [],
    );
  }

  /// `Block Rule`
  String get block_rule {
    return Intl.message('Block Rule', name: 'block_rule', desc: '', args: []);
  }

  /// `Enable`
  String get enable {
    return Intl.message('Enable', name: 'enable', desc: '', args: []);
  }

  /// `Regex`
  String get regex {
    return Intl.message('Regex', name: 'regex', desc: '', args: []);
  }

  /// `Title`
  String get title {
    return Intl.message('Title', name: 'title', desc: '', args: []);
  }

  /// `Comment`
  String get comment {
    return Intl.message('Comment', name: 'comment', desc: '', args: []);
  }

  /// `Commentator`
  String get commentator {
    return Intl.message('Commentator', name: 'commentator', desc: '', args: []);
  }

  /// `Regex format error`
  String get regex_format_error {
    return Intl.message(
      'Regex format error',
      name: 'regex_format_error',
      desc: '',
      args: [],
    );
  }

  /// `Experimental feature`
  String get experimental_feature {
    return Intl.message(
      'Experimental feature',
      name: 'experimental_feature',
      desc: '',
      args: [],
    );
  }

  /// `Page View Type`
  String get page_view_type {
    return Intl.message(
      'Page View Type',
      name: 'page_view_type',
      desc: '',
      args: [],
    );
  }

  /// `Slide Out Page`
  String get slide_out_page {
    return Intl.message(
      'Slide Out Page',
      name: 'slide_out_page',
      desc: '',
      args: [],
    );
  }

  /// `High Resolution Images Limited`
  String get high_resolution_images_limited {
    return Intl.message(
      'High Resolution Images Limited',
      name: 'high_resolution_images_limited',
      desc: '',
      args: [],
    );
  }

  /// `Refresh Igneous`
  String get refresh_igneous {
    return Intl.message(
      'Refresh Igneous',
      name: 'refresh_igneous',
      desc: '',
      args: [],
    );
  }

  /// `Files temporarily unavailable`
  String get download_files_unavailable {
    return Intl.message(
      'Files temporarily unavailable',
      name: 'download_files_unavailable',
      desc: '',
      args: [],
    );
  }

  /// `Check files and continue`
  String get check_download_files_and_continue {
    return Intl.message(
      'Check files and continue',
      name: 'check_download_files_and_continue',
      desc: '',
      args: [],
    );
  }

  /// `Glass effect`
  String get glass_effect {
    return Intl.message(
      'Glass effect',
      name: 'glass_effect',
      desc: '',
      args: [],
    );
  }

  /// `Use glass for navigation bars, tab bars, buttons and menus. Frosted glass uses less power and scrolls more smoothly.`
  String get liquid_glass_description {
    return Intl.message(
      'Use glass for navigation bars, tab bars, buttons and menus. Frosted glass uses less power and scrolls more smoothly.',
      name: 'liquid_glass_description',
      desc: '',
      args: [],
    );
  }

  /// `Glass material`
  String get glass_material {
    return Intl.message(
      'Glass material',
      name: 'glass_material',
      desc: '',
      args: [],
    );
  }

  /// `Liquid glass`
  String get glass_material_liquid {
    return Intl.message(
      'Liquid glass',
      name: 'glass_material_liquid',
      desc: '',
      args: [],
    );
  }

  /// `Refraction and highlights; uses more power`
  String get glass_material_liquid_detail {
    return Intl.message(
      'Refraction and highlights; uses more power',
      name: 'glass_material_liquid_detail',
      desc: '',
      args: [],
    );
  }

  /// `Frosted glass`
  String get glass_material_frosted {
    return Intl.message(
      'Frosted glass',
      name: 'glass_material_frosted',
      desc: '',
      args: [],
    );
  }

  /// `Soft blur; better performance`
  String get glass_material_frosted_detail {
    return Intl.message(
      'Soft blur; better performance',
      name: 'glass_material_frosted_detail',
      desc: '',
      args: [],
    );
  }

  /// `Vertical tab bars drawn by the system, such as the side bar on the iPhone Duo outer display, always use Liquid Glass.`
  String get glass_system_bar_note {
    return Intl.message(
      'Vertical tab bars drawn by the system, such as the side bar on the iPhone Duo outer display, always use Liquid Glass.',
      name: 'glass_system_bar_note',
      desc: '',
      args: [],
    );
  }

  /// `Top category layout`
  String get liquid_glass_top_layout {
    return Intl.message(
      'Top category layout',
      name: 'liquid_glass_top_layout',
      desc: '',
      args: [],
    );
  }

  /// `Two rows (default)`
  String get liquid_glass_two_row {
    return Intl.message(
      'Two rows (default)',
      name: 'liquid_glass_two_row',
      desc: '',
      args: [],
    );
  }

  /// `Actions and categories on separate rows`
  String get liquid_glass_two_row_detail {
    return Intl.message(
      'Actions and categories on separate rows',
      name: 'liquid_glass_two_row_detail',
      desc: '',
      args: [],
    );
  }

  /// `Compact row`
  String get liquid_glass_inline {
    return Intl.message(
      'Compact row',
      name: 'liquid_glass_inline',
      desc: '',
      args: [],
    );
  }

  /// `Actions and categories share one row`
  String get liquid_glass_inline_detail {
    return Intl.message(
      'Actions and categories share one row',
      name: 'liquid_glass_inline_detail',
      desc: '',
      args: [],
    );
  }

  /// `Note (optional)`
  String get favorite_note_hint {
    return Intl.message(
      'Note (optional)',
      name: 'favorite_note_hint',
      desc: '',
      args: [],
    );
  }

  /// `Save current image`
  String get save_current_image {
    return Intl.message(
      'Save current image',
      name: 'save_current_image',
      desc: '',
      args: [],
    );
  }

  /// `Save original image`
  String get save_original_image {
    return Intl.message(
      'Save original image',
      name: 'save_original_image',
      desc: '',
      args: [],
    );
  }

  /// `Photo access was denied. Allow adding photos in system settings. If using LiveContainer, check its photo permission.`
  String get image_save_permission {
    return Intl.message(
      'Photo access was denied. Allow adding photos in system settings. If using LiveContainer, check its photo permission.',
      name: 'image_save_permission',
      desc: '',
      args: [],
    );
  }

  /// `The image file is missing, incomplete or invalid.`
  String get image_save_invalid {
    return Intl.message(
      'The image file is missing, incomplete or invalid.',
      name: 'image_save_invalid',
      desc: '',
      args: [],
    );
  }

  /// `Could not download the image. Please try again.`
  String get image_save_download {
    return Intl.message(
      'Could not download the image. Please try again.',
      name: 'image_save_download',
      desc: '',
      args: [],
    );
  }

  /// `Photos does not support this image format.`
  String get image_save_unsupported {
    return Intl.message(
      'Photos does not support this image format.',
      name: 'image_save_unsupported',
      desc: '',
      args: [],
    );
  }

  /// `Could not write the image to Photos. Please try again.`
  String get image_save_write {
    return Intl.message(
      'Could not write the image to Photos. Please try again.',
      name: 'image_save_write',
      desc: '',
      args: [],
    );
  }

  /// `An image is already being saved.`
  String get image_save_busy {
    return Intl.message(
      'An image is already being saved.',
      name: 'image_save_busy',
      desc: '',
      args: [],
    );
  }

  /// `Fill screen in landscape`
  String get reader_fill_landscape {
    return Intl.message(
      'Fill screen in landscape',
      name: 'reader_fill_landscape',
      desc: '',
      args: [],
    );
  }

  /// `Fill screen in portrait`
  String get reader_fill_portrait {
    return Intl.message(
      'Fill screen in portrait',
      name: 'reader_fill_portrait',
      desc: '',
      args: [],
    );
  }

  /// `Hides the status bar and system symbols while reading in that orientation, and lets images ignore the safe area`
  String get reader_fill_footer {
    return Intl.message(
      'Hides the status bar and system symbols while reading in that orientation, and lets images ignore the safe area',
      name: 'reader_fill_footer',
      desc: '',
      args: [],
    );
  }

  /// `Page Layout`
  String get reader_page_layout {
    return Intl.message(
      'Page Layout',
      name: 'reader_page_layout',
      desc: '',
      args: [],
    );
  }

  /// `Tabletop`
  String get reader_surface_tabletop {
    return Intl.message(
      'Tabletop',
      name: 'reader_surface_tabletop',
      desc: '',
      args: [],
    );
  }

  /// `Standard`
  String get reader_surface_standard {
    return Intl.message(
      'Standard',
      name: 'reader_surface_standard',
      desc: '',
      args: [],
    );
  }

  /// `Single Page`
  String get reader_single_page {
    return Intl.message(
      'Single Page',
      name: 'reader_single_page',
      desc: '',
      args: [],
    );
  }

  /// `Two Pages (Odd on Left)`
  String get reader_double_odd_left {
    return Intl.message(
      'Two Pages (Odd on Left)',
      name: 'reader_double_odd_left',
      desc: '',
      args: [],
    );
  }

  /// `Two Pages (Even on Left)`
  String get reader_double_even_left {
    return Intl.message(
      'Two Pages (Even on Left)',
      name: 'reader_double_even_left',
      desc: '',
      args: [],
    );
  }

  /// `Auto Page Turn`
  String get reader_auto_read {
    return Intl.message(
      'Auto Page Turn',
      name: 'reader_auto_read',
      desc: '',
      args: [],
    );
  }

  /// `Page Interval`
  String get reader_auto_read_interval {
    return Intl.message(
      'Page Interval',
      name: 'reader_auto_read_interval',
      desc: '',
      args: [],
    );
  }

  /// `{seconds} s`
  String reader_interval_seconds(Object seconds) {
    return Intl.message(
      '$seconds s',
      name: 'reader_interval_seconds',
      desc: '',
      args: [seconds],
    );
  }

  /// `Custom…`
  String get reader_custom_interval {
    return Intl.message(
      'Custom…',
      name: 'reader_custom_interval',
      desc: '',
      args: [],
    );
  }

  /// `Full Title`
  String get full_title {
    return Intl.message('Full Title', name: 'full_title', desc: '', args: []);
  }

  /// `Manage Groups`
  String get group_management {
    return Intl.message(
      'Manage Groups',
      name: 'group_management',
      desc: '',
      args: [],
    );
  }

  /// `Choose Favorites Folder`
  String get choose_favcat {
    return Intl.message(
      'Choose Favorites Folder',
      name: 'choose_favcat',
      desc: '',
      args: [],
    );
  }

  /// `Back to Top`
  String get back_to_top {
    return Intl.message('Back to Top', name: 'back_to_top', desc: '', args: []);
  }

  /// `Ranking Period`
  String get ranking_period {
    return Intl.message(
      'Ranking Period',
      name: 'ranking_period',
      desc: '',
      args: [],
    );
  }

  /// `Continue · Page {page}`
  String continue_reading_page(Object page) {
    return Intl.message(
      'Continue · Page $page',
      name: 'continue_reading_page',
      desc: '',
      args: [page],
    );
  }

  /// `See All`
  String get see_all {
    return Intl.message('See All', name: 'see_all', desc: '', args: []);
  }

  /// `{count} pages`
  String page_count(Object count) {
    return Intl.message(
      '$count pages',
      name: 'page_count',
      desc: '',
      args: [count],
    );
  }

  /// `{count} comments`
  String comment_count(Object count) {
    return Intl.message(
      '$count comments',
      name: 'comment_count',
      desc: '',
      args: [count],
    );
  }

  /// `More`
  String get more_actions {
    return Intl.message('More', name: 'more_actions', desc: '', args: []);
  }

  /// `Copy Link`
  String get copy_link {
    return Intl.message('Copy Link', name: 'copy_link', desc: '', args: []);
  }

  /// `Size`
  String get file_size {
    return Intl.message('Size', name: 'file_size', desc: '', args: []);
  }

  /// `Ambient Background in Gallery`
  String get detail_ambient_background {
    return Intl.message(
      'Ambient Background in Gallery',
      name: 'detail_ambient_background',
      desc: '',
      args: [],
    );
  }

  /// `English Title`
  String get english_title {
    return Intl.message(
      'English Title',
      name: 'english_title',
      desc: '',
      args: [],
    );
  }

  /// `Japanese Title`
  String get japanese_title {
    return Intl.message(
      'Japanese Title',
      name: 'japanese_title',
      desc: '',
      args: [],
    );
  }

  /// `Show Full Title`
  String get full_title_in_gallery {
    return Intl.message(
      'Show Full Title',
      name: 'full_title_in_gallery',
      desc: '',
      args: [],
    );
  }

  /// `Alternate title on its own line, in lists and gallery pages`
  String get full_title_in_gallery_subtitle {
    return Intl.message(
      'Alternate title on its own line, in lists and gallery pages',
      name: 'full_title_in_gallery_subtitle',
      desc: '',
      args: [],
    );
  }

  /// `Showing`
  String get title_showing {
    return Intl.message('Showing', name: 'title_showing', desc: '', args: []);
  }

  /// `Show English Title`
  String get show_english_title {
    return Intl.message(
      'Show English Title',
      name: 'show_english_title',
      desc: '',
      args: [],
    );
  }

  /// `Show Japanese Title`
  String get show_japanese_title {
    return Intl.message(
      'Show Japanese Title',
      name: 'show_japanese_title',
      desc: '',
      args: [],
    );
  }

  /// `Search Title`
  String get search_title {
    return Intl.message(
      'Search Title',
      name: 'search_title',
      desc: '',
      args: [],
    );
  }

  /// `Copy Title`
  String get copy_title {
    return Intl.message('Copy Title', name: 'copy_title', desc: '', args: []);
  }

  /// `Appearance & Layout`
  String get appearance_and_layout {
    return Intl.message(
      'Appearance & Layout',
      name: 'appearance_and_layout',
      desc: '',
      args: [],
    );
  }

  /// `Site`
  String get setting_site {
    return Intl.message('Site', name: 'setting_site', desc: '', args: []);
  }

  /// `Browsing`
  String get setting_group_browse {
    return Intl.message(
      'Browsing',
      name: 'setting_group_browse',
      desc: '',
      args: [],
    );
  }

  /// `Content`
  String get setting_group_content {
    return Intl.message(
      'Content',
      name: 'setting_group_content',
      desc: '',
      args: [],
    );
  }

  /// `System`
  String get setting_group_system {
    return Intl.message(
      'System',
      name: 'setting_group_system',
      desc: '',
      args: [],
    );
  }

  /// `Add`
  String get add {
    return Intl.message('Add', name: 'add', desc: '', args: []);
  }

  /// `Auto Scroll`
  String get auto_scroll {
    return Intl.message('Auto Scroll', name: 'auto_scroll', desc: '', args: []);
  }

  /// `Reload`
  String get reload {
    return Intl.message('Reload', name: 'reload', desc: '', args: []);
  }

  /// `Card Style`
  String get card_style {
    return Intl.message('Card Style', name: 'card_style', desc: '', args: []);
  }

  /// `Standard`
  String get card_style_standard {
    return Intl.message(
      'Standard',
      name: 'card_style_standard',
      desc: '',
      args: [],
    );
  }

  /// `Immersive`
  String get card_style_immersive {
    return Intl.message(
      'Immersive',
      name: 'card_style_immersive',
      desc: '',
      args: [],
    );
  }

  /// `Cover, title, details and tags`
  String get card_style_standard_detail {
    return Intl.message(
      'Cover, title, details and tags',
      name: 'card_style_standard_detail',
      desc: '',
      args: [],
    );
  }

  /// `Cover only, with the title and rating on it`
  String get card_style_immersive_detail {
    return Intl.message(
      'Cover only, with the title and rating on it',
      name: 'card_style_immersive_detail',
      desc: '',
      args: [],
    );
  }

  /// `Gallery info`
  String get gallery_info {
    return Intl.message(
      'Gallery info',
      name: 'gallery_info',
      desc: '',
      args: [],
    );
  }

  /// `Search by image`
  String get search_by_image {
    return Intl.message(
      'Search by image',
      name: 'search_by_image',
      desc: '',
      args: [],
    );
  }

  /// `Remove all`
  String get remove_all {
    return Intl.message('Remove all', name: 'remove_all', desc: '', args: []);
  }

  /// `Import and export`
  String get import_export {
    return Intl.message(
      'Import and export',
      name: 'import_export',
      desc: '',
      args: [],
    );
  }

  /// `Card Size`
  String get card_size {
    return Intl.message('Card Size', name: 'card_size', desc: '', args: []);
  }

  /// `Small`
  String get card_size_small {
    return Intl.message('Small', name: 'card_size_small', desc: '', args: []);
  }

  /// `Smaller`
  String get card_size_smaller {
    return Intl.message(
      'Smaller',
      name: 'card_size_smaller',
      desc: '',
      args: [],
    );
  }

  /// `Standard`
  String get card_size_standard {
    return Intl.message(
      'Standard',
      name: 'card_size_standard',
      desc: '',
      args: [],
    );
  }

  /// `Larger`
  String get card_size_larger {
    return Intl.message('Larger', name: 'card_size_larger', desc: '', args: []);
  }

  /// `Large`
  String get card_size_large {
    return Intl.message('Large', name: 'card_size_large', desc: '', args: []);
  }

  /// `Columns are counted from the width of the pane the list is in, so they change when you switch displays, rotate or drag the divider. Standard matches the previous automatic columns.`
  String get card_size_footer {
    return Intl.message(
      'Columns are counted from the width of the pane the list is in, so they change when you switch displays, rotate or drag the divider. Standard matches the previous automatic columns.',
      name: 'card_size_footer',
      desc: '',
      args: [],
    );
  }

  /// `Outer Display`
  String get outer_display {
    return Intl.message(
      'Outer Display',
      name: 'outer_display',
      desc: '',
      args: [],
    );
  }

  /// `Inner Display`
  String get inner_display {
    return Intl.message(
      'Inner Display',
      name: 'inner_display',
      desc: '',
      args: [],
    );
  }

  /// `Portrait`
  String get portrait {
    return Intl.message('Portrait', name: 'portrait', desc: '', args: []);
  }

  /// `{count} columns`
  String column_count(Object count) {
    return Intl.message(
      '$count columns',
      name: 'column_count',
      desc: '',
      args: [count],
    );
  }

  /// `{min}–{max} columns`
  String column_range(Object min, Object max) {
    return Intl.message(
      '$min–$max columns',
      name: 'column_range',
      desc: '',
      args: [min, max],
    );
  }

  /// `Split, set by divider`
  String get split_follows_divider {
    return Intl.message(
      'Split, set by divider',
      name: 'split_follows_divider',
      desc: '',
      args: [],
    );
  }

  /// `Library`
  String get sidebar_library {
    return Intl.message('Library', name: 'sidebar_library', desc: '', args: []);
  }

  /// `Filter by uploader`
  String get filter_by_uploader {
    return Intl.message(
      'Filter by uploader',
      name: 'filter_by_uploader',
      desc: '',
      args: [],
    );
  }

  /// `Double`
  String get reader_double_page {
    return Intl.message(
      'Double',
      name: 'reader_double_page',
      desc: '',
      args: [],
    );
  }

  /// `Vertical`
  String get reader_vertical {
    return Intl.message(
      'Vertical',
      name: 'reader_vertical',
      desc: '',
      args: [],
    );
  }

  /// `Turn page`
  String get reader_turn_page {
    return Intl.message(
      'Turn page',
      name: 'reader_turn_page',
      desc: '',
      args: [],
    );
  }

  /// `Previous page`
  String get reader_previous_page {
    return Intl.message(
      'Previous page',
      name: 'reader_previous_page',
      desc: '',
      args: [],
    );
  }

  /// `Next page`
  String get reader_next_page {
    return Intl.message(
      'Next page',
      name: 'reader_next_page',
      desc: '',
      args: [],
    );
  }

  /// `Page {page} of {total}`
  String reader_page_of(Object page, Object total) {
    return Intl.message(
      'Page $page of $total',
      name: 'reader_page_of',
      desc: '',
      args: [page, total],
    );
  }

  /// `Submit rating`
  String get sp_rate_submit {
    return Intl.message(
      'Submit rating',
      name: 'sp_rate_submit',
      desc: '',
      args: [],
    );
  }

  /// `Avg {avg} · {count} ratings`
  String sp_rating_summary(Object avg, Object count) {
    return Intl.message(
      'Avg $avg · $count ratings',
      name: 'sp_rating_summary',
      desc: '',
      args: [avg, count],
    );
  }

  /// `{count} pages`
  String sp_page_total(Object count) {
    return Intl.message(
      '$count pages',
      name: 'sp_page_total',
      desc: '',
      args: [count],
    );
  }

  /// `First`
  String get sp_first_page {
    return Intl.message('First', name: 'sp_first_page', desc: '', args: []);
  }

  /// `Middle`
  String get sp_middle_page {
    return Intl.message('Middle', name: 'sp_middle_page', desc: '', args: []);
  }

  /// `Last`
  String get sp_last_page {
    return Intl.message('Last', name: 'sp_last_page', desc: '', args: []);
  }

  /// `Go`
  String get sp_go {
    return Intl.message('Go', name: 'sp_go', desc: '', args: []);
  }

  /// `Go to preview page`
  String get sp_thumbs_jump {
    return Intl.message(
      'Go to preview page',
      name: 'sp_thumbs_jump',
      desc: '',
      args: [],
    );
  }

  /// `{count} pages · {per} per page`
  String sp_thumbs_per_page(Object count, Object per) {
    return Intl.message(
      '$count pages · $per per page',
      name: 'sp_thumbs_per_page',
      desc: '',
      args: [count, per],
    );
  }

  /// `Date`
  String get sp_date {
    return Intl.message('Date', name: 'sp_date', desc: '', args: []);
  }

  /// `Optional`
  String get sp_optional {
    return Intl.message('Optional', name: 'sp_optional', desc: '', args: []);
  }

  /// `Date 2024-05-01 · offset 3d 2w 1y · or a GID`
  String get sp_seek_hint {
    return Intl.message(
      'Date 2024-05-01 · offset 3d 2w 1y · or a GID',
      name: 'sp_seek_hint',
      desc: '',
      args: [],
    );
  }

  /// `Choose date`
  String get sp_show_date_picker {
    return Intl.message(
      'Choose date',
      name: 'sp_show_date_picker',
      desc: '',
      args: [],
    );
  }

  /// `Download to device`
  String get sp_archiver_local {
    return Intl.message(
      'Download to device',
      name: 'sp_archiver_local',
      desc: '',
      args: [],
    );
  }

  /// `H@H remote download`
  String get sp_archiver_hath {
    return Intl.message(
      'H@H remote download',
      name: 'sp_archiver_hath',
      desc: '',
      args: [],
    );
  }

  /// `Original archive`
  String get sp_archive_original {
    return Intl.message(
      'Original archive',
      name: 'sp_archive_original',
      desc: '',
      args: [],
    );
  }

  /// `Resample archive`
  String get sp_archive_resample {
    return Intl.message(
      'Resample archive',
      name: 'sp_archive_resample',
      desc: '',
      args: [],
    );
  }

  /// `Original`
  String get sp_original {
    return Intl.message('Original', name: 'sp_original', desc: '', args: []);
  }

  /// `Free`
  String get sp_free {
    return Intl.message('Free', name: 'sp_free', desc: '', args: []);
  }

  /// `Loading archive info`
  String get sp_archiver_loading {
    return Intl.message(
      'Loading archive info',
      name: 'sp_archiver_loading',
      desc: '',
      args: [],
    );
  }

  /// `Failed to load`
  String get sp_archiver_error {
    return Intl.message(
      'Failed to load',
      name: 'sp_archiver_error',
      desc: '',
      args: [],
    );
  }

  /// `Retry`
  String get sp_retry {
    return Intl.message('Retry', name: 'sp_retry', desc: '', args: []);
  }

  /// `Clear`
  String get sp_clear {
    return Intl.message('Clear', name: 'sp_clear', desc: '', args: []);
  }

  /// `Translate`
  String get sp_translate {
    return Intl.message('Translate', name: 'sp_translate', desc: '', args: []);
  }

  /// `All`
  String get sp_all {
    return Intl.message('All', name: 'sp_all', desc: '', args: []);
  }

  /// `Recent`
  String get sp_recent_searches {
    return Intl.message(
      'Recent',
      name: 'sp_recent_searches',
      desc: '',
      args: [],
    );
  }

  /// `Search titles, tags or paste a link`
  String get sp_search_placeholder {
    return Intl.message(
      'Search titles, tags or paste a link',
      name: 'sp_search_placeholder',
      desc: '',
      args: [],
    );
  }

  /// `Search “{text}”`
  String sp_search_for(Object text) {
    return Intl.message(
      'Search “$text”',
      name: 'sp_search_for',
      desc: '',
      args: [text],
    );
  }

  /// `Search by image`
  String get sp_image_search {
    return Intl.message(
      'Search by image',
      name: 'sp_image_search',
      desc: '',
      args: [],
    );
  }

  /// `Quick searches`
  String get sp_quick_search_list {
    return Intl.message(
      'Quick searches',
      name: 'sp_quick_search_list',
      desc: '',
      args: [],
    );
  }

  /// `Add to quick searches`
  String get sp_add_quick_search {
    return Intl.message(
      'Add to quick searches',
      name: 'sp_add_quick_search',
      desc: '',
      args: [],
    );
  }

  /// `Filter`
  String get sp_filter {
    return Intl.message('Filter', name: 'sp_filter', desc: '', args: []);
  }

  /// `More`
  String get sp_more {
    return Intl.message('More', name: 'sp_more', desc: '', args: []);
  }

  /// `Hide keyboard`
  String get sp_hide_keyboard {
    return Intl.message(
      'Hide keyboard',
      name: 'sp_hide_keyboard',
      desc: '',
      args: [],
    );
  }

  /// `Open gallery link`
  String get sp_open_link {
    return Intl.message(
      'Open gallery link',
      name: 'sp_open_link',
      desc: '',
      args: [],
    );
  }

  /// `Clear text`
  String get sp_clear_text {
    return Intl.message(
      'Clear text',
      name: 'sp_clear_text',
      desc: '',
      args: [],
    );
  }

  /// `Refresh`
  String get sp_refresh {
    return Intl.message('Refresh', name: 'sp_refresh', desc: '', args: []);
  }

  /// `Suggestions`
  String get sp_suggestions {
    return Intl.message(
      'Suggestions',
      name: 'sp_suggestions',
      desc: '',
      args: [],
    );
  }

  /// `{count} added · separate with commas`
  String sp_tags_added(Object count) {
    return Intl.message(
      '$count added · separate with commas',
      name: 'sp_tags_added',
      desc: '',
      args: [count],
    );
  }

  /// `e.g. female:glasses, full color`
  String get sp_tags_example {
    return Intl.message(
      'e.g. female:glasses, full color',
      name: 'sp_tags_example',
      desc: '',
      args: [],
    );
  }

  /// `Add {tag}`
  String sp_add_tag(Object tag) {
    return Intl.message('Add $tag', name: 'sp_add_tag', desc: '', args: [tag]);
  }

  /// `First`
  String get sp_page_first {
    return Intl.message('First', name: 'sp_page_first', desc: '', args: []);
  }

  /// `Prev`
  String get sp_page_prev {
    return Intl.message('Prev', name: 'sp_page_prev', desc: '', args: []);
  }

  /// `Next`
  String get sp_page_next {
    return Intl.message('Next', name: 'sp_page_next', desc: '', args: []);
  }

  /// `Last`
  String get sp_page_last {
    return Intl.message('Last', name: 'sp_page_last', desc: '', args: []);
  }

  /// `Newer`
  String get sp_seek_newer {
    return Intl.message('Newer', name: 'sp_seek_newer', desc: '', args: []);
  }

  /// `Older`
  String get sp_seek_older {
    return Intl.message('Older', name: 'sp_seek_older', desc: '', args: []);
  }

  /// `Seek by date or GID`
  String get sp_seek_section {
    return Intl.message(
      'Seek by date or GID',
      name: 'sp_seek_section',
      desc: '',
      args: [],
    );
  }

  /// `Torrents · {count}`
  String sp_torrent_title(Object count) {
    return Intl.message(
      'Torrents · $count',
      name: 'sp_torrent_title',
      desc: '',
      args: [count],
    );
  }

  /// `Download torrent`
  String get sp_torrent_download {
    return Intl.message(
      'Download torrent',
      name: 'sp_torrent_download',
      desc: '',
      args: [],
    );
  }

  /// `Share magnet`
  String get sp_torrent_magnet {
    return Intl.message(
      'Share magnet',
      name: 'sp_torrent_magnet',
      desc: '',
      args: [],
    );
  }

  /// `Seeds`
  String get sp_torrent_seeds {
    return Intl.message('Seeds', name: 'sp_torrent_seeds', desc: '', args: []);
  }

  /// `Peers`
  String get sp_torrent_peers {
    return Intl.message('Peers', name: 'sp_torrent_peers', desc: '', args: []);
  }

  /// `Done`
  String get sp_torrent_completed {
    return Intl.message(
      'Done',
      name: 'sp_torrent_completed',
      desc: '',
      args: [],
    );
  }

  /// `No torrents available`
  String get sp_torrent_empty {
    return Intl.message(
      'No torrents available',
      name: 'sp_torrent_empty',
      desc: '',
      args: [],
    );
  }

  /// `Reset`
  String get sp_reset {
    return Intl.message('Reset', name: 'sp_reset', desc: '', args: []);
  }

  /// `Done`
  String get sp_done {
    return Intl.message('Done', name: 'sp_done', desc: '', args: []);
  }

  /// `Categories`
  String get sp_category {
    return Intl.message('Categories', name: 'sp_category', desc: '', args: []);
  }

  /// `All`
  String get sp_select_all {
    return Intl.message('All', name: 'sp_select_all', desc: '', args: []);
  }

  /// `Invert`
  String get sp_invert_selection {
    return Intl.message(
      'Invert',
      name: 'sp_invert_selection',
      desc: '',
      args: [],
    );
  }

  /// `Favorites`
  String get sp_favcat {
    return Intl.message('Favorites', name: 'sp_favcat', desc: '', args: []);
  }

  /// `All favorites`
  String get sp_all_favcats {
    return Intl.message(
      'All favorites',
      name: 'sp_all_favcats',
      desc: '',
      args: [],
    );
  }

  /// `Tap to choose an image`
  String get sp_pick_image {
    return Intl.message(
      'Tap to choose an image',
      name: 'sp_pick_image',
      desc: '',
      args: [],
    );
  }

  /// `Change`
  String get sp_change_image {
    return Intl.message('Change', name: 'sp_change_image', desc: '', args: []);
  }

  /// `Search`
  String get sp_start_search {
    return Intl.message('Search', name: 'sp_start_search', desc: '', args: []);
  }

  /// `Similarity scan`
  String get sp_similar_scan {
    return Intl.message(
      'Similarity scan',
      name: 'sp_similar_scan',
      desc: '',
      args: [],
    );
  }

  /// `Covers only`
  String get sp_only_covers {
    return Intl.message(
      'Covers only',
      name: 'sp_only_covers',
      desc: '',
      args: [],
    );
  }

  /// `Include expunged`
  String get sp_include_expunged {
    return Intl.message(
      'Include expunged',
      name: 'sp_include_expunged',
      desc: '',
      args: [],
    );
  }

  /// `Search options`
  String get sp_image_search_options {
    return Intl.message(
      'Search options',
      name: 'sp_image_search_options',
      desc: '',
      args: [],
    );
  }

  /// `Show sidebar`
  String get desktop_show_sidebar {
    return Intl.message(
      'Show sidebar',
      name: 'desktop_show_sidebar',
      desc: '',
      args: [],
    );
  }

  /// `Hide sidebar`
  String get desktop_hide_sidebar {
    return Intl.message(
      'Hide sidebar',
      name: 'desktop_hide_sidebar',
      desc: '',
      args: [],
    );
  }

  /// `Recently read`
  String get desktop_recent_reading {
    return Intl.message(
      'Recently read',
      name: 'desktop_recent_reading',
      desc: '',
      args: [],
    );
  }

  /// `Recently read works appear here after you start reading.`
  String get desktop_recent_empty {
    return Intl.message(
      'Recently read works appear here after you start reading.',
      name: 'desktop_recent_empty',
      desc: '',
      args: [],
    );
  }

  /// `View all history`
  String get desktop_all_history {
    return Intl.message(
      'View all history',
      name: 'desktop_all_history',
      desc: '',
      args: [],
    );
  }

  /// `No groups`
  String get desktop_no_groups {
    return Intl.message(
      'No groups',
      name: 'desktop_no_groups',
      desc: '',
      args: [],
    );
  }

  /// `Refresh current list`
  String get desktop_refresh {
    return Intl.message(
      'Refresh current list',
      name: 'desktop_refresh',
      desc: '',
      args: [],
    );
  }

  /// `Refreshing current list`
  String get desktop_refreshing {
    return Intl.message(
      'Refreshing current list',
      name: 'desktop_refreshing',
      desc: '',
      args: [],
    );
  }

  /// `Display mode`
  String get desktop_display_mode {
    return Intl.message(
      'Display mode',
      name: 'desktop_display_mode',
      desc: '',
      args: [],
    );
  }

  /// `Global display mode`
  String get desktop_global_mode {
    return Intl.message(
      'Global display mode',
      name: 'desktop_global_mode',
      desc: '',
      args: [],
    );
  }

  /// `Also affects lists that follow global settings`
  String get desktop_global_mode_hint {
    return Intl.message(
      'Also affects lists that follow global settings',
      name: 'desktop_global_mode_hint',
      desc: '',
      args: [],
    );
  }

  /// `Follow global`
  String get desktop_follow_global {
    return Intl.message(
      'Follow global',
      name: 'desktop_follow_global',
      desc: '',
      args: [],
    );
  }

  /// `Current group`
  String get desktop_current_group {
    return Intl.message(
      'Current group',
      name: 'desktop_current_group',
      desc: '',
      args: [],
    );
  }

  /// `Adjust gallery and detail widths`
  String get desktop_resize_panes {
    return Intl.message(
      'Adjust gallery and detail widths',
      name: 'desktop_resize_panes',
      desc: '',
      args: [],
    );
  }

  /// `Clears browsing history and recently read works on this device. Reading progress and downloads are kept.`
  String get desktop_clear_history_detail {
    return Intl.message(
      'Clears browsing history and recently read works on this device. Reading progress and downloads are kept.',
      name: 'desktop_clear_history_detail',
      desc: '',
      args: [],
    );
  }

  /// `Unable to open this work. Check its source and try again.`
  String get desktop_read_unavailable {
    return Intl.message(
      'Unable to open this work. Check its source and try again.',
      name: 'desktop_read_unavailable',
      desc: '',
      args: [],
    );
  }

  /// `Untitled work`
  String get desktop_untitled {
    return Intl.message(
      'Untitled work',
      name: 'desktop_untitled',
      desc: '',
      args: [],
    );
  }

  /// `View details`
  String get desktop_view_details {
    return Intl.message(
      'View details',
      name: 'desktop_view_details',
      desc: '',
      args: [],
    );
  }

  /// `Display mode saved locally. Sync failed; check your connection.`
  String get desktop_mode_sync_failed {
    return Intl.message(
      'Display mode saved locally. Sync failed; check your connection.',
      name: 'desktop_mode_sync_failed',
      desc: '',
      args: [],
    );
  }

  /// `The History tab is not shown in the iPhone Duo side bar; access History from the page action bar instead.`
  String get tab_history_duo_sidebar_note {
    return Intl.message(
      'The History tab is not shown in the iPhone Duo side bar; access History from the page action bar instead.',
      name: 'tab_history_duo_sidebar_note',
      desc: '',
      args: [],
    );
  }

  /// `Version Lineage`
  String get gallery_lineage {
    return Intl.message(
      'Version Lineage',
      name: 'gallery_lineage',
      desc: '',
      args: [],
    );
  }

  /// `Metadata`
  String get gallery_metadata {
    return Intl.message(
      'Metadata',
      name: 'gallery_metadata',
      desc: '',
      args: [],
    );
  }

  /// `Parent`
  String get gallery_parent {
    return Intl.message('Parent', name: 'gallery_parent', desc: '', args: []);
  }

  /// `None`
  String get gallery_parent_none {
    return Intl.message(
      'None',
      name: 'gallery_parent_none',
      desc: '',
      args: [],
    );
  }

  /// `Unavailable`
  String get gallery_parent_unavailable {
    return Intl.message(
      'Unavailable',
      name: 'gallery_parent_unavailable',
      desc: '',
      args: [],
    );
  }

  /// `Newer Versions`
  String get gallery_newer_versions {
    return Intl.message(
      'Newer Versions',
      name: 'gallery_newer_versions',
      desc: '',
      args: [],
    );
  }

  /// `Latest`
  String get gallery_latest_version {
    return Intl.message(
      'Latest',
      name: 'gallery_latest_version',
      desc: '',
      args: [],
    );
  }

  /// `Current`
  String get gallery_lineage_current {
    return Intl.message(
      'Current',
      name: 'gallery_lineage_current',
      desc: '',
      args: [],
    );
  }

  /// `Newer version`
  String get gallery_lineage_newer {
    return Intl.message(
      'Newer version',
      name: 'gallery_lineage_newer',
      desc: '',
      args: [],
    );
  }

  /// `{count} versions`
  String gallery_lineage_count(Object count) {
    return Intl.message(
      '$count versions',
      name: 'gallery_lineage_count',
      desc: '',
      args: [count],
    );
  }

  /// `From parent · {count} versions`
  String gallery_lineage_from_parent(Object count) {
    return Intl.message(
      'From parent · $count versions',
      name: 'gallery_lineage_from_parent',
      desc: '',
      args: [count],
    );
  }

  /// `Tap to open gallery · Long press to copy link`
  String get gallery_lineage_copy_hint {
    return Intl.message(
      'Tap to open gallery · Long press to copy link',
      name: 'gallery_lineage_copy_hint',
      desc: '',
      args: [],
    );
  }

  /// `Open Latest Version`
  String get gallery_open_latest_version {
    return Intl.message(
      'Open Latest Version',
      name: 'gallery_open_latest_version',
      desc: '',
      args: [],
    );
  }

  /// `Open Parent Gallery`
  String get gallery_open_parent {
    return Intl.message(
      'Open Parent Gallery',
      name: 'gallery_open_parent',
      desc: '',
      args: [],
    );
  }

  /// `Downloaded, newer version available`
  String get gallery_downloaded_has_update {
    return Intl.message(
      'Downloaded, newer version available',
      name: 'gallery_downloaded_has_update',
      desc: '',
      args: [],
    );
  }

  /// `{count} newer versions`
  String gallery_newer_version_count(Object count) {
    return Intl.message(
      '$count newer versions',
      name: 'gallery_newer_version_count',
      desc: '',
      args: [count],
    );
  }

  /// `Newer version available`
  String get gallery_newer_version_single {
    return Intl.message(
      'Newer version available',
      name: 'gallery_newer_version_single',
      desc: '',
      args: [],
    );
  }

  /// `Updatable`
  String get gallery_updatable_hint {
    return Intl.message(
      'Updatable',
      name: 'gallery_updatable_hint',
      desc: '',
      args: [],
    );
  }

  /// `Updated {date}`
  String gallery_updated_on(Object date) {
    return Intl.message(
      'Updated $date',
      name: 'gallery_updated_on',
      desc: '',
      args: [date],
    );
  }

  /// `Check updates`
  String get download_check_updates {
    return Intl.message(
      'Check updates',
      name: 'download_check_updates',
      desc: '',
      args: [],
    );
  }

  /// `Checking updates {checked} / {total}`
  String download_checking_updates_progress(Object checked, Object total) {
    return Intl.message(
      'Checking updates $checked / $total',
      name: 'download_checking_updates_progress',
      desc: '',
      args: [checked, total],
    );
  }

  /// `Stop`
  String get download_stop_check {
    return Intl.message(
      'Stop',
      name: 'download_stop_check',
      desc: '',
      args: [],
    );
  }

  /// `{count} updates`
  String download_updates_found(Object count) {
    return Intl.message(
      '$count updates',
      name: 'download_updates_found',
      desc: '',
      args: [count],
    );
  }

  /// `{count} failed`
  String download_updates_failed_count(Object count) {
    return Intl.message(
      '$count failed',
      name: 'download_updates_failed_count',
      desc: '',
      args: [count],
    );
  }

  /// `All up to date · {count} checked`
  String download_updates_none(Object count) {
    return Intl.message(
      'All up to date · $count checked',
      name: 'download_updates_none',
      desc: '',
      args: [count],
    );
  }

  /// `No completed downloads to check`
  String get download_updates_no_targets {
    return Intl.message(
      'No completed downloads to check',
      name: 'download_updates_no_targets',
      desc: '',
      args: [],
    );
  }

  /// `Checked {checked} · {found} updates ({failed} failed)`
  String download_updates_checked_with_errors(
    Object checked,
    Object found,
    Object failed,
  ) {
    return Intl.message(
      'Checked $checked · $found updates ($failed failed)',
      name: 'download_updates_checked_with_errors',
      desc: '',
      args: [checked, found, failed],
    );
  }

  /// `Updates only`
  String get download_filter_updatable {
    return Intl.message(
      'Updates only',
      name: 'download_filter_updatable',
      desc: '',
      args: [],
    );
  }

  /// `Update`
  String get download_has_update_badge {
    return Intl.message(
      'Update',
      name: 'download_has_update_badge',
      desc: '',
      args: [],
    );
  }

  /// `Update`
  String get download_update_action {
    return Intl.message(
      'Update',
      name: 'download_update_action',
      desc: '',
      args: [],
    );
  }

  /// `Updating`
  String get download_incremental_updating {
    return Intl.message(
      'Updating',
      name: 'download_incremental_updating',
      desc: '',
      args: [],
    );
  }

  /// `Updating · {reused} reused`
  String download_incremental_status(Object reused) {
    return Intl.message(
      'Updating · $reused reused',
      name: 'download_incremental_status',
      desc: '',
      args: [reused],
    );
  }

  /// `Paused · {reused} reused`
  String download_incremental_paused_status(Object reused) {
    return Intl.message(
      'Paused · $reused reused',
      name: 'download_incremental_paused_status',
      desc: '',
      args: [reused],
    );
  }

  /// `Downloading {done} / {total}`
  String download_incremental_download_progress(Object done, Object total) {
    return Intl.message(
      'Downloading $done / $total',
      name: 'download_incremental_download_progress',
      desc: '',
      args: [done, total],
    );
  }

  /// `Update failed`
  String get download_incremental_failed_status {
    return Intl.message(
      'Update failed',
      name: 'download_incremental_failed_status',
      desc: '',
      args: [],
    );
  }

  /// `Update all`
  String get download_update_all {
    return Intl.message(
      'Update all',
      name: 'download_update_all',
      desc: '',
      args: [],
    );
  }

  /// `Update Downloaded Gallery`
  String get incremental_update_title {
    return Intl.message(
      'Update Downloaded Gallery',
      name: 'incremental_update_title',
      desc: '',
      args: [],
    );
  }

  /// `Reuse unchanged local pages`
  String get incremental_update_subtitle {
    return Intl.message(
      'Reuse unchanged local pages',
      name: 'incremental_update_subtitle',
      desc: '',
      args: [],
    );
  }

  /// `Incremental update downloaded gallery`
  String get incremental_update_entry {
    return Intl.message(
      'Incremental update downloaded gallery',
      name: 'incremental_update_entry',
      desc: '',
      args: [],
    );
  }

  /// `Update to Latest`
  String get incremental_update_to_latest {
    return Intl.message(
      'Update to Latest',
      name: 'incremental_update_to_latest',
      desc: '',
      args: [],
    );
  }

  /// `Comparing newer pages…`
  String get incremental_update_comparing {
    return Intl.message(
      'Comparing newer pages…',
      name: 'incremental_update_comparing',
      desc: '',
      args: [],
    );
  }

  /// `Failed to compare newer version`
  String get incremental_update_compare_failed {
    return Intl.message(
      'Failed to compare newer version',
      name: 'incremental_update_compare_failed',
      desc: '',
      args: [],
    );
  }

  /// `Target version`
  String get incremental_update_target_version {
    return Intl.message(
      'Target version',
      name: 'incremental_update_target_version',
      desc: '',
      args: [],
    );
  }

  /// `{count} to download`
  String incremental_update_need_download(Object count) {
    return Intl.message(
      '$count to download',
      name: 'incremental_update_need_download',
      desc: '',
      args: [count],
    );
  }

  /// `{count} pages total`
  String incremental_update_total_pages(Object count) {
    return Intl.message(
      '$count pages total',
      name: 'incremental_update_total_pages',
      desc: '',
      args: [count],
    );
  }

  /// `Reused`
  String get incremental_update_reused {
    return Intl.message(
      'Reused',
      name: 'incremental_update_reused',
      desc: '',
      args: [],
    );
  }

  /// `Reused {count}`
  String incremental_update_reused_pages(Object count) {
    return Intl.message(
      'Reused $count',
      name: 'incremental_update_reused_pages',
      desc: '',
      args: [count],
    );
  }

  /// `Added`
  String get incremental_update_added {
    return Intl.message(
      'Added',
      name: 'incremental_update_added',
      desc: '',
      args: [],
    );
  }

  /// `Added {count}`
  String incremental_update_added_pages(Object count) {
    return Intl.message(
      'Added $count',
      name: 'incremental_update_added_pages',
      desc: '',
      args: [count],
    );
  }

  /// `~{count} revised`
  String incremental_update_replaced_approx(Object count) {
    return Intl.message(
      '~$count revised',
      name: 'incremental_update_replaced_approx',
      desc: '',
      args: [count],
    );
  }

  /// `All pages reused locally`
  String get incremental_update_all_reused {
    return Intl.message(
      'All pages reused locally',
      name: 'incremental_update_all_reused',
      desc: '',
      args: [],
    );
  }

  /// `Cannot reuse`
  String get incremental_update_cannot_reuse {
    return Intl.message(
      'Cannot reuse',
      name: 'incremental_update_cannot_reuse',
      desc: '',
      args: [],
    );
  }

  /// `Current SAF storage cannot reuse local files`
  String get incremental_update_saf_short_note {
    return Intl.message(
      'Current SAF storage cannot reuse local files',
      name: 'incremental_update_saf_short_note',
      desc: '',
      args: [],
    );
  }

  /// `Old Version`
  String get incremental_update_old_version {
    return Intl.message(
      'Old Version',
      name: 'incremental_update_old_version',
      desc: '',
      args: [],
    );
  }

  /// `Replace`
  String get incremental_update_mode_inplace {
    return Intl.message(
      'Replace',
      name: 'incremental_update_mode_inplace',
      desc: '',
      args: [],
    );
  }

  /// `Replaces the old folder with the newer version and maps your reading position.`
  String get incremental_update_mode_inplace_desc {
    return Intl.message(
      'Replaces the old folder with the newer version and maps your reading position.',
      name: 'incremental_update_mode_inplace_desc',
      desc: '',
      args: [],
    );
  }

  /// `Keep as new task`
  String get incremental_update_mode_new {
    return Intl.message(
      'Keep as new task',
      name: 'incremental_update_mode_new',
      desc: '',
      args: [],
    );
  }

  /// `Creates a new task reusing unchanged pages while keeping the old version.`
  String get incremental_update_mode_new_desc {
    return Intl.message(
      'Creates a new task reusing unchanged pages while keeping the old version.',
      name: 'incremental_update_mode_new_desc',
      desc: '',
      args: [],
    );
  }

  /// `Downloads the newer version as a new task while keeping the old version.`
  String get incremental_update_mode_new_saf_desc {
    return Intl.message(
      'Downloads the newer version as a new task while keeping the old version.',
      name: 'incremental_update_mode_new_saf_desc',
      desc: '',
      args: [],
    );
  }

  /// `Start Update`
  String get incremental_update_start {
    return Intl.message(
      'Start Update',
      name: 'incremental_update_start',
      desc: '',
      args: [],
    );
  }

  /// `Complete Update Now`
  String get incremental_update_start_reuse_only {
    return Intl.message(
      'Complete Update Now',
      name: 'incremental_update_start_reuse_only',
      desc: '',
      args: [],
    );
  }

  /// `Download Full New Version`
  String get incremental_update_start_saf_full {
    return Intl.message(
      'Download Full New Version',
      name: 'incremental_update_start_saf_full',
      desc: '',
      args: [],
    );
  }

  /// `View Newer Details`
  String get incremental_update_view_newer {
    return Intl.message(
      'View Newer Details',
      name: 'incremental_update_view_newer',
      desc: '',
      args: [],
    );
  }

  /// `Incremental update started (reused {reused}, fetching {fetch})`
  String incremental_update_started(Object reused, Object fetch) {
    return Intl.message(
      'Incremental update started (reused $reused, fetching $fetch)',
      name: 'incremental_update_started',
      desc: '',
      args: [reused, fetch],
    );
  }

  /// `Updated to #{gid} locally ({reused} pages reused)`
  String incremental_update_completed_locally(Object gid, Object reused) {
    return Intl.message(
      'Updated to #$gid locally ($reused pages reused)',
      name: 'incremental_update_completed_locally',
      desc: '',
      args: [gid, reused],
    );
  }

  /// `SAF storage does not support local reuse or in-place upgrade; all pages will be downloaded as a new task.`
  String get incremental_update_saf_inplace_unsupported {
    return Intl.message(
      'SAF storage does not support local reuse or in-place upgrade; all pages will be downloaded as a new task.',
      name: 'incremental_update_saf_inplace_unsupported',
      desc: '',
      args: [],
    );
  }

  /// `Applying update…`
  String get incremental_update_applying {
    return Intl.message(
      'Applying update…',
      name: 'incremental_update_applying',
      desc: '',
      args: [],
    );
  }

  /// `Background download`
  String get ios_bg_download {
    return Intl.message(
      'Background download',
      name: 'ios_bg_download',
      desc: '',
      args: [],
    );
  }

  /// `Keep gallery downloads running in the background without interrupting music playback`
  String get ios_bg_download_subtitle {
    return Intl.message(
      'Keep gallery downloads running in the background without interrupting music playback',
      name: 'ios_bg_download_subtitle',
      desc: '',
      args: [],
    );
  }

  /// `Completion notification`
  String get ios_bg_download_notify {
    return Intl.message(
      'Completion notification',
      name: 'ios_bg_download_notify',
      desc: '',
      args: [],
    );
  }

  /// `Send a local notification when background downloads finish`
  String get ios_bg_download_notify_subtitle {
    return Intl.message(
      'Send a local notification when background downloads finish',
      name: 'ios_bg_download_notify_subtitle',
      desc: '',
      args: [],
    );
  }

  /// `Downloading {count} galleries`
  String ios_bg_download_multi_title(Object count) {
    return Intl.message(
      'Downloading $count galleries',
      name: 'ios_bg_download_multi_title',
      desc: '',
      args: [count],
    );
  }

  /// `{completed}/{total} pages`
  String ios_bg_download_progress_pages(Object completed, Object total) {
    return Intl.message(
      '$completed/$total pages',
      name: 'ios_bg_download_progress_pages',
      desc: '',
      args: [completed, total],
    );
  }

  /// `Download complete`
  String get ios_bg_download_complete_title {
    return Intl.message(
      'Download complete',
      name: 'ios_bg_download_complete_title',
      desc: '',
      args: [],
    );
  }

  /// `{title} finished downloading`
  String ios_bg_download_complete_single(Object title) {
    return Intl.message(
      '$title finished downloading',
      name: 'ios_bg_download_complete_single',
      desc: '',
      args: [title],
    );
  }

  /// `{count} galleries finished downloading`
  String ios_bg_download_complete_multi(Object count) {
    return Intl.message(
      '$count galleries finished downloading',
      name: 'ios_bg_download_complete_multi',
      desc: '',
      args: [count],
    );
  }

  /// `Direct Connection`
  String get sni_bypass {
    return Intl.message(
      'Direct Connection',
      name: 'sni_bypass',
      desc: '',
      args: [],
    );
  }

  /// `Connection Mode`
  String get sni_mode_section {
    return Intl.message(
      'Connection Mode',
      name: 'sni_mode_section',
      desc: '',
      args: [],
    );
  }

  /// `Standard`
  String get sni_mode_standard {
    return Intl.message(
      'Standard',
      name: 'sni_mode_standard',
      desc: '',
      args: [],
    );
  }

  /// `Use system or proxy settings (recommended for Surge / VPN)`
  String get sni_mode_standard_desc {
    return Intl.message(
      'Use system or proxy settings (recommended for Surge / VPN)',
      name: 'sni_mode_standard_desc',
      desc: '',
      args: [],
    );
  }

  /// `Enhanced Direct (Recommended)`
  String get sni_mode_enhanced {
    return Intl.message(
      'Enhanced Direct (Recommended)',
      name: 'sni_mode_enhanced',
      desc: '',
      args: [],
    );
  }

  /// `Enhanced`
  String get sni_mode_enhanced_short {
    return Intl.message(
      'Enhanced',
      name: 'sni_mode_enhanced_short',
      desc: '',
      args: [],
    );
  }

  /// `Resolves via DoH and fragments TLS ClientHello with full certificate verification`
  String get sni_mode_enhanced_desc {
    return Intl.message(
      'Resolves via DoH and fragments TLS ClientHello with full certificate verification',
      name: 'sni_mode_enhanced_desc',
      desc: '',
      args: [],
    );
  }

  /// `Compatibility`
  String get sni_mode_compat {
    return Intl.message(
      'Compatibility',
      name: 'sni_mode_compat',
      desc: '',
      args: [],
    );
  }

  /// `Resolves via DoH and splits TCP segments with full certificate verification`
  String get sni_mode_compat_desc {
    return Intl.message(
      'Resolves via DoH and splits TCP segments with full certificate verification',
      name: 'sni_mode_compat_desc',
      desc: '',
      args: [],
    );
  }

  /// `System proxy or Fake-IP tunnel detected`
  String get sni_conflict_title {
    return Intl.message(
      'System proxy or Fake-IP tunnel detected',
      name: 'sni_conflict_title',
      desc: '',
      args: [],
    );
  }

  /// `Your traffic appears routed by Surge / VPN. Direct bypass may conflict or fail.`
  String get sni_conflict_desc {
    return Intl.message(
      'Your traffic appears routed by Surge / VPN. Direct bypass may conflict or fail.',
      name: 'sni_conflict_desc',
      desc: '',
      args: [],
    );
  }

  /// `Switch to Standard`
  String get sni_switch_to_standard {
    return Intl.message(
      'Switch to Standard',
      name: 'sni_switch_to_standard',
      desc: '',
      args: [],
    );
  }

  /// `DoH Servers`
  String get sni_doh_section {
    return Intl.message(
      'DoH Servers',
      name: 'sni_doh_section',
      desc: '',
      args: [],
    );
  }

  /// `Sync`
  String get sni_doh_sync {
    return Intl.message('Sync', name: 'sni_doh_sync', desc: '', args: []);
  }

  /// `Test`
  String get sni_doh_speed_test {
    return Intl.message('Test', name: 'sni_doh_speed_test', desc: '', args: []);
  }

  /// `Syncing…`
  String get sni_doh_syncing {
    return Intl.message(
      'Syncing…',
      name: 'sni_doh_syncing',
      desc: '',
      args: [],
    );
  }

  /// `Testing…`
  String get sni_doh_testing {
    return Intl.message(
      'Testing…',
      name: 'sni_doh_testing',
      desc: '',
      args: [],
    );
  }

  /// `· Synced {time}`
  String sni_doh_synced_at(Object time) {
    return Intl.message(
      '· Synced $time',
      name: 'sni_doh_synced_at',
      desc: '',
      args: [time],
    );
  }

  /// `DoH server list updated`
  String get sni_doh_sync_success {
    return Intl.message(
      'DoH server list updated',
      name: 'sni_doh_sync_success',
      desc: '',
      args: [],
    );
  }

  /// `Sync failed; using local server list`
  String get sni_doh_sync_failed {
    return Intl.message(
      'Sync failed; using local server list',
      name: 'sni_doh_sync_failed',
      desc: '',
      args: [],
    );
  }

  /// `Automatic`
  String get sni_doh_auto {
    return Intl.message('Automatic', name: 'sni_doh_auto', desc: '', args: []);
  }

  /// `Active: {name}`
  String sni_doh_auto_selected(Object name) {
    return Intl.message(
      'Active: $name',
      name: 'sni_doh_auto_selected',
      desc: '',
      args: [name],
    );
  }

  /// `Polluted`
  String get sni_doh_polluted {
    return Intl.message(
      'Polluted',
      name: 'sni_doh_polluted',
      desc: '',
      args: [],
    );
  }

  /// `Timeout`
  String get sni_status_timeout {
    return Intl.message(
      'Timeout',
      name: 'sni_status_timeout',
      desc: '',
      args: [],
    );
  }

  /// `Failed`
  String get sni_status_failed {
    return Intl.message(
      'Failed',
      name: 'sni_status_failed',
      desc: '',
      args: [],
    );
  }

  /// `Idle`
  String get sni_status_untested {
    return Intl.message(
      'Idle',
      name: 'sni_status_untested',
      desc: '',
      args: [],
    );
  }

  /// `Add Custom DoH Server`
  String get sni_add_custom_doh {
    return Intl.message(
      'Add Custom DoH Server',
      name: 'sni_add_custom_doh',
      desc: '',
      args: [],
    );
  }

  /// `Name (optional)`
  String get sni_add_custom_doh_name {
    return Intl.message(
      'Name (optional)',
      name: 'sni_add_custom_doh_name',
      desc: '',
      args: [],
    );
  }

  /// `DoH URL (https://...)`
  String get sni_add_custom_doh_url {
    return Intl.message(
      'DoH URL (https://...)',
      name: 'sni_add_custom_doh_url',
      desc: '',
      args: [],
    );
  }

  /// `Bootstrap IP (optional, comma-separated)`
  String get sni_add_custom_doh_bootstrap {
    return Intl.message(
      'Bootstrap IP (optional, comma-separated)',
      name: 'sni_add_custom_doh_bootstrap',
      desc: '',
      args: [],
    );
  }

  /// `Connectivity Diagnostics`
  String get sni_diag_section {
    return Intl.message(
      'Connectivity Diagnostics',
      name: 'sni_diag_section',
      desc: '',
      args: [],
    );
  }

  /// `Retest`
  String get sni_diag_retest {
    return Intl.message('Retest', name: 'sni_diag_retest', desc: '', args: []);
  }

  /// `E-Hentai Nodes`
  String get sni_diag_eh_nodes {
    return Intl.message(
      'E-Hentai Nodes',
      name: 'sni_diag_eh_nodes',
      desc: '',
      args: [],
    );
  }

  /// `{ok}/{total} reachable`
  String sni_diag_summary_ok(Object ok, Object total) {
    return Intl.message(
      '$ok/$total reachable',
      name: 'sni_diag_summary_ok',
      desc: '',
      args: [ok, total],
    );
  }

  /// `Tap to test`
  String get sni_diag_tap_to_test {
    return Intl.message(
      'Tap to test',
      name: 'sni_diag_tap_to_test',
      desc: '',
      args: [],
    );
  }

  /// `Manual sync fetches the daily verified DoH server list and fallback IPs from the repository.`
  String get sni_custom_hosts_footer {
    return Intl.message(
      'Manual sync fetches the daily verified DoH server list and fallback IPs from the repository.',
      name: 'sni_custom_hosts_footer',
      desc: '',
      args: [],
    );
  }

  /// `Titles`
  String get gallery_info_section_titles {
    return Intl.message(
      'Titles',
      name: 'gallery_info_section_titles',
      desc: '',
      args: [],
    );
  }

  /// `Details`
  String get gallery_info_section_details {
    return Intl.message(
      'Details',
      name: 'gallery_info_section_details',
      desc: '',
      args: [],
    );
  }

  /// `Identifiers & Links`
  String get gallery_info_section_identifiers {
    return Intl.message(
      'Identifiers & Links',
      name: 'gallery_info_section_identifiers',
      desc: '',
      args: [],
    );
  }

  /// `Category`
  String get gallery_info_category {
    return Intl.message(
      'Category',
      name: 'gallery_info_category',
      desc: '',
      args: [],
    );
  }

  /// `Posted`
  String get gallery_info_posted {
    return Intl.message(
      'Posted',
      name: 'gallery_info_posted',
      desc: '',
      args: [],
    );
  }

  /// `Favorite`
  String get gallery_info_favorite_status {
    return Intl.message(
      'Favorite',
      name: 'gallery_info_favorite_status',
      desc: '',
      args: [],
    );
  }

  /// `Visible`
  String get gallery_info_visible {
    return Intl.message(
      'Visible',
      name: 'gallery_info_visible',
      desc: '',
      args: [],
    );
  }

  /// `Expunged`
  String get gallery_info_expunged {
    return Intl.message(
      'Expunged',
      name: 'gallery_info_expunged',
      desc: '',
      args: [],
    );
  }

  /// `Gallery URL`
  String get gallery_info_gallery_url {
    return Intl.message(
      'Gallery URL',
      name: 'gallery_info_gallery_url',
      desc: '',
      args: [],
    );
  }

  /// `Cover URL`
  String get gallery_info_cover_url {
    return Intl.message(
      'Cover URL',
      name: 'gallery_info_cover_url',
      desc: '',
      args: [],
    );
  }

  /// `Open in browser`
  String get gallery_info_open_browser {
    return Intl.message(
      'Open in browser',
      name: 'gallery_info_open_browser',
      desc: '',
      args: [],
    );
  }

  /// `Could not open link in browser`
  String get gallery_info_open_browser_failed {
    return Intl.message(
      'Could not open link in browser',
      name: 'gallery_info_open_browser_failed',
      desc: '',
      args: [],
    );
  }

  /// `{count, plural, one{{count} rating} other{{count} ratings}}`
  String gallery_info_rating_votes(num count) {
    return Intl.plural(
      count,
      one: '$count rating',
      other: '$count ratings',
      name: 'gallery_info_rating_votes',
      desc: '',
      args: [count],
    );
  }

  /// `Gallery Stats`
  String get gallery_stats {
    return Intl.message(
      'Gallery Stats',
      name: 'gallery_stats',
      desc: '',
      args: [],
    );
  }

  /// `Current version #{gid}`
  String gallery_stats_current_version(Object gid) {
    return Intl.message(
      'Current version #$gid',
      name: 'gallery_stats_current_version',
      desc: '',
      args: [gid],
    );
  }

  /// `Total Visits`
  String get gallery_stats_total_visits {
    return Intl.message(
      'Total Visits',
      name: 'gallery_stats_total_visits',
      desc: '',
      args: [],
    );
  }

  /// `Fav Rate`
  String get gallery_stats_fav_rate {
    return Intl.message(
      'Fav Rate',
      name: 'gallery_stats_fav_rate',
      desc: '',
      args: [],
    );
  }

  /// `Daily Avg`
  String get gallery_stats_daily_avg {
    return Intl.message(
      'Daily Avg',
      name: 'gallery_stats_daily_avg',
      desc: '',
      args: [],
    );
  }

  /// `Rankings`
  String get gallery_stats_ranking {
    return Intl.message(
      'Rankings',
      name: 'gallery_stats_ranking',
      desc: '',
      args: [],
    );
  }

  /// `All-Time`
  String get gallery_stats_all_time {
    return Intl.message(
      'All-Time',
      name: 'gallery_stats_all_time',
      desc: '',
      args: [],
    );
  }

  /// `Past Year`
  String get gallery_stats_past_year {
    return Intl.message(
      'Past Year',
      name: 'gallery_stats_past_year',
      desc: '',
      args: [],
    );
  }

  /// `Past Month`
  String get gallery_stats_past_month {
    return Intl.message(
      'Past Month',
      name: 'gallery_stats_past_month',
      desc: '',
      args: [],
    );
  }

  /// `Yesterday`
  String get gallery_stats_yesterday {
    return Intl.message(
      'Yesterday',
      name: 'gallery_stats_yesterday',
      desc: '',
      args: [],
    );
  }

  /// `Score {score}`
  String gallery_stats_score(Object score) {
    return Intl.message(
      'Score $score',
      name: 'gallery_stats_score',
      desc: '',
      args: [score],
    );
  }

  /// `Unranked`
  String get gallery_stats_unranked {
    return Intl.message(
      'Unranked',
      name: 'gallery_stats_unranked',
      desc: '',
      args: [],
    );
  }

  /// `Not ranked on any toplist period`
  String get gallery_stats_no_rankings {
    return Intl.message(
      'Not ranked on any toplist period',
      name: 'gallery_stats_no_rankings',
      desc: '',
      args: [],
    );
  }

  /// `Visits`
  String get gallery_stats_visits {
    return Intl.message(
      'Visits',
      name: 'gallery_stats_visits',
      desc: '',
      args: [],
    );
  }

  /// `Hits`
  String get gallery_stats_hits {
    return Intl.message('Hits', name: 'gallery_stats_hits', desc: '', args: []);
  }

  /// `Yearly`
  String get gallery_stats_yearly {
    return Intl.message(
      'Yearly',
      name: 'gallery_stats_yearly',
      desc: '',
      args: [],
    );
  }

  /// `Monthly`
  String get gallery_stats_monthly {
    return Intl.message(
      'Monthly',
      name: 'gallery_stats_monthly',
      desc: '',
      args: [],
    );
  }

  /// `Daily`
  String get gallery_stats_daily {
    return Intl.message(
      'Daily',
      name: 'gallery_stats_daily',
      desc: '',
      args: [],
    );
  }

  /// `Peak {value}`
  String gallery_stats_peak(Object value) {
    return Intl.message(
      'Peak $value',
      name: 'gallery_stats_peak',
      desc: '',
      args: [value],
    );
  }

  /// `Total {value}`
  String gallery_stats_period_total(Object value) {
    return Intl.message(
      'Total $value',
      name: 'gallery_stats_period_total',
      desc: '',
      args: [value],
    );
  }

  /// `Avg {value}`
  String gallery_stats_period_avg(Object value) {
    return Intl.message(
      'Avg $value',
      name: 'gallery_stats_period_avg',
      desc: '',
      args: [value],
    );
  }

  /// `Loading stats.php…`
  String get gallery_stats_loading {
    return Intl.message(
      'Loading stats.php…',
      name: 'gallery_stats_loading',
      desc: '',
      args: [],
    );
  }

  /// `Sign in to E-Hentai to view gallery statistics`
  String get gallery_stats_login_required {
    return Intl.message(
      'Sign in to E-Hentai to view gallery statistics',
      name: 'gallery_stats_login_required',
      desc: '',
      args: [],
    );
  }

  /// `Statistics unavailable`
  String get gallery_stats_empty_title {
    return Intl.message(
      'Statistics unavailable',
      name: 'gallery_stats_empty_title',
      desc: '',
      args: [],
    );
  }

  /// `E-Hentai stats.php depends on account permissions (such as donor or uploader access) and gallery availability.`
  String get gallery_stats_empty_body {
    return Intl.message(
      'E-Hentai stats.php depends on account permissions (such as donor or uploader access) and gallery availability.',
      name: 'gallery_stats_empty_body',
      desc: '',
      args: [],
    );
  }

  /// `Could not load gallery statistics`
  String get gallery_stats_load_failed {
    return Intl.message(
      'Could not load gallery statistics',
      name: 'gallery_stats_load_failed',
      desc: '',
      args: [],
    );
  }

  /// `Retry`
  String get gallery_stats_retry {
    return Intl.message(
      'Retry',
      name: 'gallery_stats_retry',
      desc: '',
      args: [],
    );
  }

  /// `Refresh stats`
  String get gallery_stats_refresh {
    return Intl.message(
      'Refresh stats',
      name: 'gallery_stats_refresh',
      desc: '',
      args: [],
    );
  }

  /// `Open stats.php`
  String get gallery_stats_open_web {
    return Intl.message(
      'Open stats.php',
      name: 'gallery_stats_open_web',
      desc: '',
      args: [],
    );
  }

  /// `No historical data for this period`
  String get gallery_stats_no_series_data {
    return Intl.message(
      'No historical data for this period',
      name: 'gallery_stats_no_series_data',
      desc: '',
      args: [],
    );
  }

  /// `{period} · {percent}%`
  String gallery_stats_period_share(Object period, Object percent) {
    return Intl.message(
      '$period · $percent%',
      name: 'gallery_stats_period_share',
      desc: '',
      args: [period, percent],
    );
  }

  /// `Load gallery stats`
  String get gallery_stats_expand_action {
    return Intl.message(
      'Load gallery stats',
      name: 'gallery_stats_expand_action',
      desc: '',
      args: [],
    );
  }

  /// `Fetch stats.php on demand (subject to account access)`
  String get gallery_stats_expand_hint {
    return Intl.message(
      'Fetch stats.php on demand (subject to account access)',
      name: 'gallery_stats_expand_hint',
      desc: '',
      args: [],
    );
  }

  /// `Hide`
  String get gallery_stats_collapse {
    return Intl.message(
      'Hide',
      name: 'gallery_stats_collapse',
      desc: '',
      args: [],
    );
  }

  /// `Select`
  String get fav_select {
    return Intl.message('Select', name: 'fav_select', desc: '', args: []);
  }

  /// `{count} selected`
  String fav_selected_count(Object count) {
    return Intl.message(
      '$count selected',
      name: 'fav_selected_count',
      desc: '',
      args: [count],
    );
  }

  /// `{favcat} · {total} items`
  String fav_selected_scope(Object favcat, Object total) {
    return Intl.message(
      '$favcat · $total items',
      name: 'fav_selected_scope',
      desc: '',
      args: [favcat, total],
    );
  }

  /// `Deselect all`
  String get fav_deselect_all {
    return Intl.message(
      'Deselect all',
      name: 'fav_deselect_all',
      desc: '',
      args: [],
    );
  }

  /// `Move to…`
  String get fav_move_to {
    return Intl.message('Move to…', name: 'fav_move_to', desc: '', args: []);
  }

  /// `Current`
  String get fav_current {
    return Intl.message('Current', name: 'fav_current', desc: '', args: []);
  }

  /// `Moved to "{favcat}"`
  String fav_moved_to(Object favcat) {
    return Intl.message(
      'Moved to "$favcat"',
      name: 'fav_moved_to',
      desc: '',
      args: [favcat],
    );
  }

  /// `Removed {count} favorites`
  String fav_removed_count(Object count) {
    return Intl.message(
      'Removed $count favorites',
      name: 'fav_removed_count',
      desc: '',
      args: [count],
    );
  }

  /// `Remove {count} favorites?`
  String fav_remove_title(Object count) {
    return Intl.message(
      'Remove $count favorites?',
      name: 'fav_remove_title',
      desc: '',
      args: [count],
    );
  }

  /// `{notes} notes will also be deleted. This cannot be undone.`
  String fav_remove_note_warn(Object notes) {
    return Intl.message(
      '$notes notes will also be deleted. This cannot be undone.',
      name: 'fav_remove_note_warn',
      desc: '',
      args: [notes],
    );
  }

  /// `This cannot be undone.`
  String get fav_remove_irreversible {
    return Intl.message(
      'This cannot be undone.',
      name: 'fav_remove_irreversible',
      desc: '',
      args: [],
    );
  }

  /// `{ok} moved, {fail} failed`
  String fav_partial_failed(Object ok, Object fail) {
    return Intl.message(
      '$ok moved, $fail failed',
      name: 'fav_partial_failed',
      desc: '',
      args: [ok, fail],
    );
  }

  /// `{ok} removed, {fail} failed`
  String fav_partial_remove_failed(Object ok, Object fail) {
    return Intl.message(
      '$ok removed, $fail failed',
      name: 'fav_partial_remove_failed',
      desc: '',
      args: [ok, fail],
    );
  }

  /// `Working…`
  String get fav_batch_working {
    return Intl.message(
      'Working…',
      name: 'fav_batch_working',
      desc: '',
      args: [],
    );
  }

  /// `Undo`
  String get undo {
    return Intl.message('Undo', name: 'undo', desc: '', args: []);
  }

  /// `Retry`
  String get retry {
    return Intl.message('Retry', name: 'retry', desc: '', args: []);
  }

  /// `Add note`
  String get fav_note_add {
    return Intl.message('Add note', name: 'fav_note_add', desc: '', args: []);
  }

  /// `Edit note`
  String get fav_note_edit {
    return Intl.message('Edit note', name: 'fav_note_edit', desc: '', args: []);
  }

  /// `Saved in {favcat}`
  String fav_saved_in(Object favcat) {
    return Intl.message(
      'Saved in $favcat',
      name: 'fav_saved_in',
      desc: '',
      args: [favcat],
    );
  }

  /// `All`
  String get fav_scope_all {
    return Intl.message('All', name: 'fav_scope_all', desc: '', args: []);
  }

  /// `Title`
  String get fav_scope_title {
    return Intl.message('Title', name: 'fav_scope_title', desc: '', args: []);
  }

  /// `Tag`
  String get fav_scope_tag {
    return Intl.message('Tag', name: 'fav_scope_tag', desc: '', args: []);
  }

  /// `Note`
  String get fav_scope_note {
    return Intl.message('Note', name: 'fav_scope_note', desc: '', args: []);
  }

  /// `Search in {favcat}`
  String fav_search_in(Object favcat) {
    return Intl.message(
      'Search in $favcat',
      name: 'fav_search_in',
      desc: '',
      args: [favcat],
    );
  }

  /// `{count} results in {scope}`
  String fav_search_count(Object count, Object scope) {
    return Intl.message(
      '$count results in $scope',
      name: 'fav_search_count',
      desc: '',
      args: [count, scope],
    );
  }

  /// `No "{query}" in {scope}`
  String fav_search_empty(Object query, Object scope) {
    return Intl.message(
      'No "$query" in $scope',
      name: 'fav_search_empty',
      desc: '',
      args: [query, scope],
    );
  }

  /// `Search all fields`
  String get fav_search_all_fields {
    return Intl.message(
      'Search all fields',
      name: 'fav_search_all_fields',
      desc: '',
      args: [],
    );
  }

  /// `Search all folders`
  String get fav_search_all_folders {
    return Intl.message(
      'Search all folders',
      name: 'fav_search_all_folders',
      desc: '',
      args: [],
    );
  }

  /// `Rule Favorites`
  String get fav_rule_title {
    return Intl.message(
      'Rule Favorites',
      name: 'fav_rule_title',
      desc: '',
      args: [],
    );
  }

  /// `Sort into folders by tag or category when favoriting`
  String get fav_rule_entry_desc {
    return Intl.message(
      'Sort into folders by tag or category when favoriting',
      name: 'fav_rule_entry_desc',
      desc: '',
      args: [],
    );
  }

  /// `On`
  String get fav_rule_status_enabled {
    return Intl.message(
      'On',
      name: 'fav_rule_status_enabled',
      desc: '',
      args: [],
    );
  }

  /// `On · {count}`
  String fav_rule_status_enabled_count(Object count) {
    return Intl.message(
      'On · $count',
      name: 'fav_rule_status_enabled_count',
      desc: '',
      args: [count],
    );
  }

  /// `Off`
  String get fav_rule_status_disabled {
    return Intl.message(
      'Off',
      name: 'fav_rule_status_disabled',
      desc: '',
      args: [],
    );
  }

  /// `Enable Rule Favorites`
  String get fav_rule_enable {
    return Intl.message(
      'Enable Rule Favorites',
      name: 'fav_rule_enable',
      desc: '',
      args: [],
    );
  }

  /// `Save directly to the matching folder when a rule hits`
  String get fav_rule_enable_desc {
    return Intl.message(
      'Save directly to the matching folder when a rule hits',
      name: 'fav_rule_enable_desc',
      desc: '',
      args: [],
    );
  }

  /// `When One-Step Favorite is also on, tapping checks enabled rules first; with no enabled rules, it uses One-Step Favorite unless Fixed Folder fallback is set.`
  String get fav_rule_coexist_tap_hint {
    return Intl.message(
      'When One-Step Favorite is also on, tapping checks enabled rules first; with no enabled rules, it uses One-Step Favorite unless Fixed Folder fallback is set.',
      name: 'fav_rule_coexist_tap_hint',
      desc: '',
      args: [],
    );
  }

  /// `When One-Step Favorite is also on, tapping uses One-Step Favorite and long-pressing triggers Rule Favorites.`
  String get fav_rule_coexist_long_press_hint {
    return Intl.message(
      'When One-Step Favorite is also on, tapping uses One-Step Favorite and long-pressing triggers Rule Favorites.',
      name: 'fav_rule_coexist_long_press_hint',
      desc: '',
      args: [],
    );
  }

  /// `Trigger & Fallback`
  String get fav_rule_section_trigger {
    return Intl.message(
      'Trigger & Fallback',
      name: 'fav_rule_section_trigger',
      desc: '',
      args: [],
    );
  }

  /// `Trigger Gesture`
  String get fav_rule_trigger {
    return Intl.message(
      'Trigger Gesture',
      name: 'fav_rule_trigger',
      desc: '',
      args: [],
    );
  }

  /// `Long-press Favorite`
  String get fav_rule_trigger_long_press {
    return Intl.message(
      'Long-press Favorite',
      name: 'fav_rule_trigger_long_press',
      desc: '',
      args: [],
    );
  }

  /// `Tap Favorite`
  String get fav_rule_trigger_tap {
    return Intl.message(
      'Tap Favorite',
      name: 'fav_rule_trigger_tap',
      desc: '',
      args: [],
    );
  }

  /// `When No Rule Matches`
  String get fav_rule_fallback {
    return Intl.message(
      'When No Rule Matches',
      name: 'fav_rule_fallback',
      desc: '',
      args: [],
    );
  }

  /// `Open Folder Picker`
  String get fav_rule_fallback_picker {
    return Intl.message(
      'Open Folder Picker',
      name: 'fav_rule_fallback_picker',
      desc: '',
      args: [],
    );
  }

  /// `Save to Last Used Folder`
  String get fav_rule_fallback_last {
    return Intl.message(
      'Save to Last Used Folder',
      name: 'fav_rule_fallback_last',
      desc: '',
      args: [],
    );
  }

  /// `Save to Fixed Folder`
  String get fav_rule_fallback_fixed {
    return Intl.message(
      'Save to Fixed Folder',
      name: 'fav_rule_fallback_fixed',
      desc: '',
      args: [],
    );
  }

  /// `Fixed Folder`
  String get fav_rule_fallback_folder {
    return Intl.message(
      'Fixed Folder',
      name: 'fav_rule_fallback_folder',
      desc: '',
      args: [],
    );
  }

  /// `If Already Favorited`
  String get fav_rule_existing {
    return Intl.message(
      'If Already Favorited',
      name: 'fav_rule_existing',
      desc: '',
      args: [],
    );
  }

  /// `Move to Target Folder`
  String get fav_rule_existing_move {
    return Intl.message(
      'Move to Target Folder',
      name: 'fav_rule_existing_move',
      desc: '',
      args: [],
    );
  }

  /// `Keep Current Folder`
  String get fav_rule_existing_keep {
    return Intl.message(
      'Keep Current Folder',
      name: 'fav_rule_existing_keep',
      desc: '',
      args: [],
    );
  }

  /// `Panel Styles`
  String get fav_rule_section_ui_style {
    return Intl.message(
      'Panel Styles',
      name: 'fav_rule_section_ui_style',
      desc: '',
      args: [],
    );
  }

  /// `List Long-Press Menu`
  String get fav_rule_list_menu_style {
    return Intl.message(
      'List Long-Press Menu',
      name: 'fav_rule_list_menu_style',
      desc: '',
      args: [],
    );
  }

  /// `Floating Card Menu`
  String get fav_rule_list_menu_context {
    return Intl.message(
      'Floating Card Menu',
      name: 'fav_rule_list_menu_context',
      desc: '',
      args: [],
    );
  }

  /// `Bottom Action Sheet`
  String get fav_rule_list_menu_sheet {
    return Intl.message(
      'Bottom Action Sheet',
      name: 'fav_rule_list_menu_sheet',
      desc: '',
      args: [],
    );
  }

  /// `Folder Picker Style`
  String get fav_rule_picker_style {
    return Intl.message(
      'Folder Picker Style',
      name: 'fav_rule_picker_style',
      desc: '',
      args: [],
    );
  }

  /// `Color Grid`
  String get fav_rule_picker_grid {
    return Intl.message(
      'Color Grid',
      name: 'fav_rule_picker_grid',
      desc: '',
      args: [],
    );
  }

  /// `Classic List`
  String get fav_rule_picker_list {
    return Intl.message(
      'Classic List',
      name: 'fav_rule_picker_list',
      desc: '',
      args: [],
    );
  }

  /// `Wheel Picker`
  String get fav_rule_picker_wheel {
    return Intl.message(
      'Wheel Picker',
      name: 'fav_rule_picker_wheel',
      desc: '',
      args: [],
    );
  }

  /// `Picker style switched`
  String get fav_rule_picker_switched {
    return Intl.message(
      'Picker style switched',
      name: 'fav_rule_picker_switched',
      desc: '',
      args: [],
    );
  }

  /// `Rules`
  String get fav_rule_section_rules {
    return Intl.message(
      'Rules',
      name: 'fav_rule_section_rules',
      desc: '',
      args: [],
    );
  }

  /// `Top to bottom, first match wins`
  String get fav_rule_order_hint {
    return Intl.message(
      'Top to bottom, first match wins',
      name: 'fav_rule_order_hint',
      desc: '',
      args: [],
    );
  }

  /// `Long-press to reorder, swipe left to delete.`
  String get fav_rule_list_footer {
    return Intl.message(
      'Long-press to reorder, swipe left to delete.',
      name: 'fav_rule_list_footer',
      desc: '',
      args: [],
    );
  }

  /// `New Rule`
  String get fav_rule_new_title {
    return Intl.message(
      'New Rule',
      name: 'fav_rule_new_title',
      desc: '',
      args: [],
    );
  }

  /// `Edit Rule`
  String get fav_rule_edit_title {
    return Intl.message(
      'Edit Rule',
      name: 'fav_rule_edit_title',
      desc: '',
      args: [],
    );
  }

  /// `Test Rules`
  String get fav_rule_test_title {
    return Intl.message(
      'Test Rules',
      name: 'fav_rule_test_title',
      desc: '',
      args: [],
    );
  }

  /// `One-Step Favorite upgraded to Rule Favorites`
  String get fav_rule_migrated_title {
    return Intl.message(
      'One-Step Favorite upgraded to Rule Favorites',
      name: 'fav_rule_migrated_title',
      desc: '',
      args: [],
    );
  }

  /// `Your previous tap-to-last-folder behavior has been preserved. Add tag or category rules anytime to choose folders when favoriting.`
  String get fav_rule_migrated_desc {
    return Intl.message(
      'Your previous tap-to-last-folder behavior has been preserved. Add tag or category rules anytime to choose folders when favoriting.',
      name: 'fav_rule_migrated_desc',
      desc: '',
      args: [],
    );
  }

  /// `Rule name (generated from condition if empty)`
  String get fav_rule_name_placeholder {
    return Intl.message(
      'Rule name (generated from condition if empty)',
      name: 'fav_rule_name_placeholder',
      desc: '',
      args: [],
    );
  }

  /// `Matched {count} times`
  String fav_rule_hit_stats(Object count) {
    return Intl.message(
      'Matched $count times',
      name: 'fav_rule_hit_stats',
      desc: '',
      args: [count],
    );
  }

  /// `Matched {count} times · Last {time}`
  String fav_rule_hit_stats_with_time(Object count, Object time) {
    return Intl.message(
      'Matched $count times · Last $time',
      name: 'fav_rule_hit_stats_with_time',
      desc: '',
      args: [count, time],
    );
  }

  /// `Conditions`
  String get fav_rule_conditions {
    return Intl.message(
      'Conditions',
      name: 'fav_rule_conditions',
      desc: '',
      args: [],
    );
  }

  /// `Match Any`
  String get fav_rule_match_any {
    return Intl.message(
      'Match Any',
      name: 'fav_rule_match_any',
      desc: '',
      args: [],
    );
  }

  /// `Match All`
  String get fav_rule_match_all {
    return Intl.message(
      'Match All',
      name: 'fav_rule_match_all',
      desc: '',
      args: [],
    );
  }

  /// `Add Condition`
  String get fav_rule_add_condition {
    return Intl.message(
      'Add Condition',
      name: 'fav_rule_add_condition',
      desc: '',
      args: [],
    );
  }

  /// `Edit Condition`
  String get fav_rule_edit_condition {
    return Intl.message(
      'Edit Condition',
      name: 'fav_rule_edit_condition',
      desc: '',
      args: [],
    );
  }

  /// `Save To`
  String get fav_rule_target_folder {
    return Intl.message(
      'Save To',
      name: 'fav_rule_target_folder',
      desc: '',
      args: [],
    );
  }

  /// `{count} galleries`
  String fav_rule_gallery_count(Object count) {
    return Intl.message(
      '$count galleries',
      name: 'fav_rule_gallery_count',
      desc: '',
      args: [count],
    );
  }

  /// `{count}`
  String fav_rule_count_items(Object count) {
    return Intl.message(
      '$count',
      name: 'fav_rule_count_items',
      desc: '',
      args: [count],
    );
  }

  /// `Preview`
  String get fav_rule_preview {
    return Intl.message(
      'Preview',
      name: 'fav_rule_preview',
      desc: '',
      args: [],
    );
  }

  /// `{count} galleries matched in history`
  String fav_rule_history_hits_count(Object count) {
    return Intl.message(
      '$count galleries matched in history',
      name: 'fav_rule_history_hits_count',
      desc: '',
      args: [count],
    );
  }

  /// `No galleries in your history match this rule yet.`
  String get fav_rule_history_hits_empty {
    return Intl.message(
      'No galleries in your history match this rule yet.',
      name: 'fav_rule_history_hits_empty',
      desc: '',
      args: [],
    );
  }

  /// `Add at least one condition`
  String get fav_rule_need_condition {
    return Intl.message(
      'Add at least one condition',
      name: 'fav_rule_need_condition',
      desc: '',
      args: [],
    );
  }

  /// `Invalid condition or regular expression`
  String get fav_rule_invalid_condition {
    return Intl.message(
      'Invalid condition or regular expression',
      name: 'fav_rule_invalid_condition',
      desc: '',
      args: [],
    );
  }

  /// `Delete Rule`
  String get fav_rule_delete_title {
    return Intl.message(
      'Delete Rule',
      name: 'fav_rule_delete_title',
      desc: '',
      args: [],
    );
  }

  /// `Delete this favorite rule?`
  String get fav_rule_delete_confirm {
    return Intl.message(
      'Delete this favorite rule?',
      name: 'fav_rule_delete_confirm',
      desc: '',
      args: [],
    );
  }

  /// `{count} tags`
  String fav_rule_hit_tag_count(Object count) {
    return Intl.message(
      '$count tags',
      name: 'fav_rule_hit_tag_count',
      desc: '',
      args: [count],
    );
  }

  /// `Also match translated tag names`
  String get fav_rule_match_translation_hint {
    return Intl.message(
      'Also match translated tag names',
      name: 'fav_rule_match_translation_hint',
      desc: '',
      args: [],
    );
  }

  /// `Namespace`
  String get fav_rule_tag_namespace {
    return Intl.message(
      'Namespace',
      name: 'fav_rule_tag_namespace',
      desc: '',
      args: [],
    );
  }

  /// `Any`
  String get fav_rule_namespace_any {
    return Intl.message(
      'Any',
      name: 'fav_rule_namespace_any',
      desc: '',
      args: [],
    );
  }

  /// `More`
  String get fav_rule_namespace_more {
    return Intl.message(
      'More',
      name: 'fav_rule_namespace_more',
      desc: '',
      args: [],
    );
  }

  /// `Match Mode`
  String get fav_rule_match_op {
    return Intl.message(
      'Match Mode',
      name: 'fav_rule_match_op',
      desc: '',
      args: [],
    );
  }

  /// `Exact`
  String get fav_rule_op_equals {
    return Intl.message(
      'Exact',
      name: 'fav_rule_op_equals',
      desc: '',
      args: [],
    );
  }

  /// `Contains`
  String get fav_rule_op_contains {
    return Intl.message(
      'Contains',
      name: 'fav_rule_op_contains',
      desc: '',
      args: [],
    );
  }

  /// `Regex`
  String get fav_rule_op_regex {
    return Intl.message('Regex', name: 'fav_rule_op_regex', desc: '', args: []);
  }

  /// `Enter tag or keyword`
  String get fav_rule_value_placeholder {
    return Intl.message(
      'Enter tag or keyword',
      name: 'fav_rule_value_placeholder',
      desc: '',
      args: [],
    );
  }

  /// `Regular expression, e.g. ^foot.*`
  String get fav_rule_regex_placeholder {
    return Intl.message(
      'Regular expression, e.g. ^foot.*',
      name: 'fav_rule_regex_placeholder',
      desc: '',
      args: [],
    );
  }

  /// `Invalid regular expression`
  String get fav_rule_invalid_regex {
    return Intl.message(
      'Invalid regular expression',
      name: 'fav_rule_invalid_regex',
      desc: '',
      args: [],
    );
  }

  /// `Matching Known Tags`
  String get fav_rule_matched_known_tags {
    return Intl.message(
      'Matching Known Tags',
      name: 'fav_rule_matched_known_tags',
      desc: '',
      args: [],
    );
  }

  /// `{count} total`
  String fav_rule_total_count(Object count) {
    return Intl.message(
      '$count total',
      name: 'fav_rule_total_count',
      desc: '',
      args: [count],
    );
  }

  /// `Tag translation database is not downloaded yet; live preview is unavailable (rules still match normally).`
  String get fav_rule_no_tag_db_hint {
    return Intl.message(
      'Tag translation database is not downloaded yet; live preview is unavailable (rules still match normally).',
      name: 'fav_rule_no_tag_db_hint',
      desc: '',
      args: [],
    );
  }

  /// `Type a keyword to preview matching known tags.`
  String get fav_rule_type_to_preview_tags {
    return Intl.message(
      'Type a keyword to preview matching known tags.',
      name: 'fav_rule_type_to_preview_tags',
      desc: '',
      args: [],
    );
  }

  /// `No known tags matched in the local database; you can still save this condition.`
  String get fav_rule_no_known_tag_matches {
    return Intl.message(
      'No known tags matched in the local database; you can still save this condition.',
      name: 'fav_rule_no_known_tag_matches',
      desc: '',
      args: [],
    );
  }

  /// `Matching favorite rules…`
  String get fav_rule_matching_tags {
    return Intl.message(
      'Matching favorite rules…',
      name: 'fav_rule_matching_tags',
      desc: '',
      args: [],
    );
  }

  /// `Could not fetch full tags`
  String get fav_rule_fetch_tags_failed {
    return Intl.message(
      'Could not fetch full tags',
      name: 'fav_rule_fetch_tags_failed',
      desc: '',
      args: [],
    );
  }

  /// `Save to "{folder}"`
  String fav_rule_save_to_folder(Object folder) {
    return Intl.message(
      'Save to "$folder"',
      name: 'fav_rule_save_to_folder',
      desc: '',
      args: [folder],
    );
  }

  /// `Saved to "{folder}"`
  String fav_rule_saved_to_folder(Object folder) {
    return Intl.message(
      'Saved to "$folder"',
      name: 'fav_rule_saved_to_folder',
      desc: '',
      args: [folder],
    );
  }

  /// `Move to "{folder}"`
  String fav_rule_move_to_folder(Object folder) {
    return Intl.message(
      'Move to "$folder"',
      name: 'fav_rule_move_to_folder',
      desc: '',
      args: [folder],
    );
  }

  /// `Moved from "{from}" to "{to}"`
  String fav_rule_moved_folder(Object from, Object to) {
    return Intl.message(
      'Moved from "$from" to "$to"',
      name: 'fav_rule_moved_folder',
      desc: '',
      args: [from, to],
    );
  }

  /// `Already in "{folder}"`
  String fav_rule_already_in_folder(Object folder) {
    return Intl.message(
      'Already in "$folder"',
      name: 'fav_rule_already_in_folder',
      desc: '',
      args: [folder],
    );
  }

  /// `Kept in "{folder}"`
  String fav_rule_kept_in_folder(Object folder) {
    return Intl.message(
      'Kept in "$folder"',
      name: 'fav_rule_kept_in_folder',
      desc: '',
      args: [folder],
    );
  }

  /// `Rule "{rule}"`
  String fav_rule_reason_only(Object rule) {
    return Intl.message(
      'Rule "$rule"',
      name: 'fav_rule_reason_only',
      desc: '',
      args: [rule],
    );
  }

  /// `Rule "{rule}" · {tag}`
  String fav_rule_reason_with_tag(Object rule, Object tag) {
    return Intl.message(
      'Rule "$rule" · $tag',
      name: 'fav_rule_reason_with_tag',
      desc: '',
      args: [rule, tag],
    );
  }

  /// `Also matched "{rules}" (lower priority)`
  String fav_rule_other_hits_note(Object rules) {
    return Intl.message(
      'Also matched "$rules" (lower priority)',
      name: 'fav_rule_other_hits_note',
      desc: '',
      args: [rules],
    );
  }

  /// `Undo`
  String get fav_rule_undo {
    return Intl.message('Undo', name: 'fav_rule_undo', desc: '', args: []);
  }

  /// `Change`
  String get fav_rule_change_folder {
    return Intl.message(
      'Change',
      name: 'fav_rule_change_folder',
      desc: '',
      args: [],
    );
  }

  /// `No rule matched`
  String get fav_rule_miss_title {
    return Intl.message(
      'No rule matched',
      name: 'fav_rule_miss_title',
      desc: '',
      args: [],
    );
  }

  /// `No rule matched · Saved to last folder`
  String get fav_rule_miss_saved_last {
    return Intl.message(
      'No rule matched · Saved to last folder',
      name: 'fav_rule_miss_saved_last',
      desc: '',
      args: [],
    );
  }

  /// `No rule matched · Saved to fixed folder`
  String get fav_rule_miss_saved_fixed {
    return Intl.message(
      'No rule matched · Saved to fixed folder',
      name: 'fav_rule_miss_saved_fixed',
      desc: '',
      args: [],
    );
  }

  /// `Last`
  String get fav_rule_last_used_badge {
    return Intl.message(
      'Last',
      name: 'fav_rule_last_used_badge',
      desc: '',
      args: [],
    );
  }

  /// `My Tags`
  String get fav_rule_my_tags_short {
    return Intl.message(
      'My Tags',
      name: 'fav_rule_my_tags_short',
      desc: '',
      args: [],
    );
  }

  /// `New Rule`
  String get fav_rule_create_from_tag_short {
    return Intl.message(
      'New Rule',
      name: 'fav_rule_create_from_tag_short',
      desc: '',
      args: [],
    );
  }

  /// `New rule for "{category}"`
  String fav_rule_create_by_category(Object category) {
    return Intl.message(
      'New rule for "$category"',
      name: 'fav_rule_create_by_category',
      desc: '',
      args: [category],
    );
  }

  /// `New rule from this gallery`
  String get fav_rule_create_from_gallery {
    return Intl.message(
      'New rule from this gallery',
      name: 'fav_rule_create_from_gallery',
      desc: '',
      args: [],
    );
  }

  /// `Remember`
  String get fav_rule_remember_action {
    return Intl.message(
      'Remember',
      name: 'fav_rule_remember_action',
      desc: '',
      args: [],
    );
  }

  /// `Rule created`
  String get fav_rule_remember_created_title {
    return Intl.message(
      'Rule created',
      name: 'fav_rule_remember_created_title',
      desc: '',
      args: [],
    );
  }

  /// `Category`
  String get fav_rule_category_badge {
    return Intl.message(
      'Category',
      name: 'fav_rule_category_badge',
      desc: '',
      args: [],
    );
  }

  /// `Search Category`
  String get fav_rule_search_this_category {
    return Intl.message(
      'Search Category',
      name: 'fav_rule_search_this_category',
      desc: '',
      args: [],
    );
  }

  /// `Used in {count} rules`
  String fav_rule_category_used_count(Object count) {
    return Intl.message(
      'Used in $count rules',
      name: 'fav_rule_category_used_count',
      desc: '',
      args: [count],
    );
  }

  /// `Tag`
  String get fav_rule_mode_tag {
    return Intl.message('Tag', name: 'fav_rule_mode_tag', desc: '', args: []);
  }

  /// `Category`
  String get fav_rule_mode_category {
    return Intl.message(
      'Category',
      name: 'fav_rule_mode_category',
      desc: '',
      args: [],
    );
  }

  /// `Select Categories`
  String get fav_rule_select_category {
    return Intl.message(
      'Select Categories',
      name: 'fav_rule_select_category',
      desc: '',
      args: [],
    );
  }

  /// `Clear`
  String get fav_rule_clear_selection {
    return Intl.message(
      'Clear',
      name: 'fav_rule_clear_selection',
      desc: '',
      args: [],
    );
  }

  /// `Delete Condition`
  String get fav_rule_delete_condition {
    return Intl.message(
      'Delete Condition',
      name: 'fav_rule_delete_condition',
      desc: '',
      args: [],
    );
  }

  /// `No galleries matched yet`
  String get fav_rule_no_hits_yet {
    return Intl.message(
      'No galleries matched yet',
      name: 'fav_rule_no_hits_yet',
      desc: '',
      args: [],
    );
  }

  /// `New rule · Name optional`
  String get fav_rule_new_subtitle {
    return Intl.message(
      'New rule · Name optional',
      name: 'fav_rule_new_subtitle',
      desc: '',
      args: [],
    );
  }

  /// `Select a folder`
  String get fav_rule_pick_one_folder_hint {
    return Intl.message(
      'Select a folder',
      name: 'fav_rule_pick_one_folder_hint',
      desc: '',
      args: [],
    );
  }

  /// `Save to`
  String get fav_rule_save_into_lead {
    return Intl.message(
      'Save to',
      name: 'fav_rule_save_into_lead',
      desc: '',
      args: [],
    );
  }

  /// `{count} galleries match in history`
  String fav_rule_history_hits_matched(Object count) {
    return Intl.message(
      '$count galleries match in history',
      name: 'fav_rule_history_hits_matched',
      desc: '',
      args: [count],
    );
  }

  /// `No galleries in your history match yet; the rule will still take effect once saved.`
  String get fav_rule_history_empty_save_ok {
    return Intl.message(
      'No galleries in your history match yet; the rule will still take effect once saved.',
      name: 'fav_rule_history_empty_save_ok',
      desc: '',
      args: [],
    );
  }

  /// `From History`
  String get fav_rule_test_from_history {
    return Intl.message(
      'From History',
      name: 'fav_rule_test_from_history',
      desc: '',
      args: [],
    );
  }

  /// `Custom Tags`
  String get fav_rule_test_custom_tags {
    return Intl.message(
      'Custom Tags',
      name: 'fav_rule_test_custom_tags',
      desc: '',
      args: [],
    );
  }

  /// `Enter tags (comma or newline separated)`
  String get fav_rule_test_input_label {
    return Intl.message(
      'Enter tags (comma or newline separated)',
      name: 'fav_rule_test_input_label',
      desc: '',
      args: [],
    );
  }

  /// `e.g. artist:mitsuki, female:foot focus`
  String get fav_rule_test_input_placeholder {
    return Intl.message(
      'e.g. artist:mitsuki, female:foot focus',
      name: 'fav_rule_test_input_placeholder',
      desc: '',
      args: [],
    );
  }

  /// `Pick a gallery to test rule order`
  String get fav_rule_test_pick_gallery {
    return Intl.message(
      'Pick a gallery to test rule order',
      name: 'fav_rule_test_pick_gallery',
      desc: '',
      args: [],
    );
  }

  /// `No browsing history yet. Switch to Custom Tags to test.`
  String get fav_rule_test_no_history {
    return Intl.message(
      'No browsing history yet. Switch to Custom Tags to test.',
      name: 'fav_rule_test_no_history',
      desc: '',
      args: [],
    );
  }

  /// `Fallback action: {fallback}`
  String fav_rule_test_fallback_desc(Object fallback) {
    return Intl.message(
      'Fallback action: $fallback',
      name: 'fav_rule_test_fallback_desc',
      desc: '',
      args: [fallback],
    );
  }

  /// `Used {used} / {total}`
  String image_limits_used(Object used, Object total) {
    return Intl.message(
      'Used $used / $total',
      name: 'image_limits_used',
      desc: '',
      args: [used, total],
    );
  }

  /// `Near limit`
  String get image_limits_near {
    return Intl.message(
      'Near limit',
      name: 'image_limits_near',
      desc: '',
      args: [],
    );
  }

  /// `Exhausted`
  String get image_limits_exhausted {
    return Intl.message(
      'Exhausted',
      name: 'image_limits_exhausted',
      desc: '',
      args: [],
    );
  }

  /// `Standard resolution only for now`
  String get image_limits_exhausted_desc {
    return Intl.message(
      'Standard resolution only for now',
      name: 'image_limits_exhausted_desc',
      desc: '',
      args: [],
    );
  }

  /// `HD limited · {cost} GP to unlock`
  String image_limits_unlock_cost(Object cost) {
    return Intl.message(
      'HD limited · $cost GP to unlock',
      name: 'image_limits_unlock_cost',
      desc: '',
      args: [cost],
    );
  }

  /// `IP-based · Unrestricted`
  String get image_limits_ip_unrestricted {
    return Intl.message(
      'IP-based · Unrestricted',
      name: 'image_limits_ip_unrestricted',
      desc: '',
      args: [],
    );
  }

  /// `Your limits are tracked by IP address and shared with other users on the same IP. No restrictions are currently in effect.`
  String get image_limits_ip_unrestricted_desc {
    return Intl.message(
      'Your limits are tracked by IP address and shared with other users on the same IP. No restrictions are currently in effect.',
      name: 'image_limits_ip_unrestricted_desc',
      desc: '',
      args: [],
    );
  }

  /// `Optionally spend {cost} GP to unlock a 24-hour account quota (reverts if cookies are cleared).`
  String image_limits_ip_unlock_optional(Object cost) {
    return Intl.message(
      'Optionally spend $cost GP to unlock a 24-hour account quota (reverts if cookies are cleared).',
      name: 'image_limits_ip_unlock_optional',
      desc: '',
      args: [cost],
    );
  }

  /// `HD images restricted`
  String get image_limits_hd_restricted_title {
    return Intl.message(
      'HD images restricted',
      name: 'image_limits_hd_restricted_title',
      desc: '',
      args: [],
    );
  }

  /// `Your current IP is limited to standard resolution (1280x) and recovers over time. You can also spend {cost} GP to unlock a 24-hour account quota.`
  String image_limits_hd_restricted_desc(Object cost) {
    return Intl.message(
      'Your current IP is limited to standard resolution (1280x) and recovers over time. You can also spend $cost GP to unlock a 24-hour account quota.',
      name: 'image_limits_hd_restricted_desc',
      desc: '',
      args: [cost],
    );
  }

  /// `Your current IP is limited to standard resolution (1280x) and recovers over time.`
  String get image_limits_hd_restricted_desc_no_cost {
    return Intl.message(
      'Your current IP is limited to standard resolution (1280x) and recovers over time.',
      name: 'image_limits_hd_restricted_desc_no_cost',
      desc: '',
      args: [],
    );
  }

  /// `View in Browser`
  String get view_in_browser {
    return Intl.message(
      'View in Browser',
      name: 'view_in_browser',
      desc: '',
      args: [],
    );
  }

  /// `Unlock in Browser`
  String get unlock_in_browser {
    return Intl.message(
      'Unlock in Browser',
      name: 'unlock_in_browser',
      desc: '',
      args: [],
    );
  }

  /// `Opens E-Hentai Home in your browser and refreshes automatically when you return.`
  String get image_limits_browser_view_hint {
    return Intl.message(
      'Opens E-Hentai Home in your browser and refreshes automatically when you return.',
      name: 'image_limits_browser_view_hint',
      desc: '',
      args: [],
    );
  }

  /// `Syncing…`
  String get image_limits_syncing {
    return Intl.message(
      'Syncing…',
      name: 'image_limits_syncing',
      desc: '',
      args: [],
    );
  }

  /// `Sync failed · Tap to retry`
  String get image_limits_sync_failed {
    return Intl.message(
      'Sync failed · Tap to retry',
      name: 'image_limits_sync_failed',
      desc: '',
      args: [],
    );
  }

  /// `{remaining} left`
  String image_limits_remaining(Object remaining) {
    return Intl.message(
      '$remaining left',
      name: 'image_limits_remaining',
      desc: '',
      args: [remaining],
    );
  }

  /// `Reset for {cost} GP`
  String reset_image_limits_for(Object cost) {
    return Intl.message(
      'Reset for $cost GP',
      name: 'reset_image_limits_for',
      desc: '',
      args: [cost],
    );
  }

  /// `Reset in Browser`
  String get reset_in_browser {
    return Intl.message(
      'Reset in Browser',
      name: 'reset_in_browser',
      desc: '',
      args: [],
    );
  }

  /// `GP Balance`
  String get gp_balance {
    return Intl.message('GP Balance', name: 'gp_balance', desc: '', args: []);
  }

  /// `Credits Balance`
  String get credits_balance {
    return Intl.message(
      'Credits Balance',
      name: 'credits_balance',
      desc: '',
      args: [],
    );
  }

  /// `This action cannot be undone. The current page will reload immediately.`
  String get reset_irreversible {
    return Intl.message(
      'This action cannot be undone. The current page will reload immediately.',
      name: 'reset_irreversible',
      desc: '',
      args: [],
    );
  }

  /// `Opens E-Hentai Home in your browser. Return here to refresh after resetting.`
  String get image_limits_browser_hint {
    return Intl.message(
      'Opens E-Hentai Home in your browser. Return here to refresh after resetting.',
      name: 'image_limits_browser_hint',
      desc: '',
      args: [],
    );
  }

  /// `Not enough GP ({cost} GP required)`
  String gp_insufficient(Object cost) {
    return Intl.message(
      'Not enough GP ($cost GP required)',
      name: 'gp_insufficient',
      desc: '',
      args: [cost],
    );
  }

  /// `Image limits reset`
  String get image_limits_reset_done {
    return Intl.message(
      'Image limits reset',
      name: 'image_limits_reset_done',
      desc: '',
      args: [],
    );
  }

  /// `Limits reset, reloading this page`
  String get image_limits_reset_done_reloading {
    return Intl.message(
      'Limits reset, reloading this page',
      name: 'image_limits_reset_done_reloading',
      desc: '',
      args: [],
    );
  }

  /// `Back to Reading`
  String get image_limits_return_reading {
    return Intl.message(
      'Back to Reading',
      name: 'image_limits_return_reading',
      desc: '',
      args: [],
    );
  }

  /// `Reset failed, please try again later`
  String get image_limits_reset_failed {
    return Intl.message(
      'Reset failed, please try again later',
      name: 'image_limits_reset_failed',
      desc: '',
      args: [],
    );
  }

  /// `Quota is still sufficient, no reset needed`
  String get image_limits_nothing_to_reset {
    return Intl.message(
      'Quota is still sufficient, no reset needed',
      name: 'image_limits_nothing_to_reset',
      desc: '',
      args: [],
    );
  }

  /// `Only standard resolution images load when exhausted. Limits recover over time.`
  String get image_limits_sheet_caption {
    return Intl.message(
      'Only standard resolution images load when exhausted. Limits recover over time.',
      name: 'image_limits_sheet_caption',
      desc: '',
      args: [],
    );
  }

  /// `High-resolution images are restricted. Unlock to restore full quality.`
  String get image_limits_hd_locked_caption {
    return Intl.message(
      'High-resolution images are restricted. Unlock to restore full quality.',
      name: 'image_limits_hd_locked_caption',
      desc: '',
      args: [],
    );
  }

  /// `Resetting…`
  String get image_limits_submitting {
    return Intl.message(
      'Resetting…',
      name: 'image_limits_submitting',
      desc: '',
      args: [],
    );
  }

  /// `Verifying…`
  String get image_limits_verifying {
    return Intl.message(
      'Verifying…',
      name: 'image_limits_verifying',
      desc: '',
      args: [],
    );
  }

  /// `Updated just now`
  String get image_limits_synced_just_now {
    return Intl.message(
      'Updated just now',
      name: 'image_limits_synced_just_now',
      desc: '',
      args: [],
    );
  }

  /// `Updated {minutes}m ago`
  String image_limits_synced_minutes_ago(Object minutes) {
    return Intl.message(
      'Updated ${minutes}m ago',
      name: 'image_limits_synced_minutes_ago',
      desc: '',
      args: [minutes],
    );
  }

  /// `Updated {hours}h ago`
  String image_limits_synced_hours_ago(Object hours) {
    return Intl.message(
      'Updated ${hours}h ago',
      name: 'image_limits_synced_hours_ago',
      desc: '',
      args: [hours],
    );
  }

  /// `Reset Cost`
  String get image_limits_this_cost {
    return Intl.message(
      'Reset Cost',
      name: 'image_limits_this_cost',
      desc: '',
      args: [],
    );
  }

  /// `Unlock Cost`
  String get image_limits_unlock_cost_label {
    return Intl.message(
      'Unlock Cost',
      name: 'image_limits_unlock_cost_label',
      desc: '',
      args: [],
    );
  }

  /// `Image Limit Reached`
  String get image_limit_hit_title {
    return Intl.message(
      'Image Limit Reached',
      name: 'image_limit_hit_title',
      desc: '',
      args: [],
    );
  }

  /// `Recovers over time, or spend GP to reset now`
  String get image_limit_hit_body {
    return Intl.message(
      'Recovers over time, or spend GP to reset now',
      name: 'image_limit_hit_body',
      desc: '',
      args: [],
    );
  }

  /// `Reset Limits…`
  String get reset_image_limits_ellipsis {
    return Intl.message(
      'Reset Limits…',
      name: 'reset_image_limits_ellipsis',
      desc: '',
      args: [],
    );
  }

  /// `Daily Login Reward`
  String get daily_reward {
    return Intl.message(
      'Daily Login Reward',
      name: 'daily_reward',
      desc: '',
      args: [],
    );
  }

  /// `Claimed today at {time}`
  String daily_reward_claimed(Object time) {
    return Intl.message(
      'Claimed today at $time',
      name: 'daily_reward_claimed',
      desc: '',
      args: [time],
    );
  }

  /// `Claimed today at {time}\n{items}`
  String daily_reward_claimed_with_items(Object time, Object items) {
    return Intl.message(
      'Claimed today at $time\n$items',
      name: 'daily_reward_claimed_with_items',
      desc: '',
      args: [time, items],
    );
  }

  /// `Auto-claimed on first open after {time}`
  String daily_reward_pending(Object time) {
    return Intl.message(
      'Auto-claimed on first open after $time',
      name: 'daily_reward_pending',
      desc: '',
      args: [time],
    );
  }

  /// `Checked in today`
  String get daily_reward_elsewhere {
    return Intl.message(
      'Checked in today',
      name: 'daily_reward_elsewhere',
      desc: '',
      args: [],
    );
  }

  /// `Off`
  String get daily_reward_off {
    return Intl.message('Off', name: 'daily_reward_off', desc: '', args: []);
  }

  /// `Daily Login Reward Claimed`
  String get daily_reward_banner_title {
    return Intl.message(
      'Daily Login Reward Claimed',
      name: 'daily_reward_banner_title',
      desc: '',
      args: [],
    );
  }

  /// `Checked in`
  String get daily_reward_badge_claimed {
    return Intl.message(
      'Checked in',
      name: 'daily_reward_badge_claimed',
      desc: '',
      args: [],
    );
  }

  /// `Not checked in`
  String get daily_reward_badge_pending {
    return Intl.message(
      'Not checked in',
      name: 'daily_reward_badge_pending',
      desc: '',
      args: [],
    );
  }

  /// `Checking…`
  String get daily_reward_badge_checking {
    return Intl.message(
      'Checking…',
      name: 'daily_reward_badge_checking',
      desc: '',
      args: [],
    );
  }

  /// `Checking today's check-in…`
  String get daily_reward_checking {
    return Intl.message(
      'Checking today\'s check-in…',
      name: 'daily_reward_checking',
      desc: '',
      args: [],
    );
  }

  /// `Auto-claims after {time} · Tap to check now`
  String daily_reward_pending_tap(Object time) {
    return Intl.message(
      'Auto-claims after $time · Tap to check now',
      name: 'daily_reward_pending_tap',
      desc: '',
      args: [time],
    );
  }

  /// `Account Assets & Status`
  String get account_assets_section {
    return Intl.message(
      'Account Assets & Status',
      name: 'account_assets_section',
      desc: '',
      args: [],
    );
  }

  /// `Moderation Power`
  String get account_moderation_power {
    return Intl.message(
      'Moderation Power',
      name: 'account_moderation_power',
      desc: '',
      args: [],
    );
  }

  /// `Refresh assets & limits`
  String get account_assets_refresh {
    return Intl.message(
      'Refresh assets & limits',
      name: 'account_assets_refresh',
      desc: '',
      args: [],
    );
  }

  /// `Available`
  String get account_assets_available {
    return Intl.message(
      'Available',
      name: 'account_assets_available',
      desc: '',
      args: [],
    );
  }

  /// `Cached`
  String get account_assets_cached {
    return Intl.message(
      'Cached',
      name: 'account_assets_cached',
      desc: '',
      args: [],
    );
  }

  /// `Unavailable`
  String get account_assets_unavailable {
    return Intl.message(
      'Unavailable',
      name: 'account_assets_unavailable',
      desc: '',
      args: [],
    );
  }

  /// `Partially updated`
  String get account_assets_partial_error {
    return Intl.message(
      'Partially updated',
      name: 'account_assets_partial_error',
      desc: '',
      args: [],
    );
  }

  /// `Refresh failed`
  String get account_assets_refresh_failed {
    return Intl.message(
      'Refresh failed',
      name: 'account_assets_refresh_failed',
      desc: '',
      args: [],
    );
  }

  /// `{time} · Refresh failed`
  String account_assets_stale_failed(Object time) {
    return Intl.message(
      '$time · Refresh failed',
      name: 'account_assets_stale_failed',
      desc: '',
      args: [time],
    );
  }

  /// `{amount} kGP`
  String account_assets_kgp_unit(Object amount) {
    return Intl.message(
      '$amount kGP',
      name: 'account_assets_kgp_unit',
      desc: '',
      args: [amount],
    );
  }

  /// `{minutes}m ago`
  String account_assets_minutes_ago(Object minutes) {
    return Intl.message(
      '${minutes}m ago',
      name: 'account_assets_minutes_ago',
      desc: '',
      args: [minutes],
    );
  }

  /// `{hours}h ago`
  String account_assets_hours_ago(Object hours) {
    return Intl.message(
      '${hours}h ago',
      name: 'account_assets_hours_ago',
      desc: '',
      args: [hours],
    );
  }

  /// `{days}d ago`
  String account_assets_days_ago(Object days) {
    return Intl.message(
      '${days}d ago',
      name: 'account_assets_days_ago',
      desc: '',
      args: [days],
    );
  }

  /// `{count} pages missing, node connection failed`
  String download_missing_pages_node_failed(Object count) {
    return Intl.message(
      '$count pages missing, node connection failed',
      name: 'download_missing_pages_node_failed',
      desc: '',
      args: [count],
    );
  }

  /// `Stable`
  String get version_channel_stable {
    return Intl.message(
      'Stable',
      name: 'version_channel_stable',
      desc: '',
      args: [],
    );
  }

  /// `Nightly`
  String get version_channel_nightly {
    return Intl.message(
      'Nightly',
      name: 'version_channel_nightly',
      desc: '',
      args: [],
    );
  }

  /// `Dev`
  String get version_channel_dev {
    return Intl.message('Dev', name: 'version_channel_dev', desc: '', args: []);
  }

  /// `Copy`
  String get copy_version_info {
    return Intl.message('Copy', name: 'copy_version_info', desc: '', args: []);
  }

  /// `Copied`
  String get version_copied_short {
    return Intl.message(
      'Copied',
      name: 'version_copied_short',
      desc: '',
      args: [],
    );
  }

  /// `Version info copied`
  String get version_info_copied {
    return Intl.message(
      'Version info copied',
      name: 'version_info_copied',
      desc: '',
      args: [],
    );
  }

  /// `Software Update`
  String get about_section_update {
    return Intl.message(
      'Software Update',
      name: 'about_section_update',
      desc: '',
      args: [],
    );
  }

  /// `Project & Licenses`
  String get about_section_project {
    return Intl.message(
      'Project & Licenses',
      name: 'about_section_project',
      desc: '',
      args: [],
    );
  }

  /// `GitHub Releases`
  String get about_github_releases {
    return Intl.message(
      'GitHub Releases',
      name: 'about_github_releases',
      desc: '',
      args: [],
    );
  }

  /// `Update`
  String get update_available_badge {
    return Intl.message(
      'Update',
      name: 'update_available_badge',
      desc: '',
      args: [],
    );
  }

  /// `Update available: {version}`
  String update_available_title(Object version) {
    return Intl.message(
      'Update available: $version',
      name: 'update_available_title',
      desc: '',
      args: [version],
    );
  }

  /// `Checking for updates…`
  String get update_checking {
    return Intl.message(
      'Checking for updates…',
      name: 'update_checking',
      desc: '',
      args: [],
    );
  }

  /// `Connecting to GitHub Releases`
  String get update_checking_subtitle {
    return Intl.message(
      'Connecting to GitHub Releases',
      name: 'update_checking_subtitle',
      desc: '',
      args: [],
    );
  }

  /// `Up to date`
  String get update_up_to_date {
    return Intl.message(
      'Up to date',
      name: 'update_up_to_date',
      desc: '',
      args: [],
    );
  }

  /// `Stable releases only · Tap to recheck`
  String get update_up_to_date_stable_subtitle {
    return Intl.message(
      'Stable releases only · Tap to recheck',
      name: 'update_up_to_date_stable_subtitle',
      desc: '',
      args: [],
    );
  }

  /// `Nightly & stable · Tap to recheck`
  String get update_up_to_date_nightly_subtitle {
    return Intl.message(
      'Nightly & stable · Tap to recheck',
      name: 'update_up_to_date_nightly_subtitle',
      desc: '',
      args: [],
    );
  }

  /// `Tap to check boitar/eros_fe releases`
  String get update_check_idle_subtitle {
    return Intl.message(
      'Tap to check boitar/eros_fe releases',
      name: 'update_check_idle_subtitle',
      desc: '',
      args: [],
    );
  }

  /// `Update check failed`
  String get update_check_failed {
    return Intl.message(
      'Update check failed',
      name: 'update_check_failed',
      desc: '',
      args: [],
    );
  }

  /// `Could not reach GitHub · Tap to retry`
  String get update_tap_to_retry {
    return Intl.message(
      'Could not reach GitHub · Tap to retry',
      name: 'update_tap_to_retry',
      desc: '',
      args: [],
    );
  }

  /// `Retry`
  String get update_retry {
    return Intl.message('Retry', name: 'update_retry', desc: '', args: []);
  }

  /// `Recheck`
  String get update_recheck {
    return Intl.message('Recheck', name: 'update_recheck', desc: '', args: []);
  }

  /// `View Details`
  String get update_view_details {
    return Intl.message(
      'View Details',
      name: 'update_view_details',
      desc: '',
      args: [],
    );
  }

  /// `View`
  String get update_view_short {
    return Intl.message('View', name: 'update_view_short', desc: '', args: []);
  }

  /// `Ignored {version}`
  String update_ignored_version(Object version) {
    return Intl.message(
      'Ignored $version',
      name: 'update_ignored_version',
      desc: '',
      args: [version],
    );
  }

  /// `Muted · Tap to view or restore`
  String get update_ignored_subtitle {
    return Intl.message(
      'Muted · Tap to view or restore',
      name: 'update_ignored_subtitle',
      desc: '',
      args: [],
    );
  }

  /// `Receive Nightly Updates`
  String get update_receive_nightly {
    return Intl.message(
      'Receive Nightly Updates',
      name: 'update_receive_nightly',
      desc: '',
      args: [],
    );
  }

  /// `Checks latest Nightly pre-releases and stable releases`
  String get update_receive_nightly_on_desc {
    return Intl.message(
      'Checks latest Nightly pre-releases and stable releases',
      name: 'update_receive_nightly_on_desc',
      desc: '',
      args: [],
    );
  }

  /// `Enabled by default on Nightly builds · Checks Nightly & stable`
  String get update_receive_nightly_on_default_desc {
    return Intl.message(
      'Enabled by default on Nightly builds · Checks Nightly & stable',
      name: 'update_receive_nightly_on_default_desc',
      desc: '',
      args: [],
    );
  }

  /// `Checks stable releases only`
  String get update_receive_nightly_off_desc {
    return Intl.message(
      'Checks stable releases only',
      name: 'update_receive_nightly_off_desc',
      desc: '',
      args: [],
    );
  }

  /// `Tap to view release notes · Swipe up to dismiss`
  String get update_banner_subtitle {
    return Intl.message(
      'Tap to view release notes · Swipe up to dismiss',
      name: 'update_banner_subtitle',
      desc: '',
      args: [],
    );
  }

  /// `Update Available`
  String get update_sheet_title {
    return Intl.message(
      'Update Available',
      name: 'update_sheet_title',
      desc: '',
      args: [],
    );
  }

  /// `Ignored Update`
  String get update_sheet_ignored_title {
    return Intl.message(
      'Ignored Update',
      name: 'update_sheet_ignored_title',
      desc: '',
      args: [],
    );
  }

  /// `Published {date}`
  String update_published_on(Object date) {
    return Intl.message(
      'Published $date',
      name: 'update_published_on',
      desc: '',
      args: [date],
    );
  }

  /// `Release Notes`
  String get update_release_notes {
    return Intl.message(
      'Release Notes',
      name: 'update_release_notes',
      desc: '',
      args: [],
    );
  }

  /// `No release notes provided. Open GitHub Release to inspect details.`
  String get update_no_release_notes {
    return Intl.message(
      'No release notes provided. Open GitHub Release to inspect details.',
      name: 'update_no_release_notes',
      desc: '',
      args: [],
    );
  }

  /// `Open installer`
  String get update_install {
    return Intl.message(
      'Open installer',
      name: 'update_install',
      desc: '',
      args: [],
    );
  }

  /// `Preparing installation…`
  String get update_installing {
    return Intl.message(
      'Preparing installation…',
      name: 'update_installing',
      desc: '',
      args: [],
    );
  }

  /// `Restart now`
  String get update_restart_now {
    return Intl.message(
      'Restart now',
      name: 'update_restart_now',
      desc: '',
      args: [],
    );
  }

  /// `Restart later`
  String get update_restart_later {
    return Intl.message(
      'Restart later',
      name: 'update_restart_later',
      desc: '',
      args: [],
    );
  }

  /// `Restarting…`
  String get update_restarting {
    return Intl.message(
      'Restarting…',
      name: 'update_restarting',
      desc: '',
      args: [],
    );
  }

  /// `The update failed. Please try again.`
  String get update_failed {
    return Intl.message(
      'The update failed. Please try again.',
      name: 'update_failed',
      desc: '',
      args: [],
    );
  }

  /// `Download this release from GitHub to update manually.`
  String get update_manual_required {
    return Intl.message(
      'Download this release from GitHub to update manually.',
      name: 'update_manual_required',
      desc: '',
      args: [],
    );
  }

  /// `The update will be applied when you quit the app.`
  String get update_on_exit {
    return Intl.message(
      'The update will be applied when you quit the app.',
      name: 'update_on_exit',
      desc: '',
      args: [],
    );
  }

  /// `The system installer has been opened.`
  String get update_installer_opened {
    return Intl.message(
      'The system installer has been opened.',
      name: 'update_installer_opened',
      desc: '',
      args: [],
    );
  }

  /// `Download on GitHub Release`
  String get update_download_github {
    return Intl.message(
      'Download on GitHub Release',
      name: 'update_download_github',
      desc: '',
      args: [],
    );
  }

  /// `Ignore This Version`
  String get update_ignore_this_version {
    return Intl.message(
      'Ignore This Version',
      name: 'update_ignore_this_version',
      desc: '',
      args: [],
    );
  }

  /// `Unignore`
  String get update_unignore_version {
    return Intl.message(
      'Unignore',
      name: 'update_unignore_version',
      desc: '',
      args: [],
    );
  }

  /// `Later`
  String get update_later {
    return Intl.message('Later', name: 'update_later', desc: '', args: []);
  }

  /// `{date} · View release notes`
  String update_released_subtitle(Object date) {
    return Intl.message(
      '$date · View release notes',
      name: 'update_released_subtitle',
      desc: '',
      args: [date],
    );
  }

  /// `Creators`
  String get byline_creators {
    return Intl.message(
      'Creators',
      name: 'byline_creators',
      desc: '',
      args: [],
    );
  }

  /// `All {count}`
  String byline_more_count(Object count) {
    return Intl.message(
      'All $count',
      name: 'byline_more_count',
      desc: '',
      args: [count],
    );
  }

  /// `{namespace} · Tag`
  String byline_badge_tag(Object namespace) {
    return Intl.message(
      '$namespace · Tag',
      name: 'byline_badge_tag',
      desc: '',
      args: [namespace],
    );
  }

  /// `From title`
  String get byline_badge_title {
    return Intl.message(
      'From title',
      name: 'byline_badge_title',
      desc: '',
      args: [],
    );
  }

  /// `No matching tag on this gallery; defaults to keyword search`
  String get byline_untagged_hint {
    return Intl.message(
      'No matching tag on this gallery; defaults to keyword search',
      name: 'byline_untagged_hint',
      desc: '',
      args: [],
    );
  }

  /// `Search by exact tag`
  String get byline_search_by_tag {
    return Intl.message(
      'Search by exact tag',
      name: 'byline_search_by_tag',
      desc: '',
      args: [],
    );
  }

  /// `Search by title keyword`
  String get byline_search_by_title_keyword {
    return Intl.message(
      'Search by title keyword',
      name: 'byline_search_by_title_keyword',
      desc: '',
      args: [],
    );
  }

  /// `Search by keyword`
  String get byline_search_by_keyword {
    return Intl.message(
      'Search by keyword',
      name: 'byline_search_by_keyword',
      desc: '',
      args: [],
    );
  }

  /// `Try as {namespace} tag`
  String byline_try_as_tag(Object namespace) {
    return Intl.message(
      'Try as $namespace tag',
      name: 'byline_try_as_tag',
      desc: '',
      args: [namespace],
    );
  }

  /// `Default tap`
  String get byline_tap_default {
    return Intl.message(
      'Default tap',
      name: 'byline_tap_default',
      desc: '',
      args: [],
    );
  }

  /// `Copy name`
  String get byline_copy_name {
    return Intl.message(
      'Copy name',
      name: 'byline_copy_name',
      desc: '',
      args: [],
    );
  }

  /// `Tag details`
  String get byline_tag_details {
    return Intl.message(
      'Tag details',
      name: 'byline_tag_details',
      desc: '',
      args: [],
    );
  }

  /// `Keyword`
  String get byline_keyword_label {
    return Intl.message(
      'Keyword',
      name: 'byline_keyword_label',
      desc: '',
      args: [],
    );
  }

  /// `No matching tag results`
  String get search_tag_empty_title {
    return Intl.message(
      'No matching tag results',
      name: 'search_tag_empty_title',
      desc: '',
      args: [],
    );
  }

  /// `No galleries found for {query}`
  String search_tag_empty_subtitle(Object query) {
    return Intl.message(
      'No galleries found for $query',
      name: 'search_tag_empty_subtitle',
      desc: '',
      args: [query],
    );
  }

  /// `Search "{keyword}" as keyword`
  String search_fallback_keyword_action(Object keyword) {
    return Intl.message(
      'Search "$keyword" as keyword',
      name: 'search_fallback_keyword_action',
      desc: '',
      args: [keyword],
    );
  }

  /// `Replaces the search query and runs a new search`
  String get search_fallback_keyword_hint {
    return Intl.message(
      'Replaces the search query and runs a new search',
      name: 'search_fallback_keyword_hint',
      desc: '',
      args: [],
    );
  }

  /// `Image Translation`
  String get img_tr_title {
    return Intl.message(
      'Image Translation',
      name: 'img_tr_title',
      desc: '',
      args: [],
    );
  }

  /// `Off`
  String get img_tr_off {
    return Intl.message('Off', name: 'img_tr_off', desc: '', args: []);
  }

  /// `Translate`
  String get img_tr_button_label {
    return Intl.message(
      'Translate',
      name: 'img_tr_button_label',
      desc: '',
      args: [],
    );
  }

  /// `On · {percent}%`
  String img_tr_semantic_on_progress(Object percent) {
    return Intl.message(
      'On · $percent%',
      name: 'img_tr_semantic_on_progress',
      desc: '',
      args: [percent],
    );
  }

  /// `On`
  String get img_tr_semantic_on {
    return Intl.message('On', name: 'img_tr_semantic_on', desc: '', args: []);
  }

  /// `Off`
  String get img_tr_semantic_off {
    return Intl.message('Off', name: 'img_tr_semantic_off', desc: '', args: []);
  }

  /// `Switch source`
  String get img_tr_action_switch_source {
    return Intl.message(
      'Switch source',
      name: 'img_tr_action_switch_source',
      desc: '',
      args: [],
    );
  }

  /// `Retranslate page`
  String get img_tr_action_retranslate_page {
    return Intl.message(
      'Retranslate page',
      name: 'img_tr_action_retranslate_page',
      desc: '',
      args: [],
    );
  }

  /// `Retranslate gallery`
  String get img_tr_action_retranslate_gallery {
    return Intl.message(
      'Retranslate gallery',
      name: 'img_tr_action_retranslate_gallery',
      desc: '',
      args: [],
    );
  }

  /// `Translation Settings…`
  String get img_tr_action_settings {
    return Intl.message(
      'Translation Settings…',
      name: 'img_tr_action_settings',
      desc: '',
      args: [],
    );
  }

  /// `Translate this gallery`
  String get img_tr_menu_enable_gallery {
    return Intl.message(
      'Translate this gallery',
      name: 'img_tr_menu_enable_gallery',
      desc: '',
      args: [],
    );
  }

  /// `Turn off translation for this gallery`
  String get img_tr_menu_disable_gallery {
    return Intl.message(
      'Turn off translation for this gallery',
      name: 'img_tr_menu_disable_gallery',
      desc: '',
      args: [],
    );
  }

  /// `Pick a source to start translating`
  String get img_tr_menu_pick_source_start {
    return Intl.message(
      'Pick a source to start translating',
      name: 'img_tr_menu_pick_source_start',
      desc: '',
      args: [],
    );
  }

  /// `Sources · Switch anytime, cached results stay`
  String get img_tr_menu_sources_header {
    return Intl.message(
      'Sources · Switch anytime, cached results stay',
      name: 'img_tr_menu_sources_header',
      desc: '',
      args: [],
    );
  }

  /// `Showing`
  String get img_tr_status_showing {
    return Intl.message(
      'Showing',
      name: 'img_tr_status_showing',
      desc: '',
      args: [],
    );
  }

  /// `Cached for this page · instant switch`
  String get img_tr_status_cached {
    return Intl.message(
      'Cached for this page · instant switch',
      name: 'img_tr_status_cached',
      desc: '',
      args: [],
    );
  }

  /// `Not translated yet`
  String get img_tr_status_not_yet {
    return Intl.message(
      'Not translated yet',
      name: 'img_tr_status_not_yet',
      desc: '',
      args: [],
    );
  }

  /// `Translating this page…`
  String get img_tr_status_translating_page {
    return Intl.message(
      'Translating this page…',
      name: 'img_tr_status_translating_page',
      desc: '',
      args: [],
    );
  }

  /// `Failed on this page · tap to retry`
  String get img_tr_status_failed_retry {
    return Intl.message(
      'Failed on this page · tap to retry',
      name: 'img_tr_status_failed_retry',
      desc: '',
      args: [],
    );
  }

  /// `Long-press Translate to switch source or retranslate`
  String get img_tr_coach_title {
    return Intl.message(
      'Long-press Translate to switch source or retranslate',
      name: 'img_tr_coach_title',
      desc: '',
      args: [],
    );
  }

  /// `Hold and slide onto an item, release to select`
  String get img_tr_coach_subtitle {
    return Intl.message(
      'Hold and slide onto an item, release to select',
      name: 'img_tr_coach_subtitle',
      desc: '',
      args: [],
    );
  }

  /// `Preparing models…`
  String get img_tr_phase_model {
    return Intl.message(
      'Preparing models…',
      name: 'img_tr_phase_model',
      desc: '',
      args: [],
    );
  }

  /// `Detecting text`
  String get img_tr_phase_detecting {
    return Intl.message(
      'Detecting text',
      name: 'img_tr_phase_detecting',
      desc: '',
      args: [],
    );
  }

  /// `Recognizing text`
  String get img_tr_phase_recognizing {
    return Intl.message(
      'Recognizing text',
      name: 'img_tr_phase_recognizing',
      desc: '',
      args: [],
    );
  }

  /// `Translating…`
  String get img_tr_phase_translating {
    return Intl.message(
      'Translating…',
      name: 'img_tr_phase_translating',
      desc: '',
      args: [],
    );
  }

  /// `Typesetting`
  String get img_tr_phase_rendering {
    return Intl.message(
      'Typesetting',
      name: 'img_tr_phase_rendering',
      desc: '',
      args: [],
    );
  }

  /// `Translated`
  String get img_tr_phase_ready {
    return Intl.message(
      'Translated',
      name: 'img_tr_phase_ready',
      desc: '',
      args: [],
    );
  }

  /// `Queued`
  String get img_tr_phase_queued {
    return Intl.message(
      'Queued',
      name: 'img_tr_phase_queued',
      desc: '',
      args: [],
    );
  }

  /// `Translation failed`
  String get img_tr_phase_failed {
    return Intl.message(
      'Translation failed',
      name: 'img_tr_phase_failed',
      desc: '',
      args: [],
    );
  }

  /// `Source unavailable or rate-limited`
  String get img_tr_notice_switch_source {
    return Intl.message(
      'Source unavailable or rate-limited',
      name: 'img_tr_notice_switch_source',
      desc: '',
      args: [],
    );
  }

  /// `Switch to {source}`
  String img_tr_notice_switch_action(Object source) {
    return Intl.message(
      'Switch to $source',
      name: 'img_tr_notice_switch_action',
      desc: '',
      args: [source],
    );
  }

  /// `Download recognition models ({size}) to translate`
  String img_tr_notice_model_required(Object size) {
    return Intl.message(
      'Download recognition models ($size) to translate',
      name: 'img_tr_notice_model_required',
      desc: '',
      args: [size],
    );
  }

  /// `Download`
  String get img_tr_notice_download {
    return Intl.message(
      'Download',
      name: 'img_tr_notice_download',
      desc: '',
      args: [],
    );
  }

  /// `Language pack needed ({from} → {to})`
  String img_tr_notice_lang_pack(Object from, Object to) {
    return Intl.message(
      'Language pack needed ($from → $to)',
      name: 'img_tr_notice_lang_pack',
      desc: '',
      args: [from, to],
    );
  }

  /// `On-device recognition is slow. Switch to Cloud Recognition in settings?`
  String get img_tr_notice_cloud_ocr {
    return Intl.message(
      'On-device recognition is slow. Switch to Cloud Recognition in settings?',
      name: 'img_tr_notice_cloud_ocr',
      desc: '',
      args: [],
    );
  }

  /// `Retranslate the whole gallery with a paid API? Estimated cost: {cost}`
  String img_tr_notice_confirm_paid(Object cost) {
    return Intl.message(
      'Retranslate the whole gallery with a paid API? Estimated cost: $cost',
      name: 'img_tr_notice_confirm_paid',
      desc: '',
      args: [cost],
    );
  }

  /// `Retranslate the whole gallery with a paid API?`
  String get img_tr_notice_confirm_paid_unknown {
    return Intl.message(
      'Retranslate the whole gallery with a paid API?',
      name: 'img_tr_notice_confirm_paid_unknown',
      desc: '',
      args: [],
    );
  }

  /// `Original: {text}`
  String img_tr_bubble_original_prefix(Object text) {
    return Intl.message(
      'Original: $text',
      name: 'img_tr_bubble_original_prefix',
      desc: '',
      args: [text],
    );
  }

  /// `Show original`
  String get img_tr_bubble_show_original {
    return Intl.message(
      'Show original',
      name: 'img_tr_bubble_show_original',
      desc: '',
      args: [],
    );
  }

  /// `Show translation`
  String get img_tr_bubble_show_translation {
    return Intl.message(
      'Show translation',
      name: 'img_tr_bubble_show_translation',
      desc: '',
      args: [],
    );
  }

  /// `Switch source for this bubble`
  String get img_tr_bubble_switch_source {
    return Intl.message(
      'Switch source for this bubble',
      name: 'img_tr_bubble_switch_source',
      desc: '',
      args: [],
    );
  }

  /// `Retranslate this bubble`
  String get img_tr_bubble_retranslate {
    return Intl.message(
      'Retranslate this bubble',
      name: 'img_tr_bubble_retranslate',
      desc: '',
      args: [],
    );
  }

  /// `Re-recognize text (OCR)`
  String get img_tr_bubble_rerecognize {
    return Intl.message(
      'Re-recognize text (OCR)',
      name: 'img_tr_bubble_rerecognize',
      desc: '',
      args: [],
    );
  }

  /// `Edit translation…`
  String get img_tr_bubble_edit {
    return Intl.message(
      'Edit translation…',
      name: 'img_tr_bubble_edit',
      desc: '',
      args: [],
    );
  }

  /// `Version history ({current}/{total})`
  String img_tr_bubble_version_select(Object current, Object total) {
    return Intl.message(
      'Version history ($current/$total)',
      name: 'img_tr_bubble_version_select',
      desc: '',
      args: [current, total],
    );
  }

  /// `Version {version}`
  String img_tr_bubble_version_item(Object version) {
    return Intl.message(
      'Version $version',
      name: 'img_tr_bubble_version_item',
      desc: '',
      args: [version],
    );
  }

  /// `Restore page source`
  String get img_tr_bubble_restore_page {
    return Intl.message(
      'Restore page source',
      name: 'img_tr_bubble_restore_page',
      desc: '',
      args: [],
    );
  }

  /// `Show Translate button in reader`
  String get img_tr_set_show_button {
    return Intl.message(
      'Show Translate button in reader',
      name: 'img_tr_set_show_button',
      desc: '',
      args: [],
    );
  }

  /// `When off, the Translate button is hidden and recognition models will not download.`
  String get img_tr_set_show_button_footer {
    return Intl.message(
      'When off, the Translate button is hidden and recognition models will not download.',
      name: 'img_tr_set_show_button_footer',
      desc: '',
      args: [],
    );
  }

  /// `Translate to`
  String get img_tr_set_target_lang {
    return Intl.message(
      'Translate to',
      name: 'img_tr_set_target_lang',
      desc: '',
      args: [],
    );
  }

  /// `When opening a gallery`
  String get img_tr_set_on_open {
    return Intl.message(
      'When opening a gallery',
      name: 'img_tr_set_on_open',
      desc: '',
      args: [],
    );
  }

  /// `Remember per gallery`
  String get img_tr_set_on_open_remember {
    return Intl.message(
      'Remember per gallery',
      name: 'img_tr_set_on_open_remember',
      desc: '',
      args: [],
    );
  }

  /// `Always show original first`
  String get img_tr_set_on_open_original {
    return Intl.message(
      'Always show original first',
      name: 'img_tr_set_on_open_original',
      desc: '',
      args: [],
    );
  }

  /// `Auto-translate non-target language`
  String get img_tr_set_on_open_auto {
    return Intl.message(
      'Auto-translate non-target language',
      name: 'img_tr_set_on_open_auto',
      desc: '',
      args: [],
    );
  }

  /// `Auto-translate only uses on-device or free sources and never invokes paid APIs automatically.`
  String get img_tr_set_on_open_footer {
    return Intl.message(
      'Auto-translate only uses on-device or free sources and never invokes paid APIs automatically.',
      name: 'img_tr_set_on_open_footer',
      desc: '',
      args: [],
    );
  }

  /// `Translation Sources`
  String get img_tr_set_sources_header {
    return Intl.message(
      'Translation Sources',
      name: 'img_tr_set_sources_header',
      desc: '',
      args: [],
    );
  }

  /// `Drag to reorder. The first source is the default (built-in sources cannot be deleted). Long-press Translate while reading to switch anytime.`
  String get img_tr_set_sources_footer {
    return Intl.message(
      'Drag to reorder. The first source is the default (built-in sources cannot be deleted). Long-press Translate while reading to switch anytime.',
      name: 'img_tr_set_sources_footer',
      desc: '',
      args: [],
    );
  }

  /// `Default`
  String get img_tr_set_default_badge {
    return Intl.message(
      'Default',
      name: 'img_tr_set_default_badge',
      desc: '',
      args: [],
    );
  }

  /// `Add API source…`
  String get img_tr_set_add_api {
    return Intl.message(
      'Add API source…',
      name: 'img_tr_set_add_api',
      desc: '',
      args: [],
    );
  }

  /// `When a source fails`
  String get img_tr_set_on_error {
    return Intl.message(
      'When a source fails',
      name: 'img_tr_set_on_error',
      desc: '',
      args: [],
    );
  }

  /// `Ask me to switch`
  String get img_tr_set_on_error_ask {
    return Intl.message(
      'Ask me to switch',
      name: 'img_tr_set_on_error_ask',
      desc: '',
      args: [],
    );
  }

  /// `Auto-switch to next free source`
  String get img_tr_set_on_error_free {
    return Intl.message(
      'Auto-switch to next free source',
      name: 'img_tr_set_on_error_free',
      desc: '',
      args: [],
    );
  }

  /// `Request timeout`
  String get img_tr_set_timeout {
    return Intl.message(
      'Request timeout',
      name: 'img_tr_set_timeout',
      desc: '',
      args: [],
    );
  }

  /// `{seconds}s`
  String img_tr_set_timeout_seconds(Object seconds) {
    return Intl.message(
      '${seconds}s',
      name: 'img_tr_set_timeout_seconds',
      desc: '',
      args: [seconds],
    );
  }

  /// `Unlimited (wait forever)`
  String get img_tr_set_timeout_unlimited {
    return Intl.message(
      'Unlimited (wait forever)',
      name: 'img_tr_set_timeout_unlimited',
      desc: '',
      args: [],
    );
  }

  /// `Auto-switch fallback on timeout`
  String get img_tr_set_fallback_on_timeout {
    return Intl.message(
      'Auto-switch fallback on timeout',
      name: 'img_tr_set_fallback_on_timeout',
      desc: '',
      args: [],
    );
  }

  /// `Increase the timeout or choose Unlimited for slower high-quality APIs. When auto-switch on timeout is off, timeouts only prompt to retry without leaving your chosen source.`
  String get img_tr_set_timeout_footer {
    return Intl.message(
      'Increase the timeout or choose Unlimited for slower high-quality APIs. When auto-switch on timeout is off, timeouts only prompt to retry without leaving your chosen source.',
      name: 'img_tr_set_timeout_footer',
      desc: '',
      args: [],
    );
  }

  /// `Timeout is set to Unlimited; requests wait until the server responds and timeout fallback is disabled.`
  String get img_tr_set_timeout_unlimited_footer {
    return Intl.message(
      'Timeout is set to Unlimited; requests wait until the server responds and timeout fallback is disabled.',
      name: 'img_tr_set_timeout_unlimited_footer',
      desc: '',
      args: [],
    );
  }

  /// `Typesetting`
  String get img_tr_set_typeset_header {
    return Intl.message(
      'Typesetting',
      name: 'img_tr_set_typeset_header',
      desc: '',
      args: [],
    );
  }

  /// `Hold to peek original`
  String get img_tr_set_preview_hold {
    return Intl.message(
      'Hold to peek original',
      name: 'img_tr_set_preview_hold',
      desc: '',
      args: [],
    );
  }

  /// `Original`
  String get img_tr_set_preview_original {
    return Intl.message(
      'Original',
      name: 'img_tr_set_preview_original',
      desc: '',
      args: [],
    );
  }

  /// `Font`
  String get img_tr_set_font {
    return Intl.message('Font', name: 'img_tr_set_font', desc: '', args: []);
  }

  /// `System Sans`
  String get img_tr_set_font_system {
    return Intl.message(
      'System Sans',
      name: 'img_tr_set_font_system',
      desc: '',
      args: [],
    );
  }

  /// `Song / Serif`
  String get img_tr_set_font_song {
    return Intl.message(
      'Song / Serif',
      name: 'img_tr_set_font_song',
      desc: '',
      args: [],
    );
  }

  /// `Kai / Script`
  String get img_tr_set_font_kai {
    return Intl.message(
      'Kai / Script',
      name: 'img_tr_set_font_kai',
      desc: '',
      args: [],
    );
  }

  /// `Font size`
  String get img_tr_set_font_size {
    return Intl.message(
      'Font size',
      name: 'img_tr_set_font_size',
      desc: '',
      args: [],
    );
  }

  /// `Adapt per bubble`
  String get img_tr_set_font_size_bubble {
    return Intl.message(
      'Adapt per bubble',
      name: 'img_tr_set_font_size_bubble',
      desc: '',
      args: [],
    );
  }

  /// `Unify across page`
  String get img_tr_set_font_size_page {
    return Intl.message(
      'Unify across page',
      name: 'img_tr_set_font_size_page',
      desc: '',
      args: [],
    );
  }

  /// `Sound effects (SFX)`
  String get img_tr_set_sfx {
    return Intl.message(
      'Sound effects (SFX)',
      name: 'img_tr_set_sfx',
      desc: '',
      args: [],
    );
  }

  /// `Keep original`
  String get img_tr_set_sfx_keep {
    return Intl.message(
      'Keep original',
      name: 'img_tr_set_sfx_keep',
      desc: '',
      args: [],
    );
  }

  /// `Horizontal text`
  String get img_tr_set_horizontal {
    return Intl.message(
      'Horizontal text',
      name: 'img_tr_set_horizontal',
      desc: '',
      args: [],
    );
  }

  /// `Follow original`
  String get img_tr_set_horizontal_follow {
    return Intl.message(
      'Follow original',
      name: 'img_tr_set_horizontal_follow',
      desc: '',
      args: [],
    );
  }

  /// `Always horizontal`
  String get img_tr_set_horizontal_h {
    return Intl.message(
      'Always horizontal',
      name: 'img_tr_set_horizontal_h',
      desc: '',
      args: [],
    );
  }

  /// `Always vertical`
  String get img_tr_set_horizontal_v {
    return Intl.message(
      'Always vertical',
      name: 'img_tr_set_horizontal_v',
      desc: '',
      args: [],
    );
  }

  /// `Pre-translation`
  String get img_tr_set_prefetch_header {
    return Intl.message(
      'Pre-translation',
      name: 'img_tr_set_prefetch_header',
      desc: '',
      args: [],
    );
  }

  /// `Pages ahead`
  String get img_tr_set_prefetch_ahead {
    return Intl.message(
      'Pages ahead',
      name: 'img_tr_set_prefetch_ahead',
      desc: '',
      args: [],
    );
  }

  /// `Auto`
  String get img_tr_set_prefetch_auto {
    return Intl.message(
      'Auto',
      name: 'img_tr_set_prefetch_auto',
      desc: '',
      args: [],
    );
  }

  /// `{count} pages`
  String img_tr_set_prefetch_pages(Object count) {
    return Intl.message(
      '$count pages',
      name: 'img_tr_set_prefetch_pages',
      desc: '',
      args: [count],
    );
  }

  /// `Pre-translate on Wi-Fi only`
  String get img_tr_set_wifi_only {
    return Intl.message(
      'Pre-translate on Wi-Fi only',
      name: 'img_tr_set_wifi_only',
      desc: '',
      args: [],
    );
  }

  /// `Pause in Low Power Mode`
  String get img_tr_set_low_power {
    return Intl.message(
      'Pause in Low Power Mode',
      name: 'img_tr_set_low_power',
      desc: '',
      args: [],
    );
  }

  /// `When paused, only the currently visible page is translated.`
  String get img_tr_set_prefetch_footer {
    return Intl.message(
      'When paused, only the currently visible page is translated.',
      name: 'img_tr_set_prefetch_footer',
      desc: '',
      args: [],
    );
  }

  /// `Recognition & Storage`
  String get img_tr_set_recog_header {
    return Intl.message(
      'Recognition & Storage',
      name: 'img_tr_set_recog_header',
      desc: '',
      args: [],
    );
  }

  /// `Recognition mode`
  String get img_tr_set_recog_mode {
    return Intl.message(
      'Recognition mode',
      name: 'img_tr_set_recog_mode',
      desc: '',
      args: [],
    );
  }

  /// `On-device`
  String get img_tr_set_recog_on_device {
    return Intl.message(
      'On-device',
      name: 'img_tr_set_recog_on_device',
      desc: '',
      args: [],
    );
  }

  /// `Cloud recognition`
  String get img_tr_set_recog_cloud {
    return Intl.message(
      'Cloud recognition',
      name: 'img_tr_set_recog_cloud',
      desc: '',
      args: [],
    );
  }

  /// `Warning: Full-page images will be uploaded when Cloud recognition is selected.`
  String get img_tr_set_recog_cloud_warning {
    return Intl.message(
      'Warning: Full-page images will be uploaded when Cloud recognition is selected.',
      name: 'img_tr_set_recog_cloud_warning',
      desc: '',
      args: [],
    );
  }

  /// `Recognition models`
  String get img_tr_set_models {
    return Intl.message(
      'Recognition models',
      name: 'img_tr_set_models',
      desc: '',
      args: [],
    );
  }

  /// `Ready`
  String get img_tr_set_models_ready {
    return Intl.message(
      'Ready',
      name: 'img_tr_set_models_ready',
      desc: '',
      args: [],
    );
  }

  /// `Not downloaded`
  String get img_tr_set_models_not_downloaded {
    return Intl.message(
      'Not downloaded',
      name: 'img_tr_set_models_not_downloaded',
      desc: '',
      args: [],
    );
  }

  /// `Delete models`
  String get img_tr_set_models_delete {
    return Intl.message(
      'Delete models',
      name: 'img_tr_set_models_delete',
      desc: '',
      args: [],
    );
  }

  /// `Translation cache`
  String get img_tr_set_cache {
    return Intl.message(
      'Translation cache',
      name: 'img_tr_set_cache',
      desc: '',
      args: [],
    );
  }

  /// `{galleries} galleries · {size}`
  String img_tr_set_cache_summary(Object galleries, Object size) {
    return Intl.message(
      '$galleries galleries · $size',
      name: 'img_tr_set_cache_summary',
      desc: '',
      args: [galleries, size],
    );
  }

  /// `Keep cache for`
  String get img_tr_set_cache_retention {
    return Intl.message(
      'Keep cache for',
      name: 'img_tr_set_cache_retention',
      desc: '',
      args: [],
    );
  }

  /// `7 days`
  String get img_tr_set_cache_7d {
    return Intl.message(
      '7 days',
      name: 'img_tr_set_cache_7d',
      desc: '',
      args: [],
    );
  }

  /// `30 days`
  String get img_tr_set_cache_30d {
    return Intl.message(
      '30 days',
      name: 'img_tr_set_cache_30d',
      desc: '',
      args: [],
    );
  }

  /// `Forever`
  String get img_tr_set_cache_forever {
    return Intl.message(
      'Forever',
      name: 'img_tr_set_cache_forever',
      desc: '',
      args: [],
    );
  }

  /// `Clear all translation cache`
  String get img_tr_set_cache_clear {
    return Intl.message(
      'Clear all translation cache',
      name: 'img_tr_set_cache_clear',
      desc: '',
      args: [],
    );
  }

  /// `On-device translation and recognition work completely offline. Online sources only receive recognized text, not images.`
  String get img_tr_set_privacy_footer {
    return Intl.message(
      'On-device translation and recognition work completely offline. Online sources only receive recognized text, not images.',
      name: 'img_tr_set_privacy_footer',
      desc: '',
      args: [],
    );
  }

  /// `Add API Source`
  String get img_tr_api_title {
    return Intl.message(
      'Add API Source',
      name: 'img_tr_api_title',
      desc: '',
      args: [],
    );
  }

  /// `OpenAI Compatible`
  String get img_tr_api_kind_openai {
    return Intl.message(
      'OpenAI Compatible',
      name: 'img_tr_api_kind_openai',
      desc: '',
      args: [],
    );
  }

  /// `DeepL`
  String get img_tr_api_kind_deepl {
    return Intl.message(
      'DeepL',
      name: 'img_tr_api_kind_deepl',
      desc: '',
      args: [],
    );
  }

  /// `Custom`
  String get img_tr_api_kind_custom {
    return Intl.message(
      'Custom',
      name: 'img_tr_api_kind_custom',
      desc: '',
      args: [],
    );
  }

  /// `Name`
  String get img_tr_api_name {
    return Intl.message('Name', name: 'img_tr_api_name', desc: '', args: []);
  }

  /// `Endpoint URL`
  String get img_tr_api_endpoint {
    return Intl.message(
      'Endpoint URL',
      name: 'img_tr_api_endpoint',
      desc: '',
      args: [],
    );
  }

  /// `API Key`
  String get img_tr_api_key {
    return Intl.message('API Key', name: 'img_tr_api_key', desc: '', args: []);
  }

  /// `Model`
  String get img_tr_api_model {
    return Intl.message('Model', name: 'img_tr_api_model', desc: '', args: []);
  }

  /// `Price (CNY / 1K tokens)`
  String get img_tr_api_price {
    return Intl.message(
      'Price (CNY / 1K tokens)',
      name: 'img_tr_api_price',
      desc: '',
      args: [],
    );
  }

  /// `Estimated ~¥{cost} / page`
  String img_tr_api_estimate_per_page(Object cost) {
    return Intl.message(
      'Estimated ~¥$cost / page',
      name: 'img_tr_api_estimate_per_page',
      desc: '',
      args: [cost],
    );
  }

  /// `Test connection`
  String get img_tr_api_test {
    return Intl.message(
      'Test connection',
      name: 'img_tr_api_test',
      desc: '',
      args: [],
    );
  }

  /// `Testing…`
  String get img_tr_api_testing {
    return Intl.message(
      'Testing…',
      name: 'img_tr_api_testing',
      desc: '',
      args: [],
    );
  }

  /// `Connection succeeded`
  String get img_tr_api_test_ok {
    return Intl.message(
      'Connection succeeded',
      name: 'img_tr_api_test_ok',
      desc: '',
      args: [],
    );
  }

  /// `Connection failed`
  String get img_tr_api_test_fail {
    return Intl.message(
      'Connection failed',
      name: 'img_tr_api_test_fail',
      desc: '',
      args: [],
    );
  }

  /// `Language pack downloaded`
  String get img_tr_pack_ready {
    return Intl.message(
      'Language pack downloaded',
      name: 'img_tr_pack_ready',
      desc: '',
      args: [],
    );
  }

  /// `Download language pack`
  String get img_tr_pack_missing {
    return Intl.message(
      'Download language pack',
      name: 'img_tr_pack_missing',
      desc: '',
      args: [],
    );
  }

  /// `Downloading language pack…`
  String get img_tr_pack_downloading {
    return Intl.message(
      'Downloading language pack…',
      name: 'img_tr_pack_downloading',
      desc: '',
      args: [],
    );
  }

  /// `Not supported on this device`
  String get img_tr_pack_unsupported {
    return Intl.message(
      'Not supported on this device',
      name: 'img_tr_pack_unsupported',
      desc: '',
      args: [],
    );
  }

  /// `Offline · Free`
  String get img_tr_cost_offline {
    return Intl.message(
      'Offline · Free',
      name: 'img_tr_cost_offline',
      desc: '',
      args: [],
    );
  }

  /// `Free`
  String get img_tr_cost_free {
    return Intl.message('Free', name: 'img_tr_cost_free', desc: '', args: []);
  }

  /// `Paid API`
  String get img_tr_cost_paid {
    return Intl.message(
      'Paid API',
      name: 'img_tr_cost_paid',
      desc: '',
      args: [],
    );
  }

  /// `Image translation service is not initialized yet.`
  String get img_tr_service_unavailable {
    return Intl.message(
      'Image translation service is not initialized yet.',
      name: 'img_tr_service_unavailable',
      desc: '',
      args: [],
    );
  }

  /// `Recognition failed: {reason}`
  String img_tr_notice_recog_failed(Object reason) {
    return Intl.message(
      'Recognition failed: $reason',
      name: 'img_tr_notice_recog_failed',
      desc: '',
      args: [reason],
    );
  }

  /// `{source} failed: {reason}`
  String img_tr_notice_source_failed(Object source, Object reason) {
    return Intl.message(
      '$source failed: $reason',
      name: 'img_tr_notice_source_failed',
      desc: '',
      args: [source, reason],
    );
  }

  /// `{source} failed: {reason}`
  String img_tr_notice_switch_reason(Object source, Object reason) {
    return Intl.message(
      '$source failed: $reason',
      name: 'img_tr_notice_switch_reason',
      desc: '',
      args: [source, reason],
    );
  }

  /// `Retry`
  String get img_tr_notice_retry {
    return Intl.message(
      'Retry',
      name: 'img_tr_notice_retry',
      desc: '',
      args: [],
    );
  }

  /// `Recognition Models (Required · ~127 MB)`
  String get img_tr_set_models_section_header {
    return Intl.message(
      'Recognition Models (Required · ~127 MB)',
      name: 'img_tr_set_models_section_header',
      desc: '',
      args: [],
    );
  }

  /// `Not downloaded · Required`
  String get img_tr_set_models_required_badge {
    return Intl.message(
      'Not downloaded · Required',
      name: 'img_tr_set_models_required_badge',
      desc: '',
      args: [],
    );
  }

  /// `Download failed`
  String get img_tr_set_models_failed_badge {
    return Intl.message(
      'Download failed',
      name: 'img_tr_set_models_failed_badge',
      desc: '',
      args: [],
    );
  }

  /// `Ready · ~127 MB`
  String get img_tr_set_models_ready_badge {
    return Intl.message(
      'Ready · ~127 MB',
      name: 'img_tr_set_models_ready_badge',
      desc: '',
      args: [],
    );
  }

  /// `On-device bubble detection & Japanese OCR models. Required before using System or Google Translate.`
  String get img_tr_set_models_desc {
    return Intl.message(
      'On-device bubble detection & Japanese OCR models. Required before using System or Google Translate.',
      name: 'img_tr_set_models_desc',
      desc: '',
      args: [],
    );
  }

  /// `Download Now`
  String get img_tr_set_models_download_now {
    return Intl.message(
      'Download Now',
      name: 'img_tr_set_models_download_now',
      desc: '',
      args: [],
    );
  }

  /// `Model Files & Licenses`
  String get img_tr_set_models_details {
    return Intl.message(
      'Model Files & Licenses',
      name: 'img_tr_set_models_details',
      desc: '',
      args: [],
    );
  }

  /// `Storage`
  String get img_tr_set_storage_header {
    return Intl.message(
      'Storage',
      name: 'img_tr_set_storage_header',
      desc: '',
      args: [],
    );
  }

  /// `Test Translation`
  String get img_tr_set_test_translate {
    return Intl.message(
      'Test Translation',
      name: 'img_tr_set_test_translate',
      desc: '',
      args: [],
    );
  }

  /// `Success: {text}`
  String img_tr_set_test_translate_ok(Object text) {
    return Intl.message(
      'Success: $text',
      name: 'img_tr_set_test_translate_ok',
      desc: '',
      args: [text],
    );
  }

  /// `Failed: {reason}`
  String img_tr_set_test_translate_fail(Object reason) {
    return Intl.message(
      'Failed: $reason',
      name: 'img_tr_set_test_translate_fail',
      desc: '',
      args: [reason],
    );
  }

  /// `Out-of-bubble Text`
  String get img_tr_set_free_text {
    return Intl.message(
      'Out-of-bubble Text',
      name: 'img_tr_set_free_text',
      desc: '',
      args: [],
    );
  }

  /// `Off`
  String get img_tr_set_free_text_off {
    return Intl.message(
      'Off',
      name: 'img_tr_set_free_text_off',
      desc: '',
      args: [],
    );
  }

  /// `Dialogue & narration`
  String get img_tr_set_free_text_dialogue {
    return Intl.message(
      'Dialogue & narration',
      name: 'img_tr_set_free_text_dialogue',
      desc: '',
      args: [],
    );
  }

  /// `All (incl. SFX)`
  String get img_tr_set_free_text_all {
    return Intl.message(
      'All (incl. SFX)',
      name: 'img_tr_set_free_text_all',
      desc: '',
      args: [],
    );
  }

  /// `Edit Translate API`
  String get img_tr_api_edit_title {
    return Intl.message(
      'Edit Translate API',
      name: 'img_tr_api_edit_title',
      desc: '',
      args: [],
    );
  }

  /// `Leave blank to keep existing`
  String get img_tr_api_key_keep_hint {
    return Intl.message(
      'Leave blank to keep existing',
      name: 'img_tr_api_key_keep_hint',
      desc: '',
      args: [],
    );
  }

  /// `Confirm before translating`
  String get img_tr_api_confirm_paid {
    return Intl.message(
      'Confirm before translating',
      name: 'img_tr_api_confirm_paid',
      desc: '',
      args: [],
    );
  }

  /// `When on, prompts once per gallery before translating with this paid source. When off, starts translating immediately.`
  String get img_tr_api_confirm_paid_desc {
    return Intl.message(
      'When on, prompts once per gallery before translating with this paid source. When off, starts translating immediately.',
      name: 'img_tr_api_confirm_paid_desc',
      desc: '',
      args: [],
    );
  }

  /// `Current default`
  String get img_tr_status_current_default {
    return Intl.message(
      'Current default',
      name: 'img_tr_status_current_default',
      desc: '',
      args: [],
    );
  }

  /// `Default: {source} · {tier}`
  String img_tr_menu_default_source_subtitle(Object source, Object tier) {
    return Intl.message(
      'Default: $source · $tier',
      name: 'img_tr_menu_default_source_subtitle',
      desc: '',
      args: [source, tier],
    );
  }

  /// `Translate with paid source "{source}" (~{cost}/page)?`
  String img_tr_notice_confirm_paid_enable(Object source, Object cost) {
    return Intl.message(
      'Translate with paid source "$source" (~$cost/page)?',
      name: 'img_tr_notice_confirm_paid_enable',
      desc: '',
      args: [source, cost],
    );
  }

  /// `Translate with paid source "{source}"?`
  String img_tr_notice_confirm_paid_enable_unknown(Object source) {
    return Intl.message(
      'Translate with paid source "$source"?',
      name: 'img_tr_notice_confirm_paid_enable_unknown',
      desc: '',
      args: [source],
    );
  }

  /// `Continue`
  String get img_tr_notice_continue_translate {
    return Intl.message(
      'Continue',
      name: 'img_tr_notice_continue_translate',
      desc: '',
      args: [],
    );
  }

  /// `Use {source}`
  String img_tr_notice_use_free_source(Object source) {
    return Intl.message(
      'Use $source',
      name: 'img_tr_notice_use_free_source',
      desc: '',
      args: [source],
    );
  }

  /// `Model`
  String get img_tr_bili_model {
    return Intl.message('Model', name: 'img_tr_bili_model', desc: '', args: []);
  }

  /// `Index-Translate-9B (Recommended · Faster)`
  String get img_tr_bili_model_9b {
    return Intl.message(
      'Index-Translate-9B (Recommended · Faster)',
      name: 'img_tr_bili_model_9b',
      desc: '',
      args: [],
    );
  }

  /// `Index-Translate-35B-A3B (Larger · Occasional 504)`
  String get img_tr_bili_model_35b {
    return Intl.message(
      'Index-Translate-35B-A3B (Larger · Occasional 504)',
      name: 'img_tr_bili_model_35b',
      desc: '',
      args: [],
    );
  }

  /// `Bilibili official free public translation API (no key required). Sends OCR text only and never uploads original images. Experimental service with no SLA; switch or fall back to Google or System Translate if rate-limited or experiencing 504 errors.`
  String get img_tr_bili_footer {
    return Intl.message(
      'Bilibili official free public translation API (no key required). Sends OCR text only and never uploads original images. Experimental service with no SLA; switch or fall back to Google or System Translate if rate-limited or experiencing 504 errors.',
      name: 'img_tr_bili_footer',
      desc: '',
      args: [],
    );
  }

  /// `Optional for local / LAN endpoints`
  String get img_tr_api_key_optional_local_hint {
    return Intl.message(
      'Optional for local / LAN endpoints',
      name: 'img_tr_api_key_optional_local_hint',
      desc: '',
      args: [],
    );
  }

  /// `Annual Reading Report`
  String get annual_report_title {
    return Intl.message(
      'Annual Reading Report',
      name: 'annual_report_title',
      desc: '',
      args: [],
    );
  }

  /// `Revisit your yearly gallery journey and favorites`
  String get annual_report_subtitle {
    return Intl.message(
      'Revisit your yearly gallery journey and favorites',
      name: 'annual_report_subtitle',
      desc: '',
      args: [],
    );
  }

  /// `{year} Archive`
  String annual_report_year_archive(Object year) {
    return Intl.message(
      '$year Archive',
      name: 'annual_report_year_archive',
      desc: '',
      args: [year],
    );
  }

  /// `Select Report Year`
  String get annual_report_select_year {
    return Intl.message(
      'Select Report Year',
      name: 'annual_report_select_year',
      desc: '',
      args: [],
    );
  }

  /// `Preparing your {year} annual archive…`
  String annual_report_loading(Object year) {
    return Intl.message(
      'Preparing your $year annual archive…',
      name: 'annual_report_loading',
      desc: '',
      args: [year],
    );
  }

  /// `Retry`
  String get annual_report_retry {
    return Intl.message(
      'Retry',
      name: 'annual_report_retry',
      desc: '',
      args: [],
    );
  }

  /// `Appearance & Motion`
  String get annual_report_appearance {
    return Intl.message(
      'Appearance & Motion',
      name: 'annual_report_appearance',
      desc: '',
      args: [],
    );
  }

  /// `Theme`
  String get annual_report_theme {
    return Intl.message(
      'Theme',
      name: 'annual_report_theme',
      desc: '',
      args: [],
    );
  }

  /// `3D Page Motion`
  String get annual_report_motion {
    return Intl.message(
      '3D Page Motion',
      name: 'annual_report_motion',
      desc: '',
      args: [],
    );
  }

  /// `Privacy Shield`
  String get annual_report_privacy {
    return Intl.message(
      'Privacy Shield',
      name: 'annual_report_privacy',
      desc: '',
      args: [],
    );
  }

  /// `Full Explicit`
  String get annual_report_privacy_normal {
    return Intl.message(
      'Full Explicit',
      name: 'annual_report_privacy_normal',
      desc: '',
      args: [],
    );
  }

  /// `Soft Blur`
  String get annual_report_privacy_soft {
    return Intl.message(
      'Soft Blur',
      name: 'annual_report_privacy_soft',
      desc: '',
      args: [],
    );
  }

  /// `Safe Share`
  String get annual_report_privacy_strict {
    return Intl.message(
      'Safe Share',
      name: 'annual_report_privacy_strict',
      desc: '',
      args: [],
    );
  }

  /// `Full`
  String get annual_report_privacy_short_normal {
    return Intl.message(
      'Full',
      name: 'annual_report_privacy_short_normal',
      desc: '',
      args: [],
    );
  }

  /// `Blur`
  String get annual_report_privacy_short_soft {
    return Intl.message(
      'Blur',
      name: 'annual_report_privacy_short_soft',
      desc: '',
      args: [],
    );
  }

  /// `Safe`
  String get annual_report_privacy_short_strict {
    return Intl.message(
      'Safe',
      name: 'annual_report_privacy_short_strict',
      desc: '',
      args: [],
    );
  }

  /// `Save Card`
  String get annual_report_export_certificate {
    return Intl.message(
      'Save Card',
      name: 'annual_report_export_certificate',
      desc: '',
      args: [],
    );
  }

  /// `Export Wide Board`
  String get annual_report_export_wide {
    return Intl.message(
      'Export Wide Board',
      name: 'annual_report_export_wide',
      desc: '',
      args: [],
    );
  }

  /// `Export Long Sheet`
  String get annual_report_export_long {
    return Intl.message(
      'Export Long Sheet',
      name: 'annual_report_export_long',
      desc: '',
      args: [],
    );
  }

  /// `Share Image`
  String get annual_report_share {
    return Intl.message(
      'Share Image',
      name: 'annual_report_share',
      desc: '',
      args: [],
    );
  }

  /// `Rendering high-res PNG…`
  String get annual_report_exporting {
    return Intl.message(
      'Rendering high-res PNG…',
      name: 'annual_report_exporting',
      desc: '',
      args: [],
    );
  }

  /// `Saved to Photos`
  String get annual_report_export_saved_gallery {
    return Intl.message(
      'Saved to Photos',
      name: 'annual_report_export_saved_gallery',
      desc: '',
      args: [],
    );
  }

  /// `Saved to: {path}`
  String annual_report_export_saved_path(Object path) {
    return Intl.message(
      'Saved to: $path',
      name: 'annual_report_export_saved_path',
      desc: '',
      args: [path],
    );
  }

  /// `Photo library permission denied. Please enable it in Settings.`
  String get annual_report_export_permission_denied {
    return Intl.message(
      'Photo library permission denied. Please enable it in Settings.',
      name: 'annual_report_export_permission_denied',
      desc: '',
      args: [],
    );
  }

  /// `Failed to export image. Please try again.`
  String get annual_report_export_failed {
    return Intl.message(
      'Failed to export image. Please try again.',
      name: 'annual_report_export_failed',
      desc: '',
      args: [],
    );
  }

  /// `No reading records found for {year}`
  String annual_report_empty_title(Object year) {
    return Intl.message(
      'No reading records found for $year',
      name: 'annual_report_empty_title',
      desc: '',
      args: [year],
    );
  }

  /// `View Full Year Summary →`
  String get annual_report_view_full_summary {
    return Intl.message(
      'View Full Year Summary →',
      name: 'annual_report_view_full_summary',
      desc: '',
      args: [],
    );
  }

  /// `Back to Cover`
  String get annual_report_replay {
    return Intl.message(
      'Back to Cover',
      name: 'annual_report_replay',
      desc: '',
      args: [],
    );
  }

  /// `Your {year} Annual Reading Zine is Ready`
  String annual_report_invite_title(Object year) {
    return Intl.message(
      'Your $year Annual Reading Zine is Ready',
      name: 'annual_report_invite_title',
      desc: '',
      args: [year],
    );
  }

  /// `{count} reading memories archived — tap to open`
  String annual_report_invite_subtitle(Object count) {
    return Intl.message(
      '$count reading memories archived — tap to open',
      name: 'annual_report_invite_subtitle',
      desc: '',
      args: [count],
    );
  }

  /// `Open`
  String get annual_report_invite_open {
    return Intl.message(
      'Open',
      name: 'annual_report_invite_open',
      desc: '',
      args: [],
    );
  }

  /// `{year} Annual Reading Zine · Archive`
  String annual_report_history_banner_title(Object year) {
    return Intl.message(
      '$year Annual Reading Zine · Archive',
      name: 'annual_report_history_banner_title',
      desc: '',
      args: [year],
    );
  }

  /// `Explore midnight rhythms, top artists & signature tags`
  String get annual_report_history_banner_subtitle {
    return Intl.message(
      'Explore midnight rhythms, top artists & signature tags',
      name: 'annual_report_history_banner_subtitle',
      desc: '',
      args: [],
    );
  }

  /// `Open Zine →`
  String get annual_report_history_banner_cta {
    return Intl.message(
      'Open Zine →',
      name: 'annual_report_history_banner_cta',
      desc: '',
      args: [],
    );
  }
}

class AppLocalizationDelegate extends LocalizationsDelegate<L10n> {
  const AppLocalizationDelegate();

  List<Locale> get supportedLocales {
    return const <Locale>[
      Locale.fromSubtags(languageCode: 'en'),
      Locale.fromSubtags(languageCode: 'ja'),
      Locale.fromSubtags(languageCode: 'ko', countryCode: 'KR'),
      Locale.fromSubtags(languageCode: 'ru'),
      Locale.fromSubtags(languageCode: 'zh', countryCode: 'CN'),
      Locale.fromSubtags(languageCode: 'zh', countryCode: 'TW'),
    ];
  }

  @override
  bool isSupported(Locale locale) => _isSupported(locale);
  @override
  Future<L10n> load(Locale locale) => L10n.load(locale);
  @override
  bool shouldReload(AppLocalizationDelegate old) => false;

  bool _isSupported(Locale locale) {
    for (var supportedLocale in supportedLocales) {
      if (supportedLocale.languageCode == locale.languageCode) {
        return true;
      }
    }
    return false;
  }
}
