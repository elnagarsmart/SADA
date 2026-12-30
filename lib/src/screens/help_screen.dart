import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../services/support_service.dart';
import '../theme.dart';
import '../widgets/background.dart';

/// «محتاج مساعدة؟» — one screen, one box, one button.
///
/// The person writes what happened; the app adds the rest quietly (device,
/// version, who). No form to fill in, no email client to open, and nothing to
/// remember later.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  static const _kinds = <String>[
    'مشكلة في التسجيل',
    'مشكلة في الدخول',
    'المشاركة',
    'التنزيل أو التشغيل',
    'حاجة تانية',
  ];

  final _text = TextEditingController();
  String _kind = _kinds.first;
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    final message = _text.text.trim();
    if (message.isEmpty) {
      setState(() => _error = 'اكتب المشكلة الأول، ولو بسطر واحد.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SupportService(Supabase.instance.client).send(kind: _kind, message: message);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _sent = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'مبعتتش. جرّب تاني بعد شوية.';
        debugPrint('support send failed: $error');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('محتاج مساعدة؟'),
      ),
      body: SadaBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: _sent ? _sentView() : _formView(),
          ),
        ),
      ),
    );
  }

  List<Widget> _sentView() {
    return [
      const SizedBox(height: 40),
      Icon(Icons.check_circle_outline, size: 64, color: SadaColors.accent),
      const SizedBox(height: 16),
      Text('وصلتنا رسالتك',
          textAlign: TextAlign.center, style: SadaText.style(size: 22, weight: 700)),
      const SizedBox(height: 10),
      Text('هنشوفها ونتواصل معاك على بريدك لو محتاجين حاجة. شكرًا إنك قلتلنا.',
          textAlign: TextAlign.center,
          style: SadaText.style(size: 13.5, color: SadaColors.muted)),
      const SizedBox(height: 26),
      FilledButton(
        onPressed: () => Navigator.of(context).maybePop(),
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
        child: const Text('تمام'),
      ),
      const SizedBox(height: 10),
      TextButton(
        onPressed: () => setState(() {
          _sent = false;
          _text.clear();
        }),
        child: const Text('أبعت رسالة تانية'),
      ),
    ];
  }

  List<Widget> _formView() {
    return [
      Text('قولّنا إيه اللي حصل',
          style: SadaText.style(size: 22, weight: 700)),
      const SizedBox(height: 8),
      Text('مش محتاج تكتب بياناتك — بنبعت معاها نوع جهازك والنسخة اللي عندك تلقائيًا.',
          style: SadaText.style(size: 13, color: SadaColors.muted)),
      const SizedBox(height: 18),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final kind in _kinds)
            ChoiceChip(
              label: Text(kind),
              selected: _kind == kind,
              onSelected: (_) => setState(() => _kind = kind),
            ),
        ],
      ),
      const SizedBox(height: 18),
      TextField(
        controller: _text,
        minLines: 5,
        maxLines: 10,
        maxLength: 4000,
        textInputAction: TextInputAction.newline,
        decoration: const InputDecoration(
          labelText: 'المشكلة',
          hintText: 'مثال: سجّلت مقطع وطلع «الملف الأصلي مش موجود» لما جيت أشغّله.',
          alignLabelWithHint: true,
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 6),
      Text(
        'النسخة ${AppConfig.appVersion} · ${SupportService.platformLabel}',
        style: SadaText.style(size: 11.5, color: SadaColors.muted),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _busy ? null : _send,
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
        child: _busy
            ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Text('ابعت الرسالة'),
      ),
      if (_error != null) ...[
        const SizedBox(height: 10),
        Text(_error!, style: SadaText.style(size: 12.5, color: SadaColors.danger)),
      ],
    ];
  }
}
