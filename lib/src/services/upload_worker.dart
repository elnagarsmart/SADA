/// Background uploads: a real job on Android, nothing to schedule on the web.
export 'upload_worker_stub.dart' if (dart.library.io) 'upload_worker_io.dart';
