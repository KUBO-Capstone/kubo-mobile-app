import 'package:flutter/material.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/kubo_pressable.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_svg_icon.dart';
import '../../../shared/widgets/kubo_image.dart';
import '../../../shared/widgets/kubo_photo_viewer.dart';
import '../../../shared/data/profile_records.dart';
import '../../../shared/data/profile_service.dart';
import '../../../shared/widgets/kubo_star_rating.dart';

/// Profile header card that sits on top of the profile content.
class ProfileHeaderCard extends StatelessWidget {
  const ProfileHeaderCard({
    super.key,
    required this.profile,
    required this.isOwnProfile,
    required this.onEditProfile,
    required this.onShare,
    required this.onSettings,
    required this.onFollow,
    required this.onMessage,
    required this.onChangePhoto,
    this.onRatingTap,
    this.onFollowingTap,
    this.onFollowersTap,
    this.onListingsTap,
    this.isFollowing = false,
    this.isFollowBusy = false,
  });

  /// Whether the viewer already follows this profile; the Follow button
  /// then reads "Following" and unfollows.
  final bool isFollowing;

  /// A follow or unfollow is in flight; the button waits for it.
  final bool isFollowBusy;

  /// Jumps to the Reviews tab from the rating line.
  final VoidCallback? onRatingTap;

  /// The numbers under the name: open the Following and Followers lists,
  /// and jump to the Listings tab.
  final VoidCallback? onFollowingTap;
  final VoidCallback? onFollowersTap;
  final VoidCallback? onListingsTap;

  /// Shared profile record shown in the header.
  final SyntheticProfileRecord profile;

  /// Whether the header should render owner-specific actions.
  final bool isOwnProfile;

  /// Opens the edit profile flow.
  final VoidCallback onEditProfile;

  /// Opens the share action.
  final VoidCallback onShare;

  /// Opens settings for the profile owner.
  final VoidCallback onSettings;

  /// Follows the visitor profile.
  final VoidCallback onFollow;

  /// Sends a message to the visitor profile.
  final VoidCallback onMessage;
  final VoidCallback onChangePhoto;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              if (isOwnProfile)
                _HeaderActionButton(
                  label: tr('Edit Profile'),
                  icon: Icons.edit_outlined,
                  onTap: onEditProfile,
                )
              else
                _HeaderActionButton(
                  label: isFollowing ? tr('Following') : tr('Follow'),
                  icon: isFollowing ? Icons.check : null,
                  highlighted: isFollowing,
                  onTap: isFollowBusy ? null : onFollow,
                ),
              const Spacer(),
              if (isOwnProfile) ...[
                _CircularIconButton(icon: Icons.share_outlined, onTap: onShare),
                const SizedBox(width: 8),
                _CircularIconButton(
                  icon: Icons.settings_outlined,
                  onTap: onSettings,
                ),
              ] else
                _HeaderActionButton(label: tr('Message'), onTap: onMessage),
            ],
          ),
          _ProfileAvatar(
            photoUrl: profile.photoUrl,
            name: profile.displayName,
            isOwnProfile: isOwnProfile,
            onChangePhoto: onChangePhoto,
          ),
          const SizedBox(height: 10),
          Text(
            profile.displayName,
            style: const TextStyle(
              color: AppColors.black,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (profile.username.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              profile.username,
              style: const TextStyle(
                color: AppColors.black,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 8),
          KuboRatingLine(
            average: profile.reviewCount == 0 ? null : profile.reviewScore,
            count: profile.reviewCount,
            onTap: onRatingTap,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              Flexible(
                child: _ProfileStatValue(
                  value: profile.followingCount.toString(),
                  label: tr('Following'),
                  onTap: onFollowingTap,
                ),
              ),
              Flexible(
                child: _ProfileStatValue(
                  value: profile.followersCount.toString(),
                  label: tr('Followers'),
                  onTap: onFollowersTap,
                ),
              ),
              Flexible(
                child: _ProfileStatValue(
                  value: profile.listingCount.toString(),
                  label: tr('Listings'),
                  onTap: onListingsTap,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The profile photo. Tapping it opens the photo full screen, as on any
/// social app; on your own profile it first asks whether to view or change
/// it, and without a photo it goes straight to changing it.
class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({
    required this.photoUrl,
    required this.name,
    required this.isOwnProfile,
    required this.onChangePhoto,
  });

  static const double _size = 104;

  final String photoUrl;
  final String name;
  final bool isOwnProfile;
  final VoidCallback onChangePhoto;

  void _viewPhoto(BuildContext context, String url, Object heroTag) {
    final decodeWidth = kuboDecodeWidthFor(context, width: _size, height: _size);
    KuboPhotoViewer.open(
      context,
      photos: <String>[url],
      heroTagFor: (_) => heroTag,
      placeholderFor: (_) => kuboImageProvider(url, decodeWidth: decodeWidth),
    );
  }

  Future<void> _chooseOwnPhotoAction(BuildContext context, String url, Object heroTag) async {
    final view = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.white,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: Text(tr('View Profile Photo')),
              onTap: () => Navigator.of(sheetContext).pop(true),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(tr('Change Profile Photo')),
              onTap: () => Navigator.of(sheetContext).pop(false),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (view == null || !context.mounted) return;
    if (view) {
      _viewPhoto(context, url, heroTag);
    } else {
      onChangePhoto();
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = photoUrl.isEmpty ? '' : resolveProfilePhotoUrl(photoUrl);
    final hasPhoto = url.isNotEmpty;
    final heroTag = ('profile-photo', url);

    final avatar = Container(
      width: _size,
      height: _size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Color(0xFFF3F3F3),
      ),
      child: !hasPhoto
          ? const Center(child: AppSvgIcon(assetPath: AppIcons.circleUserProfile, size: 76, color: AppColors.black))
          : Hero(
              tag: heroTag,
              child: ClipOval(
                child: KuboImage(
                  url,
                  width: _size,
                  height: _size,
                  errorIcon: Icons.person_outline,
                  backgroundColor: const Color(0xFFF3F3F3),
                ),
              ),
            ),
    );

    final VoidCallback? onTap;
    if (isOwnProfile) {
      onTap = hasPhoto ? () => _chooseOwnPhotoAction(context, url, heroTag) : onChangePhoto;
    } else {
      onTap = hasPhoto ? () => _viewPhoto(context, url, heroTag) : null;
    }
    if (onTap == null) return avatar;
    return Semantics(
      button: true,
      label: isOwnProfile ? tr('Your profile photo') : tr('Profile photo of {name}', {'name': name}),
      onTap: onTap,
      excludeSemantics: true,
      child: KuboPressable(onTap: onTap, child: avatar),
    );
  }
}

class _ProfileStatValue extends StatelessWidget {
  const _ProfileStatValue({required this.value, required this.label, this.onTap});

  final String value;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Three side by side: a long count or large text shrinks to its share.
    final column = FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              color: AppColors.black,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(color: AppColors.gray, fontSize: 14),
          ),
        ],
      ),
    );
    if (onTap == null) return column;
    return Semantics(
      button: true,
      label: '$value $label',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: column,
        ),
      ),
    );
  }
}

class _HeaderActionButton extends StatelessWidget {
  const _HeaderActionButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.highlighted = false,
  });

  final String label;
  final IconData? icon;

  /// Null while the action is in flight.
  final VoidCallback? onTap;

  /// Drawn in the brand green: the state the button names is on ("Following").
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final color = highlighted ? AppColors.green : AppColors.gray;
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        // Keeps its colour while a request is in flight instead of greying out.
        disabledForegroundColor: color,
        side: BorderSide(color: highlighted ? AppColors.green : AppColors.border),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 16), const SizedBox(width: 8)],
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}

class _CircularIconButton extends StatelessWidget {
  const _CircularIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: onTap,
      radius: 20,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.border),
        ),
        child: Center(child: Icon(icon, size: 18, color: AppColors.gray)),
      ),
    );
  }
}
