import 'package:flutter/material.dart';

import '../app.dart';
import '../models.dart';
import '../theme.dart';
import 'recording_detail_screen.dart';

class SharedScreen extends StatefulWidget {
  const SharedScreen({super.key});

  @override
  State<SharedScreen> createState() => _SharedScreenState();
}

class _SharedScreenState extends State<SharedScreen> {
  List<Recording> _items = const [];
  bool _loading = true;
  String? _error;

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
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
                if (_error != null)
                  Text(_error!, style: const TextStyle(color: SadaColors.danger, fontSize: 12)),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: Text('محدش شارك معاك تسجيل لحد الآن.',
                        style: TextStyle(color: SadaColors.muted)),
                  )
                else
                  ..._items.map((recording) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: SadaColors.surfaceSoft,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: ListTile(
                          onTap: () async {
                            await Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => RecordingDetailScreen(recording: recording),
                            ));
                            await _load();
                          },
                          leading: const CircleAvatar(
                            backgroundColor: Color(0x33171D37),
                            child: Icon(Icons.headphones_rounded),
                          ),
                          title: Text(recording.title,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            [
                              recording.durationText,
                              if (recording.canDownload) 'تنزيل مسموح',
                              if (recording.canViewTranscript) 'نص مسموح',
                            ].join(' • '),
                            style: const TextStyle(fontSize: 11, color: SadaColors.muted),
                          ),
                          trailing: const Icon(Icons.chevron_left_rounded),
                        ),
                      )),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
