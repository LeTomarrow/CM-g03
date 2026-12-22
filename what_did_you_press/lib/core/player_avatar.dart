import 'package:flutter/material.dart';
import 'package:what_did_you_press/core/app_theme.dart';
import 'package:what_did_you_press/core/player_profile.dart';

class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar(this.profile, {super.key, this.radius = 18});
  final PlayerProfile? profile;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final photo = profile?.photo;
    final fallback = Icon(
      Icons.person,
      size: radius * 1.4,
      color: AppColors.textPrimary,
    );
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.metalGrey,
      child: photo == null
          ? fallback
          : ClipOval(
              child: Image.memory(
                photo,
                width: radius * 2,
                height: radius * 2,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              ),
            ),
    );
  }
}
