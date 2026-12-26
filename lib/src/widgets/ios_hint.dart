import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/biometrics.dart';
import '../theme.dart';

/// On an iPhone the app installs from Safari's share sheet. This card explains
/// that once, and stays gone after he closes it or once it runs from the home
/// screen.
class IosInstallHint extends StatefulWidget {
  const IosInstallHint({super.key});

  @override
  State<IosInstallHint> createState() => _IosInstallHintState();
}

class _IosInstallHintState extends State<IosInstallHint> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _decide();
  }

  Future<void> _decide() async {
    if (!kIsWeb) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('ios_install_hint_closed') ?? false) return;
    if (!await isIosWeb()) return;
    if (await isInstalledWeb()) return;
    if (mounted) setState(() => _visible = true);
  }

  Future<void> _close() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ios_install_hint_closed', true);
    if (mounted) setState(() => _visible = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 6, 18, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: SadaColors.surfaceSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: SadaColors.accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.ios_share_rounded, size: 18, color: SadaColors.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'ثبّت صدى على شاشتك: اضغط زرار المشاركة تحت، وبعدين «إضافة إلى الشاشة الرئيسية». '
              'هتشتغل ملء الشاشة، وتفتحها ببصمة الوش.',
              style: SadaText.style(size: 11.5, color: SadaColors.muted, height: 1.6),
            ),
          ),
          IconButton(
            tooltip: 'إخفاء',
            onPressed: _close,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 16),
          ),
        ],
      ),
    );
  }
}
