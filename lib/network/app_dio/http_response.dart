import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:eros_fe/common/parser/user_profile_parser.dart';
import 'package:eros_fe/utils/logger.dart';

import 'exception.dart';
import 'http_transformer.dart';

bool _isResponseCloudflareChallenge(Response<dynamic>? response) {
  if (response == null) {
    return false;
  }
  final mitigated = response.headers.value('cf-mitigated');
  if (isCloudflareMitigatedHeader(mitigated)) {
    return true;
  }
  final body = response.data;
  if (body is String && isCloudflareChallenge(body)) {
    return true;
  }
  return false;
}

class DioHttpResponse<T> {
  DioHttpResponse._internal({this.ok = false});

  DioHttpResponse.success(this.data) {
    ok = true;
  }

  DioHttpResponse.failure({String? errorMsg, int? errorCode}) {
    error = BadRequestException(message: errorMsg, code: errorCode);
    ok = false;
  }

  DioHttpResponse.failureFormResponse({dynamic data}) {
    error = BadResponseException(data);
    ok = false;
  }

  DioHttpResponse.failureFromError([HttpException? error]) {
    this.error = error ?? UnknownException();
    ok = false;
  }

  late bool ok;
  T? data;
  HttpException? error;
}

FutureOr<DioHttpResponse> handleResponse(Response? response,
    {HttpTransformer? httpTransformer}) async {
  httpTransformer ??= DefaultHttpTransformer.getInstance();

  // 返回值异常
  if (response == null) {
    return DioHttpResponse.failureFromError();
  }

  // Cloudflare 挑战优先识别
  if (_isResponseCloudflareChallenge(response)) {
    return DioHttpResponse.failureFromError(
      CloudflareChallengeException(
        code: response.statusCode,
        data: response.data,
      ),
    );
  }

  // token失效
  if (_isTokenTimeout(response.statusCode)) {
    return DioHttpResponse.failureFromError(
        UnauthorisedException(message: '没有权限', code: response.statusCode));
  }
  // 接口调用成功
  if (_isRequestSuccess(response.statusCode)) {
    return await httpTransformer.parse(response);
  } else {
    // 接口调用失败
    logger.d('接口调用失败');
    return DioHttpResponse.failure(
        errorMsg: response.statusMessage, errorCode: response.statusCode);
  }
}

DioHttpResponse<T> handleException<T>(Exception exception, {dynamic data}) {
  var parseException = _parseException(exception, data: data);
  return DioHttpResponse.failureFromError(parseException);
}

/// 鉴权失败
bool _isTokenTimeout(int? code) {
  return code == 401;
}

/// 请求成功
bool _isRequestSuccess(int? statusCode) {
  return statusCode != null && statusCode >= 200 && statusCode <= 304;
}

HttpException _parseException(Exception error, {dynamic data}) {
  if (error is DioException) {
    // if (error.error is Exception) {
    //   return _parseException(error.error as Exception, data: data);
    // }
    //
    // if (error.error is SocketException) {
    //   return NetworkException(message: error.message);
    // }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return NetworkException(message: error.message);
      case DioExceptionType.cancel:
        return CancelException(error.message);
      default:
        try {
          if (_isResponseCloudflareChallenge(error.response)) {
            return CloudflareChallengeException(
              code: error.response?.statusCode,
              data: data ?? error.response?.data,
            );
          }
          int? errCode = error.response?.statusCode;
          switch (errCode) {
            case 400:
              return BadRequestException(
                  message: '400', code: errCode, data: data);
            case 401:
              return UnauthorisedException(
                  message: '401 Unauthorised', code: errCode);
            case 403:
              return BadRequestException(
                  message: '403 Error', code: errCode, data: data);
            case 404:
              return BadRequestException(
                  message: '404 Not Found', code: errCode, data: data);
            case 405:
              return BadRequestException(message: '405', code: errCode);
            case 429:
              return BadRequestException(
                  message: 'Too Many Requests', code: errCode);
            case 500:
              return BadServiceException(message: '500', code: errCode);
            case 502:
              return BadServiceException(message: '502', code: errCode);
            case 503:
              return BadServiceException(message: '503', code: errCode);
            case 505:
              return UnauthorisedException(message: '505', code: errCode);
            default:
              if (error.error is SocketException ||
                  error.error is TlsException ||
                  error.error is TimeoutException) {
                return NetworkException(message: error.error.toString());
              } else if (error.error is Exception) {
                final Exception _error = error.error as Exception;
                return UnknownException(_error.toString());
              } else {
                return UnknownException(error.message);
              }
          }
        } on Exception catch (_) {
          if (error.error is SocketException) {
            return NetworkException(message: error.message);
          } else {
            return UnknownException(error.message);
          }
        }
    }
  } else {
    return UnknownException(error.toString());
  }
}
