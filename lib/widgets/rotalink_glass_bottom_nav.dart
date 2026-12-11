import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_strings.dart';
import '../onboarding/app_onboarding_controller.dart';
import '../theme/app_colors.dart';

enum RotalinkBottomNavItem { home, favorites, search, route, discover }

/// Tam genişlik alt gezinme çubuğu — banner ile hizalı, düz profesyonel görünüm.
class RotalinkGlassBottomNav extends StatelessWidget {
  const RotalinkGlassBottomNav({
    super.key,
    required this.selected,
    required this.onHome,
    required this.onFavorites,
    required this.onSearch,
    required this.onRoutePlan,
    required this.onDiscover,
    this.navTargetKeys = const {},
    this.favoritesHasBadge = false,
  });

  final RotalinkBottomNavItem selected;
  final VoidCallback onHome;
  final VoidCallback onFavorites;
  final VoidCallback onSearch;
  final VoidCallback onRoutePlan;
  final VoidCallback onDiscover;
  final Map<OnboardingTarget, GlobalKey> navTargetKeys;
  final bool favoritesHasBadge;

  static const _barHeight = 64.0;
  static const _iconSize = 24.0;

  /// Material 3 [NavigationBar] etiket boyutu (12sp).
  static const _labelFontSize = 12.0;

  /// Alt menü + sistem gezinme çubuğu için sheet/liste alt boşluğu.
  static double totalHeight(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return _barHeight + bottomInset;
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceOf(context),
      elevation: 12,
      shadowColor: Colors.black.withValues(
        alpha: AppColors.isDark(context) ? 0.4 : 0.14,
      ),
      child: SafeArea(
        top: false,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surfaceOf(context),
            border: Border(
              top: BorderSide(
                color: AppColors.primary.withValues(alpha: 0.22),
                width: 1,
              ),
            ),
          ),
          child: SizedBox(
            height: _barHeight,
            child: Row(
              children: [
                _NavSlot(
                  selected: selected == RotalinkBottomNavItem.home,
                  icon: Icons.home_rounded,
                  label: AppStrings.bottomHome,
                  onTap: onHome,
                ),
                _NavSlot(
                  selected: selected == RotalinkBottomNavItem.favorites,
                  icon: Icons.favorite_rounded,
                  label: AppStrings.bottomFavorites,
                  onTap: onFavorites,
                  anchorKey: navTargetKeys[OnboardingTarget.navFavorites],
                  showBadge: favoritesHasBadge,
                ),
                _NavSlot(
                  selected: selected == RotalinkBottomNavItem.search,
                  icon: Icons.search_rounded,
                  label: AppStrings.bottomSearch,
                  onTap: onSearch,
                  anchorKey: navTargetKeys[OnboardingTarget.navSearch],
                ),
                _NavSlot(
                  selected: selected == RotalinkBottomNavItem.route,
                  icon: Icons.map_rounded,
                  label: 'Harita',
                  onTap: onRoutePlan,
                  anchorKey: navTargetKeys[OnboardingTarget.navRoute],
                ),
                _NavSlot(
                  selected: selected == RotalinkBottomNavItem.discover,
                  icon: Icons.explore_rounded,
                  label: AppStrings.bottomExplore,
                  onTap: onDiscover,
                  anchorKey: navTargetKeys[OnboardingTarget.navDiscover],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavSlot extends StatelessWidget {
  const _NavSlot({
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
    this.anchorKey,
    this.showBadge = false,
  });

  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final GlobalKey? anchorKey;
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : AppColors.textMutedOf(context);

    return Expanded(
      child: KeyedSubtree(
        key: anchorKey,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              onTap();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
              margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.primarySoftOf(context)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(
                        icon,
                        color: color,
                        size: RotalinkGlassBottomNav._iconSize,
                      ),
                      if (showBadge)
                        Positioned(
                          right: -3,
                          top: -2,
                          child: Container(
                            width: 8.5,
                            height: 8.5,
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.surfaceOf(context),
                                width: 1.4,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: color,
                      fontSize: RotalinkGlassBottomNav._labelFontSize,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      height: 1.15,
                      letterSpacing: 0.15,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
