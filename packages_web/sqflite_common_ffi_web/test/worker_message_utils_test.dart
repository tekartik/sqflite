@TestOn('browser')
library;

import 'dart:js_interop';

import 'package:sqflite_common_ffi_web/src/web/worker_message_utils.dart';
import 'package:test/test.dart';
import 'package:web/web.dart' as web;

/// Replies to every request through its response port.
class _EchoSender extends RawMessageSender {
  web.MessagePort? responsePort;

  @override
  void postMessage(Object message, web.MessagePort responsePort) {
    this.responsePort = responsePort;
    responsePort.postMessage('reply'.toJS);
  }

  @override
  Stream<Object> get onError => const Stream.empty();
}

void main() {
  test('the response port is closed after the reply', () async {
    final errors = <String>[];
    final onError = ((web.ErrorEvent event) {
      errors.add(event.message);
      event.preventDefault();
    }).toJS;
    web.window.addEventListener('error', onError);
    addTearDown(() => web.window.removeEventListener('error', onError));
    final sender = _EchoSender();
    expect(await sender.sendRawMessage('request'), 'reply');

    // Delivered to an open port, it would complete the request a second time.
    sender.responsePort!.postMessage('late'.toJS);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(errors, isEmpty);
  });
}
