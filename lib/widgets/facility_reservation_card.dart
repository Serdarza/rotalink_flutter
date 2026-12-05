import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../billing/free_reservation_quota.dart';
import '../billing/premium_account_bridge.dart';
import '../billing/pro_service.dart';
import '../billing/reservation_access.dart';
import '../constants/facility_stay_rules.dart';
import '../data/applicant_profile_store.dart';
import '../data/facility_reservation_repository.dart';
import '../models/misafirhane.dart';
import '../screens/pro_screen.dart';
import '../services/calendar_event_service.dart';
import '../services/reservation_message_builder.dart';
import '../services/reservation_reminder_service.dart';
import '../theme/app_colors.dart';

enum ReservationFlowKind { online, email, whatsapp, phoneOnly }

/// Tesis detay kartındaki tek "Başvuru / Rezervasyon" kartı.
///
/// Akıllı akışları destekler:
/// 1. Online rezervasyon linki varsa: ön özet + resmi sisteme yönlendirme
/// 2. Kurumsal e-posta varsa: hazır resmî başvuru metni + `mailto:` (+ varsa WhatsApp seçeneği + kopyalama)
/// 3. Online yoksa ve tesis cep numarası varsa: hazır WhatsApp başvuru mesajı + `wa.me` yönlendirme
class FacilityReservationCard extends StatelessWidget {
  const FacilityReservationCard({
    super.key,
    required this.facility,
    required this.onCall,
    this.overrideUnlocked,
  });

  final Misafirhane facility;
  final VoidCallback onCall;

  /// Testlerde erişim durumunu doğrudan kontrol etmek için.
  final bool? overrideUnlocked;

  static ReservationFlowKind flowOf(Misafirhane f) {
    if (f.hasOnlineReservation) return ReservationFlowKind.online;
    if (f.hasContactEmail) return ReservationFlowKind.email;
    if (f.hasWhatsAppReservation) return ReservationFlowKind.whatsapp;
    return ReservationFlowKind.phoneOnly;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: FacilityReservationRepository.instance.revision,
      builder: (context, _, _) {
        final resolved =
            FacilityReservationRepository.instance.resolveFacility(facility);
        return AnimatedBuilder(
          animation: Listenable.merge([
            ProService.instance.isPro,
            ServerPremiumAccountBridge.instance,
            FreeReservationQuota.instance.unlockedIds,
          ]),
          builder: (context, _) => _buildCard(context, resolved),
        );
      },
    );
  }

  Widget _buildCard(BuildContext context, Misafirhane f) {
    final flow = flowOf(f);
    if (flow == ReservationFlowKind.phoneOnly ||
        !ReservationMessageBuilder.hasAnyStayAllowed(f)) {
      return const SizedBox.shrink();
    }
    final unlocked =
        overrideUnlocked ?? ReservationAccess.unlockedFor(f.stableFacilityId);
    final paidAccount = ReservationAccess.hasActivePaidPlan;
    final remaining = overrideUnlocked == null
        ? ReservationAccess.remainingCount
        : (overrideUnlocked!
              ? null
              : FreeReservationQuota.instance.remaining);
    final total = overrideUnlocked == null
        ? ReservationAccess.totalCount
        : (overrideUnlocked! ? null : FreeReservationQuota.limit);
    final canConsumeQuota = !unlocked && (remaining ?? 0) > 0;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final border = AppColors.borderOf(context);

    final (badgeText, badgeColor, subtitle, unlockedLabel, buttonIcon) =
        switch (flow) {
          ReservationFlowKind.online => (
            'Online Rezervasyon Mevcut',
            const Color(0xFF15803D),
            'Resmi rezervasyon sistemine gitmeden önce tahmini ücret ve konaklama uygunluğunu gör.',
            'Online Rezervasyona Git',
            Icons.open_in_new_rounded,
          ),
          ReservationFlowKind.whatsapp => (
            'WhatsApp ile Talep İlet',
            const Color(0xFF15803D),
            '',
            'WhatsApp İle Başvuru Talebi Oluştur',
            Icons.chat_rounded,
          ),
          ReservationFlowKind.email || ReservationFlowKind.phoneOnly => (
            f.hasWhatsAppReservation
                ? 'Hazır E-posta / WhatsApp ile Talep İlet'
                : 'Hazır E-posta ile Talep İlet',
            AppColors.primary,
            '',
            f.hasWhatsAppReservation
                ? 'Başvuru Talebi Oluştur'
                : 'E-Posta İle Başvuru Talebi Oluştur',
            Icons.mark_email_read_outlined,
          ),
        };
    final quotaSuffix = (remaining != null && total != null && total > 0)
        ? ' ($remaining / $total)'
        : (remaining != null ? ' ($remaining hak)' : '');
    final buttonLabel = unlocked
        ? unlockedLabel
        : canConsumeQuota
        ? (paidAccount
            ? '$unlockedLabel$quotaSuffix'
            : 'Ücretsiz Dene$quotaSuffix')
        : 'Hakkınız Bitti, Pro ile Devam Edin';

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.event_note_rounded,
                      size: 19,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 7),
                    const Flexible(
                      child: Text(
                        'Başvuru / Rezervasyon',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: dark ? 0.22 : 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: dark
                          ? Color.lerp(badgeColor, Colors.white, 0.35)
                          : badgeColor,
                    ),
                  ),
                ),
              ],
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.35,
                  color: AppColors.textMutedOf(context),
                ),
              ),
            ],
            const SizedBox(height: 8),
            _buildCardEligibilityStrip(context, f),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const ValueKey('facility-reservation-cta'),
              onPressed: () async {
                if (!unlocked) {
                  if (canConsumeQuota) {
                    final granted = await ReservationAccess.unlockWithQuota(
                      f.stableFacilityId,
                    );
                    if (!context.mounted) return;
                    if (granted) {
                      unawaited(
                        showFacilityReservationSheet(
                          context,
                          facility: f,
                          onCall: onCall,
                        ),
                      );
                      return;
                    }
                  }
                  if (!context.mounted) return;
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ProScreen(),
                    ),
                  );
                  return;
                }
                unawaited(
                  showFacilityReservationSheet(
                    context,
                    facility: f,
                    onCall: onCall,
                  ),
                );
              },
              icon: Icon(
                unlocked || canConsumeQuota
                    ? buttonIcon
                    : Icons.lock_open_rounded,
                size: 18,
              ),
              label: Text(buttonLabel),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
            ),
            if (paidAccount && remaining != null && total != null && total > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Kalan hak $remaining / $total',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textMutedOf(context),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: AppColors.textMutedOf(context),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Rotalink doğrudan rezervasyon yapmaz ve yer garantisi vermez; '
                    'yalnızca tesisin resmi kanalına yönlendirir. Kesin onay tesis tarafından verilir.',
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.35,
                      color: AppColors.textMutedOf(context),
                    ),
                  ),
                ),
              ],
            ),
            if (flow != ReservationFlowKind.online) ...[
              const SizedBox(height: 5),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: 14,
                    color: AppColors.textMutedOf(context),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      _workingHoursNotice,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.35,
                        color: AppColors.textMutedOf(context),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    ),
    );
  }

  static const _workingHoursNotice =
      'Kamu tesisleri mesai saatleri (08:00–17:00) dışında, '
      'hafta sonu ve resmî tatillerde geç yanıt verebilir.';

  Widget _buildCardEligibilityStrip(BuildContext context, Misafirhane f) {
    final civilAccess = ReservationMessageBuilder.accessForStatus(
      f,
      ApplicantStatus.sivil,
    );
    final summary = ReservationMessageBuilder.cardEligibilitySummary(f);
    final (Color accent, IconData icon) = switch (civilAccess) {
      StayAccess.notAllowed => (const Color(0xFFB91C1C), Icons.block_rounded),
      StayAccess.conditional => (
        const Color(0xFFB45309),
        Icons.info_outline_rounded,
      ),
      StayAccess.allowed => (
        const Color(0xFF15803D),
        Icons.check_circle_outline_rounded,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: accent),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              summary,
              style: TextStyle(
                fontSize: 12,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showFacilityReservationSheet(
  BuildContext context, {
  required Misafirhane facility,
  required VoidCallback onCall,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _FacilityReservationSheet(
      facility: facility,
      onCall: onCall,
    ),
  );
}

class _FacilityReservationSheet extends StatefulWidget {
  const _FacilityReservationSheet({
    required this.facility,
    required this.onCall,
  });

  final Misafirhane facility;
  final VoidCallback onCall;

  @override
  State<_FacilityReservationSheet> createState() =>
      _FacilityReservationSheetState();
}

class _FacilityReservationSheetState extends State<_FacilityReservationSheet> {
  late DateTime _checkIn;
  late DateTime _checkOut;
  int _adults = 2;
  int _children = 0;
  ApplicantStatus _status = ApplicantStatus.kamuPersoneli;
  final _nameCtrl = TextEditingController();
  final _institutionCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _loadingProfile = true;
  bool _showEmailFormForOnline = false;
  bool _mailtoFailed = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _checkIn = DateTime(now.year, now.month, now.day).add(const Duration(days: 15));
    _checkOut = _checkIn.add(const Duration(days: 2));
    unawaited(_loadProfile());
  }

  Future<void> _loadProfile() async {
    final profile = await ApplicantProfileStore.load();
    if (!mounted) return;
    setState(() {
      _status = profile.statu;
      _nameCtrl.text = profile.adSoyad;
      _institutionCtrl.text = profile.kurumAdi;
      _phoneCtrl.text = profile.telefon;
      _loadingProfile = false;
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _institutionCtrl.dispose();
    _phoneCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  ApplicantProfile get _profile => ApplicantProfile(
    adSoyad: _nameCtrl.text.trim(),
    statu: _status,
    kurumAdi: _institutionCtrl.text.trim(),
    telefon: _phoneCtrl.text.trim(),
  );

  ReservationRequestDraft get _draft => ReservationRequestDraft(
    checkIn: _checkIn,
    checkOut: _checkOut,
    adults: _adults,
    children: _children,
    profile: _profile,
    note: _noteCtrl.text.trim(),
  );

  Future<void> _saveProfile() => ApplicantProfileStore.save(_profile);

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2, 12, 31),
      initialDateRange: DateTimeRange(start: _checkIn, end: _checkOut),
      helpText: 'Giriş ve çıkış tarihini seçin',
    );
    if (range == null || !mounted) return;
    setState(() {
      _checkIn = range.start;
      _checkOut = range.end.isAfter(range.start)
          ? range.end
          : range.start.add(const Duration(days: 1));
    });
  }

  Future<void> _openOnlineSystem() async {
    await _saveProfile();
    final uri = Uri.tryParse(widget.facility.rezervasyonUrl.trim());
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rezervasyon sayfası açılamadı.')),
      );
    }
  }

  Future<void> _sendEmail() async {
    await _saveProfile();
    final uri = ReservationMessageBuilder.buildMailtoUri(
      widget.facility,
      _draft,
    );
    var launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }
    if (!launched && mounted) {
      setState(() => _mailtoFailed = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Varsayılan e-posta uygulaması açılamadı. Aşağıdan alıcı ve metni tek tıkla kopyalayabilirsiniz.',
          ),
        ),
      );
    }
  }

  Future<void> _copyEmailPayload() async {
    await _saveProfile();
    final to = widget.facility.contactEmails.join(', ');
    final subject = ReservationMessageBuilder.buildEmailSubject(
      widget.facility,
      _draft,
    );
    final body = ReservationMessageBuilder.buildEmailBody(
      widget.facility,
      _draft,
    );
    await Clipboard.setData(
      ClipboardData(text: 'Alıcı: $to\nKonu: $subject\n\n$body'),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Alıcı adresi ve başvuru metni kopyalandı.')),
    );
  }

  Future<void> _sendWhatsApp() async {
    await _saveProfile();
    final uri = ReservationMessageBuilder.buildWhatsAppUri(
      widget.facility,
      _draft,
    );
    var launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'WhatsApp açılamadı. Başvuru metnini kopyalayıp doğrudan gönderebilirsiniz.',
          ),
        ),
      );
    }
  }

  Future<void> _copyMessage(String text, String toast) async {
    await _saveProfile();
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(toast)));
  }

  Future<void> _copyWhatsAppText() => _copyMessage(
    ReservationMessageBuilder.buildEmailBody(widget.facility, _draft),
    'WhatsApp başvuru metni kopyalandı.',
  );

  Future<void> _copyQuickText() => _copyMessage(
    ReservationMessageBuilder.buildQuickText(widget.facility, _draft),
    'WhatsApp / dilekçe metni kopyalandı.',
  );

  Future<void> _scheduleReminder() async {
    final now = DateTime.now();
    final suggested = ReservationReminderService.computeReminderDate(_checkIn);
    final firstDate = DateTime(now.year, now.month, now.day);
    final lastDate = DateTime(now.year + 2, 12, 31);
    final initialDate = suggested.isBefore(firstDate)
        ? firstDate
        : (suggested.isAfter(lastDate) ? lastDate : suggested);

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: 'Hatırlatma tarihini seçin',
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: suggested.hour, minute: suggested.minute),
      helpText: 'Hatırlatma saatini seçin',
    );
    if (pickedTime == null || !mounted) return;

    final chosen = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );
    if (!chosen.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Lütfen şu andan ileri bir tarih ve saat seçin.'),
        ),
      );
      return;
    }

    final df = DateFormat('dd.MM.yyyy');
    final facilityName = widget.facility.isim.trim().isEmpty
        ? 'Misafirhane'
        : widget.facility.isim.trim();
    final phoneText = widget.facility.telefonNumaralari.isNotEmpty
        ? '\nTelefon: ${widget.facility.telefonNumaralari.join(' / ')}'
        : '';
    final calendarOpened = await CalendarEventService.openEditor(
      title: 'Rezervasyon Araması: $facilityName',
      begin: chosen,
      duration: const Duration(minutes: 30),
      notes:
          'Konaklama tarihi: ${df.format(_checkIn)} – ${df.format(_checkOut)} '
          '(${_draft.nights} gece)$phoneText',
    );
    if (!mounted) return;
    if (calendarOpened) {
      return;
    }

    // Takvim uygulaması açılamazsa yerel bildirim yedeğine düş.
    final planned = await ReservationReminderService.scheduleCallReminder(
      facility: widget.facility,
      checkIn: _checkIn,
      scheduledAt: chosen,
    );
    if (!mounted) return;
    if (planned == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Takvim veya hatırlatıcı açılamadı.'),
        ),
      );
      return;
    }
    final formatted = DateFormat('dd.MM.yyyy HH:mm').format(planned);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Arama hatırlatıcısı kuruldu: $formatted')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.facility;
    final flow = FacilityReservationCard.flowOf(f);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              f.isim.trim().isEmpty ? 'Başvuru / Rezervasyon' : f.isim.trim(),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Rotalink doğrudan rezervasyon almaz ve yer garantisi vermez. '
              'Başvurunuz tesise iletilir; müsaitlik ve kesin onay yalnızca tesis tarafından verilir.',
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: AppColors.textMutedOf(context),
              ),
            ),
            if (flow != ReservationFlowKind.online) ...[
              const SizedBox(height: 4),
              Text(
                FacilityReservationCard._workingHoursNotice,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: AppColors.textMutedOf(context),
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (_loadingProfile)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              _buildStatusSelector(),
              const SizedBox(height: 10),
              _buildEligibilityBanner(f),
              const SizedBox(height: 12),
              if (flow == ReservationFlowKind.online && !_showEmailFormForOnline)
                _buildOnlineFlow(f)
              else if (flow == ReservationFlowKind.email ||
                  (flow == ReservationFlowKind.online &&
                      _showEmailFormForOnline &&
                      f.hasContactEmail))
                _buildEmailFlow(f)
              else if (flow == ReservationFlowKind.whatsapp)
                _buildWhatsAppFlow(f)
              else
                _buildPhoneOnlyFlow(f),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStatusSelector() {
    String shortLabel(ApplicantStatus s) => switch (s) {
      ApplicantStatus.kurumPersoneli => 'Kurum',
      ApplicantStatus.kamuPersoneli => 'Kamu',
      ApplicantStatus.sivil => 'Sivil',
    };

    return Row(
      children: [
        for (var i = 0; i < ApplicantStatus.values.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Builder(
              builder: (context) {
                final s = ApplicantStatus.values[i];
                final selected = _status == s;
                final access = ReservationMessageBuilder.accessForStatus(
                  widget.facility,
                  s,
                );
                final subNote = switch (access) {
                  StayAccess.notAllowed => 'Kalamaz',
                  StayAccess.conditional => 'Şartlı',
                  StayAccess.allowed => null,
                };
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _status = s),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.primary
                          : AppColors.surfaceOf(context),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected
                            ? AppColors.primary
                            : AppColors.borderOf(context),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          shortLabel(s),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? Colors.white
                                : AppColors.textStrongOf(context),
                          ),
                        ),
                        if (subNote != null)
                          Text(
                            subNote,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? Colors.white.withValues(alpha: 0.9)
                                  : access == StayAccess.notAllowed
                                  ? const Color(0xFFB91C1C)
                                  : const Color(0xFFB45309),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEligibilityBanner(Misafirhane f) {
    final access = ReservationMessageBuilder.accessForStatus(f, _status);
    final group = ReservationMessageBuilder.stayGroupFor(f, _status);
    final (ValueKey<String> bannerKey, Color accent, IconData icon, String title, String detail) =
        switch (access) {
          StayAccess.notAllowed => (
            const ValueKey('reservation-eligibility-blocked'),
            const Color(0xFFB91C1C),
            Icons.block_rounded,
            'Bu tesiste ${_status.label.toLowerCase()} konaklayamaz',
            (group != null && group.detail.trim().isNotEmpty)
                ? '${group.detail} Yukarıdan uygun statüyü seçebilirsiniz.'
                : 'Lütfen uygun statüyü seçin veya tesisle doğrudan teyit edin.',
          ),
          StayAccess.conditional => (
            const ValueKey('reservation-eligibility-conditional'),
            const Color(0xFFB45309),
            Icons.warning_amber_rounded,
            'Şartlı / Referanslı Konaklama',
            (group != null && group.detail.trim().isNotEmpty)
                ? group.detail
                : 'Konaklama yer durumuna ve tesis onayına bağlıdır.',
          ),
          StayAccess.allowed => (
            const ValueKey('reservation-eligibility-allowed'),
            const Color(0xFF15803D),
            Icons.check_circle_outline_rounded,
            '${_status.label} bu tesiste konaklayabilir.',
            '',
          ),
        };
    return Container(
      key: bannerKey,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: accent),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
                if (detail.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    style: const TextStyle(fontSize: 12, height: 1.35),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOnlineFlow(Misafirhane f) {
    final blocked =
        ReservationMessageBuilder.accessForStatus(f, _status) ==
        StayAccess.notAllowed;
    final summary = ReservationMessageBuilder.buildOnlinePrecheckSummary(
      f,
      _status,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.verified_outlined,
                color: AppColors.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Bu tesis online rezervasyon alıyor. $summary',
                  style: const TextStyle(fontSize: 13, height: 1.35),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const ValueKey('reservation-go-online-btn'),
          onPressed: blocked ? null : _openOnlineSystem,
          icon: Icon(
            blocked ? Icons.block_rounded : Icons.open_in_new_rounded,
            size: 18,
          ),
          label: Text(
            blocked
                ? 'Seçili Statü İçin Başvuru Yapılamaz'
                : 'Resmi Rezervasyon Sistemine Git',
          ),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 13),
          ),
        ),
        if (f.hasContactEmail) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => setState(() => _showEmailFormForOnline = true),
            icon: const Icon(Icons.email_outlined, size: 18),
            label: const Text('Bunun yerine Hazır E-posta Hazırla'),
          ),
        ],
      ],
    );
  }

  Widget _buildEmailFlow(Misafirhane f) {
    final blocked =
        ReservationMessageBuilder.accessForStatus(f, _status) ==
        StayAccess.notAllowed;
    final bodyPreview = ReservationMessageBuilder.buildEmailBody(f, _draft);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildDateAndGuestsRow(),
        const SizedBox(height: 10),
        _buildProfileFields(),
        const SizedBox(height: 10),
        Text(
          '${f.contactEmails.length > 1 ? 'Alıcılar' : 'Alıcı'}: ${f.contactEmails.join(', ')}',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(10),
          ),
          child: SelectableText(
            bodyPreview,
            style: const TextStyle(fontSize: 12, height: 1.35),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const ValueKey('reservation-send-email-btn'),
          onPressed: blocked ? null : _sendEmail,
          icon: Icon(
            blocked ? Icons.block_rounded : Icons.send_rounded,
            size: 18,
          ),
          label: Text(
            blocked
                ? 'Seçili Statü İçin Başvuru Yapılamaz'
                : 'E-Posta Gönder',
          ),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 13),
          ),
        ),
        if (f.hasWhatsAppReservation) ...[
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const ValueKey('reservation-send-whatsapp-btn'),
            onPressed: blocked ? null : _sendWhatsApp,
            icon: Icon(
              blocked ? Icons.block_rounded : Icons.chat_rounded,
              size: 18,
            ),
            label: Text(
              blocked
                  ? 'Seçili Statü İçin Başvuru Yapılamaz'
                  : 'WhatsApp ile Gönder (${f.displayMobilePhone ?? f.telefon.trim()})',
            ),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF16A34A),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('reservation-copy-email-btn'),
          onPressed: _copyEmailPayload,
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: Text(
            _mailtoFailed
                ? 'Alıcı Adresi ve Metni Kopyala (Önerilen)'
                : 'Alıcı Adresi ve Metni Kopyala',
          ),
        ),
      ],
    );
  }

  Widget _buildWhatsAppFlow(Misafirhane f) {
    final blocked =
        ReservationMessageBuilder.accessForStatus(f, _status) ==
        StayAccess.notAllowed;
    final messagePreview = ReservationMessageBuilder.buildEmailBody(f, _draft);
    final displayPhone = f.displayMobilePhone ?? f.telefon.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildDateAndGuestsRow(),
        const SizedBox(height: 10),
        _buildProfileFields(),
        const SizedBox(height: 10),
        Text(
          'WhatsApp Alıcı: $displayPhone',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(10),
          ),
          child: SelectableText(
            messagePreview,
            style: const TextStyle(fontSize: 12, height: 1.35),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const ValueKey('reservation-send-whatsapp-btn'),
          onPressed: blocked ? null : _sendWhatsApp,
          icon: Icon(
            blocked ? Icons.block_rounded : Icons.chat_rounded,
            size: 18,
          ),
          label: Text(
            blocked
                ? 'Seçili Statü İçin Başvuru Yapılamaz'
                : 'WhatsApp ile Gönder',
          ),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF16A34A),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 13),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('reservation-copy-whatsapp-btn'),
          onPressed: _copyWhatsAppText,
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: const Text('Başvuru Metnini Kopyala'),
        ),
      ],
    );
  }

  Widget _buildPhoneOnlyFlow(Misafirhane f) {
    final checklist = ReservationMessageBuilder.phoneChecklist(f);
    final quickText = ReservationMessageBuilder.buildQuickText(f, _draft);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildDateAndGuestsRow(),
        const SizedBox(height: 10),
        _buildProfileFields(),
        const SizedBox(height: 10),
        const Text(
          'Telefonda Soracakların',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
        ),
        const SizedBox(height: 4),
        ...checklist.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('• ', style: TextStyle(fontWeight: FontWeight.w800)),
                Expanded(
                  child: Text(item, style: const TextStyle(fontSize: 12.5)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(10),
          ),
          child: SelectableText(
            quickText,
            style: const TextStyle(fontSize: 12, height: 1.35),
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          key: const ValueKey('reservation-copy-quick-btn'),
          onPressed: _copyQuickText,
          icon: const Icon(Icons.copy_all_rounded, size: 18),
          label: const Text('WhatsApp / Dilekçe Metnini Kopyala'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('reservation-call-now-btn'),
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onCall();
                },
                icon: const Icon(Icons.call_rounded, size: 18),
                label: const Text('Hemen Ara'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('reservation-reminder-btn'),
                onPressed: _scheduleReminder,
                icon: const Icon(Icons.event_available_outlined, size: 18),
                label: const Text('Takvime Ekle'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDateAndGuestsRow() {
    final df = DateFormat('dd.MM.yyyy');
    return Column(
      children: [
        InkWell(
          key: const ValueKey('reservation-date-picker-btn'),
          borderRadius: BorderRadius.circular(12),
          onTap: _pickDates,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_month_rounded,
                  size: 21,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Giriş – Çıkış Tarihi',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMutedOf(context),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${df.format(_checkIn)} – ${df.format(_checkOut)} · ${_draft.nights} gece',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textStrongOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'Tarih Seç',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _StepperChip(
                label: 'Yetişkin',
                value: _adults,
                min: 1,
                max: 8,
                onChanged: (v) => setState(() => _adults = v),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StepperChip(
                label: 'Çocuk',
                value: _children,
                min: 0,
                max: 6,
                onChanged: (v) => setState(() => _children = v),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildProfileFields() {
    return Column(
      children: [
        TextField(
          controller: _nameCtrl,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Ad Soyad',
            isDense: true,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _institutionCtrl,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Kurum (opsiyonel)',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Telefon',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StepperChip extends StatelessWidget {
  const _StepperChip({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12.5)),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: value > min ? () => onChanged(value - 1) : null,
                icon: const Icon(Icons.remove_circle_outline, size: 18),
              ),
              Text(
                '$value',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: value < max ? () => onChanged(value + 1) : null,
                icon: const Icon(Icons.add_circle_outline, size: 18),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
