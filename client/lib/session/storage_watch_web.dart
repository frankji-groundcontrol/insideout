import 'package:web/web.dart' as web;

/// Calls [changed] when another tab writes to the storage the tabs share.
void onStorageChange(void Function() changed) => web
    .EventStreamProviders
    .storageEvent
    .forTarget(web.window)
    .listen((_) => changed());
