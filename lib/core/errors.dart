// Failure types shared by the data layer and the state widgets.

/// Why a request failed. The UI picks its illustration and copy from this.
/// [rejected] means the server understood the request and said no; its
/// message is safe to show and [ApiException.code] says which rule applied.
enum ApiFailure { offline, timeout, server, rejected }

class ApiException implements Exception {
  const ApiException(this.message, {this.kind = ApiFailure.server, this.code});
  final String message;
  final ApiFailure kind;
  final String? code;

  /// True when the server may have acted on the request without us hearing
  /// back, so it must be checked before it is sent again as something new.
  bool get outcomeUnknown => kind != ApiFailure.rejected;
  @override
  String toString() => message;
}

/// Runs three requests at the same time. Unlike `(a, b, c).wait` a failure
/// arrives as itself, so "you are offline" stays "you are offline".
Future<(A, B, C)> together<A, B, C>(Future<A> a, Future<B> b, Future<C> c) async {
  // Each is awaited once: a Supabase query is sent again by a second await.
  final r = await Future.wait<Object?>([a, b, c]);
  return (r[0] as A, r[1] as B, r[2] as C);
}
