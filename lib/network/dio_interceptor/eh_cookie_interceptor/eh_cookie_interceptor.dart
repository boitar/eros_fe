import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/extension.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:get/get.dart' hide Response;

/// Response `extra` key set by `RedirectAwareHttpClientAdapter` to the verified
/// final post-redirect [Uri] reported by a native HTTP client.
const String kVerifiedFinalResponseUriExtraKey = '_eh_verified_final_uri';

/// Response `extra` key set to `true` when an adapter cannot report the final
/// post-redirect URL; cookie interceptors must fail closed and skip saving
/// response cookies.
const String kUnverifiedFinalResponseUriExtraKey = '_eh_unverified_final_uri';

/// Response `extra` key set to `true` by `CookieSafeCacheInterceptor` when a
/// response was served or merged from the HTTP cache; cookie interceptors must
/// never apply `Set-Cookie` headers from cached replays.
const String kCacheReplayedResponseExtraKey = '_eh_cache_replayed';

/// Matches comma separators between folded `Set-Cookie` headers while ignoring
/// commas inside cookie attributes such as `Expires=Sun, 19 Feb 3000 ...`.
final RegExp _ehSetCookieSplitPattern = RegExp('(?<=)(,)(?=[^;]+?=)');

class EhCookieInterceptor extends Interceptor {
  /// Returns `true` only for E-Hentai / ExHentai hosts that may receive or
  /// update authenticated session cookies. Third-party hosts (such as
  /// `api.github.com`) must never receive E-Hentai credentials.
  static bool isEhCredentialHost(String host) {
    final normalized = host.trim().toLowerCase();
    if (normalized.isEmpty) {
      return false;
    }
    return normalized == 'e-hentai.org' ||
        normalized.endsWith('.e-hentai.org') ||
        normalized == 'exhentai.org' ||
        normalized.endsWith('.exhentai.org');
  }

  /// Validates whether a response from [responseHost] is permitted by RFC 6265
  /// §5.1.3 / §5.3 (and the E-Hentai/ExHentai trust-boundary invariant) to set
  /// a cookie with [rawCookieDomain].
  static bool isCookieDomainAllowedForHost(
    String? rawCookieDomain,
    String responseHost,
  ) {
    final host = responseHost.trim().toLowerCase();
    if (host.isEmpty) {
      return false;
    }
    if (rawCookieDomain == null || rawCookieDomain.trim().isEmpty) {
      return true;
    }

    var domain = rawCookieDomain.trim().toLowerCase();
    if (domain.startsWith('.')) {
      // RFC 6265 §5.2.3 strips at most one leading dot.
      domain = domain.substring(1);
    }
    if (domain.isEmpty ||
        domain.startsWith('.') ||
        domain.endsWith('.') ||
        domain.contains('..') ||
        RegExp(r'\s').hasMatch(domain)) {
      return false;
    }

    // RFC 6265 §5.1.3: IP address literals only match identically.
    if (InternetAddress.tryParse(host) != null ||
        InternetAddress.tryParse(domain) != null) {
      return host == domain;
    }

    // Reject single-label TLD domains (such as `.org` or `.com`) unless exact
    // host match (e.g. `localhost`).
    if (!domain.contains('.') && domain != host) {
      return false;
    }

    final domainMatchesHost = host == domain || host.endsWith('.$domain');
    if (!domainMatchesHost) {
      return false;
    }

    // Enforce the E-Hentai/ExHentai trust boundary symmetrically.
    final hostIsEh = isEhCredentialHost(host);
    final domainIsEh = isEhCredentialHost(domain);
    if (hostIsEh != domainIsEh) {
      return false;
    }
    return true;
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!isEhCredentialHost(options.uri.host)) {
      super.onRequest(options, handler);
      return;
    }
    try {
      final UserController userController = Get.find();
      final user = userController.user.value;

      // 使用 WebView 登陆时获得的 UA，保证 cf_clearance 有效
      final userAgent = user.userAgent;
      if (userAgent != null && userAgent.isNotEmpty) {
        options.headers[HttpHeaders.userAgentHeader] = userAgent;
      }

      final cookieHeader =
          options.headers[HttpHeaders.cookieHeader] as String? ?? '';
      final cookiesString = cookieHeader.isNotEmpty ? cookieHeader : 'nw=1';
      logger.t('${options.uri} before checkCookies:$cookiesString');
      final cookies = cookiesString
          .split(';')
          .map((str) => Cookie.fromSetCookieValue(str))
          .toList();
      logger.t('_cookies:$cookies');

      checkCookies(cookies);
      logger.t('after checkCookies:$cookies');

      saveCookieToUser(cookies);

      options.headers[HttpHeaders.cookieHeader] = getCookies(cookies);
    } catch (e, stack) {
      logger.e('$e\n$stack');
    }

    super.onRequest(options, handler);
  }

  /// Resolves the verified final URI that produced [response], or returns `null`
  /// when redirect or origin verification cannot be guaranteed (such as cached
  /// replays, native clients that do not report their final URL, or adapters
  /// that set `isRedirect` without populating `redirects`).
  static Uri? resolveVerifiedFinalResponseUri(Response<dynamic> response) {
    if (response.extra[kCacheReplayedResponseExtraKey] == true ||
        response.extra[CacheResponse.fromNetwork] == false ||
        response.extra[kUnverifiedFinalResponseUriExtraKey] == true) {
      return null;
    }
    final verified = response.extra[kVerifiedFinalResponseUriExtraKey];
    if (verified is Uri) {
      return response.requestOptions.uri.resolveUri(verified);
    }
    if (response.isRedirect && response.redirects.isEmpty) {
      return null;
    }
    var current = response.requestOptions.uri;
    for (final redirect in response.redirects) {
      current = current.resolveUri(redirect.location);
    }
    return current;
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final finalUri = resolveVerifiedFinalResponseUri(response);
    if (finalUri == null ||
        !isEhCredentialHost(response.requestOptions.uri.host) ||
        !isEhCredentialHost(finalUri.host)) {
      super.onResponse(response, handler);
      return;
    }
    _saveCookies(response, finalUri)
        .then((_) => super.onResponse(response, handler))
        .catchError((e, StackTrace? stackTrace) {
      DioException err = DioException(
          requestOptions: response.requestOptions,
          error: e,
          stackTrace: stackTrace);
      handler.reject(err, true);
    });
  }

  // 保存cookie
  Future<void> _saveCookies(Response response, Uri finalUri) async {
    logger.t('response.headers: ${response.headers}');
    final setCookiesFromResponse =
        response.headers[HttpHeaders.setCookieHeader];

    if (setCookiesFromResponse != null) {
      logger.t('set-cookie:$setCookiesFromResponse');
      final setCookies = setCookiesFromResponse
          .map((str) => str.split(_ehSetCookieSplitPattern))
          .expand((cookie) => cookie)
          .where((cookie) => cookie.isNotEmpty)
          .map(Cookie.fromSetCookieValue)
          .where(
            (cookie) =>
                isCookieDomainAllowedForHost(cookie.domain, finalUri.host),
          )
          .toList();
      if (setCookies.isEmpty) {
        return;
      }
      logger.d('_set setCookiesFromResponse $setCookies');

      saveCookieToUser(setCookies);
    }
  }

  static String getCookies(List<Cookie> cookies) {
    return cookies.map((cookie) => '${cookie.name}=${cookie.value}').join('; ');
  }

  static String? getCookiesValue(List<Cookie> cookies, String name) {
    return cookies.firstWhereOrNull((e) => e.name == name)?.value;
  }

  // 检查并处理cookie
  void checkCookies(List<Cookie> cookies) {
    final UserController userController = Get.find();

    final nw = cookies.firstWhereOrNull((element) => element.name == 'nw');
    if (nw != null) {
      nw.value = '1';
    } else {
      cookies.add(Cookie('nw', '1'));
    }

    if (!userController.isLogin) {
      return;
    }

    final user = userController.user.value;

    updateCookie(cookies, 'ipb_member_id', user.memberId);
    updateCookie(cookies, 'ipb_pass_hash', user.passHash);
    updateCookie(cookies, 'igneous', user.igneous);
    updateCookie(cookies, 'hath_perks', user.hathPerks);
    updateCookie(cookies, 'sk', user.sk);
    updateCookie(cookies, 'star', user.star);
    updateCookie(cookies, 'yay', user.yay);
    updateCookie(cookies, 'iq', user.iq);
    updateCookie(cookies, 'cf_clearance', user.cfClearance);
    updateCookie(cookies, 'cf_duid', user.cfDuid);
  }

  void updateCookie(List<Cookie> cookies, String name, String? value) {
    if (value != null && value.isNotEmpty) {
      final tempCookie =
          cookies.firstWhereOrNull((element) => element.name == name);
      if (tempCookie != null) {
        tempCookie.value = value;
      } else {
        cookies.add(Cookie(name, value));
      }
    }
  }

  void saveCookieToUser(List<Cookie> cookies) {
    final UserController userController = Get.find();
    final igneous = getCookiesValue(cookies, 'igneous');
    final newSk = getCookiesValue(cookies, 'sk') ?? '';

    userController.user(userController.user.value.copyWith(
      memberId: getCookiesValue(cookies, 'ipb_member_id')?.oN,
      passHash: getCookiesValue(cookies, 'ipb_pass_hash')?.oN,
      igneous: igneous != 'mystery' && igneous != '' ? igneous?.oN : null,
      hathPerks: getCookiesValue(cookies, 'hath_perks')?.oN,
      sk: newSk.isNotEmpty ? newSk.oN : null,
      star: getCookiesValue(cookies, 'star')?.oN,
      yay: getCookiesValue(cookies, 'yay')?.oN,
      iq: getCookiesValue(cookies, 'iq')?.oN,
      cfClearance: getCookiesValue(cookies, 'cf_clearance')?.oN,
      cfDuid: getCookiesValue(cookies, 'cf_duid')?.oN,
    ));

    logger.t('user: ${userController.user.value.toJson()}');
  }
}
