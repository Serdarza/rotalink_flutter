import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/misafirhane.dart';
import '../providers/facility_filter_provider.dart';
import '../theme/app_colors.dart';
import '../utils/il_ilce.dart';

/// Konaklama sonuçlarının üstündeki il → ilçe filtresi ve sonuç sayısı.
///
/// İl seçilmeden ilçe seçimi kapalıdır; ilçe listesi yalnız seçili ilin resmi
/// ilçelerini gösterir.
class FacilityLocationFilterBar extends ConsumerWidget {
  const FacilityLocationFilterBar({
    super.key,
    required this.allFacilities,
    this.onSelectIl,
    this.districtOnly = false,
  });

  /// İl seçici sayıları için tüm tesisler.
  final List<Misafirhane> allFacilities;

  /// İl seçilince yeni arama başlatır; null ise il düğmesi gizlenir.
  final ValueChanged<String>? onSelectIl;
  final bool districtOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(searchPanelLocationSummaryProvider);
    final selection = ref.watch(facilityIlceFilterProvider);
    final count = ref.watch(filteredTesisListProvider).length;
    final il = summary.il;
    final ilce =
        il != null && selection != null && IlIlce.sameIl(selection.il, il)
        ? selection.ilce
        : null;

    final title = il == null ? 'Birden çok il' : IlIlce.label(il, ilce ?? '');

    if (districtOnly) {
      final district = _FilterPill(
        label: 'İlçe',
        value: ilce ?? 'Tüm ilçeler',
        active: ilce != null,
        onTap: il == null
            ? null
            : () => _pickIlce(context, ref, il, summary, ilce),
      );
      if (onSelectIl == null) return district;
      return Row(
        children: [
          Expanded(
            child: _FilterPill(
              label: 'İl',
              value: il ?? 'Tüm iller',
              active: il != null,
              onTap: () => _pickIl(context, il),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: district),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        border: Border(bottom: BorderSide(color: AppColors.borderOf(context))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.place_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textStrongOf(context),
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  '$count tesis',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (onSelectIl != null) ...[
                Expanded(
                  child: _FilterPill(
                    label: 'İl',
                    value: il ?? 'İl seç',
                    onTap: () => _pickIl(context, il),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: _FilterPill(
                  label: 'İlçe',
                  value: il == null ? 'Önce il seçin' : (ilce ?? 'Tüm ilçeler'),
                  active: ilce != null,
                  onTap: il == null
                      ? null
                      : () => _pickIlce(context, ref, il, summary, ilce),
                  onClear: ilce == null
                      ? null
                      : () =>
                            ref
                                    .read(facilityIlceFilterProvider.notifier)
                                    .state =
                                null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickIl(BuildContext context, String? current) async {
    final counts = <String, int>{};
    for (final m in allFacilities) {
      final il = IlIlce.canonicalIl(m.il) ?? m.il.trim();
      if (il.isEmpty) continue;
      counts[il] = (counts[il] ?? 0) + 1;
    }
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _LocationPickerSheet(
        title: 'İl seç',
        searchHint: 'İl ara',
        allLabel: null,
        allCount: 0,
        counts: counts,
        selected: current,
      ),
    );
    if (picked != null && picked.isNotEmpty && picked != current) {
      onSelectIl?.call(picked);
    }
  }

  Future<void> _pickIlce(
    BuildContext context,
    WidgetRef ref,
    String il,
    FacilityLocationSummary summary,
    String? current,
  ) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _LocationPickerSheet(
        title: '$il ilçeleri',
        searchHint: 'İlçe ara',
        allLabel: 'Tüm ilçeler',
        allCount: summary.total,
        counts: summary.ilceCounts,
        selected: current ?? '',
      ),
    );
    if (picked == null) return;
    ref.read(facilityIlceFilterProvider.notifier).state = picked.isEmpty
        ? null
        : IlceSelection(il: il, ilce: picked);
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.value,
    this.onTap,
    this.onClear,
    this.active = false,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;
  final VoidCallback? onClear;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final fg = !enabled
        ? AppColors.textMutedOf(context)
        : (active ? AppColors.primary : AppColors.textStrongOf(context));
    return Material(
      color: active
          ? AppColors.primary.withValues(alpha: 0.08)
          : AppColors.fieldFillOf(context),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.only(left: 12, right: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active
                  ? AppColors.primary.withValues(alpha: 0.5)
                  : const Color(0xFFE1E8EA),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: AppColors.textMutedOf(context),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (onClear != null)
                IconButton(
                  tooltip: 'İlçe filtresini kaldır',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  color: AppColors.primary,
                  onPressed: onClear,
                )
              else
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(Icons.expand_more_rounded, size: 20, color: fg),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Gezi / sosyal tesis listelerinde ilçesi adresten çıkarılamayan kayıtlar.
const String kIlceUnknown = '\u0000belirsiz';
const String kIlceUnknownLabel = 'İlçesi belirsiz';

/// Gezi ve sosyal tesis sekmelerinin il → ilçe çubuğu.
///
/// [ilce] null → tüm ilçeler; [kIlceUnknown] → ilçesi belirsiz kayıtlar.
class ListLocationFilterBar extends StatelessWidget {
  const ListLocationFilterBar({
    super.key,
    this.compact = false,
    required this.il,
    required this.ilce,
    required this.count,
    required this.noun,
    required this.total,
    required this.ilceCounts,
    required this.unknownCount,
    required this.ilCounts,
    required this.onSelectIlce,
    this.onSelectIl,
    this.showIlce = true,
  });

  final bool compact;
  final bool showIlce;
  final String? il;
  final String? ilce;
  final int count;
  final String noun;
  final int total;
  final Map<String, int> ilceCounts;
  final int unknownCount;
  final Map<String, int> ilCounts;
  final ValueChanged<String?> onSelectIlce;
  final ValueChanged<String>? onSelectIl;

  @override
  Widget build(BuildContext context) {
    final il = this.il;
    final ilceLabel = ilce == kIlceUnknown ? kIlceUnknownLabel : ilce;
    final title = il == null
        ? 'Birden çok il'
        : ilce == kIlceUnknown
        ? '$il · $kIlceUnknownLabel'
        : IlIlce.label(il, ilce ?? '');
    if (compact) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
        child: Row(
          children: [
            if (onSelectIl != null) ...[
              SizedBox(
                width: 140,
                child: _FilterPill(
                  label: 'İl',
                  value: il ?? 'İl seç',
                  onTap: () => _pickIl(context),
                ),
              ),
              if (showIlce) const SizedBox(width: 8),
            ],
            if (showIlce)
              SizedBox(
                width: 165,
                child: _FilterPill(
                  label: 'İlçe',
                  value: ilceLabel ?? 'Tüm ilçeler',
                  active: ilce != null,
                  onTap: il == null ? null : () => _pickIlce(context, il),
                  onClear: ilce == null ? null : () => onSelectIlce(null),
                ),
              ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        border: Border(bottom: BorderSide(color: AppColors.borderOf(context))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.place_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textStrongOf(context),
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  '$count $noun',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (onSelectIl != null) ...[
                Expanded(
                  child: _FilterPill(
                    label: 'İl',
                    value: il ?? 'İl seç',
                    onTap: () => _pickIl(context),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: _FilterPill(
                  label: 'İlçe',
                  value: il == null
                      ? 'Önce il seçin'
                      : (ilceLabel ?? 'Tüm ilçeler'),
                  active: ilce != null,
                  onTap: il == null ? null : () => _pickIlce(context, il),
                  onClear: ilce == null ? null : () => onSelectIlce(null),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickIl(BuildContext context) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _LocationPickerSheet(
        title: 'İl seç',
        searchHint: 'İl ara',
        allLabel: null,
        allCount: 0,
        counts: ilCounts,
        selected: il,
        noun: noun,
      ),
    );
    if (picked != null && picked.isNotEmpty && picked != il) {
      onSelectIl?.call(picked);
    }
  }

  Future<void> _pickIlce(BuildContext context, String il) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _LocationPickerSheet(
        title: '$il ilçeleri',
        searchHint: 'İlçe ara',
        allLabel: 'Tüm ilçeler',
        allCount: total,
        counts: ilceCounts,
        selected: ilce ?? '',
        noun: noun,
        extraLabel: unknownCount > 0 ? kIlceUnknownLabel : null,
        extraValue: kIlceUnknown,
        extraCount: unknownCount,
      ),
    );
    if (picked == null) return;
    onSelectIlce(picked.isEmpty ? null : picked);
  }
}

/// Aramalı il / ilçe seçim listesi. Boş string → "Tüm …" seçeneği.
class _LocationPickerSheet extends StatefulWidget {
  const _LocationPickerSheet({
    required this.title,
    required this.searchHint,
    required this.allLabel,
    required this.allCount,
    required this.counts,
    required this.selected,
    this.noun = 'tesis',
    this.extraLabel,
    this.extraValue = '',
    this.extraCount = 0,
  });

  final String title;
  final String searchHint;
  final String? allLabel;
  final int allCount;
  final Map<String, int> counts;
  final String? selected;
  final String noun;

  /// Listenin sonunda ayrı seçenek (ör. "İlçesi belirsiz"); null → gösterilmez.
  final String? extraLabel;
  final String extraValue;
  final int extraCount;

  @override
  State<_LocationPickerSheet> createState() => _LocationPickerSheetState();
}

class _LocationPickerSheetState extends State<_LocationPickerSheet> {
  final _query = TextEditingController();
  late final List<String> _names = widget.counts.keys.toList()
    ..sort((a, b) => IlIlce.key(a).compareTo(IlIlce.key(b)));

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = IlIlce.key(_query.text);
    final names = q.isEmpty
        ? _names
        : _names.where((n) => IlIlce.key(n).contains(q)).toList();
    final showAll = widget.allLabel != null && q.isEmpty;
    final showExtra = widget.extraLabel != null && q.isEmpty;
    final height = MediaQuery.sizeOf(context).height * 0.75;

    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              widget.title,
              style: TextStyle(
                color: AppColors.textStrongOf(context),
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _query,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              cursorColor: AppColors.primary,
              style: TextStyle(color: AppColors.searchTextOf(context)),
              decoration: InputDecoration(
                hintText: widget.searchHint,
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
                filled: true,
                fillColor: AppColors.fieldFillOf(context),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(
            child: names.isEmpty && !showAll
                ? Center(
                    child: Text(
                      'Eşleşen sonuç yok',
                      style: TextStyle(color: AppColors.textMutedOf(context)),
                    ),
                  )
                : ListView.builder(
                    itemCount:
                        names.length + (showAll ? 1 : 0) + (showExtra ? 1 : 0),
                    itemBuilder: (context, i) {
                      if (showAll && i == 0) {
                        return _row(
                          context,
                          name: widget.allLabel!,
                          value: '',
                          count: widget.allCount,
                          emphasized: true,
                        );
                      }
                      if (showExtra && i == names.length + (showAll ? 1 : 0)) {
                        return _row(
                          context,
                          name: widget.extraLabel!,
                          value: widget.extraValue,
                          count: widget.extraCount,
                        );
                      }
                      final n = names[i - (showAll ? 1 : 0)];
                      return _row(
                        context,
                        name: n,
                        value: n,
                        count: widget.counts[n] ?? 0,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context, {
    required String name,
    required String value,
    required int count,
    bool emphasized = false,
  }) {
    final selected = widget.selected == value;
    final empty = count == 0 && !emphasized;
    return ListTile(
      selected: selected,
      selectedColor: AppColors.primary,
      title: Text(
        name,
        style: TextStyle(
          fontWeight: emphasized || selected
              ? FontWeight.w700
              : FontWeight.w500,
          color: empty && !selected ? const Color(0xFF8A9A9F) : null,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            empty ? 'Kayıt yok' : '$count ${widget.noun}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: empty
                  ? const Color(0xFFA5B3B7)
                  : AppColors.textMutedOf(context),
            ),
          ),
          if (selected) ...[
            const SizedBox(width: 8),
            const Icon(Icons.check_rounded, color: AppColors.primary, size: 20),
          ],
        ],
      ),
      onTap: () => Navigator.of(context).pop(value),
    );
  }
}
