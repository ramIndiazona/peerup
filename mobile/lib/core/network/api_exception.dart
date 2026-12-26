class ApiException implements Exception {
  const ApiException(this.code, this.message, {this.statusCode, this.details});

  final String code;
  final String message;
  final int? statusCode;
  final dynamic details;

  bool get isUnauthorized => statusCode == 401 || code == 'UNAUTHORIZED';
  bool get isRateLimited => statusCode == 429 || code == 'RATE_LIMITED';

  /// True when the backend rejected the request because an active Premium
  /// subscription is required (HTTP 403 with code `PREMIUM_REQUIRED`).
  ///
  /// Only the specific `PREMIUM_REQUIRED` error code triggers this; a plain
  /// HTTP 403 with a different code (e.g. `FORBIDDEN`) does not.
  bool get isPremiumRequired => code == 'PREMIUM_REQUIRED';

  @override
  String toString() => message;
}

class NetworkException extends ApiException {
  const NetworkException(String message) : super('NETWORK_ERROR', message);
}
