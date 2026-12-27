import 'package:flutter/material.dart';

import '../theme.dart';

/// A dozen ready-made pictures, so nobody has to hunt for a photo. The choice
/// is stored as `preset:<index>` in the profile's avatar_path, which keeps the
/// same column the uploaded pictures already use.
const List<List<Color>> avatarGradients = [
  [Color(0xFF8C7BFF), Color(0xFF4FD1E0)],
  [Color(0xFFFF8A65), Color(0xFFFFC46B)],
  [Color(0xFF54D6A4), Color(0xFF3AA6C9)],
  [Color(0xFFE96B9B), Color(0xFF9B6BFF)],
  [Color(0xFF4B7BEC), Color(0xFF8C7BFF)],
  [Color(0xFFF2A65A), Color(0xFFE9573F)],
  [Color(0xFF2BC0A0), Color(0xFF7ADFBB)],
  [Color(0xFF7F7FD5), Color(0xFF91EAE4)],
  [Color(0xFFFFB75E), Color(0xFFED8F03)],
  [Color(0xFF6A8DFF), Color(0xFF2B3A67)],
  [Color(0xFFB06AB3), Color(0xFF4568DC)],
  [Color(0xFF11998E), Color(0xFF38EF7D)],
];

const List<IconData> avatarIcons = [
  Icons.graphic_eq_rounded,
  Icons.mic_rounded,
  Icons.headphones_rounded,
  Icons.auto_stories_rounded,
  Icons.nightlight_round,
  Icons.record_voice_over_rounded,
  Icons.spa_rounded,
  Icons.wb_sunny_rounded,
  Icons.star_rounded,
  Icons.bolt_rounded,
  Icons.favorite_rounded,
  Icons.bookmark_rounded,
];

String presetAvatarPath(int index) => 'preset:$index';

bool isPresetAvatar(String? path) => (path ?? '').startsWith('preset:');

int? presetAvatarIndex(String? path) {
  if (!isPresetAvatar(path)) return null;
  return int.tryParse(path!.split(':').last);
}

/// Draws whatever the profile points at: a ready-made picture, an uploaded one
/// through [imageUrl], or the first letter as the last resort.
class SadaAvatar extends StatelessWidget {
  const SadaAvatar({
    super.key,
    this.path,
    this.imageUrl,
    this.label = '',
    this.radius = 20,
    this.onTap,
  });

  final String? path;
  final String? imageUrl;
  final String label;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final index = presetAvatarIndex(path);
    Widget child;
    if (index != null) {
      child = _preset(index);
    } else if ((imageUrl ?? '').isNotEmpty) {
      child = CircleAvatar(radius: radius, backgroundImage: NetworkImage(imageUrl!));
    } else {
      child = CircleAvatar(
        radius: radius,
        backgroundColor: const Color(0x22FFFFFF),
        child: Text(
          label.isEmpty ? '؟' : label.characters.first,
          style: TextStyle(fontSize: radius * 0.8, fontWeight: FontWeight.bold),
        ),
      );
    }
    if (onTap == null) return child;
    return GestureDetector(onTap: onTap, child: child);
  }

  Widget _preset(int index) {
    final colors = avatarGradients[index % avatarGradients.length];
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: colors,
        ),
        boxShadow: [
          BoxShadow(color: colors.first.withValues(alpha: 0.35), blurRadius: radius * 0.9),
        ],
      ),
      child: Icon(
        avatarIcons[index % avatarIcons.length],
        color: Colors.white,
        size: radius * 0.95,
      ),
    );
  }
}

/// The picker shown in the profile: tap a picture and it is yours.
class AvatarPresetPicker extends StatelessWidget {
  const AvatarPresetPicker({
    super.key,
    required this.selected,
    required this.onPick,
    this.busy = false,
  });

  final String? selected;
  final ValueChanged<int> onPick;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final current = presetAvatarIndex(selected);
    return SizedBox(
      height: 62,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: avatarGradients.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final active = current == index;
          return GestureDetector(
            onTap: busy ? null : () => onPick(index),
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: active ? SadaColors.accent : Colors.transparent,
                  width: 2,
                ),
              ),
              child: SadaAvatar(path: presetAvatarPath(index), radius: 24),
            ),
          );
        },
      ),
    );
  }
}
