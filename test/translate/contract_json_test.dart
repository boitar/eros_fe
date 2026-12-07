import 'dart:convert';
import 'dart:ui';

import 'package:eros_fe/translate/translate.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_image_translate_host.dart';
import 'fakes/fake_reader_translate_controller.dart';

const _box = Rect.fromLTRB(0.1, 0.2, 0.4, 0.6);
const _system = 'system:v1:-:zh-Hans';
const _google = 'google:v1:-:zh-Hans';
final _time = DateTime.utc(2026, 12, 3, 1, 2, 3, 4, 5);

Map<String, Object?> _roundTrip(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

TranslationVersion _version(String text) => TranslationVersion(
  texts: {'a': text},
  createdAt: _time,
  ocrRevisions: const {'a': 2},
  costCny: 0.04,
  model: 'fixture',
);

TranslationLayer _layer() => TranslationLayer(
  imageKey: 'eh:test',
  gid: '123',
  ser: 1,
  imageWidth: 800,
  imageHeight: 1200,
  detectorId: 'detector',
  ocrId: 'ocr',
  sourceLang: 'ja',
  updatedAt: _time,
  bubbles: const [
    TranslationBubble(
      id: 'a',
      order: 0,
      kind: BubbleKind.dialogue,
      textBox: _box,
      bubbleBox: _box,
      orientation: TextOrientation.vertical,
      sourceText: '話',
      ocrRevision: 2,
      inkArgb: 0xff332211,
      patchFile: '123/a.png',
      patchRect: _box,
    ),
    TranslationBubble(
      id: 'b',
      order: 1,
      kind: BubbleKind.narration,
      textBox: _box,
      orientation: TextOrientation.horizontal,
      sourceText: '説明',
    ),
  ],
  results: {
    _system: TranslationSourceResult(
      resultKey: _system,
      sourceId: 'system',
      versions: [_version('旧译'), _version('新译')],
      current: 1,
    ),
    _google: TranslationSourceResult(
      resultKey: _google,
      sourceId: 'google',
      versions: [_version('谷歌')],
      current: 0,
    ),
  },
  pins: const {
    'a': BubblePin(
      bubbleId: 'a',
      resultKey: _system,
      version: 0,
      editedText: '手改',
    ),
  },
);

void main() {
  test(
    'layer round-trips nested versions, optional PNG rectangles and pins',
    () {
      final layer = _layer();
      final json = _roundTrip(layer.toJson());
      final restored = TranslationLayer.fromJson(json);
      expect(restored.toJson(), json);
      expect(restored.bubbles.first.toJson()['textBox'], {
        'left': 0.1,
        'top': 0.2,
        'right': 0.4,
        'bottom': 0.6,
      });
      expect(restored.bubbles.first.patchRect, _box);
      expect(restored.bubbles.last.patchRect, isNull);
      expect(restored.bubbles.last.bubbleBox, isNull);
      expect(restored.results[_system]!.currentVersion.texts['a'], '新译');
      expect(restored.results[_system]!.currentVersion.ocrRevisions, {'a': 2});
      expect(restored.updatedAt, _time);
      expect(restored.pins['a']!.editedText, '手改');
    },
  );

  test(
    'edit, pinned version, current version and missing text resolve in order',
    () {
      final layer = _layer();
      String? pinned(BubblePin pin) =>
          layer.copyWith(pins: {'a': pin}).textFor('a', _google);
      expect(layer.textFor('a', _google), '手改');
      expect(pinned(const BubblePin(bubbleId: 'a', editedText: '')), '');
      expect(
        pinned(const BubblePin(bubbleId: 'a', resultKey: _system, version: 0)),
        '旧译',
      );
      expect(
        pinned(const BubblePin(bubbleId: 'a', resultKey: _system, version: 9)),
        '谷歌',
      );
      expect(
        pinned(
          const BubblePin(bubbleId: 'a', resultKey: 'missing', version: 0),
        ),
        '谷歌',
      );
      final unpinned = layer.copyWith(pins: {});
      expect(unpinned.textFor('a', _system), '新译');
      expect(unpinned.textFor('a', 'missing'), isNull);
      expect(unpinned.textFor('b', _system), isNull);
      expect(layer.pins, isNotEmpty);
    },
  );

  test('textFor rejects stale ocrRevision versions while preserving pin.editedText', () {
    final base = _layer();
    // Bump bubble 'a' ocrRevision from 2 -> 3 while existing versions still record 2.
    final bumpedBubbles = [
      const TranslationBubble(
        id: 'a',
        order: 0,
        kind: BubbleKind.dialogue,
        textBox: _box,
        bubbleBox: _box,
        orientation: TextOrientation.vertical,
        sourceText: '新しい話',
        ocrRevision: 3,
        inkArgb: 0xff332211,
        patchFile: '123/a.png',
        patchRect: _box,
      ),
      base.bubbles[1],
    ];

    // 1. pin.editedText still wins even after ocrRevision increments.
    final editedLayer = base.copyWith(bubbles: bumpedBubbles);
    expect(editedLayer.textFor('a', _system), '手改');

    // 2. Unpinned stale version returns null (does not leak outdated translation).
    final unpinnedStale = editedLayer.copyWith(pins: const {});
    expect(unpinnedStale.textFor('a', _system), isNull);
    expect(unpinnedStale.textFor('a', _google), isNull);

    // 3. Pinned stale version (ocrRevision 2) is skipped; if fallback target
    //    has a fresh version (ocrRevision 3), it resolves to the fresh one.
    final freshGoogle = TranslationSourceResult(
      resultKey: _google,
      sourceId: 'google',
      versions: [
        TranslationVersion(
          texts: const {'a': '新谷歌译文'},
          createdAt: _time,
          ocrRevisions: const {'a': 3},
        ),
      ],
      current: 0,
    );
    final stalePinLayer = editedLayer.copyWith(
      results: {...editedLayer.results, _google: freshGoogle},
      pins: const {
        'a': BubblePin(bubbleId: 'a', resultKey: _system, version: 0),
      },
    );
    expect(stalePinLayer.textFor('a', _system), isNull);
    expect(stalePinLayer.textFor('a', _google), '新谷歌译文');

    // 4. Version missing bubbleId in ocrRevisions is treated as stale -> null.
    final missingRevResult = TranslationSourceResult(
      resultKey: _google,
      sourceId: 'google',
      versions: [
        TranslationVersion(
          texts: const {'a': '无版本记录'},
          createdAt: _time,
          ocrRevisions: const {},
        ),
      ],
      current: 0,
    );
    final missingRevLayer = unpinnedStale.copyWith(
      results: {_google: missingRevResult},
    );
    expect(missingRevLayer.textFor('a', _google), isNull);
  });

  test('invalid result version is rejected on construction and decoding', () {
    final history = [_version('one')];
    TranslationSourceResult result(int index) => TranslationSourceResult(
      resultKey: _system,
      sourceId: 'system',
      versions: history,
      current: index,
    );
    final good = result(0);
    for (final index in [-1, 1]) {
      expect(() => result(index), throwsRangeError);
      expect(
        () => TranslationSourceResult.fromJson({
          ...good.toJson(),
          'current': index,
        }),
        throwsRangeError,
      );
    }
    history.clear();
    expect(good.currentVersion.texts['a'], 'one');
    expect(() => good.versions.clear(), throwsUnsupportedError);
    expect(() => result(0), throwsArgumentError);
    expect(
      () => TranslationSourceResult.fromJson({
        ...good.toJson(),
        'versions': const [],
      }),
      throwsArgumentError,
    );
  });

  test('settings ignore future fields and preserve supported values', () {
    final settings = ImageTranslateSettings.fromJson(const {
      'future': [1, 2],
      'targetLang': 'en',
      'wifiOnly': true,
      'prefetch': 'p3',
    });
    expect(
      settings.toJson(),
      const ImageTranslateSettings(
        targetLang: 'en',
        wifiOnly: true,
        prefetch: PrefetchPolicy.p3,
      ).toJson(),
    );
    expect(settings.sourceOrder, ['system', 'google', 'bili']);
    expect(settings.biliModel, ImageTranslateSettings.defaultBiliModel);
    expect(ImageTranslateSettings.hiveKey, 'image_translate_settings_v1');
  });

  test('unknown settings enums independently fall back to their defaults', () {
    const defaults = ImageTranslateSettings();
    final json = {
      ...defaults.toJson(),
      for (final key in [
        'onOpen',
        'onSourceError',
        'fontSize',
        'sfx',
        'horizontal',
        'prefetch',
        'recognition',
        'retention',
      ])
        key: 'future-value',
    };
    expect(ImageTranslateSettings.fromJson(json).toJson(), defaults.toJson());
  });

  test('custom source settings round-trip references and fail closed on future cost tiers', () {
    final config = TranslateSourceConfig(
      id: 'custom:1',
      kind: TranslateSourceKind.openAiCompatible,
      displayName: 'Example',
      builtin: false,
      cost: TranslateCostTier.paid,
      endpoint: Uri.https('example.test', '/v1'),
      secretRef: 'key:1',
      promptVersion: '1',
      model: 'fixture',
      priceCnyPer1kTokens: 0.25,
      extra: const {'format': 'json'},
    );
    final settings = ImageTranslateSettings(
      sourceOrder: [config.id, 'system'],
      customSources: [config],
    );
    final restored = ImageTranslateSettings.fromJson(
      _roundTrip(settings.toJson()),
    );
    expect(restored.toJson(), settings.toJson());
    expect(restored.customSources.single.autoAllowed, isFalse);
    expect(restored.customSources.single.endpoint, config.endpoint);
    final future = TranslateSourceConfig.fromJson({
      ...config.toJson(),
      'kind': 'future',
      'cost': 'future',
    });
    expect(future.kind, TranslateSourceKind.custom);
    expect(future.autoAllowed, isFalse);
  });

  test(
    'UI fakes expose source order, page notifiers and toggle events',
    () async {
      final host = FakeImageTranslateHost();
      addTearDown(host.dispose);
      const testCredential = 'fake-key-for-storage-boundary-test';
      final source = await host.addCustomSource(
        TranslateSourceDraft(
          kind: TranslateSourceKind.deepl,
          displayName: 'Example',
          endpoint: Uri.https('example.test'),
        ),
        apiKey: testCredential,
      );
      await host.reorderSources([source.id, 'google', 'system']);
      expect((await host.listSources()).map((s) => s.config.id), [
        source.id,
        'google',
        'system',
      ]);
      expect(
        jsonEncode(host.settings.value.toJson()),
        isNot(contains(testCredential)),
      );
      await expectLater(host.removeCustomSource('system'), throwsStateError);
      await host.removeCustomSource(source.id);
      final reader = FakeReaderTranslateController();
      addTearDown(reader.dispose);
      final firstEvent = reader.events.first;
      await reader.toggle();
      expect((await firstEvent as TranslateToggled).enabled, isTrue);
      final page = reader.page(2);
      reader.setPage(
        2,
        const PageTranslateState(ser: 2, phase: PageTranslatePhase.recognizing),
      );
      expect(page.value.phase, PageTranslatePhase.recognizing);
      expect(reader.snapshot.value.enabled, isTrue);
    },
  );
}
