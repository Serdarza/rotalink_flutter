import 'dart:async';

import 'package:flutter/material.dart';

import '../models/misafirhane.dart';
import '../services/facility_stay_tag_service.dart';
import '../theme/app_colors.dart';

/// Tesis detay ekranında yalnızca en çok oy alan ilk 3 kalış etiketini ve
/// tek dokunuşlu "+ Kaldım" düğmesini gösteren sade, kompakt kart.
class FacilityStayTagsCard extends StatefulWidget {
  const FacilityStayTagsCard({super.key, required this.facility});

  final Misafirhane facility;

  @override
  State<FacilityStayTagsCard> createState() => _FacilityStayTagsCardState();
}

class _FacilityStayTagsCardState extends State<FacilityStayTagsCard> {
  @override
  void initState() {
    super.initState();
    unawaited(FacilityStayTagService.instance.loadForFacility(widget.facility));
  }

  @override
  void didUpdateWidget(covariant FacilityStayTagsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.facility.stableFacilityId !=
        widget.facility.stableFacilityId) {
      unawaited(
        FacilityStayTagService.instance.loadForFacility(widget.facility),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    return ValueListenableBuilder<int>(
      valueListenable: FacilityStayTagService.instance.changes,
      builder: (context, _, _) {
        final snapshot = FacilityStayTagService.instance.cachedSnapshot(
          widget.facility,
        );
        final topTags = snapshot.topTags(limit: 3);
        final votedCount = snapshot.userVoted.length;
        final isFull = votedCount >= StayTagOption.maxSelectionsPerFacility;

        final ctaLabel = votedCount == 0
            ? '+ Kaldım'
            : isFull
            ? 'Katkın ✓'
            : 'Ekle ($votedCount/${StayTagOption.maxSelectionsPerFacility})';

        return DecoratedBox(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF132429) : const Color(0xFFF1F8FA),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: isDark ? 0.35 : 0.24),
            ),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.045),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: AppColors.primarySoftOf(context),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        Icons.bolt_rounded,
                        size: 17,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Misafir deneyimi',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textStrongOf(context),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: votedCount == 0
                          ? AppColors.primary
                          : AppColors.primarySoftOf(context),
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        onTap: () => unawaited(
                          showStayTagVoteSheet(context, widget.facility),
                        ),
                        borderRadius: BorderRadius.circular(20),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5.5,
                          ),
                          child: Text(
                            ctaLabel,
                            style: TextStyle(
                              color: votedCount == 0
                                  ? Colors.white
                                  : AppColors.primary,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (topTags.isEmpty)
                  Text(
                    'Burada kaldınız mı? Yazı yazmadan 5 saniyede deneyim paylaşın.',
                    style: TextStyle(
                      color: AppColors.textMutedOf(context),
                      fontSize: 12,
                      height: 1.3,
                    ),
                  )
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final item in topTags)
                        _TagSummaryPill(
                          tag: item.tag,
                          count: item.count,
                          votedByMe: snapshot.userVoted.contains(item.tag.id),
                        ),
                      if (snapshot.nonZeroTagCount > 3)
                        InkWell(
                          onTap: () => unawaited(
                            showStayTagVoteSheet(context, widget.facility),
                          ),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceOf(context),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: AppColors.borderOf(context),
                              ),
                            ),
                            child: Text(
                              '+${snapshot.nonZeroTagCount - 3} diğer',
                              style: TextStyle(
                                color: AppColors.textMutedOf(context),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TagSummaryPill extends StatelessWidget {
  const _TagSummaryPill({
    required this.tag,
    required this.count,
    required this.votedByMe,
  });

  final StayTagOption tag;
  final int count;
  final bool votedByMe;

  @override
  Widget build(BuildContext context) {
    final bg = votedByMe
        ? AppColors.primarySoftOf(context)
        : AppColors.surfaceOf(context);
    final border = votedByMe
        ? AppColors.primary.withValues(alpha: 0.45)
        : AppColors.borderOf(context);
    final fg = votedByMe ? AppColors.primary : AppColors.textStrongOf(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            tag.icon,
            size: 13.5,
            color: votedByMe ? AppColors.primary : AppColors.textMutedOf(context),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              '${tag.label} · $count',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 5 saniyelik tek dokunuşlu etiket seçim penceresi.
Future<void> showStayTagVoteSheet(
  BuildContext context,
  Misafirhane facility,
) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _StayTagVoteSheet(facility: facility),
  );
}

class _StayTagVoteSheet extends StatefulWidget {
  const _StayTagVoteSheet({required this.facility});

  final Misafirhane facility;

  @override
  State<_StayTagVoteSheet> createState() => _StayTagVoteSheetState();
}

class _StayTagVoteSheetState extends State<_StayTagVoteSheet> {
  final Set<String> _pendingNew = <String>{};
  bool _submitting = false;
  String? _limitWarning;

  void _toggleTag(StayTagOption tag, Set<String> alreadyVoted) {
    if (alreadyVoted.contains(tag.id) || _submitting) return;
    setState(() {
      _limitWarning = null;
      if (_pendingNew.contains(tag.id)) {
        _pendingNew.remove(tag.id);
        return;
      }
      final total = alreadyVoted.length + _pendingNew.length;
      if (total >= StayTagOption.maxSelectionsPerFacility) {
        _limitWarning =
            'Bir tesis için en fazla ${StayTagOption.maxSelectionsPerFacility} etiket seçebilirsiniz.';
        return;
      }
      _pendingNew.add(tag.id);
    });
  }

  Future<void> _submit() async {
    if (_pendingNew.isEmpty || _submitting) return;
    setState(() => _submitting = true);
    await FacilityStayTagService.instance.submitNewTags(
      widget.facility,
      Set<String>.from(_pendingNew),
    );
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop();
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Deneyiminiz paylaşıldı, teşekkürler!'),
          duration: Duration(seconds: 3),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = FacilityStayTagService.instance.cachedSnapshot(
      widget.facility,
    );
    final alreadyVoted = snapshot.userVoted;
    final totalSelected = alreadyVoted.length + _pendingNew.length;
    final isFullInitially =
        alreadyVoted.length >= StayTagOption.maxSelectionsPerFacility;
    final name = widget.facility.isim.trim().isEmpty
        ? 'Tesis'
        : widget.facility.isim.trim();

    return Material(
      color: AppColors.surfaceOf(context),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.borderOf(context),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Burada kaldınız mı?',
                        style: TextStyle(
                          color: AppColors.textStrongOf(context),
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$name · Yazı yazmadan en fazla ${StayTagOption.maxSelectionsPerFacility} etiket seçin',
                        style: TextStyle(
                          color: AppColors.textMutedOf(context),
                          fontSize: 12.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoftOf(context),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$totalSelected / ${StayTagOption.maxSelectionsPerFacility}',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tag in StayTagOption.all)
                  _SelectableTagChip(
                    tag: tag,
                    count: snapshot.counts[tag.id] ?? 0,
                    alreadyVoted: alreadyVoted.contains(tag.id),
                    pendingSelected: _pendingNew.contains(tag.id),
                    onTap: () => _toggleTag(tag, alreadyVoted),
                  ),
              ],
            ),
            if (_limitWarning != null) ...[
              const SizedBox(height: 10),
              Text(
                _limitWarning!,
                style: const TextStyle(
                  color: Color(0xFFE65100),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            if (isFullInitially) ...[
              const SizedBox(height: 12),
              Text(
                'Bu tesis için ${StayTagOption.maxSelectionsPerFacility} etiket katkınızı tamamladınız.',
                style: TextStyle(
                  color: AppColors.textMutedOf(context),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                child: const Text('Tamam'),
              ),
            ] else ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _submitting
                          ? null
                          : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const Text('Vazgeç'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _pendingNew.isEmpty || _submitting
                          ? null
                          : () => unawaited(_submit()),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const Text(
                        'Deneyimi Paylaş',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SelectableTagChip extends StatelessWidget {
  const _SelectableTagChip({
    required this.tag,
    required this.count,
    required this.alreadyVoted,
    required this.pendingSelected,
    required this.onTap,
  });

  final StayTagOption tag;
  final int count;
  final bool alreadyVoted;
  final bool pendingSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final active = alreadyVoted || pendingSelected;
    final bg = pendingSelected
        ? AppColors.primary
        : alreadyVoted
        ? AppColors.primarySoftOf(context)
        : AppColors.fieldFillOf(context);
    final fg = pendingSelected
        ? Colors.white
        : alreadyVoted
        ? AppColors.primary
        : AppColors.textStrongOf(context);
    final border = active
        ? AppColors.primary.withValues(alpha: pendingSelected ? 1 : 0.45)
        : AppColors.borderOf(context);

    final text = count > 0 ? '${tag.label} · $count' : tag.label;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: alreadyVoted ? null : onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                alreadyVoted ? Icons.check_rounded : tag.icon,
                size: 16,
                color: fg,
              ),
              const SizedBox(width: 6),
              Text(
                text,
                style: TextStyle(
                  color: fg,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
