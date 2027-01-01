import 'package:flutter/material.dart';

import '../services/subscription_service.dart';

/// A seller (or VIP) badge pill: icon + name on the badge's colour.
///
/// Used on the profile header and the seller page so both show the same
/// badges at the same size.
class SellerBadge extends StatelessWidget {
  const SellerBadge._({
    required this.label,
    required this.color,
    this.asset,
    this.icon,
  });

  /// Business documents verified by an admin (`verified_business`).
  const SellerBadge.premium()
    : this._(
        label: 'Premium Seller',
        color: const Color(0xFFFB8F24),
        asset: 'images/icons/premium_seller_white.png',
        icon: Icons.workspace_premium,
      );

  /// Essential, Pro or Elite plan.
  const SellerBadge.verified()
    : this._(
        label: 'Verified Seller',
        color: const Color(0xFF1E88E5),
        asset: 'images/icons/verified_seller_white.png',
        icon: Icons.verified,
      );

  /// Elite plan.
  const SellerBadge.elite()
    : this._(
        label: 'Elite',
        color: const Color(0xFF7C3AED),
        asset: 'images/icons/vip_white.png',
        icon: Icons.diamond_outlined,
      );

  /// `users.role = 'vip'` — shown for any user, seller or not.
  const SellerBadge.vip()
    : this._(
        label: 'VIP',
        color: const Color(0xFF7B1FA2),
        asset: 'images/icons/vip_white.png',
        icon: Icons.diamond,
      );

  /// Whether a `users.role` / `public_profiles.role` value means VIP.
  static bool isVipRole(Object? role) =>
      '${role ?? ''}'.trim().toLowerCase() == 'vip';

  /// Whether [userId] has the VIP role. Reads `public_profiles` on its own
  /// and returns false on any error, so callers never fail because of it
  /// (e.g. before the `role` migration is applied).
  static Future<bool> fetchIsVip(String userId) =>
      SubscriptionService.isVip(userId);

  final String label;
  final Color color;
  /// Badge artwork; when it can't be loaded, [icon] is shown instead.
  final String? asset;
  final IconData? icon;

  static const double _iconSize = 15;

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(icon, color: Colors.white, size: _iconSize);
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 4, 10, 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (asset != null)
            Image.asset(
              asset!,
              width: _iconSize,
              height: _iconSize,
              filterQuality: FilterQuality.medium,
              // Never let a missing file turn the badge into an error box.
              errorBuilder: (_, _, _) => fallback,
            )
          else
            fallback,
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}
