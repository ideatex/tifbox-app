/// Answers from the server, kept for a short time.
///
/// [get] sends one request for a key however many screens ask, and none while
/// the last answer is younger than [keep]. [peek] returns the last answer at
/// any age, so a screen can show it at once while [get] brings a newer one.
/// Prices, plans and slots are checked again by the server when an order is
/// placed, so an answer that is a minute old can never be charged.
class Recent {
  Recent([this.keep = const Duration(minutes: 1)]);
  final Duration keep;

  final _have = <String, (DateTime, Object)>{};
  final _asked = <String, Future<Object>>{};

  T? peek<T extends Object>(String key) => switch (_have[key]) { (_, final T v) => v, _ => null };

  void put(String key, Object value) => _have[key] = (DateTime.now(), value);

  Future<T> get<T extends Object>(String key, Future<T> Function() load) {
    if (_have[key] case (final at, final T v) when DateTime.now().difference(at) < keep) return Future.value(v);
    if (_asked[key] case final Future<T> f?) return f;
    late final Future<T> f;
    f = load().then((v) {
      // Forgotten meanwhile: whoever asked still gets it, nobody else does.
      if (identical(_asked[key], f)) {
        put(key, v);
        _asked.remove(key);
      }
      return v;
    }, onError: (Object e, StackTrace s) {
      if (identical(_asked[key], f)) _asked.remove(key);
      return Error.throwWithStackTrace(e, s);
    });
    return _asked[key] = f;
  }

  /// Marks everything as old. It can still be shown, but is asked for again.
  void expire() {
    _asked.clear();
    _have.updateAll((_, v) => (DateTime.fromMillisecondsSinceEpoch(0), v.$2));
  }

  void clear() {
    _have.clear();
    _asked.clear();
  }
}
