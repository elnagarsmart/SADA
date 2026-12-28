import 'package:flutter/material.dart';

import '../app.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/skeleton.dart';
import '../widgets/sada_page_route.dart';
import 'recording_detail_screen.dart';
import '../errors.dart';

class SharedScreen extends StatefulWidget {
  const SharedScreen({super.key});

  @override
  State<SharedScreen> createState() => _SharedScreenState();
}

class _SharedScreenState extends State<SharedScreen> {
  List<Recording> _items = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Filters what arrived by name, collector or reader, so a long list stays
  /// usable without scrolling.
  bool _matches(Recording recording, String query) {
    if (query.isEmpty) return true;
    final haystack = [
      recording.title,
      recording.meta.collector ?? '',
      recording.meta.reader ?? '',
    ].join(' ').toLowerCase();
    return haystack.contains(query);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final items = await SadaScope.of(context).recordings.listSharedWithMe();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحمّل المشاركات دلوقتي.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _respond(Recording recording, bool accept) async {
    final shareId = recording.shareId;
    if (shareId == null) return;
    setState(() => _busy = true);
    try {
      final services = SadaScope.of(context);
      final share = ShareEntry(
        id: shareId,
        recordingId: recording.id,
        ownerId: recording.ownerId,
        recipientId: '',
        status: recording.shareStatus ?? 'pending',
        canListen: recording.canListen,
        canDownload: recording.canDownload,
        canViewTranscript: recording.canViewTranscript,
        canReshare: recording.canReshare,
      );
      await services.shares.respond(share, accept);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحمّل المشاركات دلوقتي.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final pending = _items
        .where((item) => item.isPendingShare && _matches(item, query))
        .toList();
    final active = _items
        .where((item) => !item.isPendingShare && _matches(item, query))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('وصلت لك')),
      body: Container(
        decoration: SadaTheme.gradient,
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                if (_items.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'ابحث في اللي وصلك',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'مسح',
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () => setState(_search.clear),
                              ),
                      ),
                    ),
                  ),
                if (_error != null)
                  Text(_error!,
                        style: SadaText.style(size: 12.5, color: SadaColors.danger)),
                if (_loading) const SkeletonList(count: 2)
                else if (_items.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: Text('محدش شارك معاك تسجيل لحد الآن.',
                        style: TextStyle(color: SadaColors.muted)),
                  )
                else if (pending.isEmpty && active.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 30),
                    child: Text('مفيش حاجة بالاسم ده.',
                        style: TextStyle(color: SadaColors.muted)),
                  )
                else ...[
                  if (pending.isNotEmpty) ...[
                    Text('طلبات مشاركة',
                        style: SadaText.display(size: 18)),
                    const SizedBox(height: 6),
                    ...pending.map((recording) => _tile(recording, pending: true)),
                    const SizedBox(height: 14),
                  ],
                  if (active.isNotEmpty) ...[
                    Text('تسجيلات مسموح لك تسمعها',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    ...active.map((recording) => _tile(recording, pending: false)),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(Recording recording, {required bool pending}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: SadaColors.surfaceSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: ListTile(
        onTap: pending
            ? null
            : () async {
                await Navigator.of(context).push(SadaPageRoute(
                  builder: (_) => RecordingDetailScreen(recording: recording),
                ));
                await _load();
              },
        leading: CircleAvatar(
          backgroundColor: SadaColors.primary.withValues(alpha: 0.12),
          child: Icon(
            pending ? Icons.mark_email_unread_outlined : Icons.headphones_rounded,
            color: SadaColors.primary,
          ),
        ),
        title: Text(recording.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [
            if (!pending) recording.durationText,
            if (!pending && (recording.meta.collector ?? '').isNotEmpty)
              'الجامع: ${recording.meta.collector}',
            if (!pending && (recording.meta.reader ?? '').isNotEmpty)
              'القارئ: ${recording.meta.reader}',
            if (recording.canDownload) 'تنزيل مسموح',
            if (recording.canViewTranscript) 'نص مسموح',
          ].where((value) => value.isNotEmpty).join(' • '),
          style: SadaText.style(size: 11.5, color: SadaColors.muted),
        ),
        trailing: pending
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'قبول',
                    onPressed: _busy ? null : () => _respond(recording, true),
                    icon: const Icon(Icons.check_circle_outline_rounded),
                  ),
                  IconButton(
                    tooltip: 'رفض',
                    onPressed: _busy ? null : () => _respond(recording, false),
                    icon: const Icon(Icons.cancel_outlined),
                  ),
                ],
              )
            : const Icon(Icons.chevron_left_rounded),
      ),
    );
  }
}
