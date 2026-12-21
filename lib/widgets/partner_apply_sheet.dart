import 'package:flutter/material.dart';

import '../data/partner_deal_repository.dart';
import '../models/partner_deal.dart';
import '../theme/app_colors.dart';
import '../theme/ara_ui.dart';

/// "İşletmeniz Burada Yer Alsın! → Hemen Başvur" modal bottom sheet formu.
/// Doğrudan `https://admin.rotalink.tr/api/public/partner-application` uç
/// noktasına gönderir ve admin panelinde "Firma Başvuruları" sekmesine düşer.
Future<void> showPartnerApplySheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surfaceOf(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => const PartnerApplySheet(),
  );
}

class PartnerApplySheet extends StatefulWidget {
  const PartnerApplySheet({super.key});

  @override
  State<PartnerApplySheet> createState() => _PartnerApplySheetState();
}

class _PartnerApplySheetState extends State<PartnerApplySheet> {
  final _formKey = GlobalKey<FormState>();
  final _businessCtrl = TextEditingController();
  final _ilCtrl = TextEditingController();
  final _ilceCtrl = TextEditingController();
  final _offerCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  PartnerCategory _category = PartnerCategory.konaklama;
  bool _submitting = false;
  bool _submitted = false;
  String? _error;

  @override
  void dispose() {
    _businessCtrl.dispose();
    _ilCtrl.dispose();
    _ilceCtrl.dispose();
    _offerCtrl.dispose();
    _contactCtrl.dispose();
    _phoneCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final res = await PartnerDealRepository.instance.submitApplication(
      businessName: _businessCtrl.text,
      il: _ilCtrl.text,
      ilce: _ilceCtrl.text,
      category: _category,
      offerSummary: _offerCtrl.text,
      contactName: _contactCtrl.text,
      phoneWhatsapp: _phoneCtrl.text,
      notes: _notesCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _submitting = false;
      if (res.ok) {
        _submitted = true;
      } else {
        _error = res.error ?? 'Başvuru gönderilemedi.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final strong = AppColors.textStrongOf(context);
    final muted = AraUi.mutedTextOf(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    if (_submitted) {
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: const Color(0xFF16A34A).withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: Color(0xFF16A34A),
                size: 32,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Başvurunuz Alındı',
              style: TextStyle(
                color: strong,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'İş birliği başvurunuz Rotalink ekibine iletildi. İnceleme sonrası WhatsApp veya telefon numaranızdan sizinle iletişime geçilecektir.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 13.5, height: 1.45),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Tamam'),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(18, 4, 18, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Rotalink İş Birliği Başvurusu',
                style: TextStyle(
                  color: strong,
                  fontSize: 18.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Otel, termal, kayak, restoran veya kamp işletmenizin fırsatını binlerce gezgine ulaştırın.',
                style: TextStyle(color: muted, fontSize: 13, height: 1.38),
              ),
              const SizedBox(height: 14),
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDC2626).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xFFDC2626),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextFormField(
                controller: _businessCtrl,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'İşletme Adı *',
                  hintText: 'ör. Erciyes Mountain Resort',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v == null || v.trim().length < 2)
                    ? 'İşletme adını yazın'
                    : null,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _ilCtrl,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'İl *',
                        hintText: 'ör. Kayseri',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.trim().length < 2)
                          ? 'İl gerekli'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _ilceCtrl,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'İlçe',
                        hintText: 'ör. Melikgazi',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<PartnerCategory>(
                initialValue: _category,
                decoration: const InputDecoration(
                  labelText: 'Kategori',
                  border: OutlineInputBorder(),
                ),
                items: PartnerCategory.values
                    .map(
                      (c) => DropdownMenuItem(
                        value: c,
                        child: Text(c.label),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _offerCtrl,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Sunulan İndirim / Fırsat *',
                  hintText: 'ör. Rotalink üyelerine %15 konaklama indirimi',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v == null || v.trim().length < 3)
                    ? 'Fırsat özetini yazın'
                    : null,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Telefon / WhatsApp *',
                        hintText: '05xx xxx xx xx',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        final digits = (v ?? '').replaceAll(
                          RegExp(r'[^0-9+]'),
                          '',
                        );
                        return digits.length < 7
                            ? 'Geçerli numara yazın'
                            : null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _contactCtrl,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Yetkili Kişi',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Ek Not (İsteğe bağlı)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _submitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFF6D00),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _submitting ? 'Gönderiliyor…' : 'Başvuruyu Gönder',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
