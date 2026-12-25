import 'dart:js_interop';

@JS('Intl.DateTimeFormat')
extension type _Format._(JSObject _) implements JSObject {
  external factory _Format();
  external _Options resolvedOptions();
}

extension type _Options._(JSObject _) implements JSObject {
  external String? get timeZone;
}

/// The browser's time zone, an IANA name such as Asia/Shanghai.
String? deviceTimeZone() => _Format().resolvedOptions().timeZone;
