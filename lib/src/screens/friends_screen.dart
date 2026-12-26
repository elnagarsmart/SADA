import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../app.dart';
import '../../friend_invite.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/page_body.dart';
import '../errors.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final TextEditingController _query = TextEditingController();
  List<FriendEntry> _entries = const [];
  List<Profile> _results = const [];
  bool _loading = true;
  bool _searching = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final entries = await SadaScope.of(context).friends.load();
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'تعذر تحميل قائمة الأصدقاء.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _search() async {
    final raw = _query.text.trim();
    final text = raw.startsWith('sada://') || raw.startsWith('@')
        ? friendQuery(raw) ?? '' : raw;
    if (text.length < 2) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final results = await SadaScope.of(context).profiles.search(text);
      if (!mounted) return;
      setState(() => _results = results);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'تعذر تحميل قائمة الأصدقاء.'));
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _invite() async {
    final profile = await SadaScope.of(context).profiles.mine();
    if (!mounted || profile?.username == null) return;
    final invite = friendInvite(profile!.username!);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('دعوتك للأصدقاء'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          QrImageView(data: invite, size: 210, backgroundColor: Colors.white),
          SelectableText(invite, textDirection: TextDirection.ltr),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')),
          FilledButton(onPressed: () async {
            await Clipboard.setData(ClipboardData(text: invite));
            if (context.mounted) Navigator.pop(context);
          }, child: const Text('نسخ الرابط')),
        ],
      ),
    );
  }

  Future<void> _scan() async {
    final value = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const _InviteScanner()),
    );
    if (!mounted || value == null) return;
    final query = friendQuery(value);
    if (query == null) return;
    _query.text = query;
    await _search();
  }

  Future<void> _add(Profile profile) async {
    try {
      await SadaScope.of(context).friends.sendRequest(profile.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تم إرسال طلب صداقة إلى ${profile.label}.')));
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'تعذر تحميل قائمة الأصدقاء.'));
    }
  }

  Future<void> _respond(FriendEntry entry, bool accept) async {
    try {
      await SadaScope.of(context).friends.respond(entry.friendshipId, accept);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'تعذر تحميل قائمة الأصدقاء.'));
    }
  }

  Future<void> _remove(FriendEntry entry) async {
    try {
      final services = SadaScope.of(context);
      if (entry.isAccepted) {
        await services.friends.block(entry.friendshipId);
      } else {
        await services.friends.cancelRequest(entry.friendshipId);
      }
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'تعذر تحميل قائمة الأصدقاء.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final incoming = _entries.where((entry) => entry.incoming && entry.isPending).toList();
    final outgoing = _entries.where((entry) => !entry.incoming && entry.isPending).toList();
    final friends = _entries.where((entry) => entry.isAccepted).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('الأصدقاء')),
      body: Container(
        decoration: SadaTheme.gradient,
        child: SafeArea(
          child: PageBody(
            child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Wrap(spacing: 8, children: [
                  OutlinedButton.icon(onPressed: _invite, icon: const Icon(Icons.qr_code), label: const Text('دعوتي')),
                  if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android ||
                      defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS))
                    OutlinedButton.icon(onPressed: _scan, icon: const Icon(Icons.qr_code_scanner), label: const Text('مسح رمز')),
                ]),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _query,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _search(),
                        decoration: const InputDecoration(
                          labelText: 'الاسم أو رابط الدعوة',
                          prefixIcon: Icon(Icons.search_rounded),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _searching ? null : _search,
                      child: _searching
                          ? const SizedBox(
                              height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('بحث'),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!,
                      style: SadaText.style(
                          size: 12.5, color: SadaColors.danger, height: 1.6)),
                ],
                if (_results.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _section('نتائج البحث'),
                  ..._results.map((profile) => _profileTile(
                        profile,
                        trailing: FilledButton.tonal(
                          onPressed: () => _add(profile),
                          child: const Text('إضافة'),
                        ),
                      )),
                ],
                if (_loading)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 26),
                    child: Column(
                      children: [
                        const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(height: 10),
                        Text('بنجيب قائمة أصدقائك…',
                            style: SadaText.style(size: 12, color: SadaColors.muted)),
                      ],
                    ),
                  ),
                if (incoming.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _section('طلبات صداقة وصلتك'),
                  ...incoming.map((entry) => _profileTile(
                        entry.profile,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'قبول',
                              onPressed: () => _respond(entry, true),
                              icon: const Icon(Icons.check_circle_outline_rounded),
                            ),
                            IconButton(
                              tooltip: 'رفض',
                              onPressed: () => _respond(entry, false),
                              icon: const Icon(Icons.cancel_outlined),
                            ),
                          ],
                        ),
                      )),
                ],
                if (outgoing.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _section('طلبات بعتها'),
                  ...outgoing.map((entry) => _profileTile(
                        entry.profile,
                        trailing: IconButton(
                          tooltip: 'إلغاء الطلب',
                          onPressed: () => _remove(entry),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      )),
                ],
                const SizedBox(height: 16),
                _section('أصدقائي (${friends.length})'),
                if (friends.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text('لسه مفيش أصدقاء. ابحث باسم المستخدم وابعت طلب.',
                        style: SadaText.style(
                            size: 12.5, color: SadaColors.muted, height: 1.7)),
                  )
                else
                  ...friends.map((entry) => _profileTile(
                        entry.profile,
                        trailing: IconButton(
                          tooltip: 'إزالة',
                          onPressed: () => _remove(entry),
                          icon: const Icon(Icons.person_remove_outlined),
                        ),
                      )),
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(title, style: SadaText.display(size: 18)),
    );
  }

  Widget _profileTile(Profile profile, {Widget? trailing}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: SadaColors.surfaceSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: SadaColors.border),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0x33171D37),
          child: Text(profile.label.substring(0, 1)),
        ),
        title: Text(profile.label,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: SadaText.style(size: 14)),
        subtitle: Text('@${profile.username ?? ''}',
            textDirection: TextDirection.ltr,
            style: SadaText.style(size: 11.5, color: SadaColors.muted)),
        trailing: trailing,
      ),
    );
  }
}

class _InviteScanner extends StatefulWidget {
  const _InviteScanner();
  @override
  State<_InviteScanner> createState() => _InviteScannerState();
}

class _InviteScannerState extends State<_InviteScanner> {
  bool found = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('مسح دعوة صديق')),
    body: MobileScanner(onDetect: (capture) {
      if (found) return;
      for (final barcode in capture.barcodes) {
        final value = barcode.rawValue;
        if (value != null && value.startsWith('sada://friend/')) {
          found = true;
          Navigator.pop(context, value);
          break;
        }
      }
    }),
  );
}
