import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';

/// The share window: pick a friend, choose what they may do with the recording.
///
/// It lives in its own file because it is the surface a theme most easily gets
/// wrong — it used to be painted a fixed navy, so a light page opened a dark
/// window. Here it takes every colour from the theme, and a widget test renders
/// it under all three looks to prove it.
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
  String? _selected;
  bool _download = false;
  bool _transcript = false;
  bool _reshare = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('شارك التسجيل', style: SadaText.display(size: 20)),
          const SizedBox(height: 4),
          Text('اختار صديق وحدد الصلاحيات.',
              style: SadaText.style(size: 12.5, color: SadaColors.muted)),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: widget.friends.length,
              itemBuilder: (context, index) {
                final friend = widget.friends[index];
                final selected = _selected == friend.profile.id;
                return ListTile(
                  onTap: () => setState(() => _selected = friend.profile.id),
                  leading: Icon(selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded),
                  title: Text(friend.profile.label),
                  subtitle: Text('@${friend.profile.username ?? ''}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 11)),
                );
              },
            ),
          ),
          SwitchListTile(
            value: _download,
            onChanged: (value) => setState(() => _download = value),
            title: const Text('السماح بالتنزيل'),
          ),
          SwitchListTile(
            value: _transcript,
            onChanged: (value) => setState(() => _transcript = value),
            title: const Text('السماح برؤية النص'),
          ),
          SwitchListTile(
            value: _reshare,
            onChanged: (value) => setState(() => _reshare = value),
            title: const Text('السماح بإعادة المشاركة'),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _selected == null
                ? null
                : () => Navigator.pop(
                      context,
                      ShareChoice(
                        friendId: _selected!,
                        canDownload: _download,
                        canViewTranscript: _transcript,
                        canReshare: _reshare,
                      ),
                    ),
            child: const Text('مشاركة'),
          ),
        ],
      ),
    );
  }
}
