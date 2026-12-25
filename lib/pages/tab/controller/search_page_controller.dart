import 'dart:collection';

import 'package:eros_fe/common/controller/quicksearch_controller.dart';
import 'package:eros_fe/common/controller/tag_trans_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/layout_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/pages/tab/controller/favorite/fav_search_scope.dart';
import 'package:eros_fe/pages/tab/controller/favorite/favorite_tabbar_controller.dart';
import 'package:eros_fe/pages/tab/view/list/tab_base.dart';
import 'package:eros_fe/route/navigator_util.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/store/db/entity/tag_translat.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:eros_fe/utils/tag_search.dart';
import 'package:eros_fe/utils/vibrate.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher_string.dart';

import '../fetch_list.dart';
import 'default_tabview_controller.dart';

enum SearchType {
  normal,
  watched,
  favorite,
}

enum ListType {
  gallery,
  tag,
  init,
}

/// Zero-result tag-search fallback descriptor offered on the normal search
/// empty state (never fires an automatic second request).
class SearchTagFallback {
  const SearchTagFallback({
    required this.originalQuery,
    required this.fallbackKeyword,
    required this.formattedKeywordQuery,
  });

  final String originalQuery;
  final String fallbackKeyword;
  final String formattedKeywordQuery;
}

class SearchPageController extends DefaultTabViewController {
  SearchPageController({SearchRepository? repository, String? controllerTag})
      : repository = repository,
        controllerTag = controllerTag ?? searchPageCtrlTag,
        _initialFallbackKeyword = repository?.fallbackKeyword?.trim(),
        _initialFallbackForQuery = repository?.searchText?.trim();

  final SearchRepository? repository;
  final String controllerTag;

  late bool _autoComplete = false;
  late final String tabIndex = 'search_$controllerTag';

  final RxBool _textIsGalleryUrl = false.obs;
  bool get textIsGalleryUrl => _textIsGalleryUrl.value;
  set textIsGalleryUrl(bool val) => _textIsGalleryUrl.value = val;
  bool? _lastClearBtnHasText;
  String? _jumpToUrl;
  String? _galleryUrlSourceText;
  int _searchRequestSeq = 0;
  String? _initialFallbackKeyword;
  String? _initialFallbackForQuery;

  /// Pure resolver for zero-result tag-search fallback state.
  static SearchTagFallback? resolveTagFallback({
    required bool isFavoriteSearch,
    required ListType listType,
    required String searchText,
    String? initialFallbackForQuery,
    String? initialFallbackKeyword,
  }) {
    if (isFavoriteSearch || listType != ListType.gallery) {
      return null;
    }
    final current = searchText.trim();
    if (current.isEmpty) {
      return null;
    }

    final parsed = parseNamespacedTagSearch(current);
    if (parsed == null) {
      return null;
    }

    final trimmedInitial = initialFallbackKeyword?.trim();
    final candidate = (initialFallbackForQuery != null &&
            current == initialFallbackForQuery.trim() &&
            trimmedInitial != null &&
            trimmedInitial.isNotEmpty)
        ? trimmedInitial
        : parsed.fallbackKeyword;
    if (candidate.isEmpty) {
      return null;
    }
    final formatted = formatKeywordSearch(candidate);
    if (formatted.isEmpty || formatted == current) {
      return null;
    }
    return SearchTagFallback(
      originalQuery: current,
      fallbackKeyword: candidate,
      formattedKeywordQuery: formatted,
    );
  }

  /// Resolves a zero-result keyword fallback when a single-tag search yields
  /// no galleries in normal/watched search.
  SearchTagFallback? get activeTagFallback => resolveTagFallback(
        isFavoriteSearch: isFavoriteSearch,
        listType: listType,
        searchText: searchText,
        initialFallbackForQuery: _initialFallbackForQuery,
        initialFallbackKeyword: _initialFallbackKeyword,
      );

  /// Replaces the current zero-result tag query with [fallbackKeyword] and
  /// triggers an on-demand keyword search.
  Future<void> applyKeywordFallback(String fallbackKeyword) async {
    final query = formatKeywordSearch(fallbackKeyword);
    if (query.isEmpty) {
      return;
    }
    _autoComplete = false;
    _initialFallbackKeyword = null;
    _initialFallbackForQuery = null;
    _jumpToUrl = null;
    _galleryUrlSourceText = null;
    textIsGalleryUrl = false;
    // Synchronize lastSearchText BEFORE updating searchTextController so the
    // 500ms `_delayedSearch` listener sees no uncommitted text delta and never
    // switches `listType` back from `ListType.gallery` to `ListType.tag`.
    lastSearchText = query;
    searchText = query;
    searchTextController.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
    dismissKeyboard(hidePlatformKeyboard: true);
    await onEditingComplete();
  }

  /// Releases focus from the search field and clears active IME composing.
  /// When [hidePlatformKeyboard] is true, also clears any stray primary focus
  /// and asks the platform text input channel to hide the soft keyboard.
  void dismissKeyboard({bool hidePlatformKeyboard = false}) {
    if (isClosed) {
      return;
    }
    if (searchTextController.value.composing.isValid) {
      searchTextController.clearComposing();
    }
    if (searchFocusNode.hasFocus) {
      searchFocusNode.unfocus();
    }
    if (hidePlatformKeyboard) {
      final primaryFocus = FocusManager.instance.primaryFocus;
      if (primaryFocus != null && primaryFocus != searchFocusNode) {
        primaryFocus.unfocus();
      }
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    }
  }

  bool get translateSearchHistory => ehSettingService.translateSearchHistory;
  set translateSearchHistory(bool value) =>
      ehSettingService.translateSearchHistory = value;

  final TagTransController tagTransController = Get.find<TagTransController>();

  // 搜索输入框的控制器
  late final TextEditingController searchTextController =
      TextEditingController();

  bool get textIsNotEmpty => searchTextController.text.isNotEmpty;

  String get placeholderText {
    final BuildContext context = Get.context!;
    // logger.t('$searchType');
    switch (searchType) {
      case SearchType.favorite:
        return '${L10n.of(context).search} ${L10n.of(context).tab_favorite}';
      case SearchType.watched:
        return '${L10n.of(context).search} ${L10n.of(context).tab_watched}';
      case SearchType.normal:
      default:
        return '${L10n.of(context).search} ${L10n.of(context).tab_gallery}';
    }
  }

  final Rx<ListType> _listType = ListType.init.obs;
  ListType get listType => _listType.value;
  set listType(ListType val) => _listType.value = val;

  final RxList<TagTranslat> qryTags = <TagTranslat>[].obs;
  late String currQryText;

  FocusNode searchFocusNode = FocusNode();

  late DateTime _lastInputCompleteAt; //上次输入完成时间

  final _lastSearchText = ''.obs;

  String get lastSearchText => _lastSearchText.value;

  set lastSearchText(String val) => _lastSearchText.value = val;

  /// 自动获取焦点
  bool autofocus = false;

  final QuickSearchController quickSearchController = Get.find();
  final LocaleService localeService = Get.find();

  bool get isTagTranslat => ehSettingService.isTagTranslate;

  /// 控制右侧按钮展开折叠
  bool get isSearchBarComp => ehSettingService.isSearchBarComp.value;

  set isSearchBarComp(bool val) => ehSettingService.isSearchBarComp.value = val;

  /// Active field scope when [searchType] is [SearchType.favorite].
  final Rx<FavSearchScope> favSearchScope = FavSearchScope.all.obs;

  /// Active folder filter (`'a'` for all folders, or `'0'`..`'9'`) when
  /// [searchType] is [SearchType.favorite].
  final RxString favSearchCat = 'a'.obs;

  /// Active preview item for unfolded iPhone Duo list-detail favorites search.
  final Rx<GalleryProvider?> selectedPreviewGallery =
      Rx<GalleryProvider?>(null);

  bool get isFavoriteSearch => searchType == SearchType.favorite;

  String get effectiveSearchText => isFavoriteSearch
      ? buildFavoriteSearchQuery(searchText, favSearchScope.value)
      : searchText;

  void setFavSearchScope(FavSearchScope scope) {
    if (favSearchScope.value == scope) {
      return;
    }
    favSearchScope.value = scope;
    if (listType == ListType.gallery && searchText.trim().isNotEmpty) {
      dismissKeyboard(hidePlatformKeyboard: true);
      _startSearch();
    }
  }

  void setFavSearchCat(String favcat) {
    if (favSearchCat.value == favcat) {
      return;
    }
    favSearchCat.value = favcat;
    if (listType == ListType.gallery && searchText.trim().isNotEmpty) {
      dismissKeyboard(hidePlatformKeyboard: true);
      _startSearch();
    }
  }

  void searchInAllFields() {
    favSearchScope.value = FavSearchScope.all;
    if (searchText.trim().isNotEmpty) {
      dismissKeyboard(hidePlatformKeyboard: true);
      listType = ListType.gallery;
      _startSearch();
    }
  }

  void searchInAllFolders() {
    favSearchCat.value = 'a';
    if (searchText.trim().isNotEmpty) {
      dismissKeyboard(hidePlatformKeyboard: true);
      listType = ListType.gallery;
      _startSearch();
    }
  }

  Future<void> applyFavoriteRecentSearch(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return;
    }
    _autoComplete = false;
    lastSearchText = trimmed;
    searchText = trimmed;
    searchTextController.value = TextEditingValue(
      text: trimmed,
      selection: TextSelection.collapsed(offset: trimmed.length),
    );
    dismissKeyboard(hidePlatformKeyboard: true);
    await onEditingComplete();
  }

  void removeGidsLocally(Set<String> gids) {
    final current = state;
    if (current == null || gids.isEmpty) {
      return;
    }
    final nextList =
        current.where((item) => !gids.contains(item.gid)).toList();
    if (selectedPreviewGallery.value != null &&
        gids.contains(selectedPreviewGallery.value!.gid)) {
      selectedPreviewGallery.value =
          nextList.isNotEmpty ? nextList.first : null;
    }
    change(nextList, status: RxStatus.success());
  }

  @override
  FetchListClient getFetchListClient(FetchParams fetchParams) {
    if (isFavoriteSearch) {
      fetchParams
        ..galleryListType = _currListType
        ..favcat = favSearchCat.value
        ..searchText = buildFavoriteSearchQuery(
          fetchParams.searchText ?? searchText,
          favSearchScope.value,
        );
    } else {
      fetchParams.galleryListType = _currListType;
    }
    return SearchFetchListClient(
      fetchParams: fetchParams,
      globalSearch: true,
    );
  }

  /// 执行搜索
  Future<void> _startSearch({bool clear = true}) async {
    final int seq = ++_searchRequestSeq;
    resetResultPage();

    searchText = searchTextController.text.trim();

    if (searchText.isNotEmpty) {
      _addHistory();

      if (clear) {
        change(state, status: RxStatus.loading());
      }

      try {
        final rult = await fetchData(refresh: true);
        if (isClosed || seq != _searchRequestSeq) {
          return;
        }
        if (rult == null) {
          change(null, status: RxStatus.loading());
          return;
        }

        nextGid = rult.nextGid;
        prevGid = rult.prevGid;
        nextPage = rult.nextPage;
        prevPage = rult.prevPage;
        maxPage = rult.maxPage;

        final results = rult.gallerys ?? [];
        if (isFavoriteSearch) {
          final currentPreview = selectedPreviewGallery.value?.gid;
          selectedPreviewGallery.value = results.firstWhereOrNull(
                (item) => item.gid == currentPreview,
              ) ??
              results.firstOrNull;
        }
        change(results, status: RxStatus.success());
      } catch (err) {
        if (isClosed || seq != _searchRequestSeq) {
          return;
        }
        change(null, status: RxStatus.error(err.toString()));
      }
    } else {
      state?.clear();
      update();
    }
  }

  /// 点击键盘完成
  Future<void> onEditingComplete({bool clear = true}) async {
    dismissKeyboard(hidePlatformKeyboard: true);
    isBackgroundRefresh = false;
    if (!(cancelToken?.isCancelled ?? false)) {
      cancelToken?.cancel();
    }
    final trimmed = searchTextController.text.trim();
    lastSearchText = trimmed;
    searchText = trimmed;
    change(state, status: RxStatus.success());
    listType = ListType.gallery;
    await _startSearch(clear: clear);
  }

  void _syncClearBtnState() {
    final trimmed = searchTextController.text.trim();
    if (searchText != trimmed) {
      searchText = trimmed;
    }
    var clearBtnChanged = false;
    final hasText = textIsNotEmpty;
    if (_lastClearBtnHasText != hasText) {
      _lastClearBtnHasText = hasText;
      clearBtnChanged = true;
    }
    if (trimmed != _galleryUrlSourceText) {
      _jumpToUrl = null;
      _galleryUrlSourceText = null;
      if (textIsGalleryUrl) {
        textIsGalleryUrl = false;
        clearBtnChanged = true;
      }
    }
    if (clearBtnChanged) {
      update([GetIds.SEARCH_CLEAR_BTN]);
    }
  }

  /// 延迟搜索
  Future<void> _delayedSearch() async {
    _syncClearBtnState();
    logger.t(' _delayedSearch');
    const Duration _duration = Duration(milliseconds: 500);
    _lastInputCompleteAt = DateTime.now();
    await Future<void>.delayed(_duration);
    if (isClosed) return;

    final querySnapshot = searchTextController.text.trim();
    if (lastSearchText.trim() != querySnapshot &&
        DateTime.now().difference(_lastInputCompleteAt) >= _duration) {
      if (querySnapshot.isEmpty) {
        logger.t('ListType to ListType.init');
        listType = ListType.init;
        _jumpToUrl = null;
        _galleryUrlSourceText = null;
        if (textIsGalleryUrl) {
          textIsGalleryUrl = false;
          update([GetIds.SEARCH_CLEAR_BTN]);
        }
        return;
      }

      lastSearchText = querySnapshot;

      if (_autoComplete) {
        listType = ListType.gallery;
        _autoComplete = false;
        return await _startSearch();
      }

      listType = ListType.tag;

      // url 直接打开
      var nextIsGalleryUrl = false;
      String? nextJumpUrl;
      if (querySnapshot.isURL && await canLaunchUrlString(querySnapshot)) {
        if (isClosed || searchTextController.text.trim() != querySnapshot) {
          return;
        }
        if (regGalleryUrl.hasMatch(querySnapshot) ||
            regGalleryPageUrl.hasMatch(querySnapshot)) {
          nextJumpUrl = regGalleryUrl.firstMatch(querySnapshot)?.group(0) ??
              regGalleryPageUrl.firstMatch(querySnapshot)?.group(0);
          logger.d('_jumpToUrl $nextJumpUrl');
          nextIsGalleryUrl = nextJumpUrl != null;
        }
      }
      if (isClosed || searchTextController.text.trim() != querySnapshot) {
        return;
      }
      _jumpToUrl = nextIsGalleryUrl ? nextJumpUrl : null;
      _galleryUrlSourceText = nextIsGalleryUrl ? querySnapshot : null;
      if (textIsGalleryUrl != nextIsGalleryUrl) {
        textIsGalleryUrl = nextIsGalleryUrl;
        update([GetIds.SEARCH_CLEAR_BTN]);
      }

      currQryText = searchTextController.text.split(RegExp(r'[ ;"]')).last;
      logger.d('currQryText $currQryText');
      if (currQryText.isEmpty) {
        qryTags([]);
        return;
      }

      /// 模糊搜索
      try {
        // 中文从翻译库匹配
        if (localeService.isLanguageCodeZh) {
          logger.d('isLanguageCodeZh');
          List<TagTranslat> qryTagsTemp = await tagTransController
              .getTagTranslatesLike(text: currQryText, limit: 200);
          if (isClosed || searchTextController.text.trim() != querySnapshot) {
            return;
          }
          if (qryTagsTemp.isNotEmpty) {
            qryTags.value = qryTagsTemp;
          }
        } else {
          // 其它通过eh的api
          qryTags.clear();
          logger.d('tagSuggest $currQryText');
          List<TagTranslat> tagTranslateList =
              await Api.tagSuggest(text: currQryText);
          if (isClosed || searchTextController.text.trim() != querySnapshot) {
            return;
          }
          qryTags.value = tagTranslateList;
        }
      } catch (_) {}

      if (isClosed || searchTextController.text.trim() != querySnapshot) {
        return;
      }
      logger.d('_autoComplete $_autoComplete');
      if (_autoComplete) {
        listType = ListType.gallery;
        await _startSearch();
      }
    }
  }

  final _typeMap = {
    SearchType.favorite: GalleryListType.favorite,
    SearchType.normal: GalleryListType.gallery,
    SearchType.watched: GalleryListType.watched,
  };

  GalleryListType get _currListType =>
      _typeMap[searchType] ?? GalleryListType.gallery;

  List<String> searchHistory = <String>[].obs;

  void _addHistory() {
    searchHistory.insert(0, searchTextController.text.trim());
    searchHistory = LinkedHashSet<String>.from(searchHistory).toList();
    if (searchHistory.length > 100) {
      searchHistory.removeRange(100, searchHistory.length);
    }
    hiveHelper.setSearchHistory(searchHistory);
  }

  void removeHistory(Object? value) {
    searchHistory.remove(value);
    update([GetIds.SEARCH_INIT_VIEW]);
    hiveHelper.setSearchHistory(searchHistory);
  }

  void clearHistory() {
    searchHistory.clear();
    update([GetIds.SEARCH_INIT_VIEW]);
    hiveHelper.setSearchHistory(searchHistory);
  }

  void switchTranslateHistory() {
    translateSearchHistory = !translateSearchHistory;
    update([GetIds.SEARCH_INIT_VIEW]);
  }

  @override
  void onInit() {
    logger.d('onInit searchPageCtrlDepth $searchPageCtrlTag');

    searchHistory = hiveHelper.getAllSearchHistory();
    super.onInit();
  }

  @override
  void onReady() {
    final searchRepository = repository ?? Get.find<SearchRepository>();
    initSearchText = searchRepository.searchText;
    searchType = searchRepository.searchType;
    _initialFallbackKeyword = searchRepository.fallbackKeyword?.trim();
    _initialFallbackForQuery = searchRepository.searchText?.trim();
    if (searchType == SearchType.favorite &&
        Get.isRegistered<FavoriteTabBarController>()) {
      final curr = Get.find<FavoriteTabBarController>().currFavcat;
      favSearchCat.value = curr == 'l' ? 'a' : curr;
    }
    _autoComplete = initSearchText?.trim().isNotEmpty ?? false;
    _lastClearBtnHasText = textIsNotEmpty;
    searchTextController.addListener(_delayedSearch);
    // searchHistory = hiveHelper.getAllSearchHistory();
    super.onReady();
  }

  @override
  Future<void> firstLoad() async {
    if (initSearchText != null && initSearchText!.trim().isNotEmpty) {
      searchTextController.text = initSearchText!.trim();
    }
    autofocus = false;
    change(<GalleryProvider>[], status: RxStatus.empty());
    canLoadMore = true;
  }

  @override
  void onClose() {
    if (searchFocusNode.hasFocus) {
      searchFocusNode.unfocus();
    }
    searchTextController.removeListener(_delayedSearch);
    searchTextController.dispose();
    searchFocusNode.dispose();
    super.onClose();
  }

  /// 添加当前搜索框内容到快速搜索
  void addToQuickSearch() {
    final String _text = searchTextController.text;
    if (_text.isNotEmpty) {
      quickSearchController.addText(_text);
    }
  }

  /// 打开快速搜索列表
  Future<void> quickSearchList() async {
    dismissKeyboard(hidePlatformKeyboard: true);
    final text = await Get.toNamed(
      EHRoutes.quickSearch,
      id: detailNavigatorId,
    );

    if (text == null) {
      return;
    }
    applyQuickSearch('$text');
  }

  /// Puts a saved quick search into the field, ready to edit or submit.
  void applyQuickSearch(String text) {
    searchTextController.value = TextEditingValue(
      text: '$text ',
      selection: TextSelection.fromPosition(
        TextPosition(
          affinity: TextAffinity.downstream,
          offset: '$text '.length,
        ),
      ),
    );

    searchFocusNode.requestFocus();
  }

  /// tag搜索结果上屏
  void addQryTag(int index) {
    final TagTranslat _qry = qryTags[index];
    final String _add = _qry.key.contains(' ')
        ? '${_qry.namespace.trim().shortName}:"${_qry.key}\$"'
        : '${_qry.namespace.trim().shortName}:${_qry.key}\$';
    logger.d('_add $_add ');

    final String _lastSearchText = lastSearchText;
    final String _newSearch =
        _lastSearchText.replaceAll(RegExp('$currQryText\$'), _add);
    logger.d(
        '_lastSearchText $_lastSearchText \n_currQry $currQryText\n_newSearch $_newSearch ');

    _autoComplete = false;
    searchTextController.value = TextEditingValue(
      text: '$_newSearch ',
      selection: TextSelection.fromPosition(TextPosition(
          affinity: TextAffinity.downstream, offset: '$_newSearch '.length)),
    );

    searchFocusNode.requestFocus();
    qryTags.clear();

    tagTransController.tapTagTranslate(_qry);
  }

  void appendTextToSearch(String text) {
    final String _lastSearchText = searchTextController.text;
    final String _newSearch = '$_lastSearchText $text';
    _autoComplete = false;
    searchTextController.value = TextEditingValue(
      text: '$_newSearch ',
      selection: TextSelection.fromPosition(
        TextPosition(
          affinity: TextAffinity.downstream,
          offset: '$_newSearch '.length,
        ),
      ),
    );

    searchFocusNode.requestFocus();
  }

  void clearText() {
    vibrateUtil.light();
    _autoComplete = false;
    ++_searchRequestSeq;
    if (!(cancelToken?.isCancelled ?? false)) {
      cancelToken?.cancel();
    }
    searchTextController.clear();
    lastSearchText = '';
    qryTags.clear();
    listType = ListType.init;
    _syncClearBtnState();
    resetResultPage();
  }

  void jumpToGallery() {
    final target = _jumpToUrl;
    if (target == null || target.isEmpty || !textIsGalleryUrl) {
      return;
    }
    dismissKeyboard(hidePlatformKeyboard: true);
    NavigatorUtil.goGalleryPage(
      url: target,
    );
  }
}
