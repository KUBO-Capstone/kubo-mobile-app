import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../core/constants/app_assets.dart';
import '../../core/constants/app_colors.dart';
import '../../core/widgets/app_svg_icon.dart';
import '../../features/login/services/auth_service.dart';
import '../../features/shell/providers/app_shell_controller.dart';
import '../../l10n/l10n.dart';
import '../data/profile_service.dart';
import 'kubo_hide_on_scroll.dart';
import 'kubo_image.dart';

/// The app's bottom bar: Home, Search, the "+" create action, Market, Profile.
class KuboBottomNavigationBar extends StatelessWidget {
  /// The bar under the shell's tabs.
  const KuboBottomNavigationBar({
    super.key,
    required AppTab this.currentTab,
    required ValueChanged<AppTab> this.onTabSelected,
    required VoidCallback this.onCreatePressed,
  });

  /// The same bar on a page pushed above the shell, such as another user's
  /// profile or search results. It highlights the tab the user came from, and
  /// a tap goes back down to the shell first, so Profile always opens the
  /// signed-in user's own profile.
  const KuboBottomNavigationBar.detached({super.key})
      : currentTab = null,
        onTabSelected = null,
        onCreatePressed = null;

  final AppTab? currentTab;
  final ValueChanged<AppTab>? onTabSelected;
  final VoidCallback? onCreatePressed;

  @override
  Widget build(BuildContext context) {
    final tab = currentTab;
    if (tab != null) {
      return _Bar(current: tab, onTabSelected: onTabSelected!, onCreatePressed: onCreatePressed!);
    }
    final shell = AppShellController.instance;
    return ListenableBuilder(
      listenable: shell,
      builder: (context, _) => _Bar(
        current: shell.current,
        onTabSelected: shell.goTo,
        onCreatePressed: () => shell.createListing(context),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.current, required this.onTabSelected, required this.onCreatePressed});

  final AppTab current;
  final ValueChanged<AppTab> onTabSelected;
  final VoidCallback onCreatePressed;

  void _select(AppTab tab) {
    HapticFeedback.selectionClick();
    onTabSelected(tab);
  }

  @override
  Widget build(BuildContext context) {
    // The bar has a fixed height; very large text would overflow it.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: _Overhang(
        bottomInset: MediaQuery.paddingOf(context).bottom,
        child: SafeArea(
          top: false,
          // Slides away while the page scrolls down and back on the way up;
          // the system gesture area under it stays clear either way.
          child: HideOnScroll(
            edge: HideOnScrollEdge.bottom,
            child: SizedBox(
              height: _barHeight + _overhang,
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  Positioned(left: 0, right: 0, bottom: 0, height: _barHeight, child: _tabs()),
                  Positioned(
                    top: _overhang - _rise,
                    child: _CenterAction(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        onCreatePressed();
                      },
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

  Widget _tabs() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _NavItem(
            label: tr('Home'),
            assetPath: AppIcons.home,
            isActive: current == AppTab.home,
            onTap: () => _select(AppTab.home),
          ),
          _NavItem(
            label: tr('Search'),
            assetPath: AppIcons.search,
            isActive: current == AppTab.search,
            onTap: () => _select(AppTab.search),
          ),
          // The "+" circle stands here, over the bar.
          const Expanded(child: SizedBox.shrink()),
          _NavItem(
            label: tr('Market'),
            assetPath: AppIcons.chartLine,
            isActive: current == AppTab.market,
            onTap: () => _select(AppTab.market),
          ),
          _NavItem(
            label: tr('Profile'),
            assetPath: AppIcons.user,
            isActive: current == AppTab.profile,
            onTap: () => _select(AppTab.profile),
            icon: _ProfileTabIcon(isActive: current == AppTab.profile),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.assetPath,
    required this.isActive,
    required this.onTap,
    this.icon,
  });

  final String label;
  final String assetPath;
  final bool isActive;
  final VoidCallback onTap;

  /// Replaces the SVG icon (the Profile tab shows the user's photo).
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    final color = isActive ? AppColors.green : AppColors.gray;

    return Expanded(
      child: Semantics(
        button: true,
        selected: isActive,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onTap,
          radius: 28,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon ?? AppSvgIcon(assetPath: assetPath, size: 22, color: color),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: isActive ? AppColors.green : Colors.transparent,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The signed-in user's photo in a ring, like the profile tab in most social
/// apps; the plain person icon until there is a photo.
class _ProfileTabIcon extends StatelessWidget {
  const _ProfileTabIcon({required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: AuthService.currentUserListenable,
      builder: (context, user, _) {
        final photo = resolveProfilePhotoUrl(user?['profile_photo_url']?.toString());
        if (photo.isEmpty) {
          return AppSvgIcon(
            assetPath: AppIcons.user,
            size: 22,
            color: isActive ? AppColors.green : AppColors.gray,
          );
        }
        return Container(
          width: 24,
          height: 24,
          padding: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: isActive ? AppColors.green : AppColors.border,
              width: isActive ? 2 : 1,
            ),
          ),
          child: ClipOval(child: KuboImage(photo, errorIcon: Icons.person)),
        );
      },
    );
  }
}

/// Height of the white bar itself.
const double _barHeight = 80;

/// How much of the "+" circle stands above the bar.
const double _rise = 20;

/// See-through strip above the bar that the circle stands in, with room for
/// its shadow. It lies over the page instead of taking space from it.
const double _overhang = _rise + 8;

/// The green "+" circle standing out of the top of the bar.
class _CenterAction extends StatelessWidget {
  const _CenterAction({required this.onTap});

  static const double size = 60;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Greyed out until the profile has a contact number and address.
    // Still tappable: the tap says what is missing.
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: AuthService.currentUserListenable,
      builder: (context, _, __) {
        final blocked = AuthService.missingProfileDetails.isNotEmpty;
        return Semantics(
          button: true,
          label: blocked ? tr('Create a listing, needs a complete profile') : tr('Create a listing'),
          onTap: onTap,
          excludeSemantics: true,
          child: SizedBox.square(
            dimension: size,
            child: Material(
              // Solid in both states, so the page does not show through.
              color: blocked ? const Color(0xFFB5B4B3) : AppColors.green,
              shape: const CircleBorder(side: BorderSide(color: AppColors.white, width: 4)),
              elevation: 4,
              shadowColor: Colors.black54,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: const Icon(Icons.add_rounded, size: 32, color: AppColors.white),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Lays the top [overhang] of [child] over whatever is above, rather than
/// counting it as height, and still takes taps there. A plain overflowing
/// child would be drawn but could not be tapped.
class _Overhang extends SingleChildRenderObjectWidget {
  const _Overhang({required this.bottomInset, required super.child});

  /// The system gesture area under the bar, which stays when the bar hides.
  final double bottomInset;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderOverhang(bottomInset);

  @override
  void updateRenderObject(BuildContext context, _RenderOverhang renderObject) => renderObject.bottomInset = bottomInset;
}

class _RenderOverhang extends RenderShiftedBox {
  _RenderOverhang(this._bottomInset) : super(null);

  double _bottomInset;
  set bottomInset(double value) {
    if (value == _bottomInset) return;
    _bottomInset = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child!;
    child.layout(constraints.copyWith(minHeight: 0, maxHeight: constraints.maxHeight + _overhang), parentUsesSize: true);
    // While the bar slides away its height shrinks, strip included.
    final shown = math.max(0.0, child.size.height - _bottomInset) / (_barHeight + _overhang);
    final above = _overhang * math.min(1.0, shown);
    size = constraints.constrain(Size(child.size.width, child.size.height - above));
    (child.parentData! as BoxParentData).offset = Offset(0, size.height - child.size.height);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    // Beside the circle the strip is empty: the tap goes to the page.
    if (!hitTestChildren(result, position: position)) return false;
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}
