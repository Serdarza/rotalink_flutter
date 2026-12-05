import 'dart:async';

import 'package:flutter/material.dart';

import '../billing/free_price_quota.dart';
import '../billing/premium_account_bridge.dart';
import '../billing/premium_auth_service.dart';
import '../billing/premium_presentation.dart';
import '../billing/premium_price_access.dart';
import '../billing/price_access.dart';
import '../billing/pro_service.dart';
import '../constants/facility_pricing.dart';
import '../constants/facility_stay_rules.dart';
import '../data/facility_price_repository.dart';
import '../models/facility_price_entry.dart';
import '../models/facility_tariff.dart';
import '../models/misafirhane.dart';
import '../navigation/rotalink_shell_routes.dart';
import '../theme/app_colors.dart';
import '../utils/stay_cost_calculator.dart';
import '../utils/minimum_price_amount.dart';
import 'facility_price_report_sheet.dart';
import 'stay_cost_calculator_sheet.dart';
import 'facility_tariff_view.dart';

/// `fiyatlar.json` kaydını il+isim ile eşleyip gösterir.
///
/// Fiyat satırları Rotalink Pro'da veya ücretsiz tesis hakkıyla açılır.
/// Eşleşme yoksa: "Fiyat Bildir"; Pro'da açık fiyatta "Fiyatı Güncelle".
class FacilityOvernightPriceBox extends StatefulWidget {
  const FacilityOvernightPriceBox({
    super.key,
    required this.facility,
    this.topSpacing = 0,
    this.compact = false,
    this.detailPresentation = false,
  });

  final Misafirhane facility;
  final double topSpacing;

  /// Kart / sohbet görünümü: yalnızca özet; detaylı tarife alt sayfada açılır.
  final bool compact;
  final bool detailPresentation;

  @override
  State<FacilityOvernightPriceBox> createState() =>
      _FacilityOvernightPriceBoxState();
}

class _FacilityOvernightPriceBoxState extends State<FacilityOvernightPriceBox> {
  bool _expanded = false;
  bool _unlocking = false;

  @override
  void initState() {
    super.initState();
    ProService.instance.isPro.addListener(_onProChanged);
    FreePriceQuota.instance.unlockedIds.addListener(_onProChanged);
    PremiumPriceAccess.instance.unlockedIds.addListener(_onProChanged);
    ServerPremiumAccountBridge.instance.addListener(_onProChanged);
    FacilityPriceRepository.instance.updates.addListener(_onProChanged);
    if (!FacilityPriceRepository.instance.isReady) {
      unawaited(FacilityPriceRepository.instance.ensureLocalDataReady());
    }
  }

  @override
  void dispose() {
    ProService.instance.isPro.removeListener(_onProChanged);
    FreePriceQuota.instance.unlockedIds.removeListener(_onProChanged);
    PremiumPriceAccess.instance.unlockedIds.removeListener(_onProChanged);
    ServerPremiumAccountBridge.instance.removeListener(_onProChanged);
    FacilityPriceRepository.instance.updates.removeListener(_onProChanged);
    super.dispose();
  }

  void _onProChanged() {
    if (mounted) setState(() {});
  }

  Misafirhane get _priced =>
      FacilityPriceRepository.instance.resolveFacility(widget.facility);

  /// `fiyat_sivil` null iken tesis kuralı şartlı/açıksa yanlışlıkla "Kalamaz" yazmaz.
  static String? _resolvedCivilValue(Misafirhane priced) {
    if (priced.fiyatSivil != null) return priced.fiyatSivil;
    return switch (FacilityStayRules.forFacility(priced).civilAccess) {
      StayAccess.notAllowed => null,
      StayAccess.conditional => 'Şartlı (teyit gerekli)',
      StayAccess.allowed => 'Tesisle teyit',
    };
  }

  bool get _unlocked =>
      PriceAccess.unlockedFor(widget.facility.stableFacilityId);

  Future<void> _unlockWithFreeQuota() async {
    final quota = FreePriceQuota.instance;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(
          Icons.lock_open_rounded,
          color: AppColors.primary,
          size: 32,
        ),
        title: const Text('Fiyatı ücretsiz gör'),
        content: Text(
          '${widget.facility.isim} tesisinin fiyatları kalıcı olarak açılacak.\n\n'
          'Kalan ücretsiz hakkınız: ${quota.remaining}/${FreePriceQuota.limit}. '
          'Haklar her cihaza bir kez verilir; uygulama silinip yeniden '
          'yüklense de yenilenmez. Tüm tesislerin fiyatları için Rotalink Pro.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Fiyatı aç'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _unlocking = true);
    final error = await quota.unlock(widget.facility.stableFacilityId);
    if (!mounted) return;
    setState(() => _unlocking = false);
    final left = quota.remaining;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error ??
              (left > 0
                  ? 'Fiyatlar açıldı. Kalan ücretsiz hak: $left.'
                  : 'Fiyatlar açıldı. Ücretsiz haklarınız bitti; '
                        'tüm tesisler için Rotalink Pro.'),
        ),
      ),
    );
  }

  bool get _signedIn {
    final user = PremiumAuthService.instance.currentUser;
    return user != null && !user.isAnonymous;
  }

  PremiumAccountSnapshot? get _account =>
      ServerPremiumAccountBridge.instance.account;

  bool get _paidPlan {
    final account = _account;
    if (account?.plan == null) return false;
    return account!.status == PremiumSubscriptionStatus.active ||
        account.status == PremiumSubscriptionStatus.renewalOff;
  }

  int get _freeRemaining {
    if (_signedIn) {
      return _account?.priceUsage?.remaining ??
          FreePriceQuota.instance.remaining;
    }
    return FreePriceQuota.instance.remaining;
  }

  void _openWithRight() {
    unawaited(_signedIn ? _unlockWithAccount() : _unlockWithFreeQuota());
  }

  String get _lockTitle {
    if (_paidPlan) {
      final left = _account?.priceUsage?.remaining;
      if (left == 0) return 'Bu dönemin fiyat hakkı doldu';
      return '${_account!.plan!.label} Pro';
    }
    if (_freeRemaining > 0) {
      return _freeRemaining == 1
          ? '1 ücretsiz fiyat hakkınız var'
          : '$_freeRemaining ücretsiz fiyat hakkınız var';
    }
    return 'Ücretsiz fiyat hakkınız doldu';
  }

  String get _lockBody {
    if (_paidPlan) {
      final quota = _account?.priceUsage;
      if (quota == null) {
        return 'Paketinizin fiyat hakkıyla bu tesisin ücretini açabilirsiniz.';
      }
      if (quota.remaining == 0) {
        return 'Dönem yenilenince haklar yeniden açılır. Daha fazla tesis için paketinizi yükseltebilirsiniz.';
      }
      return 'Bu dönemde ${quota.remaining} fiyat hakkınız kaldı. Ücreti görmek için bu tesisi açın.';
    }
    if (_freeRemaining > 0) {
      return 'Bu tesisin ücretini ücretsiz hakkınızla açabilir veya daha fazlası için Pro’ya geçebilirsiniz.';
    }
    return 'Konaklama ücretlerini görmek için Pro’ya geçin.';
  }

  void _lockPreviewTap() {
    if (_paidPlan) {
      final left = _account?.priceUsage?.remaining;
      if (left == 0) {
        unawaited(_openPro());
      } else {
        _openWithRight();
      }
      return;
    }
    if (_freeRemaining > 0) {
      _openWithRight();
      return;
    }
    unawaited(_openPro());
  }

  List<Widget> _lockActions(Color muted) {
    final buttonText = const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700);
    final filled = FilledButton.styleFrom(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: buttonText,
    );
    final outlined = OutlinedButton.styleFrom(
      foregroundColor: AppColors.primary,
      side: BorderSide(color: AppColors.primary.withValues(alpha: 0.45)),
      padding: const EdgeInsets.symmetric(vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: buttonText,
    );
    if (_paidPlan) {
      final quota = _account?.priceUsage;
      if (quota != null && quota.remaining == 0) {
        return [
          FilledButton(
            onPressed: () => unawaited(_openPro()),
            style: filled,
            child: const Text('Paketleri incele'),
          ),
        ];
      }
      return [
        FilledButton(
          onPressed: _unlocking ? null : _openWithRight,
          style: filled,
          child: _unlocking
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Ücreti görmek için aç'),
        ),
        if (quota != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Kalan hak ${quota.remaining} / ${quota.total}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ];
    }
    if (_freeRemaining > 0) {
      return [
        FilledButton(
          onPressed: _unlocking ? null : _openWithRight,
          style: filled,
          child: _unlocking
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(FacilityPricing.freeRightsButton(_freeRemaining)),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => unawaited(_openPro()),
          style: outlined,
          child: const Text('Pro’ya geç'),
        ),
      ];
    }
    return [
      FilledButton(
        onPressed: () => unawaited(_openPro()),
        style: filled,
        child: Text(FacilityPricing.freeRightsButton(0)),
      ),
    ];
  }

  Future<void> _unlockWithAccount() async {
    setState(() => _unlocking = true);
    final result = await PremiumPriceAccess.instance.claim(
      facilityId: widget.facility.stableFacilityId,
      il: widget.facility.il,
      isim: widget.facility.isim,
    );
    if (!mounted) return;
    setState(() => _unlocking = false);
    if (result.limitReached) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message ?? 'Fiyat görüntüleme hakkınız doldu.'),
        ),
      );
      await _openPro();
      return;
    }
    if (result.message != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.message!)));
    }
  }

  Future<void> _openPro() async {
    await Navigator.of(context).pushNamed(RotalinkShellRoutes.pro);
  }

  static PriceMetaFooter _footerFor(FacilityPriceEntry? entry) =>
      PriceMetaFooter(
        gecerlilik: entry?.gecerlilik ?? entry?.tarife?.donem,
        guncelleme: entry?.tarife?.guncelleme,
        dogrulama: entry?.tarife?.dogrulama,
        kaynak: entry?.kaynak,
      );

  static PriceMetaFooter _publicUpdateFor(FacilityPriceEntry? entry) =>
      PriceMetaFooter.publicUpdate(guncelleme: entry?.tarife?.guncelleme);

  Future<void> _openTariffSheet(Misafirhane priced) async {
    final entry = priced.fiyatKaydi;
    final tariff = entry?.tarife;
    if (tariff == null && entry == null) return;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (ctx, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text(
              priced.isim,
              style: Theme.of(
                ctx,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            if (tariff != null)
              _TariffDetails(tariff: tariff)
            else ...[
              for (final row in [
                (
                  label: FacilityPricing.sivilLabel,
                  defined: priced.fiyatSivilDefined,
                  value: _resolvedCivilValue(priced),
                ),
                (
                  label: FacilityPricing.kamuLabel,
                  defined: priced.fiyatKamuDefined,
                  value: priced.fiyatKamuPersoneli,
                ),
                (
                  label: FacilityPricing.kurumLabel,
                  defined: priced.fiyatKurumDefined,
                  value: priced.fiyatKurumPersoneli,
                ),
              ])
                if (row.defined)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _PriceRow(
                      label: row.label,
                      defined: row.defined,
                      value: row.value,
                      labelColor: AppColors.textMutedOf(ctx),
                      valueColor: AppColors.textStrongOf(ctx),
                      unavailableColor: Theme.of(ctx).colorScheme.error,
                    ),
                  ),
            ],
            const SizedBox(height: 12),
            _footerFor(entry),
            const SizedBox(height: 8),
            Text(
              FacilityPricing.note,
              style: const TextStyle(fontSize: 11, color: Color(0xFFD32F2F)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openReport({required bool isCorrection}) async {
    final priced = _priced;
    await showFacilityPriceReportSheet(
      context,
      facility: widget.facility,
      isCorrection: isCorrection,
      currentSivil: priced.fiyatSivil,
      currentKamu: priced.fiyatKamuPersoneli,
      currentKurum: priced.fiyatKurumPersoneli,
    );
  }

  @override
  Widget build(BuildContext context) {
    final priced = _priced;

    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;

    final surface = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : const Color(0xFFF3F8F9);
    final border = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : AppColors.primary.withValues(alpha: 0.12);
    final labelColor = isDark
        ? Colors.white.withValues(alpha: 0.62)
        : AppColors.textStrongOf(context).withValues(alpha: 0.58);
    final valueColor = isDark
        ? Colors.white.withValues(alpha: 0.95)
        : AppColors.textStrongOf(context);
    final unavailableColor = isDark
        ? const Color(0xFFFF8A80)
        : const Color(0xFFC62828);
    final titleColor = isDark
        ? Colors.white.withValues(alpha: 0.92)
        : AppColors.textStrongOf(context);

    final prices = FacilityPriceRepository.instance;
    if (!prices.isReady) {
      return Padding(
        padding: EdgeInsets.only(top: widget.topSpacing),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: prices.loadFailed
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        FacilityPricing.pricesLoadFailed,
                        style: TextStyle(
                          color: titleColor,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: () => unawaited(
                          prices.ensureLocalDataReady(),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text(FacilityPricing.pricesRetry),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          FacilityPricing.pricesLoading,
                          style: TextStyle(
                            color: titleColor,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }

    if (!priced.hasFiyatBilgisi) {
      return Padding(
        padding: EdgeInsets.only(top: widget.topSpacing),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.info_outline_rounded,
                        size: 20,
                        color: AppColors.primary.withValues(alpha: 0.9),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            FacilityPricing.missingPriceTitle,
                            style: TextStyle(
                              color: titleColor,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            FacilityPricing.missingPriceBody,
                            style: TextStyle(
                              color: labelColor,
                              fontSize: 12.5,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => unawaited(_openReport(isCorrection: false)),
                  icon: const Icon(Icons.campaign_outlined, size: 20),
                  label: const Text(FacilityPricing.reportPriceButton),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!_unlocked) {
      final publicUpdate = _publicUpdateFor(priced.fiyatKaydi);
      return Padding(
        padding: EdgeInsets.only(top: widget.topSpacing),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _PriceLockHeader(
                  title: _lockTitle,
                  body: _lockBody,
                  titleColor: titleColor,
                  bodyColor: labelColor,
                ),
                if (!publicUpdate.isEmpty) ...[
                  const SizedBox(height: 10),
                  publicUpdate,
                ],
                const SizedBox(height: 12),
                _ProPreview(
                  facility: priced,
                  includesTitle: 'Ücreti açınca görecekleriniz',
                  onTap: _lockPreviewTap,
                ),
                const SizedBox(height: 12),
                ..._lockActions(labelColor),
              ],
            ),
          ),
        ),
      );
    }

    final entry = priced.fiyatKaydi;
    final tariff = entry?.tarife;
    final hasLegacy =
        entry?.hasLegacyFiyat ??
        (priced.fiyatSivilDefined ||
            priced.fiyatKamuDefined ||
            priced.fiyatKurumDefined);
    final derived = hasLegacy
        ? const <({String label, double min, double max})>[]
        : tariff?.derivedRanges() ?? const [];
    final footer = _footerFor(entry);
    if (widget.detailPresentation) {
      return _detailPriceCard(context, priced, tariff, hasLegacy, derived);
    }

    return Padding(
      padding: EdgeInsets.only(top: widget.topSpacing),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      FacilityPricing.currentPricesTitle,
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => unawaited(_openReport(isCorrection: true)),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text(FacilityPricing.reportWrongButton),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: BorderSide(
                        color: AppColors.primary.withValues(alpha: 0.45),
                      ),
                      backgroundColor: AppColors.primary.withValues(
                        alpha: 0.06,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                FacilityPricing.note,
                style: const TextStyle(
                  color: Color(0xFFD32F2F),
                  fontSize: 11.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 10),
              if (hasLegacy) ...[
                _PriceRow(
                  label: FacilityPricing.sivilLabel,
                  defined: priced.fiyatSivilDefined,
                  value: _resolvedCivilValue(priced),
                  labelColor: labelColor,
                  valueColor: valueColor,
                  unavailableColor: unavailableColor,
                ),
                const SizedBox(height: 8),
                _PriceRow(
                  label: FacilityPricing.kamuLabel,
                  defined: priced.fiyatKamuDefined,
                  value: priced.fiyatKamuPersoneli,
                  labelColor: labelColor,
                  valueColor: valueColor,
                  unavailableColor: unavailableColor,
                ),
                const SizedBox(height: 8),
                _PriceRow(
                  label: FacilityPricing.kurumLabel,
                  defined: priced.fiyatKurumDefined,
                  value: priced.fiyatKurumPersoneli,
                  labelColor: labelColor,
                  valueColor: valueColor,
                  unavailableColor: unavailableColor,
                ),
              ] else
                for (final (i, r) in derived.indexed) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _PriceRow(
                    label: r.label,
                    defined: true,
                    value: formatTlRange(r.min, r.max),
                    labelColor: labelColor,
                    valueColor: valueColor,
                    unavailableColor: unavailableColor,
                  ),
                ],
              if (StayCostCalculator.isAvailable(tariff)) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () =>
                      unawaited(showStayCostCalculator(context, priced)),
                  icon: const Icon(Icons.calculate_outlined, size: 20),
                  label: const Text(FacilityPricing.calcButton),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
              if (tariff != null) ...[
                const SizedBox(height: 10),
                _DetailToggle(
                  label: widget.compact
                      ? FacilityPricing.showDetailedPrices
                      : _expanded
                      ? FacilityPricing.hideDetailedTariff
                      : FacilityPricing.showDetailedTariff,
                  expanded: !widget.compact && _expanded,
                  onTap: widget.compact
                      ? () => unawaited(_openTariffSheet(priced))
                      : () => setState(() => _expanded = !_expanded),
                ),
                if (!widget.compact)
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: _expanded
                        ? Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: _TariffDetails(tariff: tariff),
                          )
                        : const SizedBox(width: double.infinity),
                  ),
              ],
              if (!footer.isEmpty) ...[const SizedBox(height: 10), footer],
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailPriceCard(
    BuildContext context,
    Misafirhane priced,
    FacilityTariff? tariff,
    bool hasLegacy,
    List<({String label, double min, double max})> derived,
  ) {
    String summary(String? value) {
      if (value == null) return FacilityPricing.unavailableLabel;
      final minimum = minimumPriceAmount(value);
      return minimum == null ? value : formatTl(minimum);
    }

    final sivilVal = _resolvedCivilValue(priced);
    final prices = <({String label, String value, bool unavailable})>[
      if (hasLegacy) ...[
        if (priced.fiyatSivilDefined)
          (
            label: FacilityPricing.sivilLabel,
            value: summary(sivilVal),
            unavailable: sivilVal == null,
          ),
        if (priced.fiyatKamuDefined)
          (
            label: FacilityPricing.kamuLabel,
            value: summary(priced.fiyatKamuPersoneli),
            unavailable: priced.fiyatKamuPersoneli == null,
          ),
        if (priced.fiyatKurumDefined)
          (
            label: FacilityPricing.kurumLabel,
            value: summary(priced.fiyatKurumPersoneli),
            unavailable: priced.fiyatKurumPersoneli == null,
          ),
      ] else
        for (final range in derived)
          (label: range.label, value: formatTl(range.min), unavailable: false),
    ];
    final canCalculate = StayCostCalculator.isAvailable(tariff);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_outlined,
                color: AppColors.primary,
                size: 24,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Güncel Fiyatlar',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 128),
                child: OutlinedButton.icon(
                  onPressed: () => unawaited(_openReport(isCorrection: true)),
                  icon: const Icon(Icons.edit_outlined, size: 14),
                  label: const Text(
                    FacilityPricing.reportWrongButton,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.padded,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    side: BorderSide(
                      color: AppColors.primary.withValues(alpha: 0.4),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (tariff?.birim?.trim().isNotEmpty ?? false)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                'Başlangıç fiyatları · ${tariff!.birim}',
                style: TextStyle(
                  color: AppColors.textMutedOf(context),
                  fontSize: 11,
                ),
              ),
            ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns =
                  constraints.maxWidth < 300 ||
                      MediaQuery.textScalerOf(context).scale(12) > 15
                  ? (constraints.maxWidth < 260 ? 1 : 2)
                  : 3;
              final visibleColumns = prices.length.clamp(1, columns);
              final width =
                  (constraints.maxWidth - 8 * (visibleColumns - 1)) /
                  visibleColumns;
              return Wrap(
                spacing: 8,
                runSpacing: 10,
                children: [
                  for (final (index, price) in prices.indexed)
                    SizedBox(
                      width: width,
                      child: Column(
                        children: [
                          Icon(
                            index == 0
                                ? Icons.groups_outlined
                                : index == 1
                                ? Icons.person_outline_rounded
                                : Icons.verified_outlined,
                            color: AppColors.primary,
                            size: 23,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            price.label,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                price.value,
                                maxLines: 1,
                                softWrap: false,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: price.unavailable ? 13 : 18,
                                  fontWeight: FontWeight.w800,
                                  color: price.unavailable
                                      ? Theme.of(context).colorScheme.error
                                      : AppColors.textStrongOf(context),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
          if (priced.fiyatKaydi != null || canCalculate)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final detail = OutlinedButton.icon(
                    onPressed: () => unawaited(_openTariffSheet(priced)),
                    icon: const Icon(Icons.description_outlined, size: 19),
                    label: const Text(
                      FacilityPricing.showDetailedTariff,
                      textAlign: TextAlign.center,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  );
                  final calculate = FilledButton.icon(
                    onPressed: () =>
                        unawaited(showStayCostCalculator(context, priced)),
                    icon: const Icon(Icons.calculate_outlined, size: 19),
                    label: const Text(
                      'Konaklama ücretini hesapla',
                      textAlign: TextAlign.center,
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  );
                  final buttons = [
                    if (priced.fiyatKaydi != null) detail,
                    if (canCalculate) calculate,
                  ];
                  if (constraints.maxWidth < 300 ||
                      MediaQuery.textScalerOf(context).scale(12) > 15) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, button) in buttons.indexed) ...[
                          if (i > 0) const SizedBox(height: 8),
                          button,
                        ],
                      ],
                    );
                  }
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, button) in buttons.indexed) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(child: button),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// Kilitli durumda: tesisin gerçek tarife yapısı + maskeli tutarlar
/// ve Pro ile açılacak içeriğin veriden türetilmiş özeti.
class _PriceLockHeader extends StatelessWidget {
  const _PriceLockHeader({
    required this.title,
    required this.body,
    required this.titleColor,
    required this.bodyColor,
  });

  final String title;
  final String body;
  final Color titleColor;
  final Color bodyColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            Icons.lock_outline_rounded,
            size: 20,
            color: AppColors.primary.withValues(alpha: 0.9),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: titleColor,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                body,
                style: TextStyle(
                  color: bodyColor,
                  fontSize: 12.5,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProPreview extends StatelessWidget {
  const _ProPreview({
    required this.facility,
    required this.onTap,
    this.includesTitle = FacilityPricing.proIncludesTitle,
  });

  final Misafirhane facility;
  final VoidCallback onTap;
  final String includesTitle;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final labelColor = isDark
        ? Colors.white.withValues(alpha: 0.62)
        : AppColors.textStrongOf(context).withValues(alpha: 0.58);
    final titleColor = isDark
        ? Colors.white.withValues(alpha: 0.92)
        : AppColors.textStrongOf(context);
    final entry = facility.fiyatKaydi;
    final tariff = entry?.tarife;
    final firstTable = tariff?.hasTables == true
        ? tariff!.tablolar.first
        : null;

    final Widget sample;
    if (firstTable != null) {
      sample = FacilityTariffView.preview(tariff: tariff!);
    } else {
      final labels = [
        if (facility.fiyatSivilDefined) FacilityPricing.sivilLabel,
        if (facility.fiyatKamuDefined) FacilityPricing.kamuLabel,
        if (facility.fiyatKurumDefined) FacilityPricing.kurumLabel,
      ];
      sample = Column(
        children: [
          for (final label in labels)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: labelColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const MaskedPrice(),
                ],
              ),
            ),
        ],
      );
    }

    final hiddenRows = tariff == null
        ? 0
        : tariff.tablolar.fold<int>(0, (n, t) => n + t.satirlar.length) -
              (firstTable?.satirlar
                      .take(FacilityTariffView.previewRows)
                      .length ??
                  0);

    final perks = <String>[
      if (tariff != null && tariff.hasTables) ...[
        '${tariff.tablolar.fold<int>(0, (n, t) => n + t.satirlar.length)} '
            'konaklama tipi için ayrı fiyat',
        if (firstTable!.kategoriler.length > 1)
          '${firstTable.kategoriler.map((c) => c.ad).join(' / ')} fiyatları',
      ] else if (entry?.hasLegacyFiyat ?? false)
        'Personel türüne göre gecelik fiyatlar',
      if (StayCostCalculator.isAvailable(tariff)) FacilityPricing.calcPerk,
      if (tariff != null) ..._tariffPerks(tariff),
      if (entry?.kaynak != null) 'Fiyatın resmî kaynağı',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tariff?.baslik ?? FacilityPricing.currentPricesTitle,
                style: TextStyle(
                  color: titleColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                FacilityPricing.previewBadge,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: onTap,
          child: IgnorePointer(child: sample),
        ),
        if (hiddenRows > 0)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '+ $hiddenRows konaklama tipi daha',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: labelColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (perks.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            includesTitle,
            style: TextStyle(
              color: titleColor,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          for (final perk in perks)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      perk,
                      style: TextStyle(
                        color: labelColor,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  static List<String> _tariffPerks(FacilityTariff t) {
    final parts = [
      if (t.kurallar.isNotEmpty) 'tarife kuralları',
      if (t.dahil.isNotEmpty) 'fiyata dahil hizmetler',
      if (t.indirimler.isNotEmpty) 'indirimler',
      if (t.ekUcretler.isNotEmpty) 'ek ücretler',
      if (t.girisSaati != null || t.cikisSaati != null) 'giriş/çıkış saatleri',
    ];
    if (parts.isEmpty) return const [];
    final text = parts.length == 1
        ? parts.single
        : '${parts.sublist(0, parts.length - 1).join(', ')} ve ${parts.last}';
    final first = text[0] == 'i' ? 'İ' : text[0].toUpperCase();
    return ['$first${text.substring(1)}'];
  }
}

class _DetailToggle extends StatelessWidget {
  const _DetailToggle({
    required this.label,
    required this.expanded,
    required this.onTap,
  });

  final String label;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              const Icon(
                Icons.table_rows_outlined,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              AnimatedRotation(
                turns: expanded ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: const Icon(
                  Icons.expand_more_rounded,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarife başlığı + dönem ve [FacilityTariffView].
class _TariffDetails extends StatelessWidget {
  const _TariffDetails({required this.tariff});

  final FacilityTariff tariff;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baslik = tariff.baslik ?? FacilityPricing.detailedTariffTitle;
    final sub = [
      if (tariff.donem != null) tariff.donem!,
      if (tariff.birim != null) 'Fiyatlar ${tariff.birim}',
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          baslik,
          style: TextStyle(
            color: isDark
                ? Colors.white.withValues(alpha: 0.92)
                : AppColors.textStrongOf(context),
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (sub.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              sub,
              style: TextStyle(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.62)
                    : AppColors.textStrongOf(context).withValues(alpha: 0.58),
                fontSize: 11.5,
              ),
            ),
          ),
        const SizedBox(height: 10),
        FacilityTariffView(tariff: tariff),
      ],
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({
    required this.label,
    required this.defined,
    required this.value,
    required this.labelColor,
    required this.valueColor,
    required this.unavailableColor,
  });

  final String label;
  final bool defined;
  final String? value;
  final Color labelColor;
  final Color valueColor;
  final Color unavailableColor;

  @override
  Widget build(BuildContext context) {
    final String text;
    final Color color;
    if (!defined) {
      text = 'Belirtilmedi';
      color = labelColor;
    } else if (value == null) {
      text = FacilityPricing.unavailableLabel;
      color = unavailableColor;
    } else {
      text = value!;
      color = valueColor;
    }

    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: labelColor,
              fontSize: 13,
              height: 1.25,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Flexible(
          child: Text(
            text,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: color,
              fontSize: 13.5,
              height: 1.25,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
