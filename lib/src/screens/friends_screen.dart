import 'package:flutter/material.dart';

import '../app.dart';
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
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحمّل أصدقاءك دلوقتي.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// A search result already on the list must not offer «إضافة» again: it says
  /// what the relationship actually is, so nobody sends a second request.
  FriendEntry? _entryFor(String profileId) {
    for (final entry in _entries) {
      if (entry.profile.id == profileId) return entry;
    }
    return null;
  }

  Widget _resultAction(Profile profile) {
    final entry = _entryFor(profile.id);
    if (entry == null) {
      return FilledButton.tonal(
        onPressed: () => _add(profile),
        child: const Text('إضافة'),
      );
    }
    if (entry.isAccepted) {
      return Text('صديق بالفعل',
          style: SadaText.style(size: 12.5, weight: 600, color: SadaColors.muted));
    }
    if (entry.isPending && entry.incoming) {
      return FilledButton.tonal(
        onPressed: () => _respond(entry, true),
        child: const Text('قبول الطلب'),
      );
    }
    return Text('الطلب اتبعت',
        style: SadaText.style(size: 12.5, weight: 600, color: SadaColors.muted));
  }

  Future<void> _search() async {
    final text = _query.text.trim();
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
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحمّل أصدقاءك دلوقتي.'));
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _add(Profile profile) async {
    try {
      await SadaScope.of(context).friends.sendRequest(profile.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('بعتنا طلب صداقة لـ ${profile.label}.')));
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحمّل أصدقاءك دلوقتي.'));
    }
  }

  Future<void> _respond(FriendEntry entry, bool accept) async {
    try {
      await SadaScope.of(context).friends.respond(entry.friendshipId, accept);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحمّل أصدقاءك دلوقتي.'));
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
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحمّل أصدقاءك دلوقتي.'));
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
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _query,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _search(),
                        decoration: const InputDecoration(
                          labelText: 'ابحث باسم المستخدم أو الاسم',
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
                        trailing: _resultAction(profile),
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
                            FilledButton(
                              onPressed: () => _respond(entry, true),
                              child: const Text('قبول'),
                            ),
                            const SizedBox(width: 6),
                            TextButton(
                              onPressed: () => _respond(entry, false),
                              child: const Text('رفض'),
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
                        trailing: TextButton(
                          onPressed: () => _remove(entry),
                          child: const Text('إلغاء الطلب'),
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
                        trailing: TextButton(
                          onPressed: () => _remove(entry),
                          child: const Text('إزالة'),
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
          backgroundColor: SadaColors.primary.withValues(alpha: 0.12),
          child: Text(profile.label.substring(0, 1),
              style: SadaText.style(size: 14, weight: 600, color: SadaColors.primary)),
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
