// Sharing of server answers between screens.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tifbox/data/app_state.dart';
import 'package:tifbox/data/recent.dart';

void main() {
  test('screens that ask at the same time share one request', () async {
    final r = Recent();
    var sent = 0;
    final answer = Completer<int>();
    Future<int> load() {
      sent++;
      return answer.future;
    }

    final both = Future.wait([r.get('a', load), r.get('a', load)]);
    answer.complete(7);
    expect(await both, [7, 7]);
    expect(await r.get('a', load), 7);
    expect(sent, 1);
  });

  test('an old answer can be shown, but a new one is asked for', () async {
    final r = Recent();
    await r.get('a', () async => 1);
    r.expire();
    expect(r.peek<int>('a'), 1);
    expect(await r.get('a', () async => 2), 2);
    expect(r.peek<int>('a'), 2);
  });

  test('a failure is reported to everyone who asked and is not kept', () async {
    final r = Recent();
    Future<int> fail() async => throw const ApiException('no', kind: ApiFailure.offline);
    final a = r.get('a', fail), b = r.get('a', fail);
    await expectLater(a, throwsA(isA<ApiException>()));
    await expectLater(b, throwsA(isA<ApiException>()));
    expect(await r.get('a', () async => 3), 3);
  });

  test('an answer that arrives after signing out is not kept', () async {
    final r = Recent();
    final late = Completer<int>();
    final f = r.get('a', () => late.future);
    r.clear();
    late.complete(1);
    expect(await f, 1);
    expect(r.peek<int>('a'), isNull);
  });

  test('requests sent together report the real failure', () async {
    Future<int> offline() async => throw const ApiException('offline', kind: ApiFailure.offline);
    await expectLater(together(Future.value(1), offline(), Future.value('x')), throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiFailure.offline)));
  });
}
