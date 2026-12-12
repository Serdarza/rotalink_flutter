import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/store_links.dart';
import '../l10n/app_strings.dart';
import '../models/campaign.dart';
import '../services/view_counter_service.dart';
import '../theme/app_colors.dart';
import '../utils/action_link_parser.dart';
import '../widgets/view_count_label.dart';

/// Kotlin [CampaignDetailActivity].
class CampaignDetailScreen extends StatefulWidget {
  const CampaignDetailScreen({super.key, required this.campaign});

  final Campaign campaign;

  @override
  State<CampaignDetailScreen> createState() => _CampaignDetailScreenState();
}

class _CampaignDetailScreenState extends State<CampaignDetailScreen> {
  Campaign get campaign => widget.campaign;

  String get _dateText {
    final d = campaign.createdAt;
    if (d == null) return 'Tarih: -';
    final fmt = DateFormat('dd.MM.yyyy');
    return 'Tarih: ${fmt.format(d)}';
  }

  Future<void> _openLink(ParsedActionLink? actionLink) async {
    if (actionLink == null) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Bağlantı açılamadı.')));
      }
      return;
    }
    final ok = await launchUrl(
      actionLink.uri,
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            actionLink.kind == ActionLinkKind.phone
                ? 'Arama ekranı açılamadı.'
                : 'Bağlantı açılamadı.',
          ),
        ),
      );
    }
  }

  Future<void> _share() async {
    await Share.share(
      StoreLinks.shareMessage(campaign.title.trim(), [campaign.summary.trim()]),
      subject: campaign.title.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomPad =
        20 +
        MediaQuery.viewPaddingOf(context).bottom +
        MediaQuery.viewInsetsOf(context).bottom;
    final viewId = ViewCounterService.keyFor(
      ViewCategory.kampanya,
      '',
      campaign.id.trim().isNotEmpty ? campaign.id : campaign.title,
    );
    final actionLink = ActionLinkParser.parse(campaign.linkUrl);

    return ViewRecorder(
      viewId: viewId,
      child: Scaffold(
        backgroundColor: AppColors.backgroundMain,
        appBar: AppBar(title: const Text('Kampanya')),
        body: SafeArea(
          top: false,
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, 20, 20, bottomPad),
            children: [
              Text(
                campaign.title,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textStrongOf(context),
                ),
              ),
              if (campaign.organization.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  campaign.organization,
                  style: const TextStyle(
                    fontSize: 15,
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                _dateText,
                style: TextStyle(
                  color: AppColors.textMutedOf(context),
                  fontSize: 13,
                ),
              ),
              ViewCountLabel(viewId: viewId, minCount: 10, topPadding: 6),
              const SizedBox(height: 16),
            Text(
              campaign.summary,
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                color: AppColors.textStrongOf(context),
              ),
            ),
            if (campaign.tags.isNotEmpty) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: campaign.tags
                    .where((t) => t.trim().isNotEmpty)
                    .map((t) => Chip(label: Text(t.trim())))
                    .toList(),
              ),
            ],
            const SizedBox(height: 28),
            if (actionLink != null) ...[
              _buildCampaignActionButton(actionLink),
              const SizedBox(height: 6),
              if (!campaign.isRotalinkPromotion &&
                  actionLink.kind == ActionLinkKind.web)
                const Text(
                  'Bu bağlantı üçüncü taraf bir kaynağa aittir. '
                  'Rotalink bu kurumla bağlantılı değildir.',
                  style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFF9E9E9E),
                    height: 1.4,
                  ),
                ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _share,
              icon: const Icon(Icons.share),
              label: const Text(AppStrings.share),
            ),
          ],
        ),
      ),
    ),
    );
  }

  Widget _buildCampaignActionButton(ParsedActionLink actionLink) {
    final (bg, icon, label) = switch (actionLink.kind) {
      ActionLinkKind.phone => (
        const Color(0xFF1E8E3E),
        Icons.call_rounded,
        'Hemen Ara (${actionLink.displayLabel})',
      ),
      ActionLinkKind.email => (
        const Color(0xFFE65100),
        Icons.mail_outline_rounded,
        campaign.isRotalinkPromotion
            ? 'E-posta ile iletişime geç'
            : 'E-posta Gönder (${actionLink.displayLabel})',
      ),
      ActionLinkKind.web => (
        const Color(0xFFE65100),
        Icons.open_in_new,
        campaign.isRotalinkPromotion
            ? 'E-posta ile iletişime geç'
            : AppStrings.campaignOpenLink,
      ),
    };

    return FilledButton.icon(
      onPressed: () => _openLink(actionLink),
      icon: Icon(icon),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: AppColors.white,
        elevation: 2,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
      ),
    );
  }
}
