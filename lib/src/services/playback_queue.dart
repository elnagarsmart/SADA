import 'package:flutter/foundation.dart';

import '../models.dart';

/// «شغّل الكل» — the recordings play one after another.
///
/// A queue is a small piece of shared state, not a screen: the list starts it,
/// the detail screen advances it when a recording ends, and clearing it is what
/// stops playback from walking into something the person never chose to hear.
class PlaybackQueue extends ChangeNotifier {
  PlaybackQueue._();

  static final PlaybackQueue instance = PlaybackQueue._();

  List<Recording> _items = const [];
  int _index = 0;

  List<Recording> get items => _items;
  int get index => _index;
  bool get isActive => _items.isNotEmpty && _index >= 0 && _index < _items.length;

  Recording? get current => isActive ? _items[_index] : null;

  bool get hasNext => isActive && _index + 1 < _items.length;

  /// Starts a run through [items], beginning at [at].
  void start(List<Recording> items, {int at = 0}) {
    _items = List<Recording>.unmodifiable(items);
    _index = at.clamp(0, _items.isEmpty ? 0 : _items.length - 1);
    notifyListeners();
  }

  /// Moves to the next recording and returns it, or clears the queue and
  /// returns null when the run is over.
  Recording? advance() {
    if (!hasNext) {
      clear();
      return null;
    }
    _index++;
    notifyListeners();
    return _items[_index];
  }

  void clear() {
    if (_items.isEmpty) return;
    _items = const [];
    _index = 0;
    notifyListeners();
  }

  /// Drops a recording that was deleted while the queue was running.
  void remove(String recordingId) {
    if (_items.isEmpty) return;
    final removedBefore = _items.take(_index).where((r) => r.id == recordingId).length;
    final left = _items.where((r) => r.id != recordingId).toList();
    if (left.length == _items.length) return;
    _items = List<Recording>.unmodifiable(left);
    _index = (_index - removedBefore).clamp(0, left.isEmpty ? 0 : left.length - 1);
    if (_items.isEmpty) _index = 0;
    notifyListeners();
  }
}
