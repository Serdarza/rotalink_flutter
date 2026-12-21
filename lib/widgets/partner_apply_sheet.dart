import 'package:flutter/material.dart';

import '../constants/tr_il_ilce.dart';
import '../data/partner_deal_repository.dart';
import '../models/partner_deal.dart';
import '../theme/app_colors.dart';
import '../theme/ara_ui.dart';
import '../utils/search_normalize.dart';

/// "Kampanyanız Burada Yer Alsın! → Hemen Başvur" modal bottom sheet formu.
/// Doğrudan `https://admin.rotalink.tr/api/public/partner-application` uç
/// noktasına gönderir ve admin panelinde "Firma Başvuruları" sekmesine düşer.
Future<void> showPartnerApplySheet(
  BuildContext context, {
  String initialCity = '',
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surfaceOf(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => PartnerApplySheet(initialCity: initialCity),
  );
}

class PartnerApplySheet extends StatefulWidget {
  const PartnerApplySheet({super.key, this.initialCity = ''});

  final String initialCity;

  @override
  State<PartnerApplySheet> createState() => _PartnerApplySheetState();
}

class _PartnerApplySheetState extends State<PartnerApplySheet> {
  static final List<String> _allProvinces = kTrIlIlceleri.keys.toList(
    growable: false,
  );

  final _formKey = GlobalKey<FormState>();
  final _businessCtrl = TextEditingController();
  final _ilDisplayCtrl = TextEditingController();
  final _ilceDisplayCtrl = TextEditingController();
  final _offerCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String _selectedIl = '';
  String _selectedIlce = '';
  PartnerCategory _category = PartnerCategory.konaklama;
  bool _submitting = false;
  bool _submitted = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initCity = widget.initialCity.trim();
    if (initCity.isNotEmpty && kTrIlIlceleri.containsKey(initCity)) {
      _selectedIl = initCity;
      _ilDisplayCtrl.text = initCity;
    }
  }

  @override
  void dispose() {
    _businessCtrl.dispose();
    _ilDisplayCtrl.dispose();
    _ilceDisplayCtrl.dispose();
    _offerCtrl.dispose();
    _contactCtrl.dispose();
    _phoneCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _openProvincePicker() async {
    FocusScope.of(context).unfocus();
    final picked = await _showSearchablePickerSheet(
      context: context,
      title: 'İl Seçin (81 İl)',
      searchHint: 'İl ara (ör. İstanbul, Kayseri, Muğla)…',
      options: _allProvinces,
      currentValue: _selectedIl,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedIl = picked;
      _ilDisplayCtrl.text = picked;
      final validDistricts = kTrIlIlceleri[picked] ?? const <String>[];
      if (!validDistricts.contains(_selectedIlce)) {
        _selectedIlce = '';
        _ilceDisplayCtrl.clear();
      }
    });
  }

  Future<void> _openDistrictPicker() async {
    if (_selectedIl.isEmpty) {
      await _openProvincePicker();
      if (_selectedIl.isEmpty || !mounted) return;
    }
    FocusScope.of(context).unfocus();
    final districts = kTrIlIlceleri[_selectedIl] ?? const <String>[];
    if (districts.isEmpty) return;
    final picked = await _showSearchablePickerSheet(
      context: context,
      title: '$_selectedIl İlçe Seçin',
      searchHint: 'İlçe ara…',
      options: districts,
      currentValue: _selectedIlce,
      clearLabel: 'Belirtmek İstemiyorum',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedIlce = picked;
      _ilceDisplayCtrl.text = picked;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final res = await PartnerDealRepository.instance.submitApplication(
      businessName: _businessCtrl.text,
      il: _selectedIl,
      ilce: _selectedIlce,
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('partner_apply_il_field'),
                      controller: _ilDisplayCtrl,
                      readOnly: true,
                      onTap: _openProvincePicker,
                      decoration: const InputDecoration(
                        labelText: 'İl Seçin *',
                        hintText: '81 ilden seçin',
                        suffixIcon: Icon(Icons.arrow_drop_down_rounded),
                        border: OutlineInputBorder(),
                      ),
                      validator: (_) =>
                          _selectedIl.isEmpty ? 'İl seçin' : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('partner_apply_ilce_field'),
                      controller: _ilceDisplayCtrl,
                      readOnly: true,
                      onTap: _openDistrictPicker,
                      decoration: InputDecoration(
                        labelText: 'İlçe',
                        hintText: _selectedIl.isEmpty
                            ? 'Önce il seçin'
                            : 'İlçe seçin',
                        suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
                        border: const OutlineInputBorder(),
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
                crossAxisAlignment: CrossAxisAlignment.start,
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

Future<String?> _showSearchablePickerSheet({
  required BuildContext context,
  required String title,
  required String searchHint,
  required List<String> options,
  required String currentValue,
  String? clearLabel,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surfaceOf(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _SearchablePickerSheetBody(
      title: title,
      searchHint: searchHint,
      options: options,
      currentValue: currentValue,
      clearLabel: clearLabel,
    ),
  );
}

class _SearchablePickerSheetBody extends StatefulWidget {
  const _SearchablePickerSheetBody({
    required this.title,
    required this.searchHint,
    required this.options,
    required this.currentValue,
    this.clearLabel,
  });

  final String title;
  final String searchHint;
  final List<String> options;
  final String currentValue;
  final String? clearLabel;

  @override
  State<_SearchablePickerSheetBody> createState() =>
      _SearchablePickerSheetBodyState();
}

class _SearchablePickerSheetBodyState
    extends State<_SearchablePickerSheetBody> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final strong = AppColors.textStrongOf(context);
    final border = AraUi.cardBorderOf(context);
    final nq = normalizeForSearch(_query);
    final filtered = nq.isEmpty
        ? widget.options
        : widget.options
            .where((o) => normalizeForSearch(o).contains(nq))
            .toList(growable: false);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.68,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      builder: (_, scrollCtrl) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
              child: Text(
                widget.title,
                style: TextStyle(
                  color: strong,
                  fontSize: 17.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                autofocus: false,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(13),
                    borderSide: BorderSide(color: border),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                controller: scrollCtrl,
                itemCount:
                    filtered.length + (widget.clearLabel != null ? 1 : 0),
                itemBuilder: (_, index) {
                  if (widget.clearLabel != null && index == 0) {
                    return ListTile(
                      leading: const Icon(Icons.clear_rounded),
                      title: Text(widget.clearLabel!),
                      selected: widget.currentValue.isEmpty,
                      onTap: () => Navigator.of(context).pop(''),
                    );
                  }
                  final item =
                      filtered[index - (widget.clearLabel != null ? 1 : 0)];
                  final selected = item == widget.currentValue;
                  return ListTile(
                    leading: Icon(
                      selected
                          ? Icons.radio_button_checked_rounded
                          : Icons.location_on_outlined,
                      color: selected ? AppColors.primary : null,
                    ),
                    title: Text(
                      item,
                      style: TextStyle(
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w500,
                      ),
                    ),
                    selected: selected,
                    onTap: () => Navigator.of(context).pop(item),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
