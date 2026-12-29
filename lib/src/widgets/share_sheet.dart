import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';

/// The share window: pick one or more friends, choose what they may do with the
/// recording.
///
/// Two things here were wrong for the person using it. It only allowed a single
/// friend, so sharing with three people meant opening it three times; and the
/// button lived at the end of a column that grew with the friend list, so on a
/// short screen it sat under the keyboard or below the edge and looked missing.
/// The list now scrolls inside a fixed height and the button is pinned under it,
/// always on screen.
class ShareChoice {
  const ShareChoice({
    required this.friendId,
    required this.canDownload,
    required this.canViewTranscript,
    required this.canReshare,
  });

  final String friendId;
  final bool canDownload;
  final bool canViewTranscript;
  final bool canReshare;
}

class ShareSheet extends StatefulWidget {
  const ShareSheet({super.key, required this.friends});

  final List<FriendEntry> friends;

  @override
  State<ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<ShareSheet> {
  final Set<String> _selected = {};
  bool _download = false;
  bool _transcript = false;
  bool _reshare = false;

  void _toggle(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // The sheet never grows past most of the screen: the list scrolls inside
    // this, and the button below it keeps its place.
    final maxListHeight = (media.size.height * 0.45).clamp(140.0, 360.0);
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
        bottom: media.viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('شارك التسجيل', style: SadaText.display(size: 20)),
          const SizedBox(height: 4),
          Text(
            _selected.isEmpty
                ? 'اختار صديق أو أكتر، وحدد الصلاحيات.'
                : 'مختار ${_selected.length} من الأصدقاء.',
            style: SadaText.style(size: 12.5, color: SadaColors.muted),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxListHeight),
            child: ListView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: widget.friends.length,
              itemBuilder: (context, index) {
                final friend = widget.friends[index];
                final selected = _selected.contains(friend.profile.id);
                return ListTile(
                  dense: true,
                  onTap: () => _toggle(friend.profile.id),
                  leading: Icon(selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded),
                  title: Text(friend.profile.label),
                  subtitle: Text('@${friend.profile.username ?? ''}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 11)),
                );
              },
            ),
          ),
          const Divider(height: 12),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            value: _download,
            onChanged: (value) => setState(() => _download = value),
            title: const Text('السماح بالتنزيل'),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            value: _transcript,
            onChanged: (value) => setState(() => _transcript = value),
            title: const Text('السماح برؤية النص'),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            value: _reshare,
            onChanged: (value) => setState(() => _reshare = value),
            title: const Text('السماح بإعادة المشاركة'),
          ),
          const SizedBox(height: 6),
          SafeArea(
            top: false,
            child: FilledButton(
              onPressed: _selected.isEmpty
                  ? null
                  : () => Navigator.pop(
                        context,
                        [
                          for (final id in _selected)
                            ShareChoice(
                              friendId: id,
                              canDownload: _download,
                              canViewTranscript: _transcript,
                              canReshare: _reshare,
                            ),
                        ],
                      ),
              child: Text(_selected.isEmpty
                  ? 'مشاركة'
                  : 'مشاركة مع ${_selected.length}'),
            ),
          ),
        ],
      ),
    );
  }
}
