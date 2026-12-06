import 'dart:async';

import 'package:eros_fe/adaptive/native_navigation.dart';
import 'package:eros_fe/component/setting/setting_scaffold.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/translate/providers/openai_compatible_provider.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:eros_fe/widget/cupertino/list_tile.dart';
import 'package:eros_fe/widget/cupertino/sliver_list_section.dart';
import 'package:flutter/cupertino.dart';
import 'package:sliver_tools/sliver_tools.dart';

/// Form page to configure, test, and save a custom translation API source
/// (OpenAI Compatible / DeepL / Custom).
class AddTranslateApiPage extends StatefulWidget {
  const AddTranslateApiPage({
    super.key,
    required this.host,
    this.initialConfig,
  });

  final ImageTranslateHost host;
  final TranslateSourceConfig? initialConfig;

  @override
  State<AddTranslateApiPage> createState() => _AddTranslateApiPageState();
}

class _AddTranslateApiPageState extends State<AddTranslateApiPage> {
  late TranslateSourceKind _kind;
  late final TextEditingController _nameController;
  late final TextEditingController _endpointController;
  final TextEditingController _apiKeyController = TextEditingController();
  late final TextEditingController _modelController;
  late final TextEditingController _priceController;
  late bool _confirmBeforeTranslate;

  bool _testing = false;
  bool _saving = false;
  SourceTestResult? _testResult;
  String? _validationError;

  bool get _isEditing => widget.initialConfig != null;

  bool get _hasExistingSecret {
    final ref = widget.initialConfig?.secretRef;
    return ref != null && ref.isNotEmpty;
  }

  bool get _isLocalOrLanOptionalKey {
    if (_hasExistingSecret || _kind == TranslateSourceKind.deepl) {
      return false;
    }
    final uri = Uri.tryParse(_endpointController.text.trim());
    return OpenAiCompatibleProvider.isLocalOrLanEndpoint(uri);
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.initialConfig;
    if (initial != null) {
      _kind = switch (initial.kind) {
        TranslateSourceKind.openAiCompatible ||
        TranslateSourceKind.deepl ||
        TranslateSourceKind.custom => initial.kind,
        _ => TranslateSourceKind.custom,
      };
      _nameController = TextEditingController(text: initial.displayName);
      _endpointController = TextEditingController(
        text: initial.endpoint?.toString() ?? '',
      );
      _modelController = TextEditingController(text: initial.model ?? '');
      _priceController = TextEditingController(
        text: initial.priceCnyPer1kTokens?.toString() ?? '',
      );
      _confirmBeforeTranslate = initial.confirmBeforeTranslate;
    } else {
      _kind = TranslateSourceKind.openAiCompatible;
      _nameController = TextEditingController();
      _endpointController = TextEditingController(
        text: 'https://api.openai.com/v1',
      );
      _modelController = TextEditingController(text: 'gpt-4o-mini');
      _priceController = TextEditingController(text: '0.01');
      _confirmBeforeTranslate = true;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _endpointController.dispose();
    _apiKeyController.dispose();
    _modelController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  void _onKindChanged(TranslateSourceKind next) {
    setState(() {
      _kind = next;
      _testResult = null;
      _validationError = null;
      if (next == TranslateSourceKind.deepl) {
        _endpointController.text = 'https://api-free.deepl.com/v2/translate';
        _modelController.text = '';
      } else if (next == TranslateSourceKind.openAiCompatible) {
        _endpointController.text = 'https://api.openai.com/v1';
        if (_modelController.text.isEmpty) {
          _modelController.text = 'gpt-4o-mini';
        }
      }
    });
  }

  bool get _canSave {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      return false;
    }
    final uri = Uri.tryParse(_endpointController.text.trim());
    return uri != null && uri.hasScheme && uri.host.isNotEmpty;
  }

  double? get _parsedPrice => double.tryParse(_priceController.text.trim());

  double? get _estimatedPageCost {
    final price = _parsedPrice;
    if (price == null || price <= 0) {
      return null;
    }
    // ~400 tokens average per manga page (0.4 * price per 1k tokens).
    return price * 0.4;
  }

  TranslateSourceDraft? _buildDraft() {
    final name = _nameController.text.trim();
    final endpointText = _endpointController.text.trim();
    final uri = Uri.tryParse(endpointText);
    if (name.isEmpty) {
      setState(() => _validationError = L10n.of(context).img_tr_api_name);
      return null;
    }
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      setState(() => _validationError = L10n.of(context).img_tr_api_endpoint);
      return null;
    }
    setState(() => _validationError = null);
    final model = _modelController.text.trim();
    return TranslateSourceDraft(
      kind: _kind,
      displayName: name,
      endpoint: uri,
      model: model.isEmpty ? null : model,
      priceCnyPer1kTokens: _parsedPrice,
      confirmBeforeTranslate: _confirmBeforeTranslate,
    );
  }

  Future<void> _testConnection() async {
    if (_testing) {
      return;
    }
    final draft = _buildDraft();
    if (draft == null) {
      return;
    }
    setState(() {
      _testing = true;
      _testResult = null;
    });
    try {
      final res = await widget.host.testSource(
        draft,
        apiKey: _apiKeyController.text.trim(),
        existingSourceId: widget.initialConfig?.id,
      );
      if (mounted) {
        setState(() => _testResult = res);
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _testResult = SourceTestResult(
            ok: false,
            failure: error is TranslateFailure
                ? error
                : SourceUnavailable(error.toString()),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _testing = false);
      }
    }
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final draft = _buildDraft();
    if (draft == null) {
      return;
    }
    setState(() => _saving = true);
    try {
      final key = _apiKeyController.text.trim();
      final initial = widget.initialConfig;
      if (initial != null) {
        await widget.host.updateCustomSource(
          initial.id,
          draft,
          apiKey: key.isEmpty ? null : key,
        );
      } else {
        await widget.host.addCustomSource(draft, apiKey: key);
      }
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _validationError = error.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final est = _estimatedPageCost;
    final canSave = _canSave;

    return SettingScaffold(
      title: _isEditing ? l10n.img_tr_api_edit_title : l10n.img_tr_api_title,
      actions: <NativeNavigationAction>[
        NativeNavigationAction(
          id: 'addTranslateApi.save',
          title: l10n.save,
          symbol: 'checkmark',
          enabled: !_saving,
          prominent: canSave && !_saving,
          onPressed: _saving ? null : _save,
        ),
      ],
      trailing: CupertinoButton(
        key: const ValueKey<String>('add-api-save-button'),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(44, 32),
        onPressed: _saving ? null : () => unawaited(_save()),
        child: _saving
            ? const CupertinoActivityIndicator(radius: 9)
            : Text(l10n.save),
      ),
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: <Widget>[
          SliverSafeArea(
            sliver: MultiSliver(
              children: <Widget>[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  sliver: SliverToBoxAdapter(
                    child:
                        CupertinoSlidingSegmentedControl<TranslateSourceKind>(
                          groupValue: _kind,
                          onValueChanged: (value) {
                            if (value != null) {
                              _onKindChanged(value);
                            }
                          },
                          children: <TranslateSourceKind, Widget>{
                            TranslateSourceKind.openAiCompatible: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              child: Text(l10n.img_tr_api_kind_openai),
                            ),
                            TranslateSourceKind.deepl: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              child: Text(l10n.img_tr_api_kind_deepl),
                            ),
                            TranslateSourceKind.custom: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              child: Text(l10n.img_tr_api_kind_custom),
                            ),
                          },
                        ),
                  ),
                ),
                SliverCupertinoListSection.listInsetGrouped(
                  footer: _validationError != null
                      ? Text(
                          _validationError!,
                          style: const TextStyle(
                            color: CupertinoColors.systemRed,
                          ),
                        )
                      : null,
                  children: <Widget>[
                    _fieldRow(
                      key: const ValueKey<String>('add-api-name-field'),
                      label: l10n.img_tr_api_name,
                      controller: _nameController,
                      placeholder: 'My API',
                      onChanged: (_) => setState(() => _validationError = null),
                    ),
                    _fieldRow(
                      key: const ValueKey<String>('add-api-endpoint-field'),
                      label: l10n.img_tr_api_endpoint,
                      controller: _endpointController,
                      placeholder: 'https://api.example.com/v1',
                      keyboardType: TextInputType.url,
                      onChanged: (_) => setState(() => _validationError = null),
                    ),
                    _fieldRow(
                      key: const ValueKey<String>('add-api-key-field'),
                      label: l10n.img_tr_api_key,
                      controller: _apiKeyController,
                      placeholder: _hasExistingSecret
                          ? l10n.img_tr_api_key_keep_hint
                          : _isLocalOrLanOptionalKey
                          ? l10n.img_tr_api_key_optional_local_hint
                          : _isEditing
                          ? l10n.img_tr_api_key_keep_hint
                          : 'sk-…',
                      obscureText: true,
                    ),
                    if (_kind != TranslateSourceKind.deepl)
                      _fieldRow(
                        key: const ValueKey<String>('add-api-model-field'),
                        label: l10n.img_tr_api_model,
                        controller: _modelController,
                        placeholder: 'gpt-4o-mini',
                      ),
                    _fieldRow(
                      key: const ValueKey<String>('add-api-price-field'),
                      label: l10n.img_tr_api_price,
                      controller: _priceController,
                      placeholder: '0.01',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    EhCupertinoListTile(
                      title: Text(l10n.img_tr_api_confirm_paid),
                      subtitle: Text(l10n.img_tr_api_confirm_paid_desc),
                      trailing: CupertinoSwitch(
                        key: const ValueKey<String>(
                          'add-api-confirm-paid-switch',
                        ),
                        value: _confirmBeforeTranslate,
                        onChanged: (value) =>
                            setState(() => _confirmBeforeTranslate = value),
                      ),
                    ),
                  ],
                ),
                if (est != null)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    sliver: SliverToBoxAdapter(
                      child: Text(
                        l10n.img_tr_api_estimate_per_page(
                          est.toStringAsFixed(4),
                        ),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: CupertinoColors.secondaryLabel.resolveFrom(
                            context,
                          ),
                        ),
                      ),
                    ),
                  ),
                SliverCupertinoListSection.listInsetGrouped(
                  footer: _buildTestResultFooter(context),
                  children: <Widget>[
                    EhCupertinoListTile(
                      key: const ValueKey<String>('add-api-test-button'),
                      title: Text(
                        _testing
                            ? l10n.img_tr_api_testing
                            : l10n.img_tr_api_test,
                        style: TextStyle(
                          color: CupertinoTheme.of(context).primaryColor,
                        ),
                      ),
                      trailing: _testing
                          ? const CupertinoActivityIndicator()
                          : null,
                      onTap: _testing
                          ? null
                          : () => unawaited(_testConnection()),
                    ),
                  ],
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  sliver: SliverToBoxAdapter(
                    child: SizedBox(
                      width: double.infinity,
                      child: CupertinoButton.filled(
                        key: const ValueKey<String>(
                          'add-api-inline-save-button',
                        ),
                        onPressed: _saving ? null : () => unawaited(_save()),
                        child: _saving
                            ? CupertinoActivityIndicator(
                                color: CupertinoColors.secondaryLabel
                                    .resolveFrom(context),
                              )
                            : Text(l10n.save),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _fieldRow({
    Key? key,
    required String label,
    required TextEditingController controller,
    String? placeholder,
    bool obscureText = false,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
  }) {
    return EhCupertinoListTile(
      title: SizedBox(width: 112, child: Text(label, maxLines: 2)),
      additionalInfo: Expanded(
        child: CupertinoTextField(
          key: key,
          controller: controller,
          placeholder: placeholder,
          obscureText: obscureText,
          keyboardType: keyboardType,
          onChanged: onChanged,
          decoration: null,
          textAlign: TextAlign.end,
          autocorrect: false,
          enableSuggestions: false,
        ),
      ),
    );
  }

  Widget? _buildTestResultFooter(BuildContext context) {
    final res = _testResult;
    if (res == null) {
      return null;
    }
    final l10n = L10n.of(context);
    if (!res.ok) {
      return Text(
        '${l10n.img_tr_api_test_fail}: ${res.failure ?? ''}',
        style: const TextStyle(color: CupertinoColors.systemRed),
      );
    }
    final latency = res.latency != null
        ? ' (${(res.latency!.inMilliseconds / 1000).toStringAsFixed(2)}s)'
        : '';
    final sampleLine = (res.sample != null && res.translated != null)
        ? '\n${res.sample} → ${res.translated}'
        : '';
    return Text(
      '✓ ${l10n.img_tr_api_test_ok}$latency$sampleLine',
      style: const TextStyle(color: CupertinoColors.systemGreen),
    );
  }
}
