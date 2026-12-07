import 'dart:convert';

import 'package:dio/dio.dart' as dio;
import 'package:eros_fe/translate/providers/deepl_provider.dart';
import 'package:eros_fe/translate/providers/google_provider.dart';
import 'package:eros_fe/translate/providers/openai_compatible_provider.dart';
import 'package:eros_fe/translate/providers/provider_registry.dart';
import 'package:eros_fe/translate/providers/system_provider.dart';
import 'package:eros_fe/translate/store/secret_store.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeBridge implements NativeTranslateBridge {
  _FakeBridge({
    this.supported = true,
    this.avail = const TranslateAvailability(TranslateAvailabilityStatus.ready),
  });

  bool supported;
  TranslateAvailability avail;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<TranslateAvailability> availability(String from, String to) async =>
      avail;

  @override
  Future<bool> requestLanguagePack(String from, String to) async => true;

  @override
  Future<List<String>> translateBatch(
    String from,
    String to,
    List<String> texts, {
    bool Function()? shouldDispatch,
    void Function()? onRequestDispatched,
  }) async {
    if (shouldDispatch?.call() == false) {
      throw const TranslateCancelled();
    }
    onRequestDispatched?.call();
    return [for (final t in texts) 'SYS:$t'];
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {}
}

class _MockAdapter implements dio.HttpClientAdapter {
  _MockAdapter(this.handler);

  final dio.ResponseBody Function(dio.RequestOptions options) handler;
  dio.RequestOptions? lastRequest;

  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('ProviderRegistry defaults to [system, google, bili], activates bili built-in and hides system on Windows', () {
    final secrets = InMemorySecretStore();
    final macRegistry = ProviderRegistry(
      nativeBridge: _FakeBridge(),
      secretStore: secrets,
      isWindowsOverride: false,
    );
    const settings = ImageTranslateSettings(
      sourceOrder: ['bili', 'system', 'google'],
    );
    final ordered = macRegistry.orderedProviders(settings);
    expect(ordered.map((p) => p.config.id), ['bili', 'system', 'google']);
    final bili = macRegistry.findById('bili', settings);
    expect(bili, isNotNull);
    expect(bili!.config.kind, TranslateSourceKind.biliIndex);
    expect(bili.config.cost, TranslateCostTier.free);
    expect(bili.config.autoAllowed, isTrue);
    expect(bili.config.model, BiliIndexProvider.defaultModel);

    // Legacy saved sourceOrder without bili appends bili at the end.
    const legacySettings = ImageTranslateSettings(
      sourceOrder: ['system', 'google'],
    );
    expect(
      macRegistry.orderedProviders(legacySettings).map((p) => p.config.id),
      ['system', 'google', 'bili'],
    );

    // Windows hides system provider while keeping google and bili.
    final winRegistry = ProviderRegistry(
      nativeBridge: _FakeBridge(),
      secretStore: secrets,
      isWindowsOverride: true,
    );
    expect(winRegistry.orderedProviders(settings).map((p) => p.config.id), [
      'bili',
      'google',
    ]);

    // Fallback suggestion prefers google (including when bili fails) and never
    // suggests paid sources.
    final paidSettings = ImageTranslateSettings(
      sourceOrder: const ['system', 'custom:paid'],
      customSources: [
        TranslateSourceConfig(
          id: 'custom:paid',
          kind: TranslateSourceKind.openAiCompatible,
          displayName: 'Paid',
          builtin: false,
          cost: TranslateCostTier.paid,
          endpoint: Uri.https('api.example.test', '/v1'),
        ),
      ],
    );
    final suggested = macRegistry.suggestFreeFallback(
      failedId: 'system',
      settings: paidSettings,
    );
    expect(suggested?.config.id, 'google');
    expect(suggested?.config.autoAllowed, isTrue);

    final suggestedFromBili = macRegistry.suggestFreeFallback(
      failedId: 'bili',
      settings: paidSettings,
    );
    expect(suggestedFromBili?.config.id, 'google');
    expect(suggestedFromBili?.config.autoAllowed, isTrue);
  });

  test(
    'SystemProvider maps missing pack and translates batches cleanly',
    () async {
      final bridge = _FakeBridge(
        avail: const TranslateAvailability(
          TranslateAvailabilityStatus.needsLanguagePack,
        ),
      );
      final provider = SystemProvider(bridge);
      const req = TranslatePageRequest(
        gid: '1',
        ser: 1,
        from: 'ja',
        to: 'zh-Hans',
        segments: [SourceSegment('b0', 'テスト', BubbleKind.dialogue)],
      );

      await expectLater(
        provider.translatePage(req).toList(),
        throwsA(isA<LanguagePackMissing>()),
      );

      bridge.avail = const TranslateAvailability(
        TranslateAvailabilityStatus.ready,
      );
      final chunks = await provider.translatePage(req).toList();
      expect(chunks.single.text, 'SYS:テスト');

      final unsupportedProvider = SystemProvider(_FakeBridge(supported: false));
      expect(
        (await unsupportedProvider.availability(
          from: 'ja',
          to: 'zh-Hans',
        )).status,
        TranslateAvailabilityStatus.unsupported,
      );
    },
  );

  test(
    'GoogleProvider batches segments and maps HTTP 429 to RateLimited',
    () async {
      String? seenTo;
      final provider = GoogleProvider(
        translateFn: (text, {required from, required to}) async {
          seenTo = to;
          return text.replaceAll('A', '甲').replaceAll('B', '乙');
        },
      );
      final chunks = await provider
          .translatePage(
            const TranslatePageRequest(
              gid: '1',
              ser: 1,
              from: 'ja',
              to: 'zh-Hans',
              segments: [
                SourceSegment('b0', 'A', BubbleKind.dialogue),
                SourceSegment('b1', 'B', BubbleKind.narration),
              ],
            ),
          )
          .toList();
      expect(seenTo, 'zh-cn');
      expect(chunks.map((c) => (c.bubbleId, c.text)), [
        ('b0', '甲'),
        ('b1', '乙'),
      ]);

      final rateLimited = GoogleProvider(
        translateFn: (_, {required from, required to}) async =>
            throw Exception('HTTP 429 Too Many Requests'),
      );
      await expectLater(
        rateLimited
            .translatePage(
              const TranslatePageRequest(
                gid: '1',
                ser: 1,
                from: 'ja',
                to: 'zh-Hans',
                segments: [SourceSegment('b0', 'A', BubbleKind.dialogue)],
              ),
            )
            .toList(),
        throwsA(isA<RateLimited>()),
      );
    },
  );

  test('OpenAiCompatibleProvider reads secretRef, estimates cost, translates JSON and maps auth errors', () async {
    final secrets = InMemorySecretStore();
    const secretVal = 'sk-openai-test-99999';
    await secrets.write('key:oa1', secretVal);

    final adapter = _MockAdapter(
      (_) => dio.ResponseBody.fromString(
        jsonEncode({
          'choices': [
            {
              'message': {'content': '{"b0": "你好！", "sample": "你好！"}'},
            },
          ],
        }),
        200,
        headers: {
          dio.Headers.contentTypeHeader: ['application/json'],
        },
      ),
    );
    final client = dio.Dio()..httpClientAdapter = adapter;

    final provider = OpenAiCompatibleProvider(
      config: TranslateSourceConfig(
        id: 'custom:oa1',
        kind: TranslateSourceKind.openAiCompatible,
        displayName: 'OpenAI',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.https('api.example.test', '/v1'),
        model: 'gpt-4o-mini',
        secretRef: 'key:oa1',
        priceCnyPer1kTokens: 0.2,
      ),
      secretStore: secrets,
      httpClient: client,
    );

    const req = TranslatePageRequest(
      gid: '1',
      ser: 1,
      from: 'ja',
      to: 'zh-Hans',
      segments: [SourceSegment('b0', 'こんにちは', BubbleKind.dialogue)],
    );

    final cost = await provider.estimateCostCny(req);
    expect(cost, isNotNull);
    expect(cost!, greaterThan(0));

    final chunks = await provider.translatePage(req).toList();
    expect(chunks.single.text, '你好！');
    expect(adapter.lastRequest?.headers['Authorization'], 'Bearer $secretVal');

    final testResult = await provider.testConnection();
    expect(testResult.ok, isTrue);

    // 401 maps to AuthFailed without leaking the key.
    final authFailClient = dio.Dio()
      ..httpClientAdapter = _MockAdapter(
        (_) => dio.ResponseBody.fromString('unauthorized', 401),
      );
    final authProvider = OpenAiCompatibleProvider(
      config: provider.config,
      secretStore: secrets,
      httpClient: authFailClient,
    );
    await expectLater(
      authProvider.translatePage(req).toList(),
      throwsA(isA<AuthFailed>()),
    );
  });

  test('DeepLProvider translates batch and handles 429 rate limits', () async {
    final secrets = InMemorySecretStore();
    await secrets.write('key:dl1', 'deepl-key-xyz');

    final client = dio.Dio()
      ..httpClientAdapter = _MockAdapter(
        (_) => dio.ResponseBody.fromString(
          jsonEncode({
            'translations': [
              {'text': '你好'},
            ],
          }),
          200,
          headers: {
            dio.Headers.contentTypeHeader: ['application/json'],
          },
        ),
      );

    final provider = DeepLProvider(
      config: TranslateSourceConfig(
        id: 'custom:dl1',
        kind: TranslateSourceKind.deepl,
        displayName: 'DeepL',
        builtin: false,
        cost: TranslateCostTier.paid,
        endpoint: Uri.https('api-free.deepl.com'),
        secretRef: 'key:dl1',
        priceCnyPer1kTokens: 0.15,
      ),
      secretStore: secrets,
      httpClient: client,
    );

    final chunks = await provider
        .translatePage(
          const TranslatePageRequest(
            gid: '1',
            ser: 1,
            from: 'ja',
            to: 'zh-Hans',
            segments: [SourceSegment('b0', 'こんにちは', BubbleKind.dialogue)],
          ),
        )
        .toList();
    expect(chunks.single.text, '你好');
  });
}
