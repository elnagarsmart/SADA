/// The web has no background isolate to hand a job to: the app drains the
/// upload queue while it is open, and the queue itself is on the device, so
/// nothing is lost when the tab closes.
Future<void> scheduleUploadDrain() async {}

Future<void> cancelUploadDrain() async {}

Future<int> drainUploadsOnce() async => 0;
