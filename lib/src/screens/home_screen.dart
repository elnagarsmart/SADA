import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../app.dart';
import '../audio_settings.dart';
import '../models.dart';
import '../platform/bytes.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/page_body.dart';
import 'friends_screen.dart';
import 'profile_screen.dart';
import 'recording_detail_screen.dart';
import 'shared_screen.dart';
import '../errors.dart';
import '../open_link.dart';
import '../services/notifications.dart';
import '../services/offline_cache.dart';
import '../services/pending_uploads.dart';
import '../services/update_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.profile});

  final Profile profile;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final AudioRecorder _recorder = AudioRecorder();
  late Profile _profile = widget.profile;
  final List<Recording> _mine = [];
  final List<Recording> _incoming = [];
  Timer? _timer;
  Duration _elapsed = Duration.zero;
  bool _isRecording = false;
  bool _busy = false;
  bool _loading = true;
  String? _error;
  UpdateInfo? _update;
  Timer? _dailyCheck;
  Timer? _sharePoll;
  StreamSubscription<AppNotification>? _notifications;
  Timer? _noticeTimer;
  SadaServices? _services;
  String _query = '';
  _SortMode _sort = _SortMode.newest;
  bool _offline = false;
  int _friendRequests = 0;
  final PendingUploads _uploads = PendingUploads();
  int _pendingCount = 0;
  bool _flushing = false;

  /// What the list shows: his recordings filtered by the search box, in the
  /// order he picked.
  List<Recording> get _visibleMine {
    final term = _query.trim().toLowerCase();
    final list = _mine.where((recording) {
      if (term.isEmpty) return true;
      return recording.title.toLowerCase().contains(term) ||
          (recording.description ?? '').toLowerCase().contains(term);
    }).toList();
    switch (_sort) {
      case _SortMode.newest:
        list.sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
      case _SortMode.oldest:
        list.sort((a, b) => (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0)));
      case _SortMode.longest:
        list.sort((a, b) => (b.durationSeconds ?? 0).compareTo(a.durationSeconds ?? 0));
      case _SortMode.shortest:
        list.sort((a, b) => (a.durationSeconds ?? 0).compareTo(b.durationSeconds ?? 0));
      case _SortMode.title:
        list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }
    return list;
  }

  @override
  void initState() {
    super.initState();
    _checkUpdate();
    // Once a day, not in a loop: a version check on launch and then daily.
    _dailyCheck = Timer.periodic(const Duration(days: 1), (_) => _checkUpdate());
    // Shares can land while he is looking at the list; check quietly so a new
    // one shows up without him refreshing the screen.
    _sharePoll = Timer.periodic(const Duration(seconds: 40), (_) => _pollShares());
    // Shares that land while the app is open arrive as notifications: Realtime
    // when it is on, the poll below as the safety net.
    final services = SadaScope.of(context);
    _services = services;
    _notifications = services.notifications.stream.listen(_onNotification);
    final uid = services.uid;
    if (uid != null) {
      unawaited(services.notifications.start(uid));
    }
    _refresh();
  }

  @override
  void dispose() {
    _notifications?.cancel();
    _noticeTimer?.cancel();
    _services?.notifications.stop();
    _dailyCheck?.cancel();
    _sharePoll?.cancel();
    _timer?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _flushPending(SadaServices services) async {
    final uid = services.uid;
    if (uid == null || _flushing) return;
    _flushing = true;
    try {
      final items = await _uploads.list(uid);
      for (final item in items) {
        try {
          final id = item['id'] as String;
          final bytes = await _uploads.bytes(uid, id);
          await services.recordings.upload(
            recordingId: id, bytes: bytes, title: item['title'] as String,
            originalFilename: item['filename'] as String, mimeType: item['mimeType'] as String,
            durationSeconds: item['duration'] as int?,
          );
          await _uploads.complete(uid, id);
        } catch (_) {
          // Keep the original and retry entry until a later synchronization.
        }
      }
      final remaining = await _uploads.list(uid);
      if (mounted) setState(() => _pendingCount = remaining.length);
    } finally {
      _flushing = false;
    }
  }

  Future<void> _refresh({bool retryPending = true}) async {
    if (!mounted) return;
    setState(() => _loading = true);
    final services = SadaScope.of(context);
    try {
      if (retryPending) await _flushPending(services);
      final mine = await services.recordings.listMine();
      final incoming = await services.recordings.listSharedWithMe();
      unawaited(_loadFriendRequests());
      final profile = await services.profiles.mine();
      final uid = services.uid;
      if (uid != null) {
        // Best effort: a device that cannot write the cache still shows the list.
        try {
          await services.offline.save(uid, mine, incoming);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        if (profile != null) _profile = profile;
        _mine
          ..clear()
          ..addAll(mine);
        _incoming
          ..clear()
          ..addAll(incoming);
        _error = null;
        _offline = false;
      });
    } catch (error) {
      // No connection: show the last list this device loaded instead of an
      // error screen, and say plainly that it is a saved copy.
      CachedList? cached;
      final uid = services.uid;
      if (uid != null) {
        try {
          cached = await services.offline.load(uid);
        } catch (_) {
          cached = null;
        }
      }
      if (!mounted) return;
      final cachedMine = cached?.mine;
      final cachedIncoming = cached?.incoming;
      if (cachedMine != null && cachedIncoming != null) {
        setState(() {
          _mine
            ..clear()
            ..addAll(cachedMine);
          _incoming
            ..clear()
            ..addAll(cachedIncoming);
          _offline = true;
          _error = null;
        });
      } else {
        setState(() => _error = sadaErrorText(error, 'تعذر تحميل التسجيلات.'));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Everything that should reach him as a notification lands here.
  void _onNotification(AppNotification notification) {
    if (!mounted) return;
    // A banner at the top of the body: a bar pinned to the window's bottom edge
    // gets clipped, and a share is worth more than a cropped sentence.
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearMaterialBanners();
    messenger.showMaterialBanner(MaterialBanner(
      backgroundColor: SadaColors.surface,
      leading: const Icon(Icons.notifications_active_outlined, color: SadaColors.accent),
      content: Text(
        '${notification.title}: ${notification.body}',
        style: const TextStyle(color: SadaColors.text),
      ),
      actions: [
        TextButton(
          onPressed: messenger.clearMaterialBanners,
          child: const Text('تمام'),
        ),
      ],
    ));
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(seconds: 8), messenger.clearMaterialBanners);
    unawaited(_pollShares());
  }

  Future<void> _pollShares() async {
    if (!mounted || _loading || _isRecording) return;
    try {
      final services = SadaScope.of(context);
      final incoming = await services.recordings.listSharedWithMe();
      if (!mounted) return;
      final known = _incoming.map((recording) => recording.id).toSet();
      final fresh = incoming.where((recording) => !known.contains(recording.id)).toList();
      if (fresh.isEmpty) return;
      setState(() {
        _incoming
          ..clear()
          ..addAll(incoming);
      });
      final first = fresh.first;
      services.notifications.announce(
        fresh.length > 1
            ? AppNotification(
                title: 'مشاركة جديدة',
                body: 'وصلك ${fresh.length} تسجيلات جديدة',
                key: 'batch:${first.shareId ?? first.id}',
              )
            : AppNotification(
                title: 'مشاركة جديدة',
                body: 'وصلك ${first.title}',
                key: first.shareId ?? first.id,
              ),
      );
    } catch (_) {
      // A quiet background check: if it fails, the next one tries again.
    }
  }

  Future<void> _toggleRecording() async {
    if (_isRecording) {
      await _stopRecording();
    } else {
      await _startRecording();
    }
  }

  Future<void> _startRecording() async {
    try {
      final allowed = await _recorder.hasPermission();
      if (!allowed) {
        _showMessage('يرجى السماح باستخدام الميكروفون من إعدادات الجهاز.');
        return;
      }
      var path = '';
      if (!kIsWeb) {
        final dir = await getApplicationDocumentsDirectory();
        path = '${dir.path}/sada_${DateTime.now().millisecondsSinceEpoch}.${AudioSettings.fileExtension}';
      }
      await _recorder.start(AudioSettings.recordConfig, path: path);
      _timer?.cancel();
      setState(() {
        _isRecording = true;
        _elapsed = Duration.zero;
        _error = null;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _elapsed += const Duration(seconds: 1));
      });
    } catch (error) {
      _showMessage(sadaErrorText(error, 'تعذر بدء التسجيل.'));
    }
  }

  Future<void> _stopRecording() async {
    _timer?.cancel();
    setState(() => _isRecording = false);
    try {
      final path = await _recorder.stop();
      if (path == null || path.isEmpty) {
        _showMessage('مفيش تسجيل اتحفظ.');
        return;
      }
      await _upload(path, duration: _elapsed.inMilliseconds / 1000);
    } catch (error) {
      _showMessage(sadaErrorText(error, 'تعذر إيقاف التسجيل.'));
    }
  }

  Future<void> _upload(String path, {required double duration}) async {
    setState(() => _busy = true);
    try {
      final bytes = await readFileBytes(path);
      if (bytes.isEmpty) {
        _showMessage('الملف فاضي، جرب تسجل تاني.');
        return;
      }
      final mime = AudioSettings.mimeType;
      final extension = AudioSettings.fileExtension;
      final services = SadaScope.of(context);
      final uid = services.uid;
      if (uid == null) throw StateError('يلزم تسجيل الدخول.');
      await _uploads.enqueue(uid, bytes, title: 'تسجيل ${_stamp()}',
        filename: 'sada_${DateTime.now().millisecondsSinceEpoch}.$extension',
        mimeType: mime, duration: duration.round());
      await _flushPending(services);
      _showMessage(_pendingCount == 0 ? 'تم حفظ التسجيل في حسابك.' : 'حُفظ الأصل على الجهاز وبقي بانتظار المزامنة.');
      await _refresh(retryPending: false);
    } catch (error) {
      _showMessage(_readable(error, 'تعذر رفع التسجيل'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.audio,
        allowMultiple: false,
        withData: kIsWeb,
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.single;
      Uint8List? bytes = picked.bytes;
      if (bytes == null && picked.path != null) {
        bytes = await readFileBytes(picked.path!);
      }
      if (bytes == null) {
        _showMessage('تعذر الوصول إلى الملف المحدد.');
        return;
      }
      final name = picked.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
      setState(() => _busy = true);
      final services = SadaScope.of(context);
      final uid = services.uid;
      if (uid == null) throw StateError('يلزم تسجيل الدخول.');
      await _uploads.enqueue(uid, bytes, title: name.isEmpty ? 'ملف صوتي' : name,
        filename: picked.name, mimeType: picked.extension == null ? 'audio/mpeg' : 'audio/${picked.extension}');
      await _flushPending(services);
      _showMessage(_pendingCount == 0 ? 'تم استيراد الملف إلى حسابك.' : 'حُفظ الأصل على الجهاز وبقي بانتظار المزامنة.');
      await _refresh(retryPending: false);
    } catch (error) {
      _showMessage(_readable(error, 'تعذر استيراد الملف'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _readable(Object error, String fallback) => sadaErrorText(error, fallback);

  String _stamp() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(now.day)}/${two(now.month)} ${two(now.hour)}:${two(now.minute)}';
  }

  void _showMessage(String value) {
    if (!mounted) return;
    // Floating and lifted off the edge: a bar pinned to the very bottom gets
    // clipped by the window and reads as cut off.
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(value),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      duration: const Duration(seconds: 6),
    ));
  }

  Future<void> _open(Recording recording) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => RecordingDetailScreen(recording: recording)),
    );
    await _refresh();
  }

  Future<void> _checkUpdate() async {
    final available = await UpdateService.available();
    if (!mounted) return;
    setState(() => _update = available);
  }

  Widget _updateBanner(UpdateInfo update) {
    final target = updateTargetFor(
      update,
      platform: defaultTargetPlatform,
      isWeb: kIsWeb,
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 6, 18, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: SadaColors.surfaceSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: SadaColors.accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.system_update_alt_rounded, size: 18, color: SadaColors.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text('تحديث متاح — الإصدار ${update.version}',
                    style: SadaText.style(size: 14, weight: 600)),
              ),
            ],
          ),
          if (update.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(update.notes, style: SadaText.style(size: 12, color: SadaColors.muted)),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton(
              onPressed: () => openUpdateLink(target.url, reloadInstead: target.reload),
              child: Text(target.label),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final record = _recordPanel();
    final sections = <Widget>[
      if (_error != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Text(_error!, style: SadaText.style(size: 12.5, color: SadaColors.danger)),
        ),
      if (_incoming.isNotEmpty) _incomingSection(),
      _mineSection(),
    ];
    return Scaffold(
      body: Container(
        decoration: SadaTheme.gradient,
        child: SafeArea(
          child: PageBody(
            maxWidth: 1100,
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  _wordmark(),
                  _header(),
                  _quickNav(),
                  if (_update != null) _updateBanner(_update!),
                  if (wide)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: 380, child: record),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: sections,
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    record,
                    ...sections,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Friend requests waiting for an answer, so the friends button says so
  /// without him opening the screen to look.
  Future<void> _loadFriendRequests() async {
    try {
      final services = SadaScope.of(context);
      final entries = await services.friends.load();
      if (!mounted) return;
      final waiting = entries.where((e) => e.incoming && e.isPending).length;
      if (waiting != _friendRequests) setState(() => _friendRequests = waiting);
    } catch (_) {
      // A quiet count: the friends screen reports its own errors.
    }
  }

  Future<void> _openScreen(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (!mounted) return;
    await _refresh();
  }

  /// The three places a person needs that are not on this list. Named in words,
  /// not left behind a bare icon in the corner.
  Widget _quickNav() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 2),
      child: Row(
        children: [
          Expanded(
            child: _navTile(
              icon: Icons.people_alt_rounded,
              label: 'الأصدقاء',
              badge: _friendRequests,
              onTap: () => _openScreen(const FriendsScreen()),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _navTile(
              icon: Icons.inbox_rounded,
              label: 'وارد المشاركات',
              badge: _incoming.length,
              onTap: () => _openScreen(const SharedScreen()),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _navTile(
              icon: Icons.person_rounded,
              label: 'ملفي',
              badge: 0,
              onTap: () => _openScreen(const ProfileScreen()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _navTile({
    required IconData icon,
    required String label,
    required int badge,
    required VoidCallback onTap,
  }) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      radius: 20,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(icon, size: 22, color: SadaColors.accent),
              if (badge > 0)
                Positioned(
                  right: -12,
                  top: -6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: SadaColors.danger,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      '$badge',
                      style: SadaText.style(size: 10, weight: 700, color: Colors.white),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: SadaText.style(size: 12, weight: 600),
          ),
        ],
      ),
    );
  }

  Widget _wordmark() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 2),
      child: Row(
        children: [
          Text('صدى', style: SadaText.display(size: 28, height: 1.2)),
          const SizedBox(width: 10),
          Text('سجّل، شارك، اسمع',
              style: SadaText.style(size: 11.5, color: SadaColors.muted, height: 1.4)),
        ],
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      child: Row(
        children: [
          GestureDetector(
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              );
              await _refresh();
            },
            child: _avatar(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_profile.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SadaText.style(size: 15, weight: 600)),
                if ((_profile.username ?? '').isNotEmpty)
                  Text('@${_profile.username}',
                      textDirection: TextDirection.ltr,
                      style: SadaText.style(size: 11.5, color: SadaColors.muted)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'الأصدقاء',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const FriendsScreen()),
            ),
            icon: const Icon(Icons.people_alt_outlined),
          ),
          IconButton(
            tooltip: 'ملفي',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ProfileScreen()),
            ),
            icon: const Icon(Icons.person_outline_rounded),
          ),
        ],
      ),
    );
  }

  Widget _avatar() {
    final path = _profile.avatarPath;
    if (path != null && path.isNotEmpty) {
      final services = SadaScope.of(context);
      return FutureBuilder<String>(
        future: services.profiles.avatarUrl(path),
        builder: (context, snapshot) {
          final url = snapshot.data;
          if (url == null) {
            return const CircleAvatar(radius: 20, backgroundColor: Color(0x22FFFFFF));
          }
          return CircleAvatar(radius: 20, backgroundImage: NetworkImage(url));
        },
      );
    }
    return CircleAvatar(
      radius: 20,
      backgroundColor: const Color(0x22FFFFFF),
      child: Text(
        _profile.label.substring(0, 1),
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _recordPanel() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
      child: GlassCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        children: [
          Text(_isRecording ? 'بيتسجل دلوقتي' : 'جاهز لتسجيل جديد',
              style: SadaText.style(size: 12.5, color: SadaColors.muted, height: 1.4)),
          const SizedBox(height: 6),
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 260),
            style: SadaText.display(size: 46, weight: 400, height: 1.25, letterSpacing: 1),
            child: Text(_durationText(_elapsed)),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(21, (index) {
              final height = _isRecording
                  ? 8.0 + ((index * 17 + _elapsed.inSeconds * 11) % 26).toDouble()
                  : 6.0 + ((index * 13) % 12).toDouble();
              return Container(
                width: 4,
                height: height,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: _isRecording ? SadaColors.accent : const Color(0xFF7F80C9),
                  borderRadius: BorderRadius.circular(9),
                ),
              );
            }),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.filledTonal(
                tooltip: 'استيراد ملف صوتي',
                onPressed: _busy || _isRecording ? null : _import,
                icon: const Icon(Icons.drive_folder_upload_outlined),
              ),
              const SizedBox(width: 18),
              GestureDetector(
                onTap: _busy ? null : _toggleRecording,
                child: Container(
                  width: 74,
                  height: 74,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: _isRecording
                        ? [SadaColors.danger, const Color(0xFFD93E66)]
                        : [SadaColors.primary, SadaColors.accent]),
                    boxShadow: const [BoxShadow(color: Color(0x664A9BEF), blurRadius: 22)],
                  ),
                  child: Icon(_isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                      color: Colors.white, size: 34),
                ),
              ),
              const SizedBox(width: 18),
              IconButton.filledTonal(
                tooltip: 'تحديث',
                onPressed: _busy ? null : _refresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          if (_busy) ...[
            const SizedBox(height: 14),
            const ClipRRect(
              borderRadius: BorderRadius.all(Radius.circular(4)),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          ],
        ],
      ),
      ),
    );
  }

  Widget _incomingSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _incoming.any((r) => r.isPendingShare)
                      ? 'وصلت لك (${_incoming.where((r) => r.isPendingShare).length})'
                      : 'وصلت لك',
                  style: SadaText.display(size: 18),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SharedScreen()),
                ),
                child: const Text('الكل'),
              ),
            ],
          ),
        ),
        ..._incoming.take(3).map((recording) => _tile(recording, incoming: true)),
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _mineSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 10),
          child: Row(
            children: [
              Expanded(
                child: Text('تسجيلاتي', style: SadaText.display(size: 18)),
              ),
              Text(
                  _query.trim().isEmpty
                      ? '${_mine.length} ملف'
                      : '${_visibleMine.length} من ${_mine.length}',
                  style: SadaText.style(size: 11.5, color: SadaColors.muted)),
              if (_mine.length > 1)
                PopupMenuButton<_SortMode>(
                  tooltip: 'ترتيب',
                  icon: const Icon(Icons.sort_rounded, size: 20),
                  initialValue: _sort,
                  onSelected: (value) => setState(() => _sort = value),
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: _SortMode.newest, child: Text('الأحدث الأول')),
                    PopupMenuItem(value: _SortMode.oldest, child: Text('الأقدم الأول')),
                    PopupMenuItem(value: _SortMode.longest, child: Text('الأطول الأول')),
                    PopupMenuItem(value: _SortMode.shortest, child: Text('الأقصر الأول')),
                    PopupMenuItem(value: _SortMode.title, child: Text('بالاسم')),
                  ],
                ),
            ],
          ),
        ),
        if (_pendingCount > 0)
          ListTile(
            leading: const Icon(Icons.cloud_upload_outlined),
            title: Text('بانتظار المزامنة: $_pendingCount'),
            trailing: TextButton(onPressed: _loading ? null : _refresh, child: const Text('إعادة المحاولة')),
          ),
        if (_offline)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: const Color(0xFF3A2E12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF6B5320)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.cloud_off_rounded, size: 18, color: Color(0xFFE0BE6A)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'مفيش اتصال — دي آخر نسخة محفوظة على الجهاز. '
                      'التشغيل والتنزيل محتاجين نت.',
                      style: SadaText.style(size: 11.5, color: const Color(0xFFE0BE6A)),
                    ),
                  ),
                  TextButton(
                    onPressed: _loading ? null : _refresh,
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          ),
        if (_mine.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'ابحث في تسجيلاتك',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                isDense: true,
                filled: true,
                fillColor: SadaColors.surfaceSoft,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        if (_loading)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 30),
            child: Column(
              children: [
                const SizedBox(
                  height: 22,
                  width: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(height: 12),
                Text('بنجهّز تسجيلاتك…',
                    style: SadaText.style(size: 12, color: SadaColors.muted)),
              ],
            ),
          )
        else if (_mine.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: GlassCard(
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
              child: Column(
                children: [
                  const Icon(Icons.library_music_outlined,
                      size: 36, color: Color(0xFF8E9BD0)),
                  const SizedBox(height: 12),
                  Text('لسه مفيش تسجيلات', style: SadaText.display(size: 19)),
                  const SizedBox(height: 6),
                  Text('اضغط المايك وسجّل أول حاجة، أو استورد ملف صوتي من جهازك.',
                      textAlign: TextAlign.center,
                      style: SadaText.style(
                          size: 12.5, color: SadaColors.muted, height: 1.7)),
                ],
              ),
            ),
          )
        else if (_visibleMine.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Text('مفيش تسجيل بالاسم ده.',
                textAlign: TextAlign.center,
                style: SadaText.style(size: 12.5, color: SadaColors.muted)),
          )
        else
          ..._visibleMine.map((recording) => _tile(recording, incoming: false)),
      ],
    );
  }

  Widget _tile(Recording recording, {required bool incoming}) {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 4, 18, 6),
      decoration: BoxDecoration(
        color: SadaColors.surfaceSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: SadaColors.border),
      ),
      child: ListTile(
        onTap: recording.isPendingShare
            ? () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SharedScreen()),
                )
            : () => _open(recording),
        leading: CircleAvatar(
          backgroundColor: (incoming ? SadaColors.accent : SadaColors.primary)
              .withValues(alpha: 0.14),
          child: Icon(incoming ? Icons.download_rounded : Icons.play_arrow_rounded,
              color: incoming ? SadaColors.accent : SadaColors.primary, size: 20),
        ),
        title: Text(recording.title,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: SadaText.style(size: 14)),
        subtitle: Text(
          recording.isPendingShare
              ? 'طلب مشاركة • اضغط للمراجعة'
              : [recording.durationText, recording.sizeText]
                  .where((value) => value.isNotEmpty)
                  .join(' • '),
          style: SadaText.style(size: 11.5, color: SadaColors.muted),
        ),
        trailing: const Icon(Icons.chevron_left_rounded),
      ),
    );
  }

  String _durationText(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = duration.inHours;
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }
}


enum _SortMode { newest, oldest, longest, shortest, title }
