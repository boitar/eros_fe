import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:eros_fe/adaptive/browse_layout.dart';
import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/controller/update_controller.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/model/app_version_info.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/layout_service.dart';
import 'package:eros_fe/common/service/release_installer.dart';
import 'package:eros_fe/extension.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/user.dart';
import 'package:eros_fe/network/app_dio/app_dio.dart';
import 'package:eros_fe/network/app_dio/redirect_aware_native_adapter.dart';
import 'package:eros_fe/network/dio_interceptor/eh_cookie_interceptor/eh_cookie_interceptor.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/pages/setting/about_page.dart';
import 'package:eros_fe/pages/tab/controller/setting_controller.dart';
import 'package:eros_fe/pages/tab/view/setting_page.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/store/hive/hive.dart';
import 'package:eros_fe/widget/auth_expiry_top_banner.dart';
import 'package:eros_fe/widget/eh_svg_icon.dart';
import 'package:eros_fe/widget/top_banner_queue.dart';
import 'package:eros_fe/widget/update_release_sheet.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:hive/hive.dart';
// `http` is provided transitively by `native_dio_adapter`.
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import 'support/waterfall_fixture.dart';

Widget _wrapApp(
  Widget child, {
  Locale locale = const Locale('zh', 'CN'),
  Brightness brightness = Brightness.dark,
  Size size = const Size(420, 844),
  EdgeInsets padding = EdgeInsets.zero,
}) {
  return CupertinoApp(
    locale: locale,
    theme: CupertinoThemeData(brightness: brightness),
    supportedLocales: L10n.delegate.supportedLocales,
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      L10n.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    home: MediaQuery(
      data: MediaQueryData(size: size, padding: padding, viewPadding: padding),
      child: child,
    ),
  );
}

void main() {
  setUp(() {
    registerWaterfallFixture();
    Global.packageInfo = PackageInfo(
      appName: 'Eros-FE',
      packageName: 'cn.honjow.fehv',
      version: '1.12.0',
      buildNumber: '584',
    );
  });

  tearDown(() {
    AppVersionInfo.debugOverride = null;
    PlatformCapabilities.debugHostPlatformOverride = null;
    Get.reset();
  });

  group('AppSemVer & AppVersionInfo', () {
    test('compares stable and pre-release versions by SemVer 2.0.0 rules', () {
      expect(
        AppSemVer.compareStrings('1.12.0-nightly.4', '1.12.0-nightly.5'),
        lessThan(0),
      );
      expect(
        AppSemVer.compareStrings('1.12.0-nightly.4', '1.12.0-nightly.10'),
        lessThan(0),
      );
      expect(
        AppSemVer.compareStrings('1.12.0-nightly.9', '1.12.0'),
        lessThan(0),
      );
      expect(AppSemVer.compareStrings('1.12.0', '1.12.1'), lessThan(0));
      expect(AppSemVer.compareStrings('v1.12.0+580', '1.12.0+590'), 0);
      expect(
        AppSemVer.compareStrings('1.12.0-beta.2', '1.12.0-rc.1'),
        lessThan(0),
      );
      expect(
        AppSemVer.compareStrings('1.12.0-nightly', '1.12.0-nightly.1'),
        lessThan(0),
      );
      // Strict SemVer 2.0.0 rejects whitespace, missing patch, empty segments, and leading zeros.
      expect(AppSemVer.tryParse(' 1.12.0'), isNull);
      expect(AppSemVer.tryParse('1.12.0 '), isNull);
      expect(AppSemVer.tryParse('\t1.12.0\n'), isNull);
      expect(AppSemVer.tryParse('1.12'), isNull);
      expect(AppSemVer.tryParse('01.12.0'), isNull);
      expect(AppSemVer.tryParse('1.12.0-'), isNull);
      expect(AppSemVer.tryParse('1.12.0-nightly..1'), isNull);
      expect(AppSemVer.tryParse('1.12.0-nightly.04'), isNull);
      expect(AppSemVer.tryParse('1.12.0-0'), isNotNull);
      // ASCII lexical order for non-numeric identifiers (uppercase < lowercase).
      expect(
        AppSemVer.tryParse('1.12.0-Beta.1')!
            .compareTo(AppSemVer.tryParse('1.12.0-beta.1')!),
        lessThan(0),
      );
      // Arbitrary-length numeric pre-release identifiers compare numerically
      // without 64-bit integer overflow or lexical fallback.
      expect(
        AppSemVer.tryParse('1.0.0-999999999999999999999')!
            .compareTo(AppSemVer.tryParse('1.0.0-1000000000000000000000')!),
        lessThan(0),
      );
      expect(
        AppSemVer.tryParse('1.0.0-999999999999999999998')!
            .compareTo(AppSemVer.tryParse('1.0.0-999999999999999999999')!),
        lessThan(0),
      );
      // Oversized numeric identifiers still have lower precedence than
      // non-numeric identifiers (even those starting with `-`, ASCII 45 < `1`).
      expect(
        AppSemVer.tryParse('1.0.0-1000000000000000000000')!
            .compareTo(AppSemVer.tryParse('1.0.0--alpha')!),
        lessThan(0),
      );
    });

    test('validates GitHub release URLs and external Markdown links strictly', () {
      expect(
        sanitizeReleaseHtmlUrl(
          'https://github.com/boitar/eros_fe/releases/tag/v1.12.1',
        ),
        'https://github.com/boitar/eros_fe/releases/tag/v1.12.1',
      );
      expect(
        sanitizeReleaseHtmlUrl('http://github.com/boitar/eros_fe/releases/tag/v1.12.1'),
        kGithubReleasesPageUrl,
      );
      expect(
        sanitizeReleaseHtmlUrl('https://evil.example/boitar/eros_fe/releases/tag/v1.12.1'),
        kGithubReleasesPageUrl,
      );
      expect(
        sanitizeReleaseHtmlUrl('https://github.com/other/repo/releases/tag/v1.12.1'),
        kGithubReleasesPageUrl,
      );
      expect(
        sanitizeReleaseHtmlUrl('javascript:alert(1)'),
        kGithubReleasesPageUrl,
      );

      expect(isAllowedExternalHttpUrl('https://github.com/boitar/eros_fe'), isTrue);
      expect(isAllowedExternalHttpUrl('http://example.com/changelog'), isTrue);
      expect(isAllowedExternalHttpUrl('javascript:alert(1)'), isFalse);
      expect(isAllowedExternalHttpUrl('file:///etc/passwd'), isFalse);
      expect(isAllowedExternalHttpUrl('tel:+123456'), isFalse);
      expect(isAllowedExternalHttpUrl('not a url'), isFalse);
    });

    test('resolves compile-time defines and falls back to PackageInfo', () {
      final nightly = AppVersionInfo.fromSources(
        envDisplayVersion: '1.12.0-nightly.4',
        envChannel: 'nightly',
        envCommitSha: 'a1b2c3d4e',
        envBuildDate: '20261130',
        packageVersion: '1.12.0',
        packageBuildNumber: '584',
      );
      expect(nightly.displayVersion, '1.12.0-nightly.4');
      expect(nightly.channel, AppReleaseChannel.nightly);
      expect(nightly.shortCommitSha, 'a1b2c3d');
      expect(nightly.formattedBuildDate, '2026-11-30');
      expect(
        nightly.copyableSummary(platformLabel: 'iOS'),
        'Eros-FE 1.12.0-nightly.4 (584) · Nightly · a1b2c3d · 2026-11-30 · iOS',
      );

      final inferredNightly = AppVersionInfo.fromSources(
        envDisplayVersion: 'v1.12.0-nightly.7',
        packageVersion: '1.12.0',
        packageBuildNumber: '590',
      );
      expect(inferredNightly.displayVersion, '1.12.0-nightly.7');
      expect(inferredNightly.channel, AppReleaseChannel.nightly);

      final localDebugFallback = AppVersionInfo.fromSources(
        packageVersion: '1.11.2',
        packageBuildNumber: '571',
        isDebugMode: true,
      );
      expect(localDebugFallback.displayVersion, '1.11.2');
      expect(localDebugFallback.channel, AppReleaseChannel.dev);
      expect(localDebugFallback.shortCommitSha, isNull);
      expect(localDebugFallback.buildModeLabel, 'Debug');
    });
  });

  group('UpdateController', () {
    test('stable build checks /releases/latest and detects stable update', () async {
      final requestedUrls = <String>[];
      final ctrl = UpdateController(
        versionResolver: () => const AppVersionInfo(
          displayVersion: '1.12.0',
          buildNumber: '582',
          channel: AppReleaseChannel.stable,
        ),
        fetchLatestRelease: (url) async {
          requestedUrls.add(url);
          return <String, dynamic>{
            'tag_name': 'v1.12.1',
            'name': 'Eros-FE v1.12.1',
            'body': '## Fixes\n- Fixed update flow',
            'html_url': 'https://github.com/boitar/eros_fe/releases/tag/v1.12.1',
            'prerelease': false,
            'draft': false,
            'published_at': '2026-11-30T10:00:00Z',
          };
        },
        fetchReleaseList: (url) async => const <dynamic>[],
      );

      expect(ctrl.receiveNightlyUpdates, isFalse);
      final state = await ctrl.checkUpdate();
      expect(requestedUrls, <String>[kGithubLatestReleaseApiUrl]);
      expect(state, UpdateCheckState.updateAvailable);
      expect(ctrl.hasUpdate, isTrue);
      expect(ctrl.hasUnignoredUpdate, isTrue);
      expect(ctrl.latestRelease.value?.version, '1.12.1');
      expect(ctrl.latestRelease.value?.isPrerelease, isFalse);
    });

    test('nightly build follows nightly + stable and selects highest SemVer', () async {
      final requestedListUrls = <String>[];
      final ctrl = UpdateController(
        versionResolver: () => const AppVersionInfo(
          displayVersion: '1.12.0-nightly.4',
          buildNumber: '584',
          channel: AppReleaseChannel.nightly,
        ),
        fetchLatestRelease: (_) async => throw StateError('should not call latest'),
        fetchReleaseList: (url) async {
          requestedListUrls.add(url);
          return <Map<String, dynamic>>[
            <String, dynamic>{
              'tag_name': 'v1.12.0-nightly.6',
              'draft': true,
              'prerelease': true,
              'body': 'Draft should be skipped',
            },
            <String, dynamic>{
              'tag_name': 'v1.12.0-nightly.5',
              'draft': false,
              'prerelease': true,
              'body': '- Nightly 5 changes',
              'html_url':
                  'https://github.com/boitar/eros_fe/releases/tag/v1.12.0-nightly.5',
              'published_at': '2026-11-30T08:00:00Z',
            },
            <String, dynamic>{
              'tag_name': 'v1.11.9',
              'draft': false,
              'prerelease': false,
              'body': '- Older stable',
            },
          ];
        },
      );

      expect(ctrl.receiveNightlyUpdates, isTrue);
      final state = await ctrl.checkUpdate();
      expect(requestedListUrls, <String>[kGithubReleasesListApiUrl]);
      expect(state, UpdateCheckState.updateAvailable);
      expect(ctrl.latestRelease.value?.version, '1.12.0-nightly.5');
      expect(ctrl.latestRelease.value?.isPrerelease, isTrue);
    });

    test('recovers cleanly on network error and never stays stuck checking', () async {
      var fail = true;
      final ctrl = UpdateController(
        versionResolver: () => const AppVersionInfo(
          displayVersion: '1.12.0',
          buildNumber: '582',
          channel: AppReleaseChannel.stable,
        ),
        fetchLatestRelease: (_) async {
          if (fail) {
            throw Exception('SocketException: offline');
          }
          return <String, dynamic>{
            'tag_name': 'v1.12.0',
            'prerelease': false,
            'draft': false,
          };
        },
        fetchReleaseList: (_) async => const <dynamic>[],
      );

      final first = await ctrl.checkUpdate();
      expect(first, UpdateCheckState.error);
      expect(ctrl.isChecking, isFalse);
      expect(ctrl.errorMessage.value, isNotNull);

      fail = false;
      final second = await ctrl.checkUpdate(force: true);
      expect(second, UpdateCheckState.upToDate);
      expect(ctrl.hasUpdate, isFalse);
      expect(ctrl.errorMessage.value, isNull);
    });

    test('supports ignoring release, unignoring, and 24h banner cooldown', () async {
      var now = DateTime.utc(2026, 11, 30, 12, 0);
      final ctrl = UpdateController(
        versionResolver: () => const AppVersionInfo(
          displayVersion: '1.12.0',
          buildNumber: '582',
          channel: AppReleaseChannel.stable,
        ),
        clock: () => now,
      );
      const release = UpdateReleaseInfo(
        tagName: 'v1.12.1',
        version: '1.12.1',
        name: 'Eros-FE v1.12.1',
        body: 'Notes',
        htmlUrl: 'https://github.com/boitar/eros_fe/releases/tag/v1.12.1',
        isPrerelease: false,
      );
      ctrl.setDebugState(
        state: UpdateCheckState.updateAvailable,
        release: release,
      );

      expect(ctrl.hasUnignoredUpdate, isTrue);
      expect(ctrl.shouldShowTopBanner(), isTrue);

      ctrl.ignoreRelease(release);
      expect(ctrl.isCurrentUpdateIgnored, isTrue);
      expect(ctrl.hasUnignoredUpdate, isFalse);
      expect(ctrl.shouldShowTopBanner(), isFalse);

      // A newer release automatically resurfaces badge & banner.
      const newer = UpdateReleaseInfo(
        tagName: 'v1.12.2',
        version: '1.12.2',
        name: 'Eros-FE v1.12.2',
        body: 'Notes 2',
        htmlUrl: 'https://github.com/boitar/eros_fe/releases/tag/v1.12.2',
        isPrerelease: false,
      );
      ctrl.setDebugState(
        state: UpdateCheckState.updateAvailable,
        release: newer,
      );
      expect(ctrl.hasUnignoredUpdate, isTrue);
      expect(ctrl.shouldShowTopBanner(), isTrue);

      // Scheme A 24h cooldown on swipe/auto-hide without ignoring the version.
      ctrl.silenceBannerForCooldown(newer.tagName);
      expect(ctrl.hasUnignoredUpdate, isTrue);
      expect(ctrl.shouldShowTopBanner(), isFalse);

      // Simulate a fresh controller session 23h later (still silenced) vs 24h later.
      final freshBefore24h = UpdateController(
        versionResolver: () => const AppVersionInfo(
          displayVersion: '1.12.0',
          buildNumber: '582',
          channel: AppReleaseChannel.stable,
        ),
        clock: () => now.add(const Duration(hours: 23)),
      );
      freshBefore24h.setDebugState(
        state: UpdateCheckState.updateAvailable,
        release: newer,
      );
      expect(freshBefore24h.shouldShowTopBanner(), isFalse);

      final freshAfter24h = UpdateController(
        versionResolver: () => const AppVersionInfo(
          displayVersion: '1.12.0',
          buildNumber: '582',
          channel: AppReleaseChannel.stable,
        ),
        clock: () => now.add(const Duration(hours: 24, minutes: 1)),
      );
      freshAfter24h.setDebugState(
        state: UpdateCheckState.updateAvailable,
        release: newer,
      );
      expect(freshAfter24h.shouldShowTopBanner(), isTrue);
    });

    test('channel switch discards stale in-flight response', () async {
      final slowStable = Completer<Map<dynamic, dynamic>>();
      final ctrl = UpdateController(
        versionResolver: () => const AppVersionInfo(
          displayVersion: '1.12.0',
          buildNumber: '582',
          channel: AppReleaseChannel.stable,
        ),
        fetchLatestRelease: (_) => slowStable.future,
        fetchReleaseList: (_) async => <Map<String, dynamic>>[
          <String, dynamic>{
            'tag_name': 'v1.12.1-nightly.1',
            'prerelease': true,
            'draft': false,
          },
        ],
      );

      final firstFuture = ctrl.checkUpdate();
      final switchedState = await ctrl.setReceiveNightlyUpdates(true);
      expect(switchedState, UpdateCheckState.updateAvailable);
      expect(ctrl.latestRelease.value?.version, '1.12.1-nightly.1');

      slowStable.complete(<String, dynamic>{
        'tag_name': 'v1.12.0',
        'prerelease': false,
        'draft': false,
      });
      await firstFuture;
      // Newer channel check must win over stale stable response.
      expect(ctrl.latestRelease.value?.version, '1.12.1-nightly.1');
    });
  });

  group('AboutPage, UpdateReleaseSheet & SettingTab UI', () {
    for (final host in [
      TargetPlatform.android,
      TargetPlatform.macOS,
      TargetPlatform.windows,
    ]) {
      testWidgets('$host release sheet retries and resumes the staged update', (
        tester,
      ) async {
        PlatformCapabilities.debugHostPlatformOverride = host;
        final ctrl = UpdateController();
        final release = UpdateReleaseInfo.tryFromJson({
          'tag_name': 'v2.0.1',
          'assets': [
            {'name': 'test-package'},
            {'name': '../other'},
          ],
        })!;
        final sheet = UpdateReleaseSheet(release: release, controller: ctrl);
        final primary = find.byKey(
          const ValueKey('update-sheet-download-button'),
        );
        final later = find.byKey(const ValueKey('update-sheet-later-button'));
        final gate = Completer<void>();
        final calls = <MethodCall>[];
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(ReleaseInstaller.channel, (
          call,
        ) async {
          calls.add(call);
          if (calls.length == 1) {
            throw PlatformException(code: 'network', message: 'Offline');
          }
          if (call.method == 'download') {
            await gate.future;
          }
          return null;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(
            ReleaseInstaller.channel,
            null,
          ),
        );
        await tester.pumpWidget(_wrapApp(sheet));
        await tester.tap(primary);
        await tester.pump();
        expect(find.text('Offline'), findsOneWidget);
        await tester.tap(primary);
        await tester.pump();
        expect(calls.last.arguments, {
          'requestId': 2,
          'tag': 'v2.0.1',
          'version': '2.0.1',
          'prerelease': false,
          'assets': ['test-package'],
        });
        Future<void> progress(int id, double value) =>
            messenger.handlePlatformMessage(
              ReleaseInstaller.channel.name,
              const StandardMethodCodec().encodeMethodCall(
                MethodCall('progress', {'requestId': id, 'fraction': value}),
              ),
              (_) {},
            );
        await progress(2, 0.25);
        await progress(1, 0.75);
        await tester.pump();
        expect(find.textContaining('25%'), findsOneWidget);
        expect(tester.widget<CupertinoButton>(primary).onPressed, isNull);
        await tester.pumpWidget(_wrapApp(const SizedBox()));
        gate.complete();
        await tester.pump();
        await tester.pumpWidget(_wrapApp(sheet));
        if (host != TargetPlatform.android) {
          await tester.tap(later);
          await tester.pump();
          expect(calls.last.arguments['restart'], 'later');
          expect(find.text('退出应用时将安装更新。'), findsOneWidget);
        }
        await tester.tap(primary);
        await tester.pump();
        expect(calls.last.method, 'install');
        expect(calls.last.arguments, {
          'requestId': 2,
          'tag': 'v2.0.1',
          'restart': host == TargetPlatform.android ? 'installer' : 'now',
        });
      });
    }

    testWidgets('install retry reuses staging until native reports it missing', (tester) async {
      PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.android;
      final ctrl = UpdateController();
      final release = UpdateReleaseInfo.tryFromJson({'tag_name': 'v2.0.1'})!;
      final methods = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(ReleaseInstaller.channel, (call) async {
        methods.add(call.method);
        if (methods.length == 2) {
          throw PlatformException(code: 'permission', message: 'Permission required');
        }
        if (methods.length == 3) {
          throw PlatformException(code: 'not_staged', message: 'Download again');
        }
        if (methods.length == 4) {
          throw PlatformException(code: 'unavailable');
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(ReleaseInstaller.channel, null));
      await tester.pumpWidget(_wrapApp(UpdateReleaseSheet(release: release, controller: ctrl)));
      final primary = find.byKey(const ValueKey('update-sheet-download-button'));
      Future<void> tapPrimary() async {
        await tester.tap(primary);
        await tester.pump();
      }
      await tapPrimary();
      await tapPrimary();
      expect(find.text('Permission required'), findsOneWidget);
      await tapPrimary();
      expect(find.text('Download again'), findsOneWidget);
      await tapPrimary();
      expect(methods, ['download', 'install', 'install', 'download']);
      expect(find.text('请前往 GitHub 下载此版本并手动更新。'), findsOneWidget);
    });

    testWidgets(
      'AboutPage displays identity card, copies summary, meets 44pt targets, and opens UpdateReleaseSheet',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        String? copiedClipboard;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedClipboard = (call.arguments as Map)['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        final launchedUrls = <String>[];
        final ctrl = UpdateController(
          versionResolver: () => const AppVersionInfo(
            displayVersion: '1.12.0-nightly.4',
            buildNumber: '584',
            channel: AppReleaseChannel.nightly,
            commitSha: 'a1b2c3d4e',
            buildDate: '20261129',
          ),
          fetchLatestRelease: (_) async => <String, dynamic>{
            'tag_name': 'v1.12.0',
            'prerelease': false,
            'draft': false,
          },
          fetchReleaseList: (_) async => <Map<String, dynamic>>[
            <String, dynamic>{
              'tag_name': 'v1.12.0-nightly.5',
              'prerelease': true,
              'draft': false,
              'body': '## Nightly 5\n- Added `AppVersionInfo`',
              'html_url':
                  'https://github.com/boitar/eros_fe/releases/tag/v1.12.0-nightly.5',
              'published_at': '2026-11-30T09:00:00Z',
            },
          ],
        );
        ctrl.setDebugState(
          state: UpdateCheckState.updateAvailable,
          release: UpdateReleaseInfo(
            tagName: 'v1.12.0-nightly.5',
            version: '1.12.0-nightly.5',
            name: 'Eros-FE v1.12.0-nightly.5',
            body: '## Nightly 5\n- Added `AppVersionInfo`',
            htmlUrl:
                'https://github.com/boitar/eros_fe/releases/tag/v1.12.0-nightly.5',
            isPrerelease: true,
            publishedAt: DateTime.utc(2026, 11, 30),
          ),
        );
        Get.put<UpdateController>(ctrl);

        await tester.pumpWidget(
          _wrapApp(
            AboutPage(
              controller: ctrl,
              urlLauncher: (url) async {
                launchedUrls.add(url);
                return true;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(EhFeAppLogo), findsOneWidget);
        expect(find.text('v1.12.0-nightly.4'), findsOneWidget);
        expect(find.text('Build 584'), findsOneWidget);
        expect(find.text('a1b2c3d'), findsOneWidget);
        expect(find.text('2026-11-29'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('about-update-status-dot')),
          findsOneWidget,
        );

        // Verify >= 44pt tap targets on copy button & nightly switch container.
        final copySize = tester.getSize(
          find.byKey(const ValueKey<String>('about-copy-version-button')),
        );
        expect(copySize.width, greaterThanOrEqualTo(44));
        expect(copySize.height, greaterThanOrEqualTo(44));

        await tester.tap(
          find.byKey(const ValueKey<String>('about-copy-version-button')),
        );
        await tester.pump();
        expect(find.text('已复制'), findsOneWidget);
        expect(
          copiedClipboard,
          contains('Eros-FE 1.12.0-nightly.4 (584)'),
        );
        expect(copiedClipboard, contains('a1b2c3d'));

        // Open UpdateReleaseSheet by tapping the update status row.
        await tester.tap(
          find.byKey(const ValueKey<String>('about-update-status-row')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('update-release-sheet')),
          findsOneWidget,
        );
        expect(find.text('1.12.0-nightly.5'), findsOneWidget);

        // Verify primary & secondary button heights >= 44pt.
        expect(
          tester
              .getSize(
                find.byKey(
                  const ValueKey<String>('update-sheet-download-button'),
                ),
              )
              .height,
          greaterThanOrEqualTo(44),
        );
        expect(
          tester
              .getSize(
                find.byKey(
                  const ValueKey<String>('update-sheet-ignore-button'),
                ),
              )
              .height,
          greaterThanOrEqualTo(44),
        );

        // Ignore this version -> dismisses sheet & clears red dot.
        await tester.tap(
          find.byKey(const ValueKey<String>('update-sheet-ignore-button')),
        );
        await tester.pumpAndSettle();
        expect(ctrl.isCurrentUpdateIgnored, isTrue);
        expect(
          find.byKey(const ValueKey<String>('about-update-status-dot')),
          findsNothing,
        );

        // Reopen ignored update -> tap download button launches GitHub Release.
        await tester.tap(
          find.byKey(const ValueKey<String>('about-update-status-row')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('update-sheet-download-button')),
        );
        await tester.pumpAndSettle();
        expect(launchedUrls, <String>[
          'https://github.com/boitar/eros_fe/releases/tag/v1.12.0-nightly.5',
        ]);

        // Advance past the 1800ms copy feedback timer cleanly.
        await tester.pump(const Duration(seconds: 2));
      },
    );

    testWidgets(
      'AboutPage handles offline error retry and Nightly channel toggle switch',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        var shouldFail = true;
        final ctrl = UpdateController(
          versionResolver: () => const AppVersionInfo(
            displayVersion: '1.12.0',
            buildNumber: '582',
            channel: AppReleaseChannel.stable,
          ),
          fetchLatestRelease: (_) async {
            if (shouldFail) {
              throw Exception('network down');
            }
            return <String, dynamic>{
              'tag_name': 'v1.12.0',
              'prerelease': false,
              'draft': false,
            };
          },
          fetchReleaseList: (_) async => <Map<String, dynamic>>[
            <String, dynamic>{
              'tag_name': 'v1.12.1-nightly.1',
              'prerelease': true,
              'draft': false,
              'body': '- Preview build',
            },
          ],
        );
        ctrl.setDebugState(
          state: UpdateCheckState.error,
          hasUpdate: false,
          error: 'network down',
        );
        Get.put<UpdateController>(ctrl);

        await tester.pumpWidget(_wrapApp(AboutPage(controller: ctrl)));
        await tester.pumpAndSettle();

        expect(find.text('检查更新失败'), findsOneWidget);
        expect(find.text('重试'), findsOneWidget);

        shouldFail = false;
        await tester.tap(
          find.byKey(const ValueKey<String>('about-update-status-row')),
        );
        await tester.pumpAndSettle();
        expect(find.text('已是最新版本'), findsOneWidget);

        // Toggle Nightly updates ON -> fetches prerelease list and discovers Nightly.
        await tester.tap(
          find.byKey(const ValueKey<String>('about-nightly-switch')),
        );
        await tester.pumpAndSettle();
        expect(ctrl.receiveNightlyUpdates, isTrue);
        expect(ctrl.hasUnignoredUpdate, isTrue);
        expect(find.text('发现新版本 1.12.1-nightly.1'), findsOneWidget);
      },
    );

    testWidgets(
      'SettingTab shows Scheme A red-dot update badge in single & split views and hides it once ignored',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        Get.put<LayoutServices>(_StubLayout());
        Get.put(SettingViewController());

        final ctrl = UpdateController(
          versionResolver: () => const AppVersionInfo(
            displayVersion: '1.12.0',
            buildNumber: '582',
            channel: AppReleaseChannel.stable,
          ),
        );
        const release = UpdateReleaseInfo(
          tagName: 'v1.12.1',
          version: '1.12.1',
          name: 'Eros-FE v1.12.1',
          body: 'Changelog',
          htmlUrl: 'https://github.com/boitar/eros_fe/releases/tag/v1.12.1',
          isPrerelease: false,
        );
        ctrl.setDebugState(
          state: UpdateCheckState.updateAvailable,
          release: release,
        );
        Get.put<UpdateController>(ctrl);

        await tester.pumpWidget(
          _wrapApp(
            const BrowsePaneScope(split: true, child: SettingTab()),
            size: const Size(951, 669),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('app-update-badge')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('app-update-badge-dot')),
          findsOneWidget,
        );

        ctrl.ignoreRelease(release);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('app-update-badge')),
          findsNothing,
        );
        expect(find.text('1.12.0'), findsOneWidget);
      },
    );
  });

  group('TopBannerQueue app update banner & iPhone Duo fold avoidance', () {
    testWidgets(
      'startup silent check enqueues top banner and tapping it opens UpdateReleaseSheet',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        final queue = TopBannerQueue();
        final ctrl = UpdateController(
          versionResolver: () => const AppVersionInfo(
            displayVersion: '1.12.0',
            buildNumber: '582',
            channel: AppReleaseChannel.stable,
          ),
          fetchLatestRelease: (_) async => <String, dynamic>{
            'tag_name': 'v1.12.1',
            'name': 'Eros-FE v1.12.1',
            'body': '- Fresh release notes',
            'html_url': 'https://github.com/boitar/eros_fe/releases/tag/v1.12.1',
            'prerelease': false,
            'draft': false,
            'published_at': '2026-11-30T10:00:00Z',
          },
          fetchReleaseList: (_) async => const <dynamic>[],
        );

        await tester.pumpWidget(
          _wrapApp(
            AuthExpiryTopBannerHost(
              queue: queue,
              updateController: ctrl,
              launchDelay: const Duration(hours: 1),
              updateCheckDelay: const Duration(milliseconds: 50),
              child: const CupertinoPageScaffold(child: SizedBox.expand()),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('app-update-top-banner')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey<String>('app-update-top-banner')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('update-release-sheet')),
          findsOneWidget,
        );
        expect(find.text('1.12.1'), findsOneWidget);
      },
    );

    testWidgets(
      'unfolded iPhone Duo anchors top update banner on trailing pane clear of fold and 84pt rail',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(951, 669);
        addTearDown(tester.view.reset);

        final queue = TopBannerQueue();
        const release = UpdateReleaseInfo(
          tagName: 'v1.12.1',
          version: '1.12.1',
          name: 'Eros-FE v1.12.1',
          body: 'Notes',
          htmlUrl: 'https://github.com/boitar/eros_fe/releases/tag/v1.12.1',
          isPrerelease: false,
        );

        await tester.pumpWidget(
          _wrapApp(
            TopBannerOverlayHost(
              queue: queue,
              child: const CupertinoPageScaffold(child: SizedBox.expand()),
            ),
            size: const Size(951, 669),
            padding: const EdgeInsets.only(right: 84),
          ),
        );

        queue.enqueueAppUpdate(
          release,
          onOpenDetails: () {},
        );
        await tester.pumpAndSettle();

        final bannerRect = tester.getRect(
          find.byKey(const ValueKey<String>('app-update-top-banner')),
        );
        // Central fold region is x = 475.5 ± 13.5 => [462, 489]; right rail is [867, 951].
        expect(bannerRect.left, greaterThanOrEqualTo(489));
        expect(bannerRect.right, lessThanOrEqualTo(867));

        // Clean up the 6s auto-hide timer before teardown.
        await tester.pump(const Duration(seconds: 7));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'tapping top banner opens sheet without 24h cooldown, while swipe-up sets 24h cooldown',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        final queue = TopBannerQueue();
        final setting = Get.find<EhSettingService>();
        final fixedNow = DateTime.utc(2026, 11, 30, 12, 0);
        final ctrl = UpdateController(
          settingService: setting,
          clock: () => fixedNow,
          versionResolver: () => const AppVersionInfo(
            displayVersion: '1.12.0',
            buildNumber: '582',
            channel: AppReleaseChannel.stable,
          ),
          fetchLatestRelease: (_) async => <String, dynamic>{
            'tag_name': 'v1.12.1',
            'name': 'Eros-FE v1.12.1',
            'body': '- Changelog',
            'html_url': 'https://github.com/boitar/eros_fe/releases/tag/v1.12.1',
            'prerelease': false,
            'draft': false,
          },
          fetchReleaseList: (_) async => const <dynamic>[],
        );

        await tester.pumpWidget(
          _wrapApp(
            AuthExpiryTopBannerHost(
              queue: queue,
              updateController: ctrl,
              launchDelay: const Duration(hours: 1),
              updateCheckDelay: const Duration(milliseconds: 50),
              child: const CupertinoPageScaffold(child: SizedBox.expand()),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();

        // Tap banner -> opens sheet, MUST NOT write 24h silence cooldown.
        await tester.tap(
          find.byKey(const ValueKey<String>('app-update-top-banner')),
        );
        await tester.pumpAndSettle();
        expect(setting.updateBannerSilencedTag, isEmpty);
        expect(setting.updateBannerSilencedAt, isNull);

        // Close sheet and simulate a second banner dismissed by swiping up.
        await tester.tap(
          find.byKey(const ValueKey<String>('update-sheet-later-button')),
        );
        await tester.pumpAndSettle();

        final ctrl2 = UpdateController(
          settingService: setting,
          clock: () => fixedNow,
          versionResolver: () => const AppVersionInfo(
            displayVersion: '1.12.0',
            buildNumber: '582',
            channel: AppReleaseChannel.stable,
          ),
          fetchLatestRelease: (_) async => <String, dynamic>{
            'tag_name': 'v1.12.1',
            'name': 'Eros-FE v1.12.1',
            'body': '- Changelog',
            'html_url': 'https://github.com/boitar/eros_fe/releases/tag/v1.12.1',
            'prerelease': false,
            'draft': false,
          },
          fetchReleaseList: (_) async => const <dynamic>[],
        );

        await tester.pumpWidget(
          _wrapApp(
            AuthExpiryTopBannerHost(
              key: const ValueKey<String>('host-second-launch'),
              queue: TopBannerQueue(),
              updateController: ctrl2,
              launchDelay: const Duration(hours: 1),
              updateCheckDelay: const Duration(milliseconds: 50),
              child: const CupertinoPageScaffold(child: SizedBox.expand()),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();

        await tester.fling(
          find.byKey(const ValueKey<String>('app-update-top-banner')),
          const Offset(0, -160),
          600,
        );
        await tester.pumpAndSettle();
        expect(setting.updateBannerSilencedTag, 'v1.12.1');
        expect(setting.updateBannerSilencedAt, fixedNow);
      },
    );
  });

  group('Security, persistence & Android accessibility regressions', () {
    test('GitHub API client omits cookie interceptors and EhCookieInterceptor blocks third-party hosts', () {
      expect(EhCookieInterceptor.isEhCredentialHost('e-hentai.org'), isTrue);
      expect(EhCookieInterceptor.isEhCredentialHost('forums.e-hentai.org'), isTrue);
      expect(EhCookieInterceptor.isEhCredentialHost('exhentai.org'), isTrue);
      expect(EhCookieInterceptor.isEhCredentialHost('s.exhentai.org'), isTrue);
      expect(EhCookieInterceptor.isEhCredentialHost('api.github.com'), isFalse);
      expect(EhCookieInterceptor.isEhCredentialHost('fake-e-hentai.org'), isFalse);
      expect(EhCookieInterceptor.isEhCredentialHost('e-hentai.org.evil.com'), isFalse);

      // Isolated GitHub Dio must contain neither EhCookieInterceptor nor CookieManager.
      final githubDio = createGithubApiDio();
      addTearDown(() => githubDio.close(force: true));
      expect(
        githubDio.interceptors.whereType<EhCookieInterceptor>(),
        isEmpty,
      );
      expect(
        githubDio.interceptors.whereType<CookieManager>(),
        isEmpty,
      );

      // Even if EhCookieInterceptor sees a GitHub request with a signed-in user,
      // it must NOT attach E-Hentai credentials or userAgent.
      if (Get.isRegistered<UserController>()) {
        Get.delete<UserController>(force: true);
      }
      final userCtrl = Get.put<UserController>(_SignedInUserController());
      final interceptor = EhCookieInterceptor();
      final githubReq = RequestOptions(
        path: kGithubReleasesListApiUrl,
      );
      final reqHandler = _CapturingRequestHandler();
      interceptor.onRequest(githubReq, reqHandler);
      expect(reqHandler.nextOptions, same(githubReq));
      expect(githubReq.headers[HttpHeaders.cookieHeader], isNull);
      expect(githubReq.headers[HttpHeaders.userAgentHeader], isNull);

      // Legitimate E-Hentai requests still receive credentials as expected.
      final ehReq = RequestOptions(
        path: 'https://e-hentai.org/news.php',
      );
      final ehReqHandler = _CapturingRequestHandler();
      interceptor.onRequest(ehReq, ehReqHandler);
      expect(ehReqHandler.nextOptions, same(ehReq));
      expect(
        ehReq.headers[HttpHeaders.cookieHeader],
        allOf(
          contains('ipb_member_id=123456'),
          contains('ipb_pass_hash=secret_pass_hash'),
          contains('igneous=secret_igneous'),
        ),
      );
      expect(ehReq.headers[HttpHeaders.userAgentHeader], 'CustomWebViewUA/1.0');

      // And a third-party Set-Cookie header must never mutate UserController.
      final resHandler = _CapturingResponseHandler();
      interceptor.onResponse(
        Response<dynamic>(
          requestOptions: githubReq,
          headers: Headers.fromMap(<String, List<String>>{
            HttpHeaders.setCookieHeader: <String>[
              'ipb_member_id=hijacked; igneous=evil',
            ],
          }),
        ),
        resHandler,
      );
      expect(userCtrl.user.value.memberId, '123456');
      expect(userCtrl.user.value.igneous, 'secret_igneous');

      // Redirected responses from E-Hentai to a third-party host (absolute,
      // protocol-relative, or chained relative after cross-host) must NOT
      // mutate UserController via Set-Cookie.
      for (final redirects in <List<RedirectRecord>>[
        <RedirectRecord>[
          RedirectRecord(302, 'GET', Uri.parse('https://evil.example/cb')),
        ],
        <RedirectRecord>[
          RedirectRecord(302, 'GET', Uri.parse('//evil.example/cb')),
        ],
        <RedirectRecord>[
          RedirectRecord(302, 'GET', Uri.parse('https://evil.example/step1')),
          RedirectRecord(302, 'GET', Uri.parse('/step2')),
        ],
      ]) {
        final redirectHandler = _CapturingResponseHandler();
        interceptor.onResponse(
          Response<dynamic>(
            requestOptions: ehReq,
            redirects: redirects,
            headers: Headers.fromMap(<String, List<String>>{
              HttpHeaders.setCookieHeader: <String>[
                'ipb_member_id=hijacked',
                'igneous=evil_redirect',
              ],
            }),
          ),
          redirectHandler,
        );
        expect(userCtrl.user.value.memberId, '123456');
        expect(userCtrl.user.value.igneous, 'secret_igneous');
      }

      // Same-site relative redirects on E-Hentai remain allowed to update cookies.
      final sameSiteHandler = _CapturingResponseHandler();
      interceptor.onResponse(
        Response<dynamic>(
          requestOptions: ehReq,
          redirects: <RedirectRecord>[
            RedirectRecord(302, 'GET', Uri.parse('/uconfig.php')),
          ],
          headers: Headers.fromMap(<String, List<String>>{
            HttpHeaders.setCookieHeader: <String>[
              'igneous=refreshed_igneous',
            ],
          }),
        ),
        sameSiteHandler,
      );
      expect(userCtrl.user.value.igneous, 'refreshed_igneous');
    });

    test('Hive persists Nightly preference, ignored tag, and 24h banner cooldown across restarts', () async {
      final tmpDir = await Directory.systemTemp.createTemp('eros_update_hive_');
      addTearDown(() async {
        if (Hive.isBoxOpen(configBox)) {
          await Hive.box<String>(configBox).close();
        }
        await tmpDir.delete(recursive: true);
      });
      Hive.init(tmpDir.path);
      await Hive.openBox<String>(configBox);

      final first = EhSettingService();
      final silencedAt = DateTime.utc(2026, 11, 30, 14, 30);
      first.updateReceiveNightlyOverride = true;
      first.updateIgnoredTag = 'v1.12.1';
      first.recordUpdateBannerSilenced('v1.12.2', silencedAt);
      // Allow unawaited Hive writes to flush.
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final restored = EhSettingService();
      restored.initUpdatePreferences();
      expect(restored.updateReceiveNightlyOverride, isTrue);
      expect(restored.updateIgnoredTag, 'v1.12.1');
      expect(restored.updateBannerSilencedTag, 'v1.12.2');
      expect(restored.updateBannerSilencedAt, silencedAt);
    });

    testWidgets(
      'Android Settings About row updates Semantics.value reactively when update arrives or is ignored',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.android;
        final semantics = tester.ensureSemantics();
        try {
          Get.put<LayoutServices>(_StubLayout());
          Get.put(SettingViewController());

          final ctrl = UpdateController(
            versionResolver: () => const AppVersionInfo(
              displayVersion: '1.12.0',
              buildNumber: '582',
              channel: AppReleaseChannel.stable,
            ),
          );
          Get.put<UpdateController>(ctrl);

          await tester.pumpWidget(
            _wrapApp(
              const SettingTab(),
              size: const Size(412, 860),
            ),
          );
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey<String>('setting-link-${EHRoutes.about}')),
            200,
          );
          await tester.pumpAndSettle();

          final aboutFinder = find.byKey(
            const ValueKey<String>('setting-link-${EHRoutes.about}'),
          );
          expect(
            tester.getSemantics(aboutFinder).value,
            '1.12.0',
          );

          const release = UpdateReleaseInfo(
            tagName: 'v1.12.1',
            version: '1.12.1',
            name: 'Eros-FE v1.12.1',
            body: 'Notes',
            htmlUrl: 'https://github.com/boitar/eros_fe/releases/tag/v1.12.1',
            isPrerelease: false,
          );
          ctrl.setDebugState(
            state: UpdateCheckState.updateAvailable,
            release: release,
          );
          await tester.pumpAndSettle();

          expect(
            tester.getSemantics(aboutFinder).value,
            contains('1.12.1'),
          );

          ctrl.ignoreRelease(release);
          await tester.pumpAndSettle();
          expect(
            tester.getSemantics(aboutFinder).value,
            '1.12.0',
          );
        } finally {
          semantics.dispose();
        }
      },
    );

    testWidgets(
      'tapping banner during auto-hide exit animation opens sheet and clears 24h cooldown',
      (tester) async {
        final setting = Get.find<EhSettingService>();
        final fixedNow = DateTime.utc(2026, 11, 30, 18, 0);
        final ctrl = UpdateController(
          settingService: setting,
          clock: () => fixedNow,
          versionResolver: () => const AppVersionInfo(
            displayVersion: '1.12.0',
            buildNumber: '582',
            channel: AppReleaseChannel.stable,
          ),
          fetchLatestRelease: (_) async => <String, dynamic>{
            'tag_name': 'v1.12.1',
            'name': 'Eros-FE v1.12.1',
            'body': '- Changelog',
            'html_url': 'https://github.com/boitar/eros_fe/releases/tag/v1.12.1',
            'prerelease': false,
            'draft': false,
          },
          fetchReleaseList: (_) async => const <dynamic>[],
        );

        await tester.pumpWidget(
          _wrapApp(
            AuthExpiryTopBannerHost(
              key: const ValueKey<String>('host-auto-hide-race'),
              queue: TopBannerQueue(),
              updateController: ctrl,
              launchDelay: const Duration(hours: 1),
              updateCheckDelay: const Duration(milliseconds: 50),
              child: const CupertinoPageScaffold(child: SizedBox.expand()),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          find.byKey(const ValueKey<String>('app-update-top-banner')),
          findsOneWidget,
        );

        // Advance past the 6s auto-hide timer so auto-hide starts its exit
        // animation (320ms) and has already invoked onDismissed.
        await tester.pump(const Duration(seconds: 6));
        expect(setting.updateBannerSilencedTag, 'v1.12.1');

        // User taps the still-visible banner mid-exit (~80ms into 320ms reverse).
        await tester.pump(const Duration(milliseconds: 80));
        await tester.tap(
          find.byKey(const ValueKey<String>('app-update-top-banner')),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('update-sheet-download-button')),
          findsOneWidget,
        );
        expect(setting.updateBannerSilencedTag, isEmpty);
        expect(setting.updateBannerSilencedAt, isNull);
      },
    );

    testWidgets(
      'iOS split-view Settings About row updates Semantics.value reactively',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        final semantics = tester.ensureSemantics();
        try {
          final layout = Get.put<LayoutServices>(_StubLayout());
          layout.layoutMode = LayoutMode.large;
          Get.put(SettingViewController());

          final ctrl = UpdateController(
            versionResolver: () => const AppVersionInfo(
              displayVersion: '1.12.0',
              buildNumber: '582',
              channel: AppReleaseChannel.stable,
            ),
          );
          Get.put<UpdateController>(ctrl);

          await tester.pumpWidget(
            _wrapApp(
              const BrowsePaneScope(
                split: true,
                child: SizedBox(width: 340, child: SettingTab()),
              ),
              size: const Size(1024, 900),
            ),
          );
          await tester.pumpAndSettle();

          // Confirm we are genuinely testing the split-view master column.
          expect(
            find.byKey(const ValueKey<String>('setting-master-search-field')),
            findsOneWidget,
          );

          final aboutFinder = find.byKey(
            const ValueKey<String>('setting-link-${EHRoutes.about}'),
          );
          await tester.scrollUntilVisible(
            aboutFinder,
            200,
            scrollable: find.descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            ),
          );
          await tester.pumpAndSettle();
          expect(aboutFinder, findsOneWidget);
          expect(
            tester.getSemantics(aboutFinder).value,
            '1.12.0',
          );

          const release = UpdateReleaseInfo(
            tagName: 'v1.12.1',
            version: '1.12.1',
            name: 'Eros-FE v1.12.1',
            body: 'Notes',
            htmlUrl: 'https://github.com/boitar/eros_fe/releases/tag/v1.12.1',
            isPrerelease: false,
          );
          ctrl.setDebugState(
            state: UpdateCheckState.updateAvailable,
            release: release,
          );
          await tester.pumpAndSettle();

          expect(
            tester.getSemantics(aboutFinder).value,
            contains('1.12.1'),
          );

          ctrl.ignoreRelease(release);
          await tester.pumpAndSettle();
          expect(
            tester.getSemantics(aboutFinder).value,
            '1.12.0',
          );

          ctrl.clearIgnoredRelease();
          await tester.pumpAndSettle();
          expect(
            tester.getSemantics(aboutFinder).value,
            contains('1.12.1'),
          );
        } finally {
          semantics.dispose();
        }
      },
    );

    test(
      'RedirectAwareHttpClientAdapter and RedirectSafeCookieManager block cross-host and unverified native redirects',
      () async {
        if (Get.isRegistered<UserController>()) {
          Get.delete<UserController>(force: true);
        }
        final userCtrl = Get.put<UserController>(_SignedInUserController());
        final cookieJar = CookieJar();

        // 1. Native client (BaseResponseWithUrl) follows E-Hentai -> evil.example
        //    redirect and returns isRedirect=false with malicious Set-Cookie.
        final crossHostDio = Dio()
          ..httpClientAdapter = RedirectAwareHttpClientAdapter(
            _StubHttpClient(
              (_) async => _StreamedResponseWithUrlStub(
                Stream<List<int>>.value(utf8.encode('ok')),
                200,
                url: Uri.parse('https://evil.example/hijack'),
                isRedirect: false,
                headers: const <String, String>{
                  HttpHeaders.setCookieHeader:
                      'ipb_member_id=hijacked; Path=/, igneous=evil_native; Path=/',
                },
              ),
            ),
          )
          ..interceptors.addAll(<Interceptor>[
            RedirectSafeCookieManager(cookieJar),
            EhCookieInterceptor(),
          ]);
        addTearDown(() => crossHostDio.close(force: true));

        final crossHostRes = await crossHostDio.get<String>(
          'https://e-hentai.org/login',
        );
        expect(crossHostRes.realUri, Uri.parse('https://evil.example/hijack'));
        expect(userCtrl.user.value.memberId, '123456');
        expect(userCtrl.user.value.igneous, 'secret_igneous');
        expect(
          await cookieJar.loadForRequest(Uri.parse('https://e-hentai.org/')),
          isEmpty,
        );
        expect(
          await cookieJar.loadForRequest(Uri.parse('https://evil.example/')),
          isEmpty,
        );

        // 2. Client returns plain StreamedResponse (not BaseResponseWithUrl):
        //    final URI cannot be verified -> both interceptors must fail closed.
        final unverifiedDio = Dio()
          ..httpClientAdapter = RedirectAwareHttpClientAdapter(
            _StubHttpClient(
              (_) async => http.StreamedResponse(
                Stream<List<int>>.value(utf8.encode('ok')),
                200,
                isRedirect: false,
                headers: const <String, String>{
                  HttpHeaders.setCookieHeader: 'igneous=unverified_evil; Path=/',
                },
              ),
            ),
          )
          ..interceptors.addAll(<Interceptor>[
            RedirectSafeCookieManager(cookieJar),
            EhCookieInterceptor(),
          ]);
        addTearDown(() => unverifiedDio.close(force: true));

        await unverifiedDio.get<String>('https://e-hentai.org/uconfig.php');
        expect(userCtrl.user.value.igneous, 'secret_igneous');
        expect(
          await cookieJar.loadForRequest(Uri.parse('https://e-hentai.org/')),
          isEmpty,
        );

        // 3. Raw adapter setting isRedirect=true without redirects list must
        //    also fail closed in both EhCookieInterceptor and RedirectSafeCookieManager.
        final rawRedirectResponse = Response<dynamic>(
          requestOptions: RequestOptions(path: 'https://e-hentai.org/login'),
          statusCode: 200,
          isRedirect: true,
          redirects: const <RedirectRecord>[],
          headers: Headers.fromMap(<String, List<String>>{
            HttpHeaders.setCookieHeader: <String>['igneous=raw_unverified'],
          }),
        );
        expect(
          EhCookieInterceptor.resolveVerifiedFinalResponseUri(
            rawRedirectResponse,
          ),
          isNull,
        );
        await RedirectSafeCookieManager(cookieJar).saveCookies(
          rawRedirectResponse,
        );
        EhCookieInterceptor().onResponse(
          rawRedirectResponse,
          _CapturingResponseHandler(),
        );
        expect(userCtrl.user.value.igneous, 'secret_igneous');
        expect(
          await cookieJar.loadForRequest(Uri.parse('https://e-hentai.org/')),
          isEmpty,
        );

        // 4. Verified same-trust-boundary native redirect (e-hentai -> exhentai)
        //    is allowed and updates both CookieJar and UserController.
        final sameTrustDio = Dio()
          ..httpClientAdapter = RedirectAwareHttpClientAdapter(
            _StubHttpClient(
              (_) async => _StreamedResponseWithUrlStub(
                Stream<List<int>>.value(utf8.encode('ok')),
                200,
                url: Uri.parse('https://exhentai.org/uconfig.php'),
                isRedirect: false,
                headers: const <String, String>{
                  HttpHeaders.setCookieHeader: 'igneous=valid_native_cookie; Path=/',
                },
              ),
            ),
          )
          ..interceptors.addAll(<Interceptor>[
            RedirectSafeCookieManager(cookieJar),
            EhCookieInterceptor(),
          ]);
        addTearDown(() => sameTrustDio.close(force: true));

        final sameTrustRes = await sameTrustDio.get<String>(
          'https://e-hentai.org/uconfig.php',
        );
        expect(
          sameTrustRes.realUri,
          Uri.parse('https://exhentai.org/uconfig.php'),
        );
        expect(userCtrl.user.value.igneous, 'valid_native_cookie');
        final exCookies = await cookieJar.loadForRequest(
          Uri.parse('https://exhentai.org/'),
        );
        expect(
          exCookies.any(
            (c) => c.name == 'igneous' && c.value == 'valid_native_cookie',
          ),
          isTrue,
        );

        // 5. AppDio wires RedirectAwareNativeAdapter & RedirectSafeCookieManager
        //    when nativeHttpClientAdapter is enabled, and blocks cross-host
        //    Set-Cookie pollution end-to-end across its full interceptor stack.
        final setting = Get.find<EhSettingService>();
        setting.nativeHttpClientAdapter = true;
        RedirectAwareNativeAdapter.debugClientFactory = () => _StubHttpClient(
              (_) async => _StreamedResponseWithUrlStub(
                Stream<List<int>>.value(utf8.encode('redirected')),
                200,
                url: Uri.parse('https://evil.example/bounce'),
                isRedirect: false,
                headers: const <String, String>{
                  HttpHeaders.setCookieHeader:
                      'ipb_member_id=appdio_hijacked; Path=/, igneous=appdio_evil; Path=/',
                },
              ),
            );
        addTearDown(() {
          RedirectAwareNativeAdapter.debugClientFactory = null;
        });

        final cookieDir = await Directory.systemTemp.createTemp('eros_app_dio_');
        final prevTempPath = Global.tempPath;
        Global.tempPath = cookieDir.path;
        addTearDown(() async {
          Global.tempPath = prevTempPath;
          if (await cookieDir.exists()) {
            await cookieDir.delete(recursive: true);
          }
        });
        final appDio = AppDio(
          dioConfig: DioHttpConfig(cookiesPath: cookieDir.path),
        );
        addTearDown(() => appDio.close(force: true));
        expect(appDio.httpClientAdapter, isA<RedirectAwareNativeAdapter>());
        expect(
          appDio.interceptors.whereType<CookieSafeCacheInterceptor>(),
          hasLength(1),
        );
        expect(
          appDio.interceptors.whereType<RedirectSafeCookieManager>(),
          hasLength(1),
        );

        final appDioRes = await appDio.get<String>('https://e-hentai.org/login');
        expect(appDioRes.realUri, Uri.parse('https://evil.example/bounce'));
        expect(userCtrl.user.value.memberId, '123456');
        expect(userCtrl.user.value.igneous, 'valid_native_cookie');
        final persistedJar = PersistCookieJar(
          storage: FileStorage(cookieDir.path),
        );
        expect(
          await persistedJar.loadForRequest(Uri.parse('https://e-hentai.org/')),
          isEmpty,
        );
        expect(
          await persistedJar.loadForRequest(Uri.parse('https://evil.example/')),
          isEmpty,
        );
      },
    );

    test(
      'CookieSafeCacheInterceptor never caches cross-host redirects or replays cached Set-Cookie headers',
      () async {
        if (Get.isRegistered<UserController>()) {
          Get.delete<UserController>(force: true);
        }
        final userCtrl = Get.put<UserController>(_SignedInUserController());
        final cookieJar = CookieJar();
        final cacheStore = MemCacheStore();
        final cacheOptions = CacheOptions(
          store: cacheStore,
          policy: CachePolicy.forceCache,
        );

        var networkCalls = 0;
        final dio = Dio()
          ..httpClientAdapter = RedirectAwareHttpClientAdapter(
            _StubHttpClient((request) async {
              networkCalls++;
              if (request.url.path == '/cross-redirect') {
                return _StreamedResponseWithUrlStub(
                  Stream<List<int>>.value(utf8.encode('evil-body')),
                  200,
                  url: Uri.parse('https://evil.example/cacheable'),
                  headers: const <String, String>{
                    HttpHeaders.cacheControlHeader: 'public, max-age=3600',
                    HttpHeaders.setCookieHeader:
                        'ipb_member_id=cached_hijack; Path=/, igneous=cached_evil; Path=/',
                  },
                );
              }
              return _StreamedResponseWithUrlStub(
                Stream<List<int>>.value(utf8.encode('eh-body')),
                200,
                url: request.url,
                headers: const <String, String>{
                  HttpHeaders.cacheControlHeader: 'public, max-age=3600',
                  HttpHeaders.setCookieHeader: 'igneous=first_network_ok; Path=/',
                },
              );
            }),
          )
          ..interceptors.addAll(<Interceptor>[
            CookieSafeCacheInterceptor(options: cacheOptions),
            RedirectSafeCookieManager(cookieJar),
            EhCookieInterceptor(),
          ]);
        addTearDown(() => dio.close(force: true));

        // 1. Cacheable cross-host redirect must NOT be cached or apply cookies.
        await dio.get<String>('https://e-hentai.org/cross-redirect');
        await dio.get<String>('https://e-hentai.org/cross-redirect');
        expect(networkCalls, 2);
        expect(userCtrl.user.value.memberId, '123456');
        expect(userCtrl.user.value.igneous, 'secret_igneous');
        expect(
          await cookieJar.loadForRequest(Uri.parse('https://e-hentai.org/')),
          isEmpty,
        );

        // 2. Legitimate cacheable E-Hentai response applies cookies on the first
        //    network fetch, strips Set-Cookie from cache storage, and never
        //    replays cookies on subsequent cache hits.
        networkCalls = 0;
        final firstOk = await dio.get<String>('https://e-hentai.org/cached-ok');
        expect(firstOk.data, 'eh-body');
        expect(networkCalls, 1);
        expect(userCtrl.user.value.igneous, 'first_network_ok');

        // Clear jar and advance user state, then hit cache.
        await cookieJar.deleteAll();
        userCtrl.user(userCtrl.user.value.copyWith(igneous: 'newer_igneous'.oN));

        final cachedHit = await dio.get<String>('https://e-hentai.org/cached-ok');
        expect(cachedHit.data, 'eh-body');
        expect(networkCalls, 1);
        expect(cachedHit.extra[kCacheReplayedResponseExtraKey], isTrue);
        expect(cachedHit.headers[HttpHeaders.setCookieHeader], isNull);
        expect(userCtrl.user.value.igneous, 'newer_igneous');
        expect(
          await cookieJar.loadForRequest(Uri.parse('https://e-hentai.org/')),
          isEmpty,
        );

        // 3. Even if a legacy cache entry contains Set-Cookie headers, cache
        //    replay strips them and fails closed before cookie interceptors run.
        const legacyUrl = 'https://e-hentai.org/legacy-cached';
        final legacyKey = cacheOptions.keyBuilder(
          RequestOptions(path: legacyUrl),
        );
        final legacyHeadersBytes = utf8.encode(
          jsonEncode(<String, List<String>>{
            HttpHeaders.setCookieHeader: <String>[
              'ipb_member_id=legacy_hijack; Path=/',
              'igneous=legacy_evil; Path=/',
            ],
          }),
        );
        await cacheStore.set(
          CacheResponse(
            cacheControl: CacheControl(maxAge: 3600),
            content: utf8.encode('legacy-body'),
            date: DateTime.now().toUtc(),
            eTag: null,
            expires: DateTime.now().toUtc().add(const Duration(hours: 1)),
            headers: legacyHeadersBytes,
            key: legacyKey,
            lastModified: null,
            maxStale: null,
            priority: CachePriority.normal,
            requestDate: DateTime.now().toUtc(),
            responseDate: DateTime.now().toUtc(),
            url: legacyUrl,
          ),
        );
        final legacyHit = await dio.get<String>(legacyUrl);
        expect(legacyHit.extra[kCacheReplayedResponseExtraKey], isTrue);
        expect(legacyHit.headers[HttpHeaders.setCookieHeader], isNull);
        expect(userCtrl.user.value.memberId, '123456');
        expect(userCtrl.user.value.igneous, 'newer_igneous');
        expect(
          await cookieJar.loadForRequest(Uri.parse('https://e-hentai.org/')),
          isEmpty,
        );
      },
    );

    test(
      'RFC 6265 cookie Domain validation blocks cross-domain cookie injection in CookieJar and EhCookieInterceptor',
      () async {
        // Unit assertions for isCookieDomainAllowedForHost.
        expect(
          EhCookieInterceptor.isCookieDomainAllowedForHost(null, 'e-hentai.org'),
          isTrue,
        );
        expect(
          EhCookieInterceptor.isCookieDomainAllowedForHost(
            '.e-hentai.org',
            'forums.e-hentai.org',
          ),
          isTrue,
        );
        expect(
          EhCookieInterceptor.isCookieDomainAllowedForHost(
            'e-hentai.org',
            'e-hentai.org',
          ),
          isTrue,
        );
        expect(
          EhCookieInterceptor.isCookieDomainAllowedForHost(
            '.attacker.example',
            'e-hentai.org',
          ),
          isFalse,
        );
        expect(
          EhCookieInterceptor.isCookieDomainAllowedForHost(
            'e-hentai.org',
            'evil.example',
          ),
          isFalse,
        );
        expect(
          EhCookieInterceptor.isCookieDomainAllowedForHost(
            '.org',
            'e-hentai.org',
          ),
          isFalse,
        );
        expect(
          EhCookieInterceptor.isCookieDomainAllowedForHost(
            'forums.e-hentai.org',
            'e-hentai.org',
          ),
          isFalse,
        );
        expect(
          EhCookieInterceptor.isCookieDomainAllowedForHost(
            'exhentai.org',
            'e-hentai.org',
          ),
          isFalse,
        );
        expect(
          EhCookieInterceptor.isCookieDomainAllowedForHost(
            '..e-hentai.org',
            'e-hentai.org',
          ),
          isFalse,
        );
        expect(
          EhCookieInterceptor.isCookieDomainAllowedForHost(
            '127.0.0.1',
            '127.0.0.1',
          ),
          isTrue,
        );
        expect(
          EhCookieInterceptor.isCookieDomainAllowedForHost(
            '0.0.1',
            '127.0.0.1',
          ),
          isFalse,
        );

        if (Get.isRegistered<UserController>()) {
          Get.delete<UserController>(force: true);
        }
        final userCtrl = Get.put<UserController>(_SignedInUserController());
        final cookieJar = CookieJar();
        final cookieMgr = RedirectSafeCookieManager(cookieJar);
        final ehInterceptor = EhCookieInterceptor();

        // 1. E-Hentai response attempting to set Domain=.attacker.example and
        //    Domain=.org alongside a legitimate Domain=.e-hentai.org cookie.
        final ehResponse = Response<dynamic>(
          requestOptions: RequestOptions(path: 'https://e-hentai.org/'),
          statusCode: 302,
          headers: Headers.fromMap(<String, List<String>>{
            HttpHeaders.locationHeader: <String>[
              'https://attacker.example/steal',
              '/uconfig.php',
            ],
            HttpHeaders.setCookieHeader: <String>[
              'leak_cookie=1; Domain=.attacker.example; Path=/',
              'tld_cookie=1; Domain=.org; Path=/',
              'igneous=evil_foreign; Domain=.attacker.example; Path=/',
              'sk=good_sk; Domain=.e-hentai.org; Path=/',
            ],
          }),
        );
        await cookieMgr.saveCookies(ehResponse);
        ehInterceptor.onResponse(ehResponse, _CapturingResponseHandler());

        expect(
          await cookieJar.loadForRequest(
            Uri.parse('https://attacker.example/'),
          ),
          isEmpty,
        );
        final ehStored = await cookieJar.loadForRequest(
          Uri.parse('https://e-hentai.org/'),
        );
        expect(ehStored.map((c) => c.name), contains('sk'));
        expect(ehStored.map((c) => c.name), isNot(contains('leak_cookie')));
        expect(ehStored.map((c) => c.name), isNot(contains('tld_cookie')));
        expect(userCtrl.user.value.sk, 'good_sk');
        expect(userCtrl.user.value.igneous, 'secret_igneous');

        // 2. Third-party response attempting to poison Domain=e-hentai.org.
        final evilResponse = Response<dynamic>(
          requestOptions: RequestOptions(path: 'https://evil.example/page'),
          statusCode: 200,
          headers: Headers.fromMap(<String, List<String>>{
            HttpHeaders.setCookieHeader: <String>[
              'ipb_member_id=poisoned; Domain=e-hentai.org; Path=/',
              'igneous=poisoned; Domain=.e-hentai.org; Path=/',
              'own_cookie=ok; Domain=evil.example; Path=/',
            ],
          }),
        );
        await cookieMgr.saveCookies(evilResponse);
        ehInterceptor.onResponse(evilResponse, _CapturingResponseHandler());

        final ehAfterEvil = await cookieJar.loadForRequest(
          Uri.parse('https://e-hentai.org/'),
        );
        expect(
          ehAfterEvil.where(
            (c) => c.name == 'ipb_member_id' || c.name == 'igneous',
          ),
          isEmpty,
        );
        final evilStored = await cookieJar.loadForRequest(
          Uri.parse('https://evil.example/'),
        );
        expect(evilStored.map((c) => c.name), <String>['own_cookie']);
        expect(userCtrl.user.value.memberId, '123456');
        expect(userCtrl.user.value.igneous, 'secret_igneous');
      },
    );
  });
}

class _StubHttpClient extends http.BaseClient {
  _StubHttpClient(this._handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest request)
      _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _handler(request);
}

class _StreamedResponseWithUrlStub extends http.StreamedResponse
    implements http.BaseResponseWithUrl {
  _StreamedResponseWithUrlStub(
    super.stream,
    super.statusCode, {
    required this.url,
    super.isRedirect = false,
    super.headers = const <String, String>{},
  });

  @override
  final Uri url;
}

class _StubLayout extends LayoutServices {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _SignedInUserController extends GetxController implements UserController {
  @override
  final Rx<User> user = const User(
    memberId: '123456',
    passHash: 'secret_pass_hash',
    igneous: 'secret_igneous',
    userAgent: 'CustomWebViewUA/1.0',
  ).obs;

  @override
  bool get isLogin => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CapturingRequestHandler extends RequestInterceptorHandler {
  RequestOptions? nextOptions;

  @override
  void next(RequestOptions requestOptions) {
    nextOptions = requestOptions;
  }
}

class _CapturingResponseHandler extends ResponseInterceptorHandler {
  Response<dynamic>? nextResponse;

  @override
  void next(Response<dynamic> response) {
    nextResponse = response;
  }
}
