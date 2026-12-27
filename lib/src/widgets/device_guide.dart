import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../config.dart';
import '../open_link.dart';
import '../platform/device.dart';
import '../theme.dart';

/// The first thing a visitor sees on the web: what to do on the device they
/// actually opened the site on. iPhone gets the Safari install steps and no
/// download file, Android gets the APK, a computer gets the site and the
/// Windows installer as a second choice. A browser we cannot name shows all
/// three. Nothing here appears inside the native apps.
class DeviceGuide extends StatefulWidget {
  const DeviceGuide({super.key});

  @override
  State<DeviceGuide> createState() => _DeviceGuideState();
}

class _DeviceGuideState extends State<DeviceGuide> {
  bool _hidden = false;
  SadaDevice? _device;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) _device = detectDevice();
  }

  String get _base => AppConfig.releaseBaseUrl;
  String get _site => _base.replaceFirst('https://', '').replaceAll('/', '');

  Future<void> _open(String url) => openUpdateLink(url);

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb || _hidden) return const SizedBox.shrink();
    final device = _device ?? SadaDevice.unknown;
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: SadaColors.surfaceSoft,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: SadaColors.accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(_icon(device), size: 20, color: SadaColors.accent),
              const SizedBox(width: 9),
              Expanded(
                child: Text(_title(device),
                    style: SadaText.style(size: 13.5, weight: 700, height: 1.4)),
              ),
              if (device != SadaDevice.unknown)
                IconButton(
                  tooltip: 'إخفاء',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _hidden = true),
                  icon: const Icon(Icons.close_rounded, size: 16),
                ),
            ],
          ),
          const SizedBox(height: 6),
          ..._body(device),
          const SizedBox(height: 8),
          Text(_site,
              textAlign: TextAlign.center,
              style: SadaText.style(
                  size: 11, color: SadaColors.accent, letterSpacing: 0.4)),
        ],
      ),
    );
  }

  IconData _icon(SadaDevice device) => switch (device) {
        SadaDevice.ios => Icons.ios_share_rounded,
        SadaDevice.android => Icons.android_rounded,
        SadaDevice.desktop => Icons.desktop_windows_rounded,
        SadaDevice.unknown => Icons.devices_rounded,
      };

  String _title(SadaDevice device) => switch (device) {
        SadaDevice.ios => 'إنت على آيفون — ثبّت صدى على شاشتك',
        SadaDevice.android => 'إنت على أندرويد — نزّل التطبيق',
        SadaDevice.desktop => 'إنت على الكمبيوتر — استخدم صدى هنا',
        SadaDevice.unknown => 'اختار اللي يناسب جهازك',
      };

  List<Widget> _body(SadaDevice device) {
    final steps = _iosSteps();
    final androidButton = _androidButton();
    final windowsButton = _windowsButton();
    return switch (device) {
      SadaDevice.ios => [
          ...steps,
          const SizedBox(height: 6),
          _quiet('مفيش ملف تنزيل للآيفون — التثبيت من سفاري مباشرة.'),
        ],
      SadaDevice.android => [
          _line('نزّل ملف التطبيق، وبعد التثبيت هتفتح صدى من أيقونتها على الشاشة.'),
          const SizedBox(height: 10),
          androidButton,
          TextButton(
            onPressed: () => setState(() => _hidden = true),
            child: const Text('أو استخدم الموقع من غير تثبيت'),
          ),
        ],
      SadaDevice.desktop => [
          _line('كل حاجة شغالة هنا في المتصفح — تسجيل وتشغيل ومشاركة، من غير تثبيت.'),
          const SizedBox(height: 10),
          windowsButton,
        ],
      SadaDevice.unknown => [
          androidButton,
          const SizedBox(height: 14),
          ...steps,
          const SizedBox(height: 6),
          windowsButton,
        ],
    };
  }

  List<Widget> _iosSteps() => [
        _step('١', 'افتح الصفحة في سفاري.'),
        _step('٢', 'اضغط زرار المشاركة في الشريط اللي تحت.'),
        _step('٣', 'اختار «إضافة إلى الشاشة الرئيسية» وبعدين «إضافة».'),
      ];

  Widget _androidButton() => FilledButton.icon(
        onPressed: () => _open('$_base/downloads/sada-android.apk'),
        icon: const Icon(Icons.download_rounded, size: 18),
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
        label: Text('تنزيل تطبيق أندرويد ${AppConfig.appVersion}'),
      );

  Widget _windowsButton() => OutlinedButton.icon(
        onPressed: () => _open('$_base/downloads/sada-windows-setup.exe'),
        icon: const Icon(Icons.desktop_windows_rounded, size: 17),
        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13)),
        label: const Text('تنزيل مثبّت ويندوز'),
      );

  Widget _step(String number, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(number,
                style: SadaText.style(size: 12, weight: 700, color: SadaColors.accent)),
            const SizedBox(width: 7),
            Expanded(
              child: Text(text,
                  style: SadaText.style(size: 12, color: SadaColors.text, height: 1.6)),
            ),
          ],
        ),
      );

  Widget _line(String text) => Text(text,
      style: SadaText.style(size: 12, color: SadaColors.muted, height: 1.6));

  Widget _quiet(String text) => Text(text,
      style: SadaText.style(size: 11, color: SadaColors.muted, height: 1.6));
}
