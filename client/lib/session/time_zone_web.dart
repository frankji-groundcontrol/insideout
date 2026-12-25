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

@JS('Intl')
external _Intl get _intl;

extension type _Intl._(JSObject _) implements JSObject {
  external JSArray<JSString> supportedValuesOf(String key);
}

/// Every zone the browser knows; none in one too old to tell.
List<String> timeZones() {
  try {
    final names = _intl.supportedValuesOf('timeZone').toDart;
    return [for (final name in names) name.toDart, 'UTC'];
  } catch (_) {
    return const [];
  }
}
