class Profile {
  const Profile({
    required this.id,
    this.username,
    this.displayName,
    this.bio,
    this.avatarPath,
  });

  final String id;
  final String? username;
  final String? displayName;
  final String? bio;
  final String? avatarPath;

  bool get isComplete => (username ?? '').trim().length >= 3;

  String get label {
    final name = (displayName ?? '').trim();
    if (name.isNotEmpty) return name;
    final user = (username ?? '').trim();
    if (user.isNotEmpty) return '@$user';
    return 'مستخدم SADA';
  }

  factory Profile.fromMap(Map<String, dynamic> map) {
    return Profile(
      id: map['id'] as String,
      username: map['username'] as String?,
      displayName: map['display_name'] as String?,
      bio: map['bio'] as String?,
      avatarPath: map['avatar_path'] as String?,
    );
  }
}

class Recording {
  const Recording({
    required this.id,
    required this.ownerId,
    required this.title,
    required this.storagePath,
    this.mimeType,
    this.sizeBytes,
    this.durationSeconds,
    this.createdAt,
    this.ownerLabel,
    this.shareId,
    this.canDownload = false,
    this.canReshare = false,
    this.canViewTranscript = false,
  });

  final String id;
  final String ownerId;
  final String title;
  final String storagePath;
  final String? mimeType;
  final int? sizeBytes;
  final double? durationSeconds;
  final DateTime? createdAt;
  final String? ownerLabel;
  final String? shareId;
  final bool canDownload;
  final bool canReshare;
  final bool canViewTranscript;

  bool get isMine => shareId == null;

  String get durationText {
    final seconds = (durationSeconds ?? 0).round();
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '${h.toString().padLeft(2, '0')}:$mm:$ss' : '$mm:$ss';
  }

  String get sizeText {
    final bytes = sizeBytes ?? 0;
    if (bytes <= 0) return '';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  factory Recording.fromMap(Map<String, dynamic> map, {Map<String, dynamic>? share}) {
    return Recording(
      id: map['id'] as String,
      ownerId: map['owner_id'] as String,
      title: (map['title'] as String?) ?? 'تسجيل',
      storagePath: map['storage_path'] as String,
      mimeType: map['mime_type'] as String?,
      sizeBytes: (map['size_bytes'] as num?)?.toInt(),
      durationSeconds: (map['duration_seconds'] as num?)?.toDouble(),
      createdAt: DateTime.tryParse((map['created_at'] as String?) ?? ''),
      shareId: share?['id'] as String?,
      canDownload: (share?['can_download'] as bool?) ?? false,
      canReshare: (share?['can_reshare'] as bool?) ?? false,
      canViewTranscript: (share?['can_view_transcript'] as bool?) ?? false,
    );
  }
}

class FriendEntry {
  const FriendEntry({
    required this.friendshipId,
    required this.status,
    required this.profile,
    required this.incoming,
  });

  final String friendshipId;
  final String status;
  final Profile profile;
  final bool incoming;

  bool get isAccepted => status == 'accepted';
  bool get isPending => status == 'pending';
}

class ShareEntry {
  const ShareEntry({
    required this.id,
    required this.recordingId,
    required this.recipient,
    required this.canStream,
    required this.canDownload,
    required this.canViewTranscript,
    required this.canReshare,
    required this.createdAt,
  });

  final String id;
  final String recordingId;
  final Profile? recipient;
  final bool canStream;
  final bool canDownload;
  final bool canViewTranscript;
  final bool canReshare;
  final DateTime? createdAt;
}

class TranscriptSegment {
  const TranscriptSegment({
    required this.id,
    required this.startSeconds,
    this.endSeconds,
    required this.content,
  });

  final String id;
  final double startSeconds;
  final double? endSeconds;
  final String content;

  String get stamp {
    final total = startSeconds.round();
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  factory TranscriptSegment.fromMap(Map<String, dynamic> map) {
    return TranscriptSegment(
      id: map['id'] as String,
      startSeconds: (map['start_seconds'] as num?)?.toDouble() ?? 0,
      endSeconds: (map['end_seconds'] as num?)?.toDouble(),
      content: (map['content'] as String?) ?? '',
    );
  }
}
