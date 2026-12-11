import 'dart:async';

import 'package:flutter/material.dart';

import '../data/facility_follow_store.dart';
import '../data/kamp_repository.dart';
import '../models/misafirhane.dart';
import '../services/facility_follow_notifier.dart';
import '../theme/app_colors.dart';
import '../theme/ara_ui.dart';

/// Tesis detay kartının üst çubuğunda yer alan "Takip Et" zili düğmesi.
/// Dar ekranlarda ve büyük yazı ölçeğinde yalnızca zil ikonunu gösterir.
class FacilityFollowButton extends StatefulWidget {
  const FacilityFollowButton({super.key, required this.facility});

  final Misafirhane facility;

  @override
  State<FacilityFollowButton> createState() => _FacilityFollowButtonState();
}

class _FacilityFollowButtonState extends State<FacilityFollowButton> {
  String get _id => FacilityFollowStore.facilityId(widget.facility);

  @override
  void initState() {
    super.initState();
    _scheduleMarkReadIfNeeded();
  }

  @override
  void didUpdateWidget(covariant FacilityFollowButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.facility.stableFacilityId !=
        widget.facility.stableFacilityId) {
      _scheduleMarkReadIfNeeded();
    }
  }

  void _scheduleMarkReadIfNeeded() {
    final item = FacilityFollowStore.instance.itemById(_id);
    if (item != null && item.hasUnreadUpdate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(FacilityFollowStore.instance.markRead(_id));
      });
    }
  }

  Future<void> _onToggle() async {
    final result = await FacilityFollowStore.instance.toggleFacility(
      widget.facility,
    );
    if (!mounted) return;
    final name = widget.facility.isim.trim().isEmpty
        ? 'Tesis'
        : widget.facility.isim.trim();
    if (result == FollowToggleResult.followed) {
      unawaited(FacilityFollowNotifier.requestNotificationPermissionSafely());
    }
    _showToggleSnack(context, result: result, name: name);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, FollowedItem>>(
      valueListenable: FacilityFollowStore.instance.items,
      builder: (context, map, _) {
        final followed = map.containsKey(_id);
        final bg = followed ? Colors.white : const Color(0xFFFFC107);
        final fg = followed ? const Color(0xFF006978) : const Color(0xFF142124);
        final helperText = followed
            ? 'Fiyat ve rezervasyon bildirimleri açık'
            : 'Fiyat veya rezervasyon değişince bildirim al';

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              button: true,
              selected: followed,
              child: Material(
                color: bg,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: () => unawaited(_onToggle()),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 34),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          followed
                              ? Icons.notifications_active_rounded
                              : Icons.notifications_active_outlined,
                          size: 18,
                          color: fg,
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            followed ? 'Takipte' : 'Takip et',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: fg,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (followed) ...[
                          const SizedBox(width: 5),
                          Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: fg,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  helperText,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Kamp kartı (kompakt zil ikonu) veya kamp detay sayfası (tam genişlik düğme)
/// için "Takip Et" kontrolü.
class CampFollowButton extends StatelessWidget {
  const CampFollowButton({
    super.key,
    required this.camp,
    this.compactIconOnly = false,
  });

  final KampAlani camp;
  final bool compactIconOnly;

  Future<void> _onToggle(BuildContext context) async {
    final result = await FacilityFollowStore.instance.toggleCamp(camp);
    if (!context.mounted) return;
    final name = camp.ad.trim().isEmpty ? 'Kamp alanı' : camp.ad.trim();
    if (result == FollowToggleResult.followed) {
      unawaited(FacilityFollowNotifier.requestNotificationPermissionSafely());
    }
    _showToggleSnack(context, result: result, name: name);
  }

  @override
  Widget build(BuildContext context) {
    final id = FacilityFollowStore.campId(camp);
    return ValueListenableBuilder<Map<String, FollowedItem>>(
      valueListenable: FacilityFollowStore.instance.items,
      builder: (context, map, _) {
        final followed = map.containsKey(id);
        if (compactIconOnly) {
          return IconButton(
            onPressed: () => unawaited(_onToggle(context)),
            tooltip: followed ? 'Takipten çıkar' : 'Güncellemeleri takip et',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            padding: EdgeInsets.zero,
            icon: Icon(
              followed
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_none_rounded,
              color: followed
                  ? AppColors.primary
                  : AraUi.mutedTextOf(context),
              size: 21,
            ),
          );
        }

        final isDark = AppColors.isDark(context);
        return SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => unawaited(_onToggle(context)),
            icon: Icon(
              followed
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_none_rounded,
              size: 19,
            ),
            label: Text(
              followed
                  ? 'Takipte · Ücret & bilgi bildirimi açık'
                  : 'Takip et (Ücret & bilgi bildirimi)',
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: followed
                  ? Colors.white
                  : AppColors.primary,
              backgroundColor: followed
                  ? AppColors.primary
                  : AppColors.primary.withValues(alpha: isDark ? 0.14 : 0.06),
              side: BorderSide(
                color: followed
                    ? AppColors.primary
                    : AppColors.primary.withValues(alpha: 0.3),
              ),
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
              ),
            ),
          ),
        );
      },
    );
  }
}

void _showToggleSnack(
  BuildContext context, {
  required FollowToggleResult result,
  required String name,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final message = switch (result) {
    FollowToggleResult.followed =>
      '$name takibe alındı. Güncelleme olduğunda haber vereceğiz.',
    FollowToggleResult.unfollowed => '$name takipten çıkarıldı.',
    FollowToggleResult.limitReached =>
      'En fazla ${FacilityFollowStore.maxFollowed} tesis veya kamp takip edebilirsiniz.',
  };
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 3),
      ),
    );
}
