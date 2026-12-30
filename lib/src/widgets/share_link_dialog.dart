import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../services/share_link_service.dart';
import '../theme.dart';

/// The link sheet: make a link, see the ones already out there, copy one, or
/// turn one off. It returns the link that was just created so the caller can
/// put it on the clipboard.
class ShareLinkDialog extends StatefulWidget {
  const ShareLinkDialog({
    super.key,
    required this.recording,
    required this.service,
    required this.existing,
  });

  final Recording recording;
  final ShareLinkService service;
  final List<ShareLink> existing;

  @override
  State<ShareLinkDialog> createState() => _ShareLinkDialogState();
}

class _ShareLinkDialogState extends State<ShareLinkDialog> {
  late List<ShareLink> _links = widget.existing;
  int _days = ShareLinkService.defaultDays;
  bool _allowDownload = false;
  bool _allowReshare = false;
  bool _busy = false;
  String? _error;

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final link = await widget.service.create(
        recordingId: widget.recording.id,
        days: _days,
        allowDownload: _allowDownload,
        allowReshare: _allowReshare,
      );
      if (!mounted) return;
      setState(() {
        _links = [link, ..._links];
        _busy = false;
      });
      await Clipboard.setData(ClipboardData(text: link.url));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اللينك اتنسخ. ابعته لأي حد تحبه.')),
      );
      Navigator.of(context).pop(link);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'مش قادرين نعمل اللينك دلوقتي.';
      });
    }
  }

  Future<void> _revoke(ShareLink link) async {
    setState(() => _busy = true);
    try {
      await widget.service.revoke(link.id);
      if (!mounted) return;
      setState(() {
        _links = _links
            .map((item) => item.id == link.id
                ? ShareLink(
                    id: item.id,
                    token: item.token,
                    url: item.url,
                    expiresAt: item.expiresAt,
                    revokedAt: DateTime.now(),
                    views: item.views,
                    allowDownload: item.allowDownload,
                    allowReshare: item.allowReshare,
                  )
                : item)
            .toList();
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'مش قادرين نلغي اللينك دلوقتي.';
      });
    }
  }

  String _when(ShareLink link) {
    if (link.revokedAt != null) return 'ملغي';
    final expires = link.expiresAt;
    if (expires == null) return 'مفتوح';
    final left = expires.difference(DateTime.now());
    if (left.isNegative) return 'انتهت مدته';
    if (left.inDays >= 1) return 'فاضل ${left.inDays} يوم';
    return 'فاضل ${left.inHours} ساعة';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('لينك للتسجيل'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'اللينك بيفتح التسجيل ده بس للي معاه اللينك، ومش بيظهر في جوجل. '
                'تقدر تلغيه في أي وقت.',
                style: SadaText.style(size: 12, color: SadaColors.muted, height: 1.7),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text('المدة', style: SadaText.style(size: 12.5, weight: 600)),
                  const SizedBox(width: 10),
                  DropdownButton<int>(
                    value: _days,
                    onChanged: _busy ? null : (value) => setState(() => _days = value ?? 7),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('يوم')),
                      DropdownMenuItem(value: 3, child: Text('٣ أيام')),
                      DropdownMenuItem(value: 7, child: Text('٧ أيام')),
                      DropdownMenuItem(value: 30, child: Text('٣٠ يوم')),
                    ],
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _allowDownload,
                onChanged: _busy ? null : (value) => setState(() => _allowDownload = value),
                title: Text('يسمح بالتنزيل', style: SadaText.style(size: 12.5)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _allowReshare,
                onChanged: _busy ? null : (value) => setState(() => _allowReshare = value),
                title: Text('يسمح بإعادة المشاركة', style: SadaText.style(size: 12.5)),
              ),
              if (_error != null) ...[
                const SizedBox(height: 6),
                Text(_error!,
                    style: SadaText.style(size: 12, color: SadaColors.danger)),
              ],
              if (_links.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('لينكات موجودة', style: SadaText.style(size: 12.5, weight: 700)),
                const SizedBox(height: 6),
                ..._links.map((link) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: SadaColors.surfaceSoft,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: SadaColors.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  link.isLive ? 'شغال' : _when(link),
                                  style: SadaText.style(
                                    size: 12,
                                    weight: 700,
                                    color: link.isLive ? SadaColors.text : SadaColors.muted,
                                  ),
                                ),
                                Text(
                                  '${_when(link)} · اتفتح ${link.views} مرة',
                                  style: SadaText.style(size: 11, color: SadaColors.muted),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'انسخ',
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            onPressed: () async {
                              await Clipboard.setData(ClipboardData(text: link.url));
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('اتنسخ.')),
                              );
                            },
                          ),
                          if (link.isLive)
                            IconButton(
                              tooltip: 'الغي اللينك',
                              icon: Icon(Icons.link_off_rounded,
                                  size: 18, color: SadaColors.danger),
                              onPressed: _busy ? null : () => _revoke(link),
                            ),
                        ],
                      ),
                    )),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
        FilledButton(
          onPressed: _busy ? null : _create,
          child: Text(_busy ? 'لحظة…' : 'اعمل لينك'),
        ),
      ],
    );
  }
}
