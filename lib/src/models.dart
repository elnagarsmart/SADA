const String _arabicDigitsMap = '٠١٢٣٤٥٦٧٨٩';

String _arabicDigits(String value) {
  final buffer = StringBuffer();
  for (final rune in value.runes) {
    final char = String.fromCharCode(rune);
    final digit = '0123456789'.indexOf(char);
    buffer.write(digit >= 0 ? _arabicDigitsMap[digit] : char);
  }
  return buffer.toString();
}

class Profile {
  const Profile({
    required this.id,
    this.username,
    this.displayName,
    this.avatarPath,
  });

  final String id;
  final String? username;
  final String? displayName;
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
    this.description,
    this.originalFilename,
    this.mimeType,
    this.fileSize,
    this.durationSeconds,
    this.coverPath,
    this.trimStartMs = 0,
    this.trimEndMs,
    this.createdAt,
    this.shareId,
    this.shareStatus,
    this.canListen = true,
    this.canDownload = false,
    this.canReshare = false,
    this.canViewTranscript = false,
  });

  final String id;
  final String ownerId;
  final String title;
  final String storagePath;
  final String? description;
  final String? originalFilename;
  final String? mimeType;
  final int? fileSize;
  final int? durationSeconds;
  final String? coverPath;

  /// Which part of the stored file counts as the recording. The file itself is
  /// never cut, so the original stays exactly as it was uploaded.
  final int trimStartMs;
  final int? trimEndMs;
  final DateTime? createdAt;
  final String? shareId;
  final String? shareStatus;
  final bool canListen;
  final bool canDownload;
  final bool canReshare;
  final bool canViewTranscript;

  bool get isMine => shareId == null;
  bool get isPendingShare => shareStatus == 'pending';

  /// Empty when the length is not known yet: a pending share has no readable
  /// recording row, and a bare 00:00 reads like a broken recording.
  String get durationText {
    final seconds = durationSeconds ?? 0;
    if (seconds <= 0) return '';
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '${h.toString().padLeft(2, '0')}:$mm:$ss' : '$mm:$ss';
  }

  /// Arabic numerals and Arabic units, number first: ٢ ك.ب، ١٫٤ م.ب.
  String get sizeText {
    final bytes = fileSize ?? 0;
    if (bytes <= 0) return '';
    if (bytes < 1024 * 1024) return '${_arabicDigits('${(bytes / 1024).round()}')} ك.ب';
    final megabytes = (bytes / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', '٫');
    return '${_arabicDigits(megabytes)} م.ب';
  }

  /// The row shape [Recording.fromMap] reads, so a cached list restores
  /// exactly what the screen showed, share permissions included.
  Map<String, dynamic> toMap() => {
        'id': id,
        'owner_id': ownerId,
        'title': title,
        'description': description,
        'original_filename': originalFilename,
        'mime_type': mimeType,
        'file_size': fileSize,
        'duration_seconds': durationSeconds,
        'storage_path': storagePath,
        'cover_path': coverPath,
        'trim_start_ms': trimStartMs,
        'trim_end_ms': trimEndMs,
        'created_at': createdAt?.toUtc().toIso8601String(),
        if (shareId != null)
          'share': {
            'id': shareId,
            'status': shareStatus,
            'can_listen': canListen,
            'can_download': canDownload,
            'can_reshare': canReshare,
            'can_view_transcript': canViewTranscript,
          },
      };

  factory Recording.fromCache(Map<String, dynamic> map) => Recording.fromMap(
        map,
        share: (map['share'] as Map?)?.cast<String, dynamic>(),
      );

  factory Recording.fromMap(Map<String, dynamic> map, {Map<String, dynamic>? share}) {
    return Recording(
      id: map['id'] as String,
      ownerId: map['owner_id'] as String,
      title: (map['title'] as String?) ?? 'تسجيل',
      description: map['description'] as String?,
      originalFilename: map['original_filename'] as String?,
      mimeType: map['mime_type'] as String?,
      fileSize: (map['file_size'] as num?)?.toInt(),
      durationSeconds: (map['duration_seconds'] as num?)?.toInt(),
      storagePath: map['storage_path'] as String,
      coverPath: map['cover_path'] as String?,
      trimStartMs: (map['trim_start_ms'] as num?)?.toInt() ?? 0,
      trimEndMs: (map['trim_end_ms'] as num?)?.toInt(),
      createdAt: DateTime.tryParse((map['created_at'] as String?) ?? ''),
      shareId: share?['id'] as String?,
      shareStatus: share?['status'] as String?,
      canListen: (share?['can_listen'] as bool?) ?? true,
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
    required this.ownerId,
    required this.recipientId,
    required this.status,
    required this.canListen,
    required this.canDownload,
    required this.canViewTranscript,
    required this.canReshare,
    this.recipient,
    this.createdAt,
  });

  final String id;
  final String recordingId;
  final String ownerId;
  final String recipientId;
  final String status;
  final bool canListen;
  final bool canDownload;
  final bool canViewTranscript;
  final bool canReshare;
  final Profile? recipient;
  final DateTime? createdAt;

  String get permissionsText {
    final parts = <String>[
      if (canListen) 'استماع',
      if (canDownload) 'تنزيل',
      if (canViewTranscript) 'نص',
      if (canReshare) 'إعادة مشاركة',
    ];
    return parts.isEmpty ? 'بدون صلاحيات' : parts.join(' • ');
  }

  factory ShareEntry.fromMap(Map<String, dynamic> map, {Profile? recipient}) {
    return ShareEntry(
      id: map['id'] as String,
      recordingId: map['recording_id'] as String,
      ownerId: map['owner_id'] as String,
      recipientId: map['recipient_id'] as String,
      status: (map['status'] as String?) ?? 'pending',
      canListen: (map['can_listen'] as bool?) ?? true,
      canDownload: (map['can_download'] as bool?) ?? false,
      canViewTranscript: (map['can_view_transcript'] as bool?) ?? false,
      canReshare: (map['can_reshare'] as bool?) ?? false,
      recipient: recipient,
      createdAt: DateTime.tryParse((map['created_at'] as String?) ?? ''),
    );
  }
}

class TranscriptSegment {
  const TranscriptSegment({
    required this.id,
    required this.startMs,
    this.endMs,
    required this.text,
    this.source = 'manual',
  });

  final String id;
  final int startMs;
  final int? endMs;
  final String text;
  final String source;

  String get stamp {
    final total = (startMs / 1000).round();
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  factory TranscriptSegment.fromMap(Map<String, dynamic> map) {
    return TranscriptSegment(
      id: map['id'] as String,
      startMs: (map['start_ms'] as num?)?.toInt() ?? 0,
      endMs: (map['end_ms'] as num?)?.toInt(),
      text: (map['text'] as String?) ?? '',
      source: (map['source'] as String?) ?? 'manual',
    );
  }
}
