// Failure types shared by the data layer and the state widgets.

/// Why a request failed. The UI picks its illustration and copy from this,
/// so the real HTTP client should map socket errors to [offline], timeouts
/// to [timeout] and 5xx / unexpected bodies to [server].
enum ApiFailure { offline, timeout, server }

class ApiException implements Exception {
  const ApiException(this.message, {this.kind = ApiFailure.server});
  final String message;
  final ApiFailure kind;
  @override
  String toString() => message;
}
