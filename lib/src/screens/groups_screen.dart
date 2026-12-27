import 'package:flutter/material.dart';

import '../app.dart';
import '../errors.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/background.dart';
import '../widgets/glass.dart';

/// The list of groups: make one, add friends to it, and every new recording
/// reaches them without picking anyone again.
class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  List<ShareGroup> _groups = const [];
  List<FriendEntry> _friends = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final services = SadaScope.of(context);
      final groups = await services.groups.mine();
      final friends = await services.friends.load();
      if (!mounted) return;
      setState(() {
        _groups = groups;
        _friends = friends.where((entry) => entry.isAccepted).toList();
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحمّل مجموعاتك دلوقتي.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([ShareGroup? group]) async {
    final name = TextEditingController(text: group?.name ?? '');
    final selected = <String>{...?group?.memberIds};
    var autoShare = group?.autoShare ?? true;
    var canDownload = group?.canDownload ?? true;
    var canTranscript = group?.canViewTranscript ?? true;
    var canReshare = group?.canReshare ?? false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(group == null ? 'مجموعة جديدة' : 'تعديل المجموعة'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'اسم المجموعة'),
                  ),
                  const SizedBox(height: 14),
                  Text('الأعضاء', style: SadaText.style(size: 12.5, weight: 600)),
                  const SizedBox(height: 6),
                  if (_friends.isEmpty)
                    Text('مفيش أصدقاء مقبولين لحد الآن. ضيف أصدقاء الأول.',
                        style: SadaText.style(size: 11.5, color: SadaColors.muted))
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 220),
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            for (final friend in _friends)
                              CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                value: selected.contains(friend.profile.id),
                                title: Text(friend.profile.label),
                                subtitle: Text('@${friend.profile.username ?? ''}',
                                    textDirection: TextDirection.ltr),
                                onChanged: (checked) => setLocal(() {
                                  if (checked == true) {
                                    selected.add(friend.profile.id);
                                  } else {
                                    selected.remove(friend.profile.id);
                                  }
                                }),
                              ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: autoShare,
                    onChanged: (value) => setLocal(() => autoShare = value),
                    title: const Text('كل تسجيل جديد يروح لهم'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: canDownload,
                    onChanged: (value) => setLocal(() => canDownload = value),
                    title: const Text('يسمحوا بالتنزيل'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: canTranscript,
                    onChanged: (value) => setLocal(() => canTranscript = value),
                    title: const Text('يشوفوا النص'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: canReshare,
                    onChanged: (value) => setLocal(() => canReshare = value),
                    title: const Text('يعيدوا المشاركة'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (saved != true) return;
    if (name.text.trim().isEmpty) {
      if (mounted) setState(() => _error = 'اكتب اسم للمجموعة.');
      return;
    }
    setState(() => _busy = true);
    try {
      final services = SadaScope.of(context);
      if (group == null) {
        await services.groups.create(
          name: name.text,
          memberIds: selected.toList(),
          autoShare: autoShare,
          canDownload: canDownload,
          canViewTranscript: canTranscript,
          canReshare: canReshare,
        );
      } else {
        await services.groups.update(ShareGroup(
          id: group.id,
          name: name.text,
          memberIds: selected.toList(),
          autoShare: autoShare,
          canDownload: canDownload,
          canViewTranscript: canTranscript,
          canReshare: canReshare,
        ));
      }
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = sadaErrorText(error, 'مش قادرين نحفظ المجموعة.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(ShareGroup group) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف المجموعة'),
        content: Text('هتتشال «${group.name}»، والتسجيلات اللي اتبعتت قبل كده تفضل زي ما هي.',
            style: SadaText.style(size: 12.5, height: 1.7)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('احذف')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await SadaScope.of(context).groups.remove(group.id);
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = sadaErrorText(error, 'مش قادرين نحذف المجموعة.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('المجموعات')),
      body: SadaBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Text('كل تسجيل جديد يروح للمجموعة على طول، من غير ما تختار حد كل مرة.',
                    style: SadaText.style(size: 12, color: SadaColors.muted, height: 1.7)),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: SadaText.style(size: 12.5, color: SadaColors.danger)),
                ],
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _busy ? null : () => _edit(),
                  icon: const Icon(Icons.group_add_rounded),
                  label: const Text('مجموعة جديدة'),
                ),
                const SizedBox(height: 16),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_groups.isEmpty)
                  Text('مفيش مجموعات لحد الآن.',
                      style: SadaText.style(size: 12.5, color: SadaColors.muted))
                else
                  for (final group in _groups)
                    GlassCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.groups_rounded, color: SadaColors.accent),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(group.name,
                                    style: SadaText.style(size: 14, weight: 600)),
                              ),
                              IconButton(
                                tooltip: 'تعديل',
                                onPressed: _busy ? null : () => _edit(group),
                                icon: const Icon(Icons.edit_outlined, size: 18),
                              ),
                              IconButton(
                                tooltip: 'حذف',
                                onPressed: _busy ? null : () => _remove(group),
                                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                              ),
                            ],
                          ),
                          Text(
                            '${group.memberIds.length} عضو • '
                            '${group.autoShare ? 'كل تسجيل جديد يروح لهم' : 'مشاركة يدوية'}',
                            style: SadaText.style(size: 11.5, color: SadaColors.muted),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
