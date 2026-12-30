// «تنظيف الصوت» — on the device, in the browser, for free.
//
// The recording is decoded, the quiet parts between words are pulled down and
// the whole thing is lifted to a healthy level, then it is written out as a
// new WAV file. The original file is never touched: the result is a separate
// file the person can listen to first and keep or drop.
//
// No server, no package, no upload: everything happens in this page's memory.
(function () {
  // How far a sample has to stand above the noise floor to count as speech.
  var GATE_RATIO = 2.4;
  // The quietest stretch is treated as the noise floor, never as zero, so a
  // recording with no silence at all is not gated into nothing.
  var MIN_FLOOR = 0.0015;
  // Peak target: about -1 dBFS, loud enough to hear clearly, no clipping.
  var PEAK_TARGET = 0.89;

  function toWav(samples, sampleRate) {
    var length = samples.length;
    var buffer = new ArrayBuffer(44 + length * 2);
    var view = new DataView(buffer);
    var writeText = function (offset, text) {
      for (var i = 0; i < text.length; i++) view.setUint8(offset + i, text.charCodeAt(i));
    };
    writeText(0, 'RIFF');
    view.setUint32(4, 36 + length * 2, true);
    writeText(8, 'WAVE');
    writeText(12, 'fmt ');
    view.setUint32(16, 16, true);
    view.setUint16(20, 1, true); // PCM
    view.setUint16(22, 1, true); // mono
    view.setUint32(24, sampleRate, true);
    view.setUint32(28, sampleRate * 2, true);
    view.setUint16(32, 2, true);
    view.setUint16(34, 16, true);
    writeText(36, 'data');
    view.setUint32(40, length * 2, true);
    var offset = 44;
    for (var i = 0; i < length; i++) {
      var s = Math.max(-1, Math.min(1, samples[i]));
      view.setInt16(offset, s < 0 ? s * 0x8000 : s * 0x7fff, true);
      offset += 2;
    }
    return new Uint8Array(buffer);
  }

  // The noise floor is estimated from the quietest tenth of short windows: a
  // single quiet sample between two words is not the floor, a whole quiet
  // stretch is.
  function noiseFloor(channel, windowSize) {
    var levels = [];
    for (var start = 0; start + windowSize <= channel.length; start += windowSize) {
      var sum = 0;
      for (var i = 0; i < windowSize; i++) {
        var v = channel[start + i];
        sum += v * v;
      }
      levels.push(Math.sqrt(sum / windowSize));
    }
    if (!levels.length) return MIN_FLOOR;
    levels.sort(function (a, b) { return a - b; });
    var tenth = levels[Math.floor(levels.length * 0.1)] || 0;
    return Math.max(tenth, MIN_FLOOR);
  }

  /** Cleans a decoded AudioBuffer and returns a WAV file as bytes. */
  function cleanBuffer(audioBuffer) {
    var input = audioBuffer.getChannelData(0);
    var out = new Float32Array(input.length);
    out.set(input);

    var floor = noiseFloor(input, Math.max(64, Math.round(audioBuffer.sampleRate * 0.02)));
    var gate = floor * GATE_RATIO;

    // A short ramp either side of the gate keeps the words natural instead of
    // cutting them off with an audible click.
    var ramp = Math.max(1, Math.round(audioBuffer.sampleRate * 0.008));
    var gain = 0;
    for (var i = 0; i < out.length; i++) {
      var target = Math.abs(out[i]) >= gate ? 1 : 0.08;
      if (target > gain) gain = Math.min(target, gain + 1 / ramp);
      else gain = Math.max(target, gain - 1 / ramp);
      out[i] = out[i] * gain;
    }

    var peak = 0;
    for (var j = 0; j < out.length; j++) {
      var a = Math.abs(out[j]);
      if (a > peak) peak = a;
    }
    if (peak > 0) {
      var scale = PEAK_TARGET / peak;
      for (var k = 0; k < out.length; k++) out[k] = out[k] * scale;
    }
    return toWav(out, audioBuffer.sampleRate);
  }

  /** Takes the bytes of an audio file and gives back cleaned WAV bytes. */
  async function cleanBytes(arrayBuffer) {
    var Ctx = window.OfflineAudioContext || window.webkitOfflineAudioContext;
    if (!Ctx) throw new Error('no-web-audio');
    // A one-frame context is enough to borrow decodeAudioData.
    var ctx = new Ctx(1, 1, 44100);
    // Callers hand over either the file's ArrayBuffer or a typed array on it.
    var source = arrayBuffer && arrayBuffer.buffer ? arrayBuffer.buffer : arrayBuffer;
    var decoded = await ctx.decodeAudioData(source.slice(0));
    return cleanBuffer(decoded);
  }

  window.sadaAudioCleanup = {
    cleanBytes: cleanBytes,
    cleanBuffer: cleanBuffer,
    toWav: toWav
  };
})();
