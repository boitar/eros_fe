import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/pages/image_view/common.dart';
import 'package:eros_fe/pages/image_view/controller/view_controller.dart';
import 'package:eros_fe/pages/image_view/controller/view_state.dart';
import 'package:eros_fe/pages/image_view/reader_pagination.dart';
import 'package:eros_fe/pages/image_view/translate/reader_bubble_menu.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_bridge.dart';
import 'package:eros_fe/pages/image_view/translate/view_ext_reader_image_source.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../fakes/fake_image_translate_host.dart';
import '../fakes/fake_reader_translate_controller.dart';

void main() {
  tearDown(Get.reset);

  group(
    'R1 preload constraint (never mutates EhSettingService.preloadImage)',
    () {
      test('resolveEffectivePreloadCount takes max() and preserves user setting after disable', () async {
        Get.testMode = true;
        Get.put<LocaleService>(LocaleService());
        final settings = Get.put<EhSettingService>(_TestSettings(preload: 2));
        late FakeReaderTranslateController fakeCtrl;
        final host = FakeImageTranslateHost(
          readerFactory: (_) =>
              fakeCtrl = FakeReaderTranslateController()..preloadCount = 5,
        );
        Get.put<ImageTranslateHost>(host);
        final state = _TestState(settings, fileCount: 10);
        final reader = _TestReader(state);
        Get.put<ViewExtController>(reader);
        reader.initImageTranslate();
        addTearDown(() {
          reader.translateBridge?.dispose();
          reader.translateBridge = null;
        });

        // Off: requiredPreloadCount is 0 -> uses user setting (2).
        expect(reader.resolveEffectivePreloadCount(), 2);
        expect(settings.preloadImage.value, 2);

        // Enable translation: requiredPreloadCount is 5 -> effective is 5,
        // but persisted user setting MUST remain 2!
        await fakeCtrl.setEnabled(true);
        expect(reader.resolveEffectivePreloadCount(), 5);
        expect(settings.preloadImage.value, 2);

        // Disable translation: effective returns to 2 and setting is untouched.
        await fakeCtrl.setEnabled(false);
        expect(reader.resolveEffectivePreloadCount(), 2);
        expect(settings.preloadImage.value, 2);
      });
    },
  );

  group('ViewExtReaderImageSource & ImageKey derivation', () {
    test(
      'extracts eh:<imgkey10> from /s/<key>/<gid>-<ser> and falls back to sha1',
      () {
        expect(
          deriveTranslateImageKey(
            href: 'https://e-hentai.org/s/ABCDEF0123456/12345-1',
          ),
          'eh:abcdef0123',
        );
        // SHA-1 of empty bytes is da39a3ee5e6b4b0d3255bfef95601890afd80709.
        expect(
          deriveTranslateImageKey(bytes: Uint8List(0)),
          'sha1:da39a3ee5e6b4b0d3255bfef95601890afd80709',
        );
        // SHA-1 of "abc" is a9993e364706816aba3e25717850c26c9cd0d89d.
        expect(
          deriveTranslateImageKey(bytes: Uint8List.fromList('abc'.codeUnits)),
          'sha1:a9993e364706816aba3e25717850c26c9cd0d89d',
        );
      },
    );

    test('groupOf returns single ser in single/vertical mode and spread pair in double-page mode', () {
      Get.testMode = true;
      Get.put<LocaleService>(LocaleService());
      final settings = Get.put<EhSettingService>(_TestSettings());
      final state = _TestState(settings, fileCount: 10)
        ..columnMode = ViewColumnMode.oddLeft;
      final reader = _TestReader(state);
      final source = ViewExtReaderImageSource(reader);

      // Both leftToRight and rightToLeft keep [smallSer, largeSer] = [primary, secondary].
      for (final mode in const [ViewMode.leftToRight, ViewMode.rightToLeft]) {
        settings.viewMode.value = mode;
        state.columnMode = ViewColumnMode.oddLeft;
        expect(source.groupOf(1), [1, 2], reason: 'oddLeft $mode ser=1');
        expect(source.groupOf(2), [1, 2], reason: 'oddLeft $mode ser=2');
        expect(source.groupOf(3), [3, 4], reason: 'oddLeft $mode ser=3');

        state.columnMode = ViewColumnMode.evenLeft;
        expect(source.groupOf(1), [1], reason: 'evenLeft $mode cover');
        expect(source.groupOf(2), [2, 3], reason: 'evenLeft $mode ser=2');
        expect(source.groupOf(3), [2, 3], reason: 'evenLeft $mode ser=3');
      }

      settings.viewMode.value = ViewMode.topToBottom;
      expect(source.groupOf(3), [3]);
    });

    test('refreshPagination syncs empty currentSers once fileCount becomes positive even when columnMode is unchanged', () {
      Get.testMode = true;
      Get.put<LocaleService>(LocaleService());
      final settings = Get.put<EhSettingService>(_TestSettings());
      late FakeReaderTranslateController fakeCtrl;
      final host = FakeImageTranslateHost(
        readerFactory: (_) => fakeCtrl = FakeReaderTranslateController(
          initial: const ReaderTranslateSnapshot(
            available: true,
            enabled: false,
            activeSourceId: 'system',
            currentSers: <int>[],
            currentProgress: 0,
            sources: fakeBuiltinSources,
            modelState: ModelDownloadState(ModelPhase.ready),
          ),
        ),
      );
      Get.put<ImageTranslateHost>(host);

      final state = _TestState(settings, fileCount: 0);
      final reader = _TestReader(state);
      Get.put<ViewExtController>(reader);
      // Seed _renderedColumnMode = single while fileCount is still 0.
      reader.refreshPagination();
      reader.initImageTranslate();
      addTearDown(() {
        reader.translateBridge?.dispose();
        reader.translateBridge = null;
      });
      expect(fakeCtrl.snapshot.value.currentSers, isEmpty);

      // Gallery image list arrives with the same single-page mode:
      // refreshPagination early-return guard must backfill currentSers.
      state.fileCount = 6;
      reader.refreshPagination();
      expect(fakeCtrl.snapshot.value.currentSers, [1]);
      final syncCalls = fakeCtrl.calls
          .where((c) => c.$1 == 'onVisibleGroupChanged')
          .length;
      expect(syncCalls, 1);

      // Subsequent no-op refreshPagination must not redundantly re-notify.
      reader.refreshPagination();
      expect(
        fakeCtrl.calls.where((c) => c.$1 == 'onVisibleGroupChanged').length,
        1,
      );
    });
  });

  group('ReaderTranslateBridge animation & source-switch retention', () {
    const sampleBubble = BubbleRender(
      bubbleId: 'b1',
      order: 0,
      textBox: Rect.fromLTWH(0.2, 0.2, 0.3, 0.3),
      text: '你好',
      sourceText: 'こんにちは',
      glyphs: [GlyphPlacement('你', Offset(0.35, 0.30), 0.04)],
      inkArgb: 0xFF111111,
      resultKey: 'system:v1:-:zh-Hans',
      version: 0,
      versionCount: 2,
      pinned: true,
    );

    const secondBubble = BubbleRender(
      bubbleId: 'b2',
      order: 1,
      textBox: Rect.fromLTWH(0.55, 0.4, 0.25, 0.25),
      text: '世界',
      sourceText: '世界',
      glyphs: [GlyphPlacement('世', Offset(0.65, 0.50), 0.04)],
      inkArgb: 0xFF111111,
      resultKey: 'system:v1:-:zh-Hans',
      version: 0,
      versionCount: 1,
    );

    testWidgets(
      'fromCache renders immediately without wipe, fresh staggers by 70ms, source switch retains old translation',
      (tester) async {
        final host = FakeImageTranslateHost();
        final ctrl = FakeReaderTranslateController();
        final bridge = ReaderTranslateBridge(host: host, controller: ctrl);
        addTearDown(bridge.dispose);

        await ctrl.setEnabled(true);

        // Cached page settles immediately (durationMs == 0, progress == 1.0).
        ctrl.setPage(
          1,
          const PageTranslateState(
            ser: 1,
            phase: PageTranslatePhase.ready,
            progress: 1.0,
            fromCache: true,
            bubbles: [sampleBubble, secondBubble],
          ),
        );
        expect(bridge.animationFor(1, 'b1')!.durationMs, 0);
        expect(bridge.animationFor(1, 'b1')!.progressAt(bridge.nowMs), 1.0);

        // Fresh page on ser 2 staggers bubbles in reading order by 70ms.
        bridge.ensurePageWatched(2);
        ctrl.setPage(
          2,
          const PageTranslateState(
            ser: 2,
            phase: PageTranslatePhase.ready,
            progress: 1.0,
            fromCache: false,
            bubbles: [sampleBubble, secondBubble],
          ),
        );
        final anim1 = bridge.animationFor(2, 'b1')!;
        final anim2 = bridge.animationFor(2, 'b2')!;
        expect(anim1.durationMs, ReaderTranslateBridge.wipeDurationMs);
        expect(anim2.startMs - anim1.startMs, ReaderTranslateBridge.staggerMs);

        // Source switch enters translating phase with empty bubbles -> old
        // bubbles stay retained on screen with flowing border (no flash back!).
        ctrl.setPage(
          1,
          const PageTranslateState(
            ser: 1,
            phase: PageTranslatePhase.translating,
            progress: 0.3,
            showingFallbackSource: true,
            bubbles: [],
          ),
        );
        expect(bridge.bubblesToPaint(1), hasLength(2));
        expect(bridge.isPageUpdatingExisting(1), isTrue);

        bridge.dispose();
      },
    );

    testWidgets(
      'showReaderBubbleMenu covers peek original, retranslate, re-OCR, edit, version rollback, and restore',
      (tester) async {
        final host = FakeImageTranslateHost();
        final ctrl = FakeReaderTranslateController();
        final bridge = ReaderTranslateBridge(host: host, controller: ctrl);
        addTearDown(bridge.dispose);

        final hit = BubbleHit(1, sampleBubble, sampleBubble.textBox);

        late BuildContext savedContext;
        await tester.pumpWidget(
          CupertinoApp(
            locale: const Locale('zh', 'CN'),
            supportedLocales: L10n.delegate.supportedLocales,
            localizationsDelegates: const [
              L10n.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            home: Builder(
              builder: (ctx) {
                savedContext = ctx;
                return const CupertinoPageScaffold(child: SizedBox.expand());
              },
            ),
          ),
        );

        // Open menu -> toggle show original.
        final f1 = showReaderBubbleMenu(
          context: savedContext,
          bridge: bridge,
          hit: hit,
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('こんにちは'), findsOneWidget);
        expect(find.text('显示原文'), findsOneWidget);
        expect(find.text('版本回退（第 1/2 版）'), findsOneWidget);
        expect(find.text('恢复成整页来源'), findsOneWidget);

        await tester.tap(find.text('显示原文'));
        await tester.pumpAndSettle();
        await f1;
        expect(bridge.isBubbleShowingOriginal(1, 'b1'), isTrue);

        // Open menu -> restore page source.
        final f2 = showReaderBubbleMenu(
          context: savedContext,
          bridge: bridge,
          hit: hit,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('恢复成整页来源'));
        await tester.pumpAndSettle();
        await f2;
        expect(
          ctrl.calls.any((c) => c.$1 == 'restoreBubble' && c.$2[1] == 'b1'),
          isTrue,
        );

        // Open menu -> version rollback -> pick Version 2 (index 1).
        final f3 = showReaderBubbleMenu(
          context: savedContext,
          bridge: bridge,
          hit: hit,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('版本回退（第 1/2 版）'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('第 2 版'));
        await tester.pumpAndSettle();
        await f3;
        expect(
          ctrl.calls.any(
            (c) =>
                c.$1 == 'selectVersion' &&
                c.$2[0] == 1 &&
                c.$2[1] == 'b1' &&
                c.$2[2] == 1,
          ),
          isTrue,
        );

        // Open menu -> edit translation.
        final f4 = showReaderBubbleMenu(
          context: savedContext,
          bridge: bridge,
          hit: hit,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('手动改译文…'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(CupertinoTextField), '手动译文');
        await tester.tap(find.text(L10n.of(savedContext).ok));
        await tester.pumpAndSettle();
        await f4;
        expect(
          ctrl.calls.any(
            (c) => c.$1 == 'editBubble' && c.$2[1] == 'b1' && c.$2[2] == '手动译文',
          ),
          isTrue,
        );
      },
    );
  });

  group('ReaderTranslateBridge patch ui.Image ownership and eviction', () {
    Future<ui.Image> makeTinyImage() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 4, 4),
        Paint()..color = const Color(0xFFFFFFFF),
      );
      final picture = recorder.endRecording();
      try {
        return await picture.toImage(4, 4);
      } finally {
        picture.dispose();
      }
    }

    testWidgets(
      'evicts and disposes cloned patch outside current group ±1 window without disposing controller handle',
      (tester) async {
        final origPage1 = await tester.runAsync(makeTinyImage);
        final origPage2 = await tester.runAsync(makeTinyImage);
        addTearDown(() {
          if (!origPage1!.debugDisposed) {
            origPage1.dispose();
          }
          if (!origPage2!.debugDisposed) {
            origPage2.dispose();
          }
        });

        final host = FakeImageTranslateHost();
        final ctrl = FakeReaderTranslateController()
          ..patches[(1, 'b1')] = origPage1!
          ..patches[(2, 'b1')] = origPage2!;
        final bridge = ReaderTranslateBridge(host: host, controller: ctrl);
        addTearDown(bridge.dispose);

        // Current page is 1 (window: 0..2) -> load patches for pages 1 and 2.
        expect(bridge.cachedPatchImage(1, 'b1'), isNull);
        expect(bridge.cachedPatchImage(2, 'b1'), isNull);
        await tester.pump();

        final clone1 = bridge.debugCachedPatchImage(1, 'b1');
        final clone2 = bridge.debugCachedPatchImage(2, 'b1');
        expect(clone1, isNotNull);
        expect(clone2, isNotNull);
        expect(identical(clone1, origPage1), isFalse);
        expect(clone1!.debugDisposed, isFalse);
        expect(origPage1.debugDisposed, isFalse);

        // Move visible page to 3 (window: 2..4) -> page 1 leaves window.
        ctrl.onVisibleGroupChanged(const [3], jump: false);
        await tester.pump();

        expect(bridge.debugCachedPatchImage(1, 'b1'), isNull);
        expect(clone1.debugDisposed, isTrue);
        // Controller's original handle MUST remain intact.
        expect(origPage1.debugDisposed, isFalse);
        // Page 2 is still inside window [2..4].
        expect(bridge.debugCachedPatchImage(2, 'b1'), same(clone2));
        expect(clone2!.debugDisposed, isFalse);
      },
    );

    testWidgets(
      'bridge.dispose() explicitly disposes all cached cloned patch images',
      (tester) async {
        final orig = await tester.runAsync(makeTinyImage);
        addTearDown(() {
          if (!orig!.debugDisposed) {
            orig.dispose();
          }
        });

        final host = FakeImageTranslateHost();
        final ctrl = FakeReaderTranslateController()
          ..patches[(1, 'b1')] = orig!;
        final bridge = ReaderTranslateBridge(host: host, controller: ctrl);

        expect(bridge.cachedPatchImage(1, 'b1'), isNull);
        await tester.pump();

        final clone = bridge.debugCachedPatchImage(1, 'b1')!;
        expect(clone.debugDisposed, isFalse);

        bridge.dispose();
        expect(clone.debugDisposed, isTrue);
        expect(bridge.cachedPatchImageCount, 0);
        // Controller's handle stays untouched.
        expect(orig.debugDisposed, isFalse);
      },
    );

    testWidgets(
      'async patchImage completing after bridge.dispose() does not leak or cache',
      (tester) async {
        final orig = await tester.runAsync(makeTinyImage);
        addTearDown(() {
          if (!orig!.debugDisposed) {
            orig.dispose();
          }
        });

        final completer = Completer<ui.Image?>();
        final host = FakeImageTranslateHost();
        final ctrl = _DelayedPatchController(completer);
        final bridge = ReaderTranslateBridge(host: host, controller: ctrl);

        expect(bridge.cachedPatchImage(1, 'b1'), isNull);
        bridge.dispose();

        completer.complete(orig);
        await tester.pump();

        expect(bridge.cachedPatchImageCount, 0);
        expect(orig!.debugDisposed, isFalse);
      },
    );

    testWidgets(
      'changing bubble patchFile evicts and disposes old clone then loads replacement',
      (tester) async {
        final origV1 = await tester.runAsync(makeTinyImage);
        final origV2 = await tester.runAsync(makeTinyImage);
        addTearDown(() {
          if (!origV1!.debugDisposed) {
            origV1.dispose();
          }
          if (!origV2!.debugDisposed) {
            origV2.dispose();
          }
        });

        final host = FakeImageTranslateHost();
        final ctrl = FakeReaderTranslateController()
          ..patches[(1, 'b1')] = origV1!;
        final bridge = ReaderTranslateBridge(host: host, controller: ctrl);
        addTearDown(bridge.dispose);

        await ctrl.setEnabled(true);
        ctrl.setPage(
          1,
          const PageTranslateState(
            ser: 1,
            phase: PageTranslatePhase.ready,
            progress: 1.0,
            fromCache: true,
            bubbles: [
              BubbleRender(
                bubbleId: 'b1',
                order: 0,
                textBox: Rect.fromLTWH(0.2, 0.2, 0.3, 0.3),
                text: '第一版',
                sourceText: '原文',
                glyphs: [],
                inkArgb: 0xFF111111,
                resultKey: 'system:v1:-:zh-Hans',
                version: 0,
                versionCount: 1,
                patchFile: 'patch_v1.png',
              ),
            ],
          ),
        );

        expect(
          bridge.cachedPatchImage(1, 'b1', patchFile: 'patch_v1.png'),
          isNull,
        );
        await tester.pump();

        final cloneV1 = bridge.debugCachedPatchImage(1, 'b1')!;
        expect(cloneV1.debugDisposed, isFalse);

        // Re-OCR generates a new patchFile -> old clone is disposed and replaced.
        ctrl.patches[(1, 'b1')] = origV2!;
        ctrl.setPage(
          1,
          const PageTranslateState(
            ser: 1,
            phase: PageTranslatePhase.ready,
            progress: 1.0,
            fromCache: true,
            bubbles: [
              BubbleRender(
                bubbleId: 'b1',
                order: 0,
                textBox: Rect.fromLTWH(0.2, 0.2, 0.3, 0.3),
                text: '第二版',
                sourceText: '原文修',
                glyphs: [],
                inkArgb: 0xFF111111,
                resultKey: 'system:v1:-:zh-Hans',
                version: 1,
                versionCount: 2,
                patchFile: 'patch_v2.png',
              ),
            ],
          ),
        );

        expect(cloneV1.debugDisposed, isTrue);
        expect(origV1.debugDisposed, isFalse);
        expect(bridge.debugCachedPatchImage(1, 'b1'), isNull);

        expect(
          bridge.cachedPatchImage(1, 'b1', patchFile: 'patch_v2.png'),
          isNull,
        );
        await tester.pump();

        final cloneV2 = bridge.debugCachedPatchImage(1, 'b1')!;
        expect(cloneV2.debugDisposed, isFalse);
        expect(identical(cloneV2, cloneV1), isFalse);
        expect(identical(cloneV2, origV2), isFalse);

        bridge.dispose();
        expect(cloneV2.debugDisposed, isTrue);
      },
    );

    for (final v1CompletesFirst in [false, true]) {
      testWidgets(
        'in-flight patchFile V1->V2 race (${v1CompletesFirst ? 'V1 returns before V2' : 'V1 returns after V2'}) caches only V2 and repaints without leaking V1',
        (tester) async {
          Future<ui.Image> makeImageWithColor(Color color) async {
            final recorder = ui.PictureRecorder();
            final canvas = Canvas(recorder);
            canvas.drawRect(
              const Rect.fromLTWH(0, 0, 4, 4),
              Paint()..color = color,
            );
            final picture = recorder.endRecording();
            try {
              return await picture.toImage(4, 4);
            } finally {
              picture.dispose();
            }
          }

          final origV1 = await tester.runAsync(
            () => makeImageWithColor(const Color(0xFFFF0000)),
          );
          final origV2 = await tester.runAsync(
            () => makeImageWithColor(const Color(0xFF00FF00)),
          );
          addTearDown(() {
            if (!origV1!.debugDisposed) {
              origV1.dispose();
            }
            if (!origV2!.debugDisposed) {
              origV2.dispose();
            }
          });

          final completerV1 = Completer<ui.Image?>();
          final completerV2 = Completer<ui.Image?>();
          final host = FakeImageTranslateHost();
          final ctrl = _QueuedPatchController([completerV1, completerV2]);
          final bridge = ReaderTranslateBridge(host: host, controller: ctrl);
          addTearDown(bridge.dispose);

          await ctrl.setEnabled(true);
          ctrl.setPage(
            1,
            const PageTranslateState(
              ser: 1,
              phase: PageTranslatePhase.ready,
              progress: 1.0,
              fromCache: true,
              bubbles: [
                BubbleRender(
                  bubbleId: 'b1',
                  order: 0,
                  textBox: Rect.fromLTWH(0.2, 0.2, 0.3, 0.3),
                  text: '第一版',
                  sourceText: '原文',
                  glyphs: [],
                  inkArgb: 0xFF111111,
                  resultKey: 'system:v1:-:zh-Hans',
                  version: 0,
                  versionCount: 1,
                  patchFile: 'patch_v1.png',
                ),
              ],
            ),
          );

          // Start V1 load (stays pending).
          expect(
            bridge.cachedPatchImage(1, 'b1', patchFile: 'patch_v1.png'),
            isNull,
          );
          expect(ctrl.patchRequestCount, 1);

          // While V1 is still in-flight, bubble updates to patch_v2.png.
          ctrl.setPage(
            1,
            const PageTranslateState(
              ser: 1,
              phase: PageTranslatePhase.ready,
              progress: 1.0,
              fromCache: true,
              bubbles: [
                BubbleRender(
                  bubbleId: 'b1',
                  order: 0,
                  textBox: Rect.fromLTWH(0.2, 0.2, 0.3, 0.3),
                  text: '第二版',
                  sourceText: '原文修',
                  glyphs: [],
                  inkArgb: 0xFF111111,
                  resultKey: 'system:v1:-:zh-Hans',
                  version: 1,
                  versionCount: 2,
                  patchFile: 'patch_v2.png',
                ),
              ],
            ),
          );

          // Subsequent paint MUST launch V2 immediately even though V1 is pending.
          expect(
            bridge.cachedPatchImage(1, 'b1', patchFile: 'patch_v2.png'),
            isNull,
          );
          expect(ctrl.patchRequestCount, 2);

          final repaintBefore = bridge.repaintTick.value;
          if (v1CompletesFirst) {
            // V1 resolves first -> ignored, does not cache, does not clear V2 in-flight.
            completerV1.complete(origV1);
            await tester.pump();
            expect(bridge.cachedPatchImageCount, 0);
            expect(bridge.debugCachedPatchImage(1, 'b1'), isNull);
            expect(origV1!.debugDisposed, isFalse);

            // V2 resolves -> cached as clone and triggers repaint.
            completerV2.complete(origV2);
            await tester.pump();
          } else {
            // V2 resolves first -> cached as clone and triggers repaint.
            completerV2.complete(origV2);
            await tester.pump();
            final cloneAfterV2 = bridge.debugCachedPatchImage(1, 'b1');
            expect(cloneAfterV2, isNotNull);

            // Late V1 resolves afterwards -> ignored, does not overwrite V2 or leak.
            completerV1.complete(origV1);
            await tester.pump();
            expect(bridge.debugCachedPatchImage(1, 'b1'), same(cloneAfterV2));
            expect(origV1!.debugDisposed, isFalse);
          }

          expect(bridge.repaintTick.value, greaterThan(repaintBefore));
          expect(bridge.cachedPatchImageCount, 1);
          final cachedV2 = bridge.cachedPatchImage(
            1,
            'b1',
            patchFile: 'patch_v2.png',
          );
          expect(cachedV2, isNotNull);
          expect(cachedV2!.debugDisposed, isFalse);
          expect(identical(cachedV2, origV2), isFalse);
          expect(ctrl.patchRequestCount, 2);

          // Verify pixel color is green (V2), never red (V1).
          final bytes = await tester.runAsync(
            () => cachedV2.toByteData(format: ui.ImageByteFormat.rawRgba),
          );
          expect(bytes!.getUint8(0), 0x00); // R
          expect(bytes.getUint8(1), 0xFF); // G
          expect(bytes.getUint8(2), 0x00); // B

          bridge.dispose();
          expect(cachedV2.debugDisposed, isTrue);
          expect(origV2!.debugDisposed, isFalse);
        },
      );
    }
  });
}

class _DelayedPatchController extends FakeReaderTranslateController {
  _DelayedPatchController(this._completer);

  final Completer<ui.Image?> _completer;

  @override
  Future<ui.Image?> patchImage(int ser, String bubbleId) => _completer.future;
}

class _QueuedPatchController extends FakeReaderTranslateController {
  _QueuedPatchController(this._completers);

  final List<Completer<ui.Image?>> _completers;
  int patchRequestCount = 0;

  @override
  Future<ui.Image?> patchImage(int ser, String bubbleId) {
    final idx = patchRequestCount++;
    return _completers[idx].future;
  }
}

class _TestReader extends ViewExtController {
  _TestReader(ViewExtState state) : super(state: state);

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: must_call_super
  void onReady() {}

  @override
  // ignore: must_call_super
  void onClose() {}

  @override
  void resetPageController() {}
}

class _TestSettings extends EhSettingService {
  _TestSettings({int preload = 3}) {
    viewMode.value = ViewMode.rightToLeft;
    preloadImage.value = preload;
  }

  @override
  // ignore: must_call_super
  void onInit() {}
}

class _TestState extends Fake implements ViewExtState {
  _TestState(this.ehSettingService, {required this.fileCount});

  @override
  final EhSettingService ehSettingService;
  @override
  int fileCount;
  @override
  bool bookFolded = false;
  @override
  String? gid = '2001';
  @override
  GalleryPageState? pageState;
  @override
  LoadFrom loadFrom = LoadFrom.gallery;
  @override
  ViewColumnMode columnMode = ViewColumnMode.single;
  @override
  int currentItemIndex = 0;
  @override
  double sliderValue = 0;
  @override
  ViewMode get viewMode => ehSettingService.viewMode.value;
  @override
  ReaderPagination get pagination =>
      ReaderPagination(mode: columnMode, imageCount: fileCount);
}
