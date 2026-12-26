/// The device's time zone name; null where it is not known (the VM's tests).
String? deviceTimeZone() => null;

/// Every zone the device knows; none where that is not known.
List<String> timeZones() => const [];
