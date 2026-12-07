/// Notifications shown by the phone itself (no server, free). The web build
/// (used for screenshots) gets a stub, since this plugin is mobile only.
export 'notifications_local.dart' if (dart.library.js_interop) 'notifications_stub.dart';
