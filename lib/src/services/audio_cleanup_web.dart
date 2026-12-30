import 'dart:js_interop';
import 'dart:typed_data';

/// Audio cleanup runs in the browser's own audio engine: decoding, gating the
/// silence between words and lifting the level happen on the device, with no
/// server and no upload. `web/audio_cleanup.js` holds the pass itself.
const bool supportsAudioCleanup = true;

@JS('sadaAudioCleanup.cleanBytes')
external JSPromise<JSUint8Array> _cleanBytes(JSUint8Array input);

Future<Uint8List> cleanAudio(Uint8List input) async {
  final result = await _cleanBytes(input.toJS).toDart;
  return result.toDart;
}
