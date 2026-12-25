import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// The one thing KeepTang for Windows does for its page: hand a text to
/// NOAH on the same computer (desktop/src-tauri/src/noah.rs). A browser has
/// no such door.
@JS('__TAURI__.core.invoke')
external JSPromise<JSBoolean> _invoke(String command, JSObject arguments);

bool get noahReachable => globalContext.has('__TAURI__');

/// True when NOAH took it.
Future<bool> sendToNoah(String text) async {
  final arguments = JSObject()..['text'] = text.toJS;
  return (await _invoke('send_to_noah', arguments).toDart).toDart;
}
