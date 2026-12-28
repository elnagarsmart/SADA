import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../open_link.dart';
import '../theme.dart';
import '../widgets/background.dart';

/// A page of its own, not a line buried in the profile: who made SADA and how
/// to reach him. Every button opens the account; the WhatsApp handle is a
/// username rather than a number, so that one copies it instead of pretending
/// to be a link it cannot be.
class AboutDeveloperScreen extends StatelessWidget {
  const AboutDeveloperScreen({super.key});

  static const String name = 'مروان هاني النجار';
  static const String company = 'النجار سمارت سيستم';
  static const String whatsappUser = 'marwan.hany.el_nagar';
  static const String storeUrl = 'https://elnagar-store.vercel.app/';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('عن المطور')),
      body: SadaBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const SizedBox(height: 8),
              Center(
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: SadaColors.primary.withValues(alpha: 0.14),
                  ),
                  child: Center(
                    child: Text('م',
                        style: SadaText.display(size: 40, color: SadaColors.primary)),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Center(child: Text(name, style: SadaText.display(size: 22))),
              const SizedBox(height: 6),
              Center(
                child: Text(company,
                    style: SadaText.style(size: 13.5, color: SadaColors.muted)),
              ),
              const SizedBox(height: 22),
              Text('تابعني أو كلّمني', style: SadaText.display(size: 17)),
              const SizedBox(height: 10),
              _row(context, Icons.facebook_rounded, 'فيسبوك', SadaBrandColors.facebook,
                  'https://www.facebook.com/share/1G1a55n3KF/'),
              _row(context, Icons.chat_rounded, 'واتساب', SadaBrandColors.whatsapp,
                  'https://wa.me/$whatsappUser',
                  copy: whatsappUser),
              _row(context, Icons.send_rounded, 'تليجرام', SadaBrandColors.telegram,
                  'https://t.me/Marwan_Hany_EL_Nagar'),
              _row(context, Icons.camera_alt_rounded, 'إنستجرام', SadaBrandColors.instagram,
                  'https://www.instagram.com/marwan.hany.el_nagar'),
              _row(context, Icons.music_note_rounded, 'تيك توك', SadaBrandColors.tiktok,
                  'https://www.tiktok.com/@marwanhanyelnagar'),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => openUpdateLink(storeUrl),
                icon: const Icon(Icons.storefront_rounded, size: 20),
                label: const Text('كل تطبيقات النجار سمارت سيستم'),
                style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15)),
              ),
              const SizedBox(height: 18),
              Center(
                child: Text('صدى — سجّل، شارك، اسمع.',
                    style: SadaText.style(size: 12, color: SadaColors.muted)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, IconData icon, String label, Color color, String url,
      {String? copy}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: SadaColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: SadaColors.border),
      ),
      child: ListTile(
        onTap: () async {
          if (copy != null) {
            await Clipboard.setData(ClipboardData(text: copy));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('اتنسخ اليوزر: $copy — دوّره في واتساب.')),
              );
            }
            return;
          }
          await openUpdateLink(url);
        },
        leading: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: SadaBrandColors.onBrand, size: 20),
        ),
        title: Text(label, style: SadaText.style(size: 14, weight: 600)),
        subtitle: Text(copy ?? url,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textDirection: TextDirection.ltr,
            style: SadaText.style(size: 11, color: SadaColors.muted)),
        trailing: Icon(copy != null ? Icons.copy_rounded : Icons.open_in_new_rounded,
            size: 18, color: SadaColors.muted),
      ),
    );
  }
}
