import 'package:file_picker/file_picker.dart';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';

import '../app.dart';
import 'restore_screen.dart';
import '../config.dart';
import '../open_link.dart';
import '../platform/bytes.dart';
import '../platform/background_permission.dart';
import '../platform/biometric_status.dart';
import '../platform/biometrics.dart';
import '../platform/toast.dart';
import '../theme.dart';
import '../widgets/theme_picker.dart';
import 'about_developer_screen.dart';
import 'help_screen.dart';
import '../widgets/avatar.dart';
import '../widgets/background.dart';
import '../errors.dart';
import '../services/app_lock.dart';
import '../services/notify_prefs.dart';
import '../services/share_poll.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final TextEditingController _username = TextEditingController();
  final TextEditingController _displayName = TextEditingController();
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _notice;
  String? _avatarUrl;
  String? _avatarPath;
  bool _bioSupported = false;
  bool _bioOn = false;
  BiometricStatus _bioStatus = const BiometricStatus.unknown();
  bool _backgroundOk = true;
  int _recordingCount = 0;
  int _totalSeconds = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _username.dispose();
    _displayName.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final services = SadaScope.of(context);
      final profile = await services.profiles.mine();
      String? url;
      final path = profile?.avatarPath;
      if (path != null && path.isNotEmpty && !isPresetAvatar(path)) {
        try {
          url = await services.profiles.avatarUrl(path);
        } catch (_) {
          url = null;
        }
      }
      // A small, honest summary of the person's own shelf. It is read from the
      // same list the home screen shows, so it can never disagree with it.
      try {
        final mine = await services.recordings.listMine();
        _recordingCount = mine.length;
        _totalSeconds = mine.fold<int>(0, (sum, r) => sum + (r.durationSeconds ?? 0));
      } catch (_) {
        _recordingCount = 0;
        _totalSeconds = 0;
      }
      final background = await backgroundAllowed();
      final status = await biometricsStatus();
      final supported = status.ready;
      final uid = services.uid;
      final bioOn = uid == null ? false : await AppLock.enabled(uid);
      if (!mounted) return;
      setState(() {
        _username.text = profile?.username ?? '';
        _displayName.text = profile?.displayName ?? '';
        _avatarPath = path;
        _avatarUrl = url;
        _bioSupported = supported;
        _bioStatus = status;
        _bioOn = bioOn;
        _backgroundOk = background;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحدّث بياناتك.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Deleting the account is irreversible, so it says exactly what goes, asks
  /// for the username to be typed, and lets the server refuse while anything is
  /// still shared.
  Future<void> _deleteAccount() async {
    final typed = TextEditingController();
    final username = _username.text.trim();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الحساب نهائيًا؟'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('هيتحذف من حسابك:'),
              const SizedBox(height: 8),
              const Text('• كل تسجيلاتك وملفاتها الصوتية'),
              const Text('• صور الغلاف والنصوص'),
              const Text('• المشاركات اللي عملتها، والصداقات'),
              const Text('• بيانات حسابك نفسها (اسم المستخدم والصورة)'),
              const SizedBox(height: 10),
              const Text('مش هيتحذف أي حاجة تخص حد تاني.'),
              const SizedBox(height: 14),
              Text('اكتب اسم المستخدم بتاعك ($username) للتأكيد:'),
              const SizedBox(height: 8),
              TextField(
                controller: typed,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'اسم المستخدم'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(context, typed.text.trim().toLowerCase() == username.toLowerCase()),
            child: const Text('احذف الحساب'),
          ),
        ],
      ),
    );
    typed.dispose();
    if (confirmed != true) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await SadaScope.of(context).auth.deleteAccount(username);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحذف الحساب.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Shows the picked picture in a square window the person can pinch and drag,
  /// starting at the top of the photo so the face is in frame, then hands back
  /// exactly what the window shows.
  Future<Uint8List?> _frameAvatar(Uint8List bytes) async {
    final boundary = GlobalKey();
    final result = await showDialog<Uint8List?>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return Dialog(
          insetPadding: const EdgeInsets.all(20),
          backgroundColor: SadaColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('ظبّط صورتك', style: SadaText.display(size: 18)),
                const SizedBox(height: 6),
                Text('كبّر بإيدك وحرّك الصورة لحد ما وشك يبان في الدايرة.',
                    textAlign: TextAlign.center,
                    style: SadaText.style(size: 12, color: SadaColors.muted, height: 1.6)),
                const SizedBox(height: 14),
                ClipOval(
                  child: SizedBox(
                    width: 260,
                    height: 260,
                    child: RepaintBoundary(
                      key: boundary,
                      child: InteractiveViewer(
                        minScale: 1,
                        maxScale: 4,
                        child: SizedBox(
                          width: 260,
                          height: 260,
                          child: Image.memory(bytes,
                              fit: BoxFit.cover, alignment: Alignment.topCenter),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.of(context).pop(null),
                        child: const Text('إلغاء'),
                      ),
                    ),
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          final captured = await _captureBoundary(boundary);
                          if (context.mounted) Navigator.of(context).pop(captured);
                        },
                        child: const Text('استخدم الصورة'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    return result;
  }

  Future<Uint8List?> _captureBoundary(GlobalKey key) async {
    try {
      final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  Future<void> _pickAvatar() async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        withData: kIsWeb,
      );
      if (result == null || result.files.isEmpty) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      final picked = result.files.single;
      Uint8List? bytes = picked.bytes;
      if (bytes == null && picked.path != null) {
        bytes = await readFileBytes(picked.path!);
      }
      if (bytes == null) {
        if (mounted) {
          setState(() {
            _busy = false;
            _error = 'مش قادرين نوصل للصورة.';
          });
        }
        return;
      }
      // The person frames the picture before it is saved: the old code cropped
      // it dead centre, so a portrait photo lost the face and showed the body.
      final framed = await _frameAvatar(bytes);
      if (framed == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      bytes = framed;
      const extension = 'png';
      final services = SadaScope.of(context);
      final path = await services.profiles.uploadAvatar(bytes, extension);
      String? url;
      try {
        url = await services.profiles.avatarUrl(path);
      } catch (_) {
        url = null;
      }
      if (!mounted) return;
      setState(() {
        _avatarUrl = url;
        _notice = 'الصورة اتحدثت.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'مش قادرين نرفع الصورة.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final services = SadaScope.of(context);
      final username = _username.text.trim().toLowerCase();
      if (username.length < 3) {
        setState(() {
          _error = 'اسم المستخدم لازم ٣ حروف على الأقل.';
          _busy = false;
        });
        return;
      }
      final available = await services.profiles.isUsernameAvailable(username);
      if (!available) {
        if (mounted) {
          setState(() {
            _error = 'اسم المستخدم محجوز. جرب اسم تاني.';
            _busy = false;
          });
        }
        return;
      }
      await services.profiles.saveProfile(
        username: username,
        displayName: _displayName.text,
      );
      if (!mounted) return;
      setState(() {
        _username.text = username;
        _notice = 'التغييرات اتحفظت.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحدّث بياناتك.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _avatar() {
    return SadaAvatar(
      path: _avatarPath,
      imageUrl: _avatarUrl,
      label: _displayName.text,
      radius: 34,
    );
  }

  Future<void> _pickPreset(int index) async {
    setState(() => _busy = true);
    try {
      await SadaScope.of(context).profiles.setPresetAvatar(index);
      if (!mounted) return;
      setState(() {
        _avatarPath = presetAvatarPath(index);
        _avatarUrl = null;
        _notice = 'الصورة اتغيرت.';
        _error = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = sadaErrorText(error, 'مش قادرين نحفظ الصورة.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Sets a password, or replaces the one he has. Recovery lives on the sign-in
  /// screen; this is for the signed-in account.
  Future<void> _changePassword() async {
    final first = TextEditingController();
    final second = TextEditingController();
    final value = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('كلمة السر'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('٦ خانات على الأقل، أرقام أو حروف. لو مالكش كلمة سر، دي هتكون الأولى.',
                style: SadaText.style(size: 12, color: SadaColors.muted, height: 1.6)),
            const SizedBox(height: 12),
            TextField(
              controller: first,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'كلمة السر الجديدة'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: second,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'مرة تانية'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('احفظ')),
        ],
      ),
    );
    if (value != true) return;
    if (first.text != second.text) {
      if (mounted) setState(() => _error = 'كلمتا السر مش متطابقتين.');
      return;
    }
    setState(() => _busy = true);
    try {
      await SadaScope.of(context).auth.changePassword(first.text);
      if (!mounted) return;
      setState(() {
        _error = null;
        _notice = 'اتحفظت كلمة السر. تقدر تدخل بيها من دلوقتي.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحفظ كلمة السر.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleBiometrics(bool value) async {
    final uid = SadaScope.of(context).uid;
    if (uid == null) return;
    if (value) {
      final ok = await biometricsPrompt('سجّل بصمتك عشان تفتح صدى بيها', userId: uid);
      if (!ok) {
        if (mounted) {
          setState(() => _error = biometricsLastError.isEmpty
              ? 'مفتحتش البصمة. جرب تاني.'
              : biometricsExplain(biometricsLastError));
        }
        return;
      }
    }
    await AppLock.setEnabled(uid, value);
    if (!value) await biometricsForget(uid);
    if (!mounted) return;
    setState(() {
      _bioOn = value;
      _error = null;
      _notice = value
          ? 'البصمة اتفعّلت. هتتطلب أول ما تفتح التطبيق.'
          : 'البصمة اتقفلت. الدخول بكلمة السر زي الأول.';
    });
  }

  /// Shows a notification right now, so the person can see whether the phone
  /// shows SADA's notifications at all.
  Future<void> _testNotification() async {
    await ensureNotificationPermission();
    await showToast(
      title: 'صدى — تجربة',
      body: 'لو شفت الرسالة دي يبقى إشعارات صدى شغالة على الجهاز.',
    );
    if (!mounted) return;
    setState(() => _notice = 'بعتنا إشعار تجربة دلوقتي — شوف شريط الإشعارات.');
  }

  /// Opens the system's own battery question; the switch above stays the
  /// person's choice for whether SADA checks in the background at all.
  Future<void> _allowBackground() async {
    final opened = await requestBackgroundAllowed();
    final allowed = await backgroundAllowed();
    if (!mounted) return;
    setState(() {
      _backgroundOk = allowed;
      _notice = allowed
          ? 'تمام — صدى مسموح له يشتغل في الخلفية.'
          : (opened
              ? 'اختار «السماح» في الشاشة اللي فتحت عشان يشتغل في الخلفية.'
              : 'مش قادرين نفتح إعدادات البطارية على الجهاز ده. افتحها من إعدادات التطبيق.');
    });
  }

  /// Arabic counts read wrong with one blanket word: 0 تسجيل، 1 تسجيل،
  /// 2 تسجيلين، 3-10 تسجيلات، وفوق كده تسجيل.
  String _countLabel(int count) {
    if (count == 2) return 'تسجيلين';
    if (count >= 3 && count <= 10) return 'تسجيلات';
    return 'تسجيل';
  }

  /// "18 د" under an hour, "2 س 05 د" above it — short enough for a chip.
  String _totalLength() {
    final minutes = (_totalSeconds / 60).round();
    if (minutes < 60) return '$minutes د';
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    return rest == 0 ? '$hours س' : '$hours س $rest د';
  }

  Widget _stat({required IconData icon, required String value, required String label}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: SadaColors.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: SadaColors.shadow,
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: SadaColors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: SadaText.style(size: 15, weight: 700)),
                  Text(label, style: SadaText.style(size: 11.5, color: SadaColors.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = SadaScope.of(context).auth.currentUser?.email ?? '';
    return Scaffold(
      appBar: AppBar(
        title: const Text('ملفي'),
        actions: [
          Center(
            child: Container(
              margin: const EdgeInsetsDirectional.only(end: 14),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: SadaColors.surfaceSoft,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: SadaColors.accent.withValues(alpha: 0.45)),
              ),
              child: Text(
                'الإصدار ${AppConfig.appVersion}',
                textDirection: TextDirection.ltr,
                style: SadaText.style(size: 12, weight: 600, color: SadaColors.accent),
              ),
            ),
          ),
        ],
      ),
      body: SadaBackground(
        child: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info_outline_rounded,
                            size: 16, color: SadaColors.muted),
                        const SizedBox(width: 6),
                        Text('إصدار التطبيق',
                            style: SadaText.style(size: 12, color: SadaColors.muted)),
                        const SizedBox(width: 6),
                        Text('${AppConfig.appVersion}',
                            textDirection: TextDirection.ltr,
                            style: SadaText.style(size: 12, weight: 600)),
                      ],
                    ),
                    Row(
                      children: [
                        GestureDetector(onTap: _busy ? null : _pickAvatar, child: _avatar()),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(email,
                                  style: SadaText.style(size: 12, color: SadaColors.muted)),
                              const SizedBox(height: 4),
                              TextButton.icon(
                                onPressed: _busy ? null : _pickAvatar,
                                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                                label: const Text('تغيير الصورة'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _stat(
                          icon: Icons.graphic_eq_rounded,
                          value: '$_recordingCount',
                          label: _countLabel(_recordingCount),
                        ),
                        const SizedBox(width: 10),
                        _stat(
                          icon: Icons.schedule_rounded,
                          value: _totalLength(),
                          label: 'إجمالي المسجّل',
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text('صور جاهزة',
                        style: SadaText.style(size: 12.5, weight: 600)),
                    const SizedBox(height: 8),
                    AvatarPresetPicker(
                      selected: _avatarPath,
                      busy: _busy,
                      onPick: _pickPreset,
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _username,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'اسم المستخدم',
                        prefixText: '@',
                        helperText: 'حروف إنجليزية صغيرة وأرقام، ٣ إلى ٣٠ حرفًا',
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _displayName,
                      decoration: const InputDecoration(labelText: 'الاسم الظاهر'),
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _busy ? null : _save,
                      style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16)),
                      child: _busy
                          ? const SizedBox(
                              height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('حفظ'),
                    ),
                    if (_notice != null) ...[
                      const SizedBox(height: 10),
                      Text(_notice!, style: SadaText.style(size: 12.5, color: SadaColors.accent)),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(_error!, style: SadaText.style(size: 12.5, color: SadaColors.danger)),
                    ],
                    const SizedBox(height: 24),
                    SwitchListTile(
                      value: NotifyPrefs.enabled,
                      onChanged: (value) async {
                        await NotifyPrefs.set(value);
                        // Ask for the system permission now, at the moment
                        // notifications are turned on, not later when a share
                        // arrives and nobody can be asked.
                        if (value) {
                          await ensureNotificationPermission();
                          await SharePoll.schedule();
                        } else {
                          await SharePoll.cancel();
                        }
                        if (mounted) setState(() {});
                      },
                      contentPadding: EdgeInsets.zero,
                      secondary: const Icon(Icons.notifications_active_outlined),
                      title: const Text('إشعارات المشاركات'),
                      subtitle: Text('نبّهك أول ما حد يشاركك تسجيل.',
                          style: SadaText.style(size: 11.5, color: SadaColors.muted)),
                    ),
                    // Two separate questions, so a missing notification can be
                    // told apart from a background check that never ran.
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _testNotification,
                            icon: const Icon(Icons.notifications_active_outlined, size: 18),
                            label: const Text('جرّب الإشعار'),
                          ),
                        ),
                        if (!_backgroundOk) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _busy ? null : _allowBackground,
                              icon: const Icon(Icons.battery_saver_outlined, size: 18),
                              label: const Text('اسمح بالعمل في الخلفية'),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (!_backgroundOk)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'الموبايل بيمنع صدى من الفحص والتطبيق مقفول. دوس «اسمح بالعمل في الخلفية» واختار «السماح».',
                          style: SadaText.style(size: 11, color: SadaColors.muted, height: 1.6),
                        ),
                      ),
                    const SizedBox(height: 24),
                    const ThemePicker(),
                    const SizedBox(height: 24),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const RestoreScreen()),
                              ),
                      icon: const Icon(Icons.cloud_sync_rounded),
                      label: const Text('استعادة من السيرفر'),
                    ),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _changePassword,
                      icon: const Icon(Icons.lock_reset_rounded),
                      label: const Text('تغيير كلمة السر'),
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      value: _bioOn,
                      // Shown even when the device cannot do it, with the
                      // reason underneath: a missing switch told nobody why.
                      onChanged: (_bioSupported && !_busy) ? _toggleBiometrics : null,
                      contentPadding: EdgeInsets.zero,
                      secondary: const Icon(Icons.fingerprint_rounded),
                      title: const Text('الدخول بالبصمة'),
                      subtitle: Text(
                        _bioOn
                            ? 'تفتح صدى ببصمتك أو بوجهك بدل كلمة السر.'
                            : biometricsStatusLine(_bioStatus),
                        style: SadaText.style(size: 11.5, color: SadaColors.muted),
                      ),
                    ),
                    const SizedBox(height: 18),
                    // A person with a problem should not have to hunt for
                    // where to say it.
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const HelpScreen()),
                      ),
                      icon: const Icon(Icons.support_agent_rounded, size: 19),
                      label: const Text('محتاج مساعدة؟'),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        TextButton(
                          onPressed: () => openUpdateLink('${AppConfig.releaseBaseUrl}/privacy/'),
                          child: const Text('الخصوصية'),
                        ),
                        Text('·', style: SadaText.style(size: 13, color: SadaColors.muted)),
                        TextButton(
                          onPressed: () => openUpdateLink('${AppConfig.releaseBaseUrl}/terms/'),
                          child: const Text('الشروط'),
                        ),
                        Text('·', style: SadaText.style(size: 13, color: SadaColors.muted)),
                        TextButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => const AboutDeveloperScreen()),
                          ),
                          child: const Text('عن المطور'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 26),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () async {
                              await SadaScope.of(context).auth.signOut();
                              if (context.mounted) Navigator.of(context).pop();
                            },
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('خروج'),
                    ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: _busy ? null : _deleteAccount,
                      style: TextButton.styleFrom(foregroundColor: SadaColors.danger),
                      icon: const Icon(Icons.delete_forever_rounded),
                      label: const Text('حذف حسابي'),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
