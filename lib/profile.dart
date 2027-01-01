import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;
import 'dashboard.dart';
import 'buyer.dart';
import 'announcement_page.dart';
import 'blocked_sellers_page.dart';
import 'login.dart';
import 'my_offers_page.dart';
import 'main.dart';
import 'product_detail.dart';
import 'user_listings.dart';
import 'seller.dart';
import 'seller_analytics.dart';
import 'offers_page.dart';
import 'widgets/seller_badge.dart';
import 'widgets/top_message.dart';
import 'cloudinary_function.dart';
import 'friendly_error.dart';
import 'support_chat.dart';
import 'services/livestock_categories.dart';
import 'services/location_service.dart';
import 'services/marketplace_service.dart';
import 'services/notification_service.dart';
import 'services/subscription_service.dart';
import 'seller_reviews.dart';
import 'widgets/city_picker.dart';
import 'widgets/app_bottom_nav.dart';
import 'widgets/notification_dot.dart';

class ProfilePage extends StatefulWidget {
  /// When true, the "Become a Seller" sheet opens automatically after the
  /// profile loads (used when a non-seller tries to create a listing).
  const ProfilePage({super.key, this.openBecomeSeller = false});

  final bool openBecomeSeller;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  int _selectedIndex = 3;

  // ── Signed-in user data (loaded from the `users` table) ───────────────────
  bool _loadingProfile = true;
  String _name = '';
  String _email = '';
  String _phone = '';
  String _address = '';
  String _houseNumber = '';
  String _businessName = '';
  // Shop details captured when the user becomes a seller. Shown in the
  // "Details" section once `_isSeller` is true.
  String _shopCategory = '';
  String _shopDescription = '';

  /// Optional, opt-in public contact channels shown on the seller's profile
  /// alongside the in-app chat. Any may be blank.
  String _contactPhone = '';
  String _whatsapp = '';
  String _viber = '';
  String _contactEmail = '';
  String _facebook = '';
  // Active, admin-approved subscription resolved from `subscriptions`.
  // `None` means the user has no usable subscription benefits.
  String _planName = 'None';
  PlanEntitlements _planEntitlements = PlanEntitlements.none;
  String _memberSince = '';
  String _avatarUrl = '';
  bool _isSeller = false;
  int _salesCount = 0;
  int _trustScore = 0;
  SellerRating _reviewRating = SellerRating.empty;
  bool _verifiedBusiness = false;
  DateTime? _verifiedUntil;
  bool _isVip = false;
  String _verifStatus = 'none';
  String _verifNote = '';

  bool get _verifiedActive =>
      _verifiedBusiness &&
      (_verifiedUntil == null || _verifiedUntil!.isAfter(DateTime.now()));

  String _fmtDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  // ── Listings owned by the signed-in user (from the `listings` table) ──────
  List<Map<String, dynamic>> _myListings = [];
  bool _loadingListings = true;

  // Red dot on the announcements nav icon while unseen announcements exist.
  bool _hasUnseenAnnouncements = false;

  // Red dot on the Seller Dashboard's "Offers" action while pending offers
  // newer than the seller's last visit to the Offers page exist. A notifier
  // so the already-built dashboard bottom sheet updates when the async check
  // completes.
  final ValueNotifier<bool> _hasNewOffers = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadVerification();
    _loadMyListings();
    _loadReviewRating();
    NotificationService.hasUnseenAnnouncements().then((v) {
      if (mounted && v) setState(() => _hasUnseenAnnouncements = true);
    });
    _refreshOffersBadge();
    SubscriptionService.enabledNotifier.addListener(_refreshPlan);
  }

  @override
  void dispose() {
    SubscriptionService.enabledNotifier.removeListener(_refreshPlan);
    _hasNewOffers.dispose();
    super.dispose();
  }

  /// Re-resolves the plan and entitlements, e.g. when the admin switches
  /// free mode on or off while this screen is open.
  Future<void> _refreshPlan() async {
    final plan = await SubscriptionService.activePlan();
    final entitlements = await SubscriptionService.activeEntitlements();
    if (!mounted) return;
    setState(() {
      _planName = plan.label;
      _planEntitlements = entitlements;
    });
  }

  Future<void> _refreshOffersBadge() async {
    final v = await NotificationService.hasNewOffers();
    if (mounted) _hasNewOffers.value = v;
  }

  /// Loads the rating this user has received as a seller. When they have
  /// reviews, the average drives the displayed Trust Score.
  Future<void> _loadReviewRating() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    final rating = await MarketplaceService.fetchSellerRating(user.id);
    if (!mounted) return;
    setState(() {
      _reviewRating = rating;
      if (rating.hasTrustSignal) _trustScore = rating.trustPercent;
    });
  }

  void _openMyReviews() {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SellerReviewsPage(sellerId: user.id, sellerName: _name),
      ),
    ).then((_) => _loadReviewRating());
  }

  Future<void> _loadMyListings() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _loadingListings = false);
      return;
    }
    try {
      final rows = await supabase
          .from('listings')
          .select()
          .eq('seller_id', user.id)
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _myListings = (rows as List)
            .map((r) => r as Map<String, dynamic>)
            .toList();
        _loadingListings = false;
      });
    } catch (e) {
      debugPrint('Failed to load listings: $e');
      if (mounted) setState(() => _loadingListings = false);
    }
  }

  String _formatPrice(dynamic raw) {
    final value = raw is num ? raw : (num.tryParse('$raw') ?? 0);
    final text = value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString();
    return '₱$text';
  }

  void _openAllListings() {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UserListingsPage(userId: user.id, userName: _name),
      ),
      // Listings may have been deleted/disabled there, so refresh on return.
      // This keeps the "Seller" indicator in sync — it disappears once the
      // user has no listings left.
    ).then((_) => _loadMyListings());
  }

  String _relativeTime(dynamic isoDate) {
    final dt = DateTime.tryParse('$isoDate');
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inDays >= 1)
      return '${diff.inDays} day${diff.inDays == 1 ? '' : 's'} ago';
    if (diff.inHours >= 1)
      return '${diff.inHours} hour${diff.inHours == 1 ? '' : 's'} ago';
    if (diff.inMinutes >= 1) return '${diff.inMinutes} min ago';
    return 'Just now';
  }

  Future<void> _loadProfile() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _loadingProfile = false);
      return;
    }
    try {
      // Columns are named explicitly: users has column-level SELECT grants
      // (lat/lng are revoked for privacy), and `select *` fails under
      // column grants. New fields read here must also be granted in the DB.
      final row = await supabase
          .from('users')
          .select(
            'email, name, phone, address, house_number, business_name, '
            'shop_category, shop_description, avatar_url, '
            'is_seller, sales_count, trust_score, member_since, '
            'contact_phone, whatsapp_number, viber_number, contact_email, '
            'facebook_url, verified_business, verified_until',
          )
          .eq('id', user.id)
          .maybeSingle();

      if (!mounted) return;
      final data = row ?? <String, dynamic>{};
      setState(() {
        _email = (data['email'] as String?) ?? user.email ?? '';
        _name = (data['name'] as String?)?.trim().isNotEmpty == true
            ? data['name'] as String
            : (_email.isNotEmpty ? _email.split('@').first : 'AniMart User');
        _phone = (data['phone'] as String?) ?? '';
        _address = (data['address'] as String?) ?? '';
        _houseNumber = (data['house_number'] as String?) ?? '';
        _businessName = (data['business_name'] as String?) ?? '';
        // Older shops may still carry a retired category; map it onto the
        // current taxonomy so the picker still shows a match.
        _shopCategory = normalizeShopCategory(
          (data['shop_category'] as String?) ?? '',
        );
        _shopDescription = (data['shop_description'] as String?) ?? '';
        _contactPhone = (data['contact_phone'] as String?) ?? '';
        _whatsapp = (data['whatsapp_number'] as String?) ?? '';
        _viber = (data['viber_number'] as String?) ?? '';
        _contactEmail = (data['contact_email'] as String?) ?? '';
        _facebook = (data['facebook_url'] as String?) ?? '';
        _avatarUrl = (data['avatar_url'] as String?) ?? '';
        _isSeller = (data['is_seller'] as bool?) ?? false;
        _verifiedBusiness = (data['verified_business'] as bool?) ?? false;
        _verifiedUntil = DateTime.tryParse(
          '${data['verified_until'] ?? ''}',
        )?.toLocal();
        _salesCount = (data['sales_count'] as int?) ?? 0;
        // Completed deals are the real sales record; the users column is a
        // legacy/admin-set fallback shown until this resolves.
        MarketplaceService.completedSalesCount().then((c) {
          if (mounted && c > 0) setState(() => _salesCount = c);
        });
        _trustScore = (data['trust_score'] as int?) ?? 0;
        _memberSince = _formatMemberSince(
          (data['member_since'] as String?) ?? user.createdAt,
        );
        _loadingProfile = false;
      });

      // Separate from the query above so a missing `role` column (migration
      // not applied yet) can't break the rest of the profile.
      SellerBadge.fetchIsVip(user.id).then((vip) {
        if (mounted && vip != _isVip) setState(() => _isVip = vip);
      });

      // A non-seller was sent here to register before they can post a
      // listing — open the Become a Seller form for them right away.
      if (widget.openBecomeSeller && !_isSeller && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showBecomeSeller();
        });
      }

      // Resolve the active, admin-approved subscription and its entitlements.
      final plan = await SubscriptionService.activePlan();
      final entitlements = await SubscriptionService.activeEntitlements();
      if (mounted) {
        setState(() {
          _planName = plan.label;
          _planEntitlements = entitlements;
        });
      }
    } catch (e) {
      debugPrint('Failed to load profile from users table: $e');
      if (!mounted) return;
      // Fall back to the auth user so the screen still renders.
      setState(() {
        _email = user.email ?? '';
        _name = _email.isNotEmpty ? _email.split('@').first : 'AniMart User';
        _memberSince = _formatMemberSince(user.createdAt);
        _loadingProfile = false;
      });
    }
  }

  String _formatMemberSince(String? isoDate) {
    if (isoDate == null) return '';
    final dt = DateTime.tryParse(isoDate);
    if (dt == null) return '';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return 'Member since ${months[dt.month - 1]} ${dt.year}';
  }

  String get _initial =>
      _name.trim().isNotEmpty ? _name.trim()[0].toUpperCase() : 'U';

  /// Whether the user has published at least one listing — drives the "Seller"
  /// label shown under their name.
  bool get _hasListings => _myListings.isNotEmpty;

  /// Verified seller badge: Essential, Pro, and Elite (active/approved only).
  bool get _isVerifiedSeller => _isSeller && _planEntitlements.verifiedBadge;

  /// The user's real subscribed plan, or null. VIP perks don't change it.
  AppPlan? get _realPlan => SubscriptionService.planForLabel(_planName);

  /// Elite badge: a real, active Elite subscription only (VIP gets the
  /// perks, not the plan, and has its own badge).
  bool get _isSuperPremiumSeller =>
      _isSeller && (_realPlan?.superPremiumBadge ?? false);

  /// Hide sales/trust/review stats for non-sellers without a plan or VIP
  /// (free mode alone doesn't make a non-seller's stats meaningful).
  bool get _minimalStats =>
      !_isSeller && _realPlan == null && !_planEntitlements.isVip;

  // ── Bottom Nav ────────────────────────────────────────────────────────────
  void _onTabTapped(int index) {
    if (index == _selectedIndex) return;
    switch (index) {
      case 0:
        Navigator.pushAndRemoveUntil(
          context,
          instantRoute(const DashboardPage()),
          (route) => false,
        );
        break;
      case 1:
        Navigator.pushAndRemoveUntil(
          context,
          instantRoute(const BuyerPage()),
          (route) => false,
        );
        break;
      case 2:
        Navigator.pushAndRemoveUntil(
          context,
          instantRoute(const AnnouncementPage()),
          (route) => false,
        );
        break;
      case 3:
        break;
    }
  }

  // ── Log Out ───────────────────────────────────────────────────────────────
  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Log Out',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Color(0xFF1F2937),
          ),
        ),
        content: const Text(
          'Are you sure you want to log out?',
          style: TextStyle(color: Color(0xFF6B8578)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Color(0xFF6B8578)),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              final navigator = Navigator.of(context);
              // Close the dialog and leave for the login screen immediately so
              // the user is never stuck if the network sign-out call is slow.
              navigator.pop();
              navigator.pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const LoginPage()),
                (route) => false,
              );
              // Clear the Supabase session in the background; ignore network
              // errors since the local session is cleared regardless.
              supabase.auth.signOut().catchError((_) {});
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE53E3E),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Log Out'),
          ),
        ],
      ),
    );
  }

  // ── Delete Account ────────────────────────────────────────────────────────
  /// Permanent account deletion (App Store requirement). Type-to-confirm so
  /// it can't be triggered by an accidental double tap; the server RPC
  /// refuses while a reserved deal is in progress.
  void _showDeleteAccountDialog() {
    final confirmCtrl = TextEditingController();
    bool deleting = false;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setLocal) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Delete Account',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Color(0xFFE53E3E),
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This permanently deletes your account — your profile, '
                'listings, offers, deals and reviews. This cannot '
                'be undone.\n\nType DELETE to confirm.',
                style: TextStyle(fontSize: 13, color: Color(0xFF6B8578)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirmCtrl,
                onChanged: (_) => setLocal(() {}),
                decoration: InputDecoration(
                  hintText: 'DELETE',
                  hintStyle: const TextStyle(
                    fontSize: 13,
                    color: Colors.black26,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: deleting ? null : () => Navigator.pop(dialogCtx),
              child: const Text(
                'Cancel',
                style: TextStyle(color: Color(0xFF6B8578)),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE53E3E),
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.black12,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed:
                  deleting || confirmCtrl.text.trim().toUpperCase() != 'DELETE'
                  ? null
                  : () async {
                      setLocal(() => deleting = true);
                      String? error;
                      try {
                        error =
                            await supabase.rpc('delete_my_account') as String?;
                      } catch (e) {
                        debugPrint('Delete account failed: $e');
                        error = friendlyError(
                          e,
                          action: 'delete_account',
                          fallback:
                              'Could not delete your account. '
                              'Please try again.',
                        );
                      }
                      if (!dialogCtx.mounted) return;
                      if (error != null) {
                        setLocal(() => deleting = false);
                        Navigator.pop(dialogCtx);
                        if (mounted) showTopMessage(context, error);
                        return;
                      }
                      // The account is gone server-side: clear the local
                      // session and leave for the login screen.
                      final navigator = Navigator.of(dialogCtx);
                      navigator.pop();
                      navigator.pushAndRemoveUntil(
                        MaterialPageRoute(builder: (_) => const LoginPage()),
                        (route) => false,
                      );
                      supabase.auth.signOut().catchError((_) {});
                    },
              child: deleting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Delete forever'),
            ),
          ],
        ),
      ),
    );
  }

  // ── Edit Profile ──────────────────────────────────────────────────────────
  // Opens a full-screen edit page (list-row layout) for the profile fields.
  Future<void> _showEditProfile() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _EditProfilePage(
          initialName: _name,
          initialPhone: _phone,
          initialAddress: _address,
          initialHouse: _houseNumber,
          initialAvatarUrl: _avatarUrl,
          email: _email,
          memberSince: _memberSince,
          isSeller: _isSeller,
          initialBusinessName: _businessName,
          initialShopCategory: _shopCategory,
          initialShopDescription: _shopDescription,
          initialContactPhone: _contactPhone,
          initialWhatsapp: _whatsapp,
          initialViber: _viber,
          initialContactEmail: _contactEmail,
          initialFacebook: _facebook,
          onSave: _saveProfile,
          onAvatarChanged: (url) {
            if (mounted) setState(() => _avatarUrl = url);
          },
        ),
      ),
    );
    if (saved == true && mounted) {
      _showMessage('Profile updated successfully!', const Color(0xFF16AE4A));
    }
  }

  /// Persists the edited profile fields to the `users` table.
  /// Returns null on success, or an error message describing why it failed.
  Future<String?> _saveProfile({
    required String name,
    required String phone,
    required String address,
    required String houseNumber,
    required String businessName,
    required String shopCategory,
    required String shopDescription,
    String contactPhone = '',
    String whatsapp = '',
    String viber = '',
    String contactEmail = '',
    String facebook = '',
    PhCity? location,
  }) async {
    final user = supabase.auth.currentUser;
    if (user == null || supabase.auth.currentSession == null) {
      return 'You are not signed in. Please log in again.';
    }

    try {
      // Update only the editable columns of the user's existing row, keyed by
      // the auth user id. We deliberately don't touch columns like `plan`
      // (which has a CHECK constraint) so editing the profile can't break them.
      final row = await supabase
          .from('users')
          .update({
            'name': name,
            'phone': phone,
            'address': address,
            'house_number': houseNumber,
            'business_name': businessName,
            'shop_category': shopCategory,
            'shop_description': shopDescription,
            // Optional public contact channels shown on the seller profile.
            // Empty strings are stored as null so the profile treats them as
            // "not provided" and hides the button.
            'contact_phone': contactPhone.trim().isEmpty
                ? null
                : contactPhone.trim(),
            'whatsapp_number': whatsapp.trim().isEmpty ? null : whatsapp.trim(),
            'viber_number': viber.trim().isEmpty ? null : viber.trim(),
            'contact_email': contactEmail.trim().isEmpty
                ? null
                : contactEmail.trim(),
            'facebook_url': _normalizeFacebookLink(facebook),
            // Coordinates power "Explore near you" distances.
            if (location != null) 'location_name': location.label,
            if (location != null) 'latitude': location.lat,
            if (location != null) 'longitude': location.lng,
          })
          .eq('id', user.id)
          // Explicit columns: `select *` fails under users' column grants.
          .select(
            'name, phone, address, house_number, business_name, '
            'shop_category, shop_description, contact_phone, '
            'whatsapp_number, viber_number, contact_email, facebook_url',
          )
          .maybeSingle();

      if (row == null) {
        return 'Your account has no profile record yet. Please contact support.';
      }

      // Re-base everything this user has posted onto their new location so
      // their listings show (and are ranked by) where they now live.
      if (location != null) {
        try {
          await supabase
              .from('listings')
              .update({'location': location.label})
              .eq('seller_id', user.id);
        } catch (e) {
          debugPrint('Could not re-base listings location: $e');
        }
      }

      if (mounted) {
        setState(() {
          _name = (row['name'] as String?)?.trim().isNotEmpty == true
              ? row['name'] as String
              : name;
          _phone = (row['phone'] as String?) ?? phone;
          _address = (row['address'] as String?) ?? address;
          _houseNumber = (row['house_number'] as String?) ?? houseNumber;
          _businessName = (row['business_name'] as String?) ?? businessName;
          _shopCategory = (row['shop_category'] as String?) ?? shopCategory;
          _shopDescription =
              (row['shop_description'] as String?) ?? shopDescription;
          _contactPhone = (row['contact_phone'] as String?) ?? '';
          _whatsapp = (row['whatsapp_number'] as String?) ?? '';
          _viber = (row['viber_number'] as String?) ?? '';
          _contactEmail = (row['contact_email'] as String?) ?? '';
          _facebook = (row['facebook_url'] as String?) ?? '';
        });
      }
      return null;
    } catch (e) {
      debugPrint('Profile update error: $e');
      return friendlyError(
        e,
        action: 'save_profile',
        fallback: 'Could not save your profile. Please try again.',
      );
    }
  }

  /// Persists the shop details to the `users` table when a user becomes a
  /// seller. Returns null on success, or an error message describing the
  /// failure. State is updated optimistically by the caller, so on failure we
  /// surface the message but keep the entered values on screen.
  ///
  /// The optional contact channels are only written when non-null (Shop
  /// Settings passes them; Become a Seller doesn't, so it can't wipe values
  /// a seller already saved). A non-null empty string clears the channel.
  /// None of them are required — buyers always reach a seller through the
  /// in-app chat.
  Future<String?> _saveSellerDetails({
    required String businessName,
    required String shopDescription,
    required String shopCategory,
    String? contactPhone,
    String? whatsapp,
    String? viber,
    String? contactEmail,
    String? facebook,
  }) async {
    final user = supabase.auth.currentUser;
    if (user == null || supabase.auth.currentSession == null) {
      return 'You are not signed in. Please log in again.';
    }
    try {
      final row = await supabase
          .from('users')
          .update({
            'is_seller': true,
            'business_name': businessName,
            'shop_description': shopDescription,
            'shop_category': shopCategory,
            // Empty strings are stored as null so the profile treats them
            // as "not provided" and hides the button.
            if (contactPhone != null)
              'contact_phone': contactPhone.trim().isEmpty
                  ? null
                  : contactPhone.trim(),
            if (whatsapp != null)
              'whatsapp_number': whatsapp.trim().isEmpty
                  ? null
                  : whatsapp.trim(),
            if (viber != null)
              'viber_number': viber.trim().isEmpty ? null : viber.trim(),
            if (contactEmail != null)
              'contact_email': contactEmail.trim().isEmpty
                  ? null
                  : contactEmail.trim(),
            if (facebook != null)
              'facebook_url': _normalizeFacebookLink(facebook),
          })
          .eq('id', user.id)
          // Only checked for null; `select *` fails under column grants.
          .select('id')
          .maybeSingle();

      if (row == null) {
        return 'Your account has no profile record yet. Please contact support.';
      }
      return null;
    } catch (e) {
      debugPrint('Seller details update error: $e');
      return friendlyError(
        e,
        action: 'save_shop_details',
        fallback: 'Could not save your shop details. Please try again.',
      );
    }
  }

  Widget _editField(
    TextEditingController ctrl,
    String hint,
    IconData icon, {
    TextInputType type = TextInputType.text,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: type,
      style: const TextStyle(fontSize: 14, color: Color(0xFF1F2937)),
      cursorColor: const Color(0xFF16AE4A),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.black38, fontSize: 13),
        prefixIcon: Icon(icon, size: 18, color: const Color(0xFF0B5E3B)),
        filled: true,
        fillColor: const Color(0xFFF4FAF7),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFDCEFE6)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF0B5E3B), width: 1.5),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFDCEFE6)),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
    );
  }

  // ── Customer Service ──────────────────────────────────────────────────────
  Future<void> _showCustomerService() async {
    // Contact details are configured by the super admin in app_settings
    // (support_phone / support_email); a row is hidden until its value is
    // set, so no placeholder contact info is ever shown.
    final contacts = await SubscriptionService.fetchSupportContacts();
    if (!mounted) return;
    final supportPhone = contacts['support_phone'] ?? '';
    final supportEmail = contacts['support_email'] ?? '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          24 + MediaQuery.of(ctx).padding.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(height: 22),
              Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF16AE4A), Color(0xFF2E8B63)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF16AE4A).withOpacity(0.32),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.support_agent_rounded,
                  color: Colors.white,
                  size: 34,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Customer Service',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'We\'re here to help! Reach us through any of the\nchannels below.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.black45,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 22),
              if (supportPhone.isNotEmpty) ...[
                _serviceRow(
                  icon: Icons.phone_rounded,
                  title: 'Call Us',
                  subtitle: supportPhone,
                  color: const Color(0xFF16AE4A),
                  actionLabel: 'Copy',
                  onTap: () => _copyContact('Phone number', supportPhone),
                ),
                const SizedBox(height: 12),
              ],
              if (supportEmail.isNotEmpty) ...[
                _serviceRow(
                  icon: Icons.email_outlined,
                  title: 'Email Us',
                  subtitle: supportEmail,
                  color: const Color(0xFF2196F3),
                  actionLabel: 'Copy',
                  onTap: () => _copyContact('Email', supportEmail),
                ),
                const SizedBox(height: 12),
              ],
              _serviceRow(
                icon: Icons.chat_bubble_outline_rounded,
                title: 'Live Chat',
                subtitle: 'Message our support team in the app',
                color: const Color(0xFFFBBF24),
                actionLabel: 'Open',
                actionIcon: Icons.arrow_forward_rounded,
                onTap: () async {
                  Navigator.pop(ctx);
                  final entitlements =
                      await SubscriptionService.activeEntitlements();
                  if (!context.mounted) return;
                  if (!entitlements.chatSupport) {
                    showTopMessage(
                      context,
                      entitlements.isActive
                          ? 'Chat support is not included in your current plan. Upgrade to Animart Essential, Pro, or Elite.'
                          : 'Chat support requires an active, admin-approved subscription (Essential, Pro, or Elite).',
                      isError: true,
                    );
                    return;
                  }
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SupportChatPage()),
                  );
                },
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    backgroundColor: const Color(0xFFF2F4F3),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Close',
                    style: TextStyle(
                      color: Color(0xFF1F2937),
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _copyContact(String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    showTopMessage(
      context,
      '$label copied to clipboard',
      isError: false,
      icon: Icons.copy_rounded,
    );
  }

  Widget _serviceRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
    required String actionLabel,
    IconData actionIcon = Icons.copy_rounded,
    bool online = false,
  }) {
    return Material(
      color: color.withOpacity(0.06),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withOpacity(0.18)),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                              color: Color(0xFF1F2937),
                            ),
                          ),
                        ),
                        if (online) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF16AE4A).withOpacity(0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                _Dot(),
                                SizedBox(width: 5),
                                Text(
                                  'Online',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF16AE4A),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(actionIcon, size: 14, color: color),
                    const SizedBox(width: 5),
                    Text(
                      actionLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Rate Us ───────────────────────────────────────────────────────────────

  /// Persists the user's app rating to `app_reviews` (one row per user —
  /// re-submitting updates it). The admin website's Reviews page reads this
  /// table. Returns true on success.
  Future<bool> _submitAppRating(int rating, String comment) async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return false;
    try {
      await supabase.from('app_reviews').upsert({
        'reviewer_id': userId,
        'rating': rating,
        'comment': comment.isEmpty ? null : comment,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'reviewer_id');
      return true;
    } catch (e) {
      debugPrint('Failed to submit app rating: $e');
      return false;
    }
  }

  void _showRateUs() {
    int selectedStars = 0;
    bool submitting = false;
    final feedbackCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: StatefulBuilder(
          builder: (ctx2, setLocal) => Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black12,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Rate Our App',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Your feedback helps us improve!',
                  style: TextStyle(fontSize: 13, color: Colors.black45),
                ),
                const SizedBox(height: 20),
                // Stars
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (i) {
                    return GestureDetector(
                      onTap: () => setLocal(() => selectedStars = i + 1),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Icon(
                          i < selectedStars
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          size: 40,
                          color: const Color(0xFFFBBF24),
                        ),
                      ),
                    );
                  }),
                ),
                if (selectedStars > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    [
                      '',
                      'Poor',
                      'Fair',
                      'Good',
                      'Very Good',
                      'Excellent!',
                    ][selectedStars],
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFFBBF24),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                TextField(
                  controller: feedbackCtrl,
                  maxLines: 3,
                  style: const TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Leave a comment (optional)',
                    hintStyle: const TextStyle(
                      color: Colors.black38,
                      fontSize: 13,
                    ),
                    filled: true,
                    fillColor: const Color(0xFFF4FAF7),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.all(14),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: selectedStars == 0 || submitting
                        ? null
                        : () async {
                            setLocal(() => submitting = true);
                            final ok = await _submitAppRating(
                              selectedStars,
                              feedbackCtrl.text.trim(),
                            );
                            if (!ctx.mounted) return;
                            if (ok) {
                              Navigator.pop(ctx);
                              _showMessage(
                                'Thanks for your rating! ⭐',
                                const Color(0xFFFBBF24),
                              );
                            } else {
                              setLocal(() => submitting = false);
                              showTopMessage(
                                ctx,
                                'Could not submit your rating. Please try again.',
                              );
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFBBF24),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.black12,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Submit Rating',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Premium Subscription page ─────────────────────────────────────────────

  Future<void> _openPlansPage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PremiumSubscriptionPage(currentPlanLabel: _planName),
      ),
    );
    await _refreshPlan();
  }

  // ── Become a Seller ────────────────────────────────────────────────────────
  /// Normalizes the optional Facebook contact link. Blank means "not
  /// provided" (stored as null so the profile hides the button). Accepts a
  /// full URL, "facebook.com/name", "fb.com/name", or a bare page/username,
  /// and always stores a https://facebook.com/... URL.
  static String? _normalizeFacebookLink(String input) {
    var v = input.trim();
    if (v.isEmpty) return null;
    v = v
        .replaceFirst(RegExp(r'^https?://', caseSensitive: false), '')
        .replaceFirst(RegExp(r'^www\.', caseSensitive: false), '');
    final lower = v.toLowerCase();
    if (lower.startsWith('fb.com/')) {
      v = 'facebook.com/${v.substring('fb.com/'.length)}';
    } else if (!lower.startsWith('facebook.com/')) {
      v = 'facebook.com/$v';
    }
    return 'https://$v';
  }

  void _showBecomeSeller() {
    if (_isSeller) {
      _showSellerDashboard();
      return;
    }

    final shopNameCtrl = TextEditingController();
    final shopDescCtrl = TextEditingController();
    String? selectedCategory;
    const categories = kShopCategories;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: StatefulBuilder(
          builder: (ctx2, setLocal) => Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.black12,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Header
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFFA7F3D0),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.storefront_rounded,
                          color: Color(0xFF16AE4A),
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Become a Seller',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1F2937),
                            ),
                          ),
                          Text(
                            'Start selling your animals & products',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.black45,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Benefits banner
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFA7F3D0),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFC2EDD9)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text(
                          'Seller Benefits',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                        SizedBox(height: 8),
                        _BenefitRow(
                          icon: Icons.storefront_outlined,
                          text: 'List your animals & products',
                        ),
                        SizedBox(height: 4),
                        _BenefitRow(
                          icon: Icons.people_outline,
                          text: 'Reach thousands of buyers',
                        ),
                        SizedBox(height: 4),
                        _BenefitRow(
                          icon: Icons.analytics_outlined,
                          text: 'Track your sales & listings',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  const Text(
                    'Shop Details',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1F2937),
                    ),
                  ),
                  const SizedBox(height: 10),

                  _editField(
                    shopNameCtrl,
                    'Shop / Farm Name',
                    Icons.store_outlined,
                  ),
                  const SizedBox(height: 10),
                  _editField(
                    shopDescCtrl,
                    'Shop Description',
                    Icons.description_outlined,
                  ),
                  const SizedBox(height: 10),

                  // Category picker
                  GestureDetector(
                    onTap: () {
                      showModalBottomSheet(
                        context: ctx,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(20),
                          ),
                        ),
                        isScrollControlled: true,
                        builder: (_) => SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Center(
                                child: Container(
                                  width: 40,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: Colors.black12,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              const Text(
                                'Select Category',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1F2937),
                                ),
                              ),
                              const SizedBox(height: 12),
                              ...categories.map(
                                (cat) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    cat,
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                  trailing: selectedCategory == cat
                                      ? const Icon(
                                          Icons.check_circle_rounded,
                                          color: Color(0xFF0B5E3B),
                                        )
                                      : null,
                                  onTap: () {
                                    setLocal(() => selectedCategory = cat);
                                    Navigator.pop(context);
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4FAF7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.category_outlined,
                            size: 18,
                            color: Color(0xFF0B5E3B),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              selectedCategory ?? 'Select Category',
                              style: TextStyle(
                                fontSize: 14,
                                color: selectedCategory != null
                                    ? Colors.black87
                                    : Colors.black38,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: Colors.black38,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        if (shopNameCtrl.text.trim().isEmpty ||
                            selectedCategory == null) {
                          _showMessage(
                            'Please fill in all required fields.',
                            Colors.redAccent,
                          );
                          return;
                        }
                        final businessName = shopNameCtrl.text.trim();
                        final shopDescription = shopDescCtrl.text.trim();
                        final shopCategory = selectedCategory ?? '';

                        Navigator.pop(ctx);
                        // Optimistically reflect the new seller state, then
                        // persist to the database.
                        setState(() {
                          _isSeller = true;
                          _businessName = businessName;
                          _shopDescription = shopDescription;
                          _shopCategory = shopCategory;
                        });
                        final error = await _saveSellerDetails(
                          businessName: businessName,
                          shopDescription: shopDescription,
                          shopCategory: shopCategory,
                        );
                        if (!mounted) return;
                        if (error != null) {
                          // Keep the returned sentence: it carries the "Ref:"
                          // code when the failure couldn't be explained.
                          _showMessage(
                            'Saved on this device, but not online yet. '
                            '$error',
                            Colors.redAccent,
                          );
                        } else {
                          _showMessage(
                            '🎉 You are now a Seller! Welcome aboard.',
                            const Color(0xFF16AE4A),
                          );
                        }
                      },
                      icon: const Icon(Icons.storefront_rounded, size: 18),
                      label: const Text(
                        'Submit & Become a Seller',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF16AE4A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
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

  // ── Seller Dashboard (after becoming seller) ───────────────────────────────
  Future<
    ({int pending, int accepted, int meetUp, int completed, int cancelled})
  >
  _loadOrderCounts() async {
    final offers = await MarketplaceService.fetchReceivedOffers();
    final txs = await MarketplaceService.fetchTransactions(asSeller: true);

    final reservedIds = {
      for (final t in txs)
        if (t.isReserved) t.offerId,
    };
    final accepted = offers.where((o) => reservedIds.contains(o.id)).toList();
    final methods = {
      for (final l in _myListings) '${l['id']}': '${l['selling_method']}',
    };

    return (
      pending: offers.where((o) => o.status == 'pending').length,
      accepted: accepted.length,
      meetUp: accepted.where((o) => methods[o.listingId] != 'Delivery').length,
      completed: txs.where((t) => t.status == 'completed').length,
      cancelled: txs.where((t) => t.status == 'cancelled').length,
    );
  }

  Widget _orderTile(
    String value,
    String label,
    Color color,
    VoidCallback onTap,
  ) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 84,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withOpacity(0.4)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: Colors.black54),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSellerDashboard() {
    // Re-check for new offers so the "Offers" action's red dot is current.
    _refreshOffersBadge();
    final orderCounts = _loadOrderCounts();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        expand: false,
        builder: (_, scrollCtrl) => Container(
          decoration: const BoxDecoration(
            color: Color(0xFFF4FAF7),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'My Seller Dashboard',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(ctx),
                      child: const Icon(
                        Icons.close,
                        color: Colors.black45,
                        size: 22,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                  children: [
                    FutureBuilder(
                      future: orderCounts,
                      builder: (_, snap) {
                        final c = snap.data;
                        final empty = snap.hasError ? '–' : '…';
                        void open() {
                          Navigator.pop(ctx);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const OffersPage(),
                            ),
                          );
                        }

                        Widget tile(int? count, String label, Color color) =>
                            _orderTile(
                              count == null ? empty : '$count',
                              label,
                              color,
                              open,
                            );

                        return Column(
                          children: [
                            Row(
                              children: [
                                tile(
                                  c?.pending,
                                  'Pending',
                                  const Color(0xFFB45309),
                                ),
                                const SizedBox(width: 10),
                                tile(
                                  c?.accepted,
                                  'Accepted',
                                  const Color(0xFF16AE4A),
                                ),
                                const SizedBox(width: 10),
                                tile(
                                  c?.meetUp,
                                  'For walk-in / meet-up',
                                  const Color(0xFF2196F3),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                tile(
                                  c?.completed,
                                  'Completed',
                                  const Color(0xFF0B5E3B),
                                ),
                                const SizedBox(width: 10),
                                tile(
                                  c?.cancelled,
                                  'Cancelled',
                                  const Color(0xFFE53E3E),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    // Stats row
                    Row(
                      children: [
                        _dashStat(
                          '${_myListings.length}',
                          'Listings',
                          const Color(0xFF16AE4A),
                        ),
                        const SizedBox(width: 12),
                        _dashStat(
                          '$_salesCount',
                          'Sales',
                          const Color(0xFF2196F3),
                        ),
                        const SizedBox(width: 12),
                        _dashStat('₱0', 'Earnings', const Color(0xFFFBBF24)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Quick actions
                    const Text(
                      'Quick Actions',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _dashAction(
                      Icons.add_circle_outline,
                      'Add New Listing',
                      'Post a new animal or product',
                      const Color(0xFF16AE4A),
                      onTap: () {
                        Navigator.pop(ctx);
                        _openSeller(initialTab: 1);
                      },
                    ),
                    const SizedBox(height: 8),
                    _dashAction(
                      Icons.inventory_2_outlined,
                      'Listings',
                      'View and manage your listings',
                      const Color(0xFF2196F3),
                      onTap: () {
                        Navigator.pop(ctx);
                        _openSeller(initialTab: 0);
                      },
                    ),
                    if (_planEntitlements.hasBasicAnalytics) ...[
                      const SizedBox(height: 8),
                      _dashAction(
                        Icons.insights_rounded,
                        'View Analytics',
                        _planEntitlements.hasFullAnalytics
                            ? 'Your full analytics suite'
                            : 'Your basic analytics report',
                        const Color(0xFF8E5BE8),
                        onTap: () {
                          Navigator.pop(ctx);
                          showSellerAnalytics(context);
                        },
                      ),
                    ],
                    const SizedBox(height: 8),
                    // Offers from potential buyers, grouped under each of the
                    // seller's listing posts. The red dot flags offers that
                    // arrived since the seller last opened the page.
                    ValueListenableBuilder<bool>(
                      valueListenable: _hasNewOffers,
                      builder: (_, hasNewOffers, __) => _dashAction(
                        Icons.pan_tool_outlined,
                        'Offers',
                        'Buyer offers on your listings',
                        const Color(0xFFE86B5B),
                        showDot: hasNewOffers,
                        onTap: () {
                          Navigator.pop(ctx);
                          // Opening the page stamps the watermark, so clear the
                          // dot right away.
                          _hasNewOffers.value = false;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const OffersPage(),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    _dashAction(
                      Icons.reviews_outlined,
                      'My Reviews',
                      'See buyer feedback',
                      const Color(0xFFFBBF24),
                      onTap: () {
                        Navigator.pop(ctx);
                        _openMyReviews();
                      },
                    ),
                    const SizedBox(height: 8),
                    _dashAction(
                      Icons.settings_outlined,
                      'Shop Settings',
                      'Update your shop info',
                      Colors.black38,
                      onTap: () {
                        Navigator.pop(ctx);
                        _showShopSettings();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Opens the seller listings page on the given tab (0 = My Listings,
  /// 1 = Create Listing) and refreshes this page's listings on return.
  Future<void> _openSeller({int initialTab = 0}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SellerPage(initialTab: initialTab)),
    );
    if (mounted) _loadMyListings();
  }

  /// Shop Settings — edit and persist the seller's shop details.
  void _showShopSettings() {
    final shopNameCtrl = TextEditingController(text: _businessName);
    final shopDescCtrl = TextEditingController(text: _shopDescription);
    final contactPhoneCtrl = TextEditingController(text: _contactPhone);
    final whatsappCtrl = TextEditingController(text: _whatsapp);
    final viberCtrl = TextEditingController(text: _viber);
    final contactEmailCtrl = TextEditingController(text: _contactEmail);
    final facebookCtrl = TextEditingController(text: _facebook);
    String? selectedCategory = _shopCategory.isNotEmpty ? _shopCategory : null;
    const categories = kShopCategories;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: StatefulBuilder(
          builder: (ctx2, setLocal) => Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.black12,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFFA7F3D0),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.settings_outlined,
                          color: Color(0xFF16AE4A),
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Shop Settings',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1F2937),
                            ),
                          ),
                          Text(
                            'Update your shop info',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.black45,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  _editField(
                    shopNameCtrl,
                    'Shop / Farm Name',
                    Icons.store_outlined,
                  ),
                  const SizedBox(height: 10),
                  _editField(
                    shopDescCtrl,
                    'Shop Description',
                    Icons.description_outlined,
                  ),
                  const SizedBox(height: 10),

                  // Category picker
                  GestureDetector(
                    onTap: () {
                      showModalBottomSheet(
                        context: ctx,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(20),
                          ),
                        ),
                        isScrollControlled: true,
                        builder: (_) => SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Center(
                                child: Container(
                                  width: 40,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: Colors.black12,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              const Text(
                                'Select Category',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1F2937),
                                ),
                              ),
                              const SizedBox(height: 12),
                              ...categories.map(
                                (cat) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    cat,
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                  trailing: selectedCategory == cat
                                      ? const Icon(
                                          Icons.check_circle_rounded,
                                          color: Color(0xFF0B5E3B),
                                        )
                                      : null,
                                  onTap: () {
                                    setLocal(() => selectedCategory = cat);
                                    Navigator.pop(context);
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4FAF7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.category_outlined,
                            size: 18,
                            color: Color(0xFF0B5E3B),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              selectedCategory ?? 'Select Category',
                              style: TextStyle(
                                fontSize: 14,
                                color: selectedCategory != null
                                    ? Colors.black87
                                    : Colors.black38,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: Colors.black38,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Optional contact channels — same set as the Edit Profile
                  // screen; blank hides the button on the seller profile.
                  const Text(
                    'Contact options (optional)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF16AE4A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Shown as buttons on your public seller profile. '
                    'Leave any blank to hide it.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.black45,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _editField(
                    contactPhoneCtrl,
                    'Public number (call & SMS)',
                    Icons.call_outlined,
                    type: TextInputType.phone,
                  ),
                  const SizedBox(height: 10),
                  _editField(
                    whatsappCtrl,
                    'WhatsApp number',
                    Icons.chat_outlined,
                    type: TextInputType.phone,
                  ),
                  const SizedBox(height: 10),
                  _editField(
                    viberCtrl,
                    'Viber number',
                    Icons.message_outlined,
                    type: TextInputType.phone,
                  ),
                  const SizedBox(height: 10),
                  _editField(
                    contactEmailCtrl,
                    'Public contact email',
                    Icons.email_outlined,
                    type: TextInputType.emailAddress,
                  ),
                  const SizedBox(height: 10),
                  _editField(
                    facebookCtrl,
                    'facebook.com/yourpage',
                    Icons.facebook,
                    type: TextInputType.url,
                  ),
                  const SizedBox(height: 20),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        if (shopNameCtrl.text.trim().isEmpty ||
                            selectedCategory == null) {
                          _showMessage(
                            'Please fill in all required fields.',
                            Colors.redAccent,
                          );
                          return;
                        }
                        final businessName = shopNameCtrl.text.trim();
                        final shopDescription = shopDescCtrl.text.trim();
                        final shopCategory = selectedCategory ?? '';

                        final contactPhone = contactPhoneCtrl.text.trim();
                        final whatsapp = whatsappCtrl.text.trim();
                        final viber = viberCtrl.text.trim();
                        final contactEmail = contactEmailCtrl.text.trim();
                        final facebook = facebookCtrl.text.trim();

                        Navigator.pop(ctx);
                        setState(() {
                          _businessName = businessName;
                          _shopDescription = shopDescription;
                          _shopCategory = shopCategory;
                          _contactPhone = contactPhone;
                          _whatsapp = whatsapp;
                          _viber = viber;
                          _contactEmail = contactEmail;
                          _facebook = _normalizeFacebookLink(facebook) ?? '';
                        });
                        final error = await _saveSellerDetails(
                          businessName: businessName,
                          shopDescription: shopDescription,
                          shopCategory: shopCategory,
                          contactPhone: contactPhone,
                          whatsapp: whatsapp,
                          viber: viber,
                          contactEmail: contactEmail,
                          facebook: facebook,
                        );
                        if (!mounted) return;
                        if (error != null) {
                          // Keep the returned sentence: it carries the "Ref:"
                          // code when the failure couldn't be explained.
                          _showMessage(
                            'Saved on this device, but not online yet. '
                            '$error',
                            Colors.redAccent,
                          );
                        } else {
                          _showMessage(
                            'Shop details updated.',
                            const Color(0xFF16AE4A),
                          );
                        }
                      },
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text(
                        'Save Changes',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF16AE4A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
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

  Widget _dashStat(String val, String label, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Column(
          children: [
            Text(
              val,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(fontSize: 11, color: Colors.black45),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dashAction(
    IconData icon,
    String title,
    String subtitle,
    Color color, {
    required VoidCallback onTap,
    bool showDot = false,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withOpacity(0.15)),
          ),
          child: Row(
            children: [
              NotificationDot(
                show: showDot,
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: color,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 11, color: Colors.black38),
                  ),
                ],
              ),
              const Spacer(),
              const Icon(
                Icons.chevron_right_rounded,
                color: Colors.black26,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Top message helper ────────────────────────────────────────────────────
  void _showMessage(String msg, Color color) {
    showTopMessage(
      context,
      msg,
      isError: color == Colors.redAccent,
      backgroundColor: color,
    );
  }

  Future<void> _loadVerification() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      final row = await supabase
          .from('seller_verifications')
          .select('status, admin_note')
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _verifStatus = (row?['status'] as String?) ?? 'none';
        _verifNote = (row?['admin_note'] as String?) ?? '';
      });
    } catch (e) {
      debugPrint('Failed to load verification: $e');
    }
  }

  Future<String?> _submitVerification(String docType, XFile file) async {
    final user = supabase.auth.currentUser;
    if (user == null) return 'You are not signed in. Please log in again.';
    try {
      final bytes = await file.readAsBytes();
      final path =
          '${user.id}/${DateTime.now().millisecondsSinceEpoch}_$docType.jpg';
      await supabase.storage
          .from('verification-docs')
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
      await supabase.from('seller_verifications').insert({
        'user_id': user.id,
        'doc_type': docType,
        'document_path': path,
      });
      if (mounted) setState(() => _verifStatus = 'pending');
      return null;
    } catch (e) {
      debugPrint('Verification submit failed: $e');
      return friendlyError(
        e,
        action: 'submit_verification',
        fallback: 'Could not submit your document. Please try again.',
      );
    }
  }

  void _showVerificationSheet() {
    const docType = 'barangay_clearance';
    XFile? file;
    bool submitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setLocal) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(
            24,
            16,
            24,
            24 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.black12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Get Premium Seller Badge',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Optional. Upload your Barangay Clearance. Once our admin approves it, '
                  'you get the Premium Seller badge FREE for 6 months.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Colors.black54,
                    height: 1.4,
                  ),
                ),
                if (_verifStatus == 'rejected' && _verifNote.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Previous request rejected: $_verifNote',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFFE53E3E),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                InkWell(
                  onTap: submitting
                      ? null
                      : () async {
                          final picked = await ImagePicker().pickImage(
                            source: ImageSource.gallery,
                            imageQuality: 85,
                          );
                          if (picked != null) setLocal(() => file = picked);
                        },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4FAF7),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFDCEFE6)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          file == null
                              ? Icons.upload_file_rounded
                              : Icons.check_circle_rounded,
                          color: const Color(0xFF16AE4A),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            file == null
                                ? 'Attach a photo of your Barangay Clearance'
                                : file!.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: (file == null || submitting)
                        ? null
                        : () async {
                            setLocal(() => submitting = true);
                            final err = await _submitVerification(
                              docType,
                              file!,
                            );
                            if (!ctx.mounted) return;
                            if (err != null) {
                              setLocal(() => submitting = false);
                              showTopMessage(ctx, err);
                              return;
                            }
                            Navigator.pop(ctx);
                            _showMessage(
                              'Submitted! Admin will review your document.',
                              const Color(0xFF16AE4A),
                            );
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF16AE4A),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.black12,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Submit for Review',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _verificationCard() {
    final expired = _verifStatus == 'approved' && !_verifiedActive;
    final state = expired ? 'expired' : _verifStatus;
    late final String title;
    late final String subtitle;
    late final Color color;
    late final IconData icon;
    switch (state) {
      case 'pending':
        title = 'Verification under review';
        subtitle = 'Admin is checking your document.';
        color = const Color(0xFFB45309);
        icon = Icons.hourglass_top_rounded;
        break;
      case 'approved':
        title = 'Premium Seller verified';
        subtitle = _verifiedUntil != null
            ? 'Free until ${_fmtDate(_verifiedUntil!)}'
            : 'Your document was approved.';
        color = const Color(0xFF16AE4A);
        icon = Icons.verified_rounded;
        break;
      case 'expired':
        title = 'Premium Seller badge expired';
        subtitle = 'Tap to submit a new document.';
        color = const Color(0xFFB45309);
        icon = Icons.event_busy_rounded;
        break;
      case 'rejected':
        title = 'Verification rejected';
        subtitle = _verifNote.isNotEmpty ? _verifNote : 'Tap to resubmit.';
        color = const Color(0xFFE53E3E);
        icon = Icons.error_outline_rounded;
        break;
      default:
        title = 'Get Premium Seller badge (6 months free)';
        subtitle = 'Upload your Barangay Clearance';
        color = const Color(0xFF7C3AED);
        icon = Icons.workspace_premium_rounded;
    }
    final tappable = state != 'pending' && state != 'approved';
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: tappable ? _showVerificationSheet : null,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withOpacity(0.3)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              if (tappable) Icon(Icons.chevron_right, color: color, size: 22),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4FAF7),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──────────────────────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.only(
                top: 44,
                bottom: 16,
                left: 16,
                right: 16,
              ),
              decoration: const BoxDecoration(
                color: Color(0xFF0B5E3B),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(24),
                  bottomRight: Radius.circular(24),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Back arrow + centered title on a single row.
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: GestureDetector(
                          onTap: () {
                            if (Navigator.canPop(context))
                              Navigator.pop(context);
                          },
                          child: const Icon(
                            Icons.arrow_back,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                      ),
                      const Text(
                        'PROFILE',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Avatar with seller badge
                      Stack(
                        children: [
                          Container(
                            width: 70,
                            height: 70,
                            decoration: BoxDecoration(
                              color: const Color(0xFF4A9B73),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withOpacity(0.6),
                                width: 2,
                              ),
                              image: _avatarUrl.isNotEmpty
                                  ? DecorationImage(
                                      image: NetworkImage(_avatarUrl),
                                      fit: BoxFit.cover,
                                    )
                                  : null,
                            ),
                            child: _avatarUrl.isNotEmpty
                                ? null
                                : const Icon(
                                    Icons.person,
                                    color: Colors.white,
                                    size: 40,
                                  ),
                          ),
                          if (_hasListings)
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFBBF24),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 1.5,
                                  ),
                                ),
                                child: const Text(
                                  'SELLER',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 7,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Tapping the name (with its ">" indicator) opens Edit Profile.
                            GestureDetector(
                              onTap: _showEditProfile,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      _loadingProfile ? 'Loading…' : _name,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.chevron_right,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ],
                              ),
                            ),
                            if (_isVip ||
                                (_isSeller &&
                                    (_isVerifiedSeller ||
                                        _isSuperPremiumSeller ||
                                        _verifiedActive))) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  if (_isVip) const SellerBadge.vip(),
                                  if (_isSeller && _verifiedActive)
                                    const SellerBadge.premium(),
                                  if (_isSeller && _isVerifiedSeller)
                                    const SellerBadge.verified(),
                                  if (_isSeller && _isSuperPremiumSeller)
                                    const SellerBadge.elite(),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ── Become a Seller Banner ──────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GestureDetector(
                onTap: _showBecomeSeller,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: _isSeller
                          ? [const Color(0xFF16AE4A), const Color(0xFF0B5E3B)]
                          : [const Color(0xFF1F2937), const Color(0xFF2D5A3D)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          _isSeller
                              ? Icons.dashboard_rounded
                              : Icons.storefront_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _isSeller ? 'Seller Dashboard' : 'Become a Seller',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 17,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _isSeller ? 'Open' : 'Get Started',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 16),

            if (_isSeller) ...[
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _verificationCard(),
              ),
            ],

            const SizedBox(height: 16),

            // ── Account Stats ───────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF0B5E3B).withOpacity(0.2),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 14, 16, 10),
                      child: Text(
                        'Account Stats',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                    ),
                    const Divider(height: 1, thickness: 0.5),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Row(
                        children: [
                          _statItem(
                            _realPlan != null
                                ? _planName
                                : _planEntitlements.isVip
                                ? 'VIP'
                                : _planEntitlements.isFreeMode
                                ? 'Free Launch'
                                : 'No Plan',
                            _realPlan != null
                                ? (_realPlan!.durationDays >= 365
                                      ? 'Yearly Subscription'
                                      : _realPlan!.durationDays >= 30
                                      ? 'Monthly Subscription'
                                      : _realPlan!.durationDays >= 7
                                      ? 'Weekly Subscription'
                                      : 'Subscription')
                                : _planEntitlements.isVip
                                ? 'Elite perks'
                                : _planEntitlements.isFreeMode
                                ? 'Every feature is free'
                                : 'Choose a plan',
                          ),
                          // Sales / Trust Score only mean something for sellers.
                          // A free, non-seller account centers the plan instead.
                          if (!_minimalStats) ...[
                            Container(
                              width: 1,
                              height: 40,
                              color: const Color(0xFFE0E0E0),
                            ),
                            _statItem(
                              '$_salesCount',
                              'Sales',
                              valueColor: const Color(0xFF16AE4A),
                            ),
                            Container(
                              width: 1,
                              height: 40,
                              color: const Color(0xFFE0E0E0),
                            ),
                            _statItem(
                              '$_trustScore%',
                              'Trust Score',
                              valueColor: const Color(0xFF2196F3),
                            ),
                          ],
                        ],
                      ),
                    ),
                    // ── My Reviews (rating received as a seller) ─────────
                    // Hidden for free, non-seller accounts — they can't have
                    // received reviews yet, so "No reviews yet" is just noise.
                    if (!_minimalStats) ...[
                      const Divider(height: 1, thickness: 0.5),
                      InkWell(
                        onTap: _openMyReviews,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                color: Color(0xFFFBBF24),
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _reviewRating.hasReviews
                                      ? '${_reviewRating.average.toStringAsFixed(1)} · ${_reviewRating.count} review${_reviewRating.count == 1 ? '' : 's'}'
                                      : 'No reviews yet',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF1F2937),
                                  ),
                                ),
                              ),
                              const Text(
                                'My Reviews',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF16AE4A),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right,
                                size: 18,
                                color: Color(0xFF16AE4A),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const Divider(height: 1, thickness: 0.5),
                    // ── My Offers (offers made as a buyer + deal states) ─
                    InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const MyOffersPage()),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.pan_tool_outlined,
                              color: Color(0xFF0B5E3B),
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Offers you\'ve made on listings',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF1F2937),
                                ),
                              ),
                            ),
                            Text(
                              'My Offers',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF16AE4A),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: Color(0xFF16AE4A),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1, thickness: 0.5),
                    // ── Blocked Sellers (view + unblock) ─────────────────
                    InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const BlockedSellersPage(),
                        ),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.block_outlined,
                              color: Color(0xFFE57373),
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Sellers you\'ve blocked',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF1F2937),
                                ),
                              ),
                            ),
                            Text(
                              'Blocked Sellers',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF16AE4A),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: Color(0xFF16AE4A),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // ── Details (relocated just below Account Stats) ────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF0B5E3B).withOpacity(0.2),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Details',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _infoRow(
                      Icons.place_outlined,
                      _address.isNotEmpty ? _address : 'Add your address',
                    ),
                    const SizedBox(height: 8),
                    _infoRow(
                      Icons.phone_outlined,
                      _phone.isNotEmpty ? _phone : 'Add your phone number',
                    ),
                    if (_email.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _infoRow(Icons.email_outlined, _email),
                    ],
                    if (_memberSince.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _infoRow(Icons.calendar_month_outlined, _memberSince),
                    ],
                    // ── Shop details (shown once the user is a seller) ──
                    if (_isSeller) ...[
                      const SizedBox(height: 14),
                      const Divider(height: 1, thickness: 0.5),
                      const SizedBox(height: 14),
                      const Text(
                        'Shop',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (_businessName.isNotEmpty) ...[
                        _infoRow(Icons.storefront_outlined, _businessName),
                        const SizedBox(height: 8),
                      ],
                      if (_shopCategory.isNotEmpty) ...[
                        _infoRow(Icons.category_outlined, _shopCategory),
                        const SizedBox(height: 8),
                      ],
                      if (_shopDescription.isNotEmpty)
                        _infoRow(Icons.description_outlined, _shopDescription),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // ── My Listings ─────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'My Listings (${_myListings.length})',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                      if (_myListings.isNotEmpty)
                        GestureDetector(
                          onTap: _openAllListings,
                          child: const Row(
                            children: [
                              Text(
                                'See All',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF16AE4A),
                                ),
                              ),
                              Icon(
                                Icons.chevron_right,
                                size: 18,
                                color: Color(0xFF16AE4A),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_loadingListings)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFF0B5E3B),
                        ),
                      ),
                    )
                  else if (_myListings.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFF0B5E3B).withOpacity(0.2),
                        ),
                      ),
                      child: const Column(
                        children: [
                          Icon(
                            Icons.inventory_2_outlined,
                            size: 40,
                            color: Colors.black26,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'No listings yet.',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.black45,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    // Show only the latest listing; the rest are on "See All".
                    _listingCard(_myListings.first),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ── Premium Plan Action ──────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _premiumSubscriptionButton(),
            ),

            const SizedBox(height: 16),

            // ── Customer Service & Rate Us ───────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: _actionButton(
                      icon: Icons.support_agent,
                      label: 'Customer Service',
                      iconColor: const Color(0xFF16AE4A),
                      onTap: _showCustomerService,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _actionButton(
                      icon: Icons.star_border,
                      label: 'Rate Us',
                      iconColor: const Color(0xFFFBBF24),
                      onTap: _showRateUs,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // ── Log Out ──────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _showLogoutDialog,
                  icon: const Icon(Icons.logout, size: 18),
                  label: const Text(
                    'Log Out',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE53E3E),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 8),

            // ── Delete Account ───────────────────────────────────────
            Center(
              child: TextButton.icon(
                onPressed: _showDeleteAccountDialog,
                icon: const Icon(
                  Icons.delete_forever_outlined,
                  size: 17,
                  color: Colors.black38,
                ),
                label: const Text(
                  'Delete account',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Colors.black38,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 100),
          ],
        ),
      ),

      // ── Bottom Nav ─────────────────────────────────────────────────
      // Shared bar + zero-length route transitions (see instantRoute), so it
      // stays visually fixed instead of sliding in with each tab.
      bottomNavigationBar: AppBottomNav(
        currentIndex: _selectedIndex,
        onTap: _onTabTapped,
        hasUnseenAnnouncements: _hasUnseenAnnouncements,
      ),
    );
  }

  // ── Helper Widgets ──────────────────────────────────────────────────────
  Widget _infoRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 15, color: const Color(0xFF6B8578)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            text,
            style: const TextStyle(fontSize: 13, color: Color(0xFF1F2937)),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _statItem(
    String value,
    String label, {
    Color valueColor = const Color(0xFF1F2937),
  }) {
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: valueColor,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Color(0xFF6B8578)),
          ),
        ],
      ),
    );
  }

  Widget _listingCard(Map<String, dynamic> row) {
    final title = (row['title'] as String?) ?? 'Untitled';
    final price = _formatPrice(row['price']);
    final imageUrl = (row['image_url'] as String?)?.trim() ?? '';
    final status = ((row['status'] as String?) ?? 'active');
    final created = _relativeTime(row['created_at']);

    return GestureDetector(
      onTap: () async {
        final result = await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProductDetailPage(
              name: title,
              price: price,
              image: imageUrl.isNotEmpty ? imageUrl : 'images/animartLOGO.png',
              images:
                  (row['image_urls'] as List?)
                      ?.map((e) => '$e')
                      .where((e) => e.trim().isNotEmpty)
                      .toList() ??
                  const [],
              description: (row['description'] as String?) ?? '',
              condition: (row['condition'] as String?) ?? '',
              sellerName: _name,
              location: (row['location'] as String?) ?? '',
              breed: (row['breed'] as String?) ?? '',
              age: (row['age'] as String?) ?? '',
              weight: (row['weight'] as String?) ?? '',
              createdAt: '${row['created_at'] ?? ''}',
              listingId: '${row['id'] ?? ''}',
              sellerId: '${row['seller_id'] ?? ''}',
              status: status,
            ),
          ),
        );
        if (result == 'deleted' || result == 'updated') _loadMyListings();
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF0B5E3B).withOpacity(0.2)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              child: _listingImage(imageUrl),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: const Color(0xFF5CC898),
                    child: Text(
                      _initial,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          price,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF16AE4A),
                          ),
                        ),
                        if (created.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            created,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.black38,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFA7F3D0),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFC2EDD9)),
                    ),
                    child: Text(
                      status[0].toUpperCase() + status.substring(1),
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF27803F),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Renders a listing image from a network URL or bundled asset.
  Widget _listingImage(String path) {
    Widget placeholder() => Container(
      width: double.infinity,
      height: 140,
      color: const Color(0xFFA7F3D0),
      alignment: Alignment.center,
      child: Image.asset(
        'images/animartLOGO.png',
        width: 44,
        height: 44,
        fit: BoxFit.contain,
      ),
    );
    if (path.trim().isEmpty) return placeholder();
    return path.startsWith('http')
        ? Image.network(
            path,
            width: double.infinity,
            height: 140,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => placeholder(),
          )
        : Image.asset(
            path,
            width: double.infinity,
            height: 140,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => placeholder(),
          );
  }

  // ── Premium Subscription button (navigates to the plans page) ─────────────
  Widget _premiumSubscriptionButton() {
    final String title;
    final String subtitle;
    if (_planName == 'Animart Elite') {
      title = 'View Subscription';
      subtitle = "You're on Animart Elite — view your plan";
    } else if (_planEntitlements.isVip) {
      title = 'VIP Member';
      subtitle = 'You have every Elite perk — view plans';
    } else if (_planEntitlements.isFreeMode) {
      // Never VIP wording here: free mode is for everyone.
      title = 'Free Launch Period';
      subtitle = 'Every feature is free — no plan needed';
    } else if (_planName == 'Animart Pro') {
      title = 'Upgrade Plan';
      subtitle = 'Go Elite for top placement and homepage banner';
    } else if (_planName == 'Animart Essential') {
      title = 'Upgrade Plan';
      subtitle = 'Unlock more listings and full analytics';
    } else if (_planName == 'Animart Basic') {
      title = 'Upgrade Plan';
      subtitle = 'Get more listings, badges, and seller tools';
    } else {
      title = 'Choose a Plan';
      subtitle = 'Activate a subscription to unlock seller features';
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _openPlansPage,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFA7F3D0), Color(0xFFD3F0E4)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: const Color(0xFF0B5E3B).withOpacity(0.45),
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0B5E3B).withOpacity(0.12),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                ),
                child: const Icon(
                  Icons.workspace_premium,
                  color: Color(0xFF0B5E3B),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right,
                color: Color(0xFF0B5E3B),
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF0B5E3B).withOpacity(0.2)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: iconColor, size: 18),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: iconColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Benefit Row widget ────────────────────────────────────────────────────────
class _BenefitRow extends StatelessWidget {
  final IconData icon;
  final String text;
  const _BenefitRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: const Color(0xFF16AE4A)),
        const SizedBox(width: 8),
        Text(
          text,
          style: const TextStyle(fontSize: 12, color: Color(0xFF1F2937)),
        ),
      ],
    );
  }
}

// ── Premium Subscription page ──────────────────────────────────────────────
/// Full-screen plan-selection and subscription request page.
/// Plans and benefits are driven by [SubscriptionService] entitlements.
/// All plan requests require payment proof/reference and admin approval.
class PremiumSubscriptionPage extends StatefulWidget {
  final String currentPlanLabel;
  const PremiumSubscriptionPage({super.key, this.currentPlanLabel = 'None'});

  @override
  State<PremiumSubscriptionPage> createState() =>
      _PremiumSubscriptionPageState();
}

class _PremiumSubscriptionPageState extends State<PremiumSubscriptionPage> {
  static const Color _green = Color(0xFF0B5E3B);
  static const Color _greenMid = Color(0xFF16AE4A);
  static const Color _dark = Color(0xFF1F2937);

  bool _loading = true;
  PlanEntitlements _entitlements = PlanEntitlements.none;
  Map<String, PlanPricing> _prices = const {};
  PaymentDetails _payment = const PaymentDetails();
  Map<String, dynamic>? _latestSubscription;
  String? _selectedPlanId;
  final _referenceController = TextEditingController();
  XFile? _receiptFile;
  Uint8List? _receiptBytes;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
    SubscriptionService.enabledNotifier.addListener(_load);
  }

  @override
  void dispose() {
    SubscriptionService.enabledNotifier.removeListener(_load);
    _referenceController.dispose();
    super.dispose();
  }

  /// Subscriptions are disabled by the admin: plan buying is paused.
  bool get _freeMode => _entitlements.isFreeMode;

  Future<void> _load() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      SubscriptionService.activeEntitlements(),
      SubscriptionService.fetchPricing(),
      SubscriptionService.fetchPaymentDetails(),
      SubscriptionService.currentSubscription(),
    ]);
    if (!mounted) return;
    final entitlements = results[0] as PlanEntitlements;
    setState(() {
      _entitlements = entitlements;
      _prices = (results[1] as Map<String, PlanPricing>?) ?? const {};
      _payment = (results[2] as PaymentDetails?) ?? const PaymentDetails();
      _latestSubscription = results[3] as Map<String, dynamic>?;
      // A VIP with no plan has planId 'vip', which isn't a plan card.
      _selectedPlanId ??=
          SubscriptionService.plans.any((p) => p.id == entitlements.planId)
          ? entitlements.planId
          : SubscriptionService.plans.first.id;
      _loading = false;
    });
  }

  bool get _hasPendingRequest =>
      (_latestSubscription?['status'] as String?) == 'pending';

  String get _pendingPlanLabel =>
      (_latestSubscription?['plan'] as String?)?.trim() ?? '';

  AppPlan? get _selectedPlan => _selectedPlanId == null
      ? null
      : SubscriptionService.planById(_selectedPlanId!);

  String _planPriceLabel(AppPlan plan) {
    final pricing = _prices[plan.id];
    final base = pricing?.price ?? plan.price.toDouble();
    final effective = pricing?.effectivePrice ?? plan.price.toDouble();
    final amount = effective <= 0 ? 0 : effective.round();
    if (amount == 0) {
      return 'Free for ${plan.durationLabel}';
    }
    final suffix = plan.billingCycle == 'weekly'
        ? 'week'
        : plan.billingCycle == 'yearly'
        ? 'year'
        : 'month';
    final discounted = pricing?.discounted == true && base > effective;
    if (discounted) {
      return '₱${_peso(amount)} / $suffix (was ₱${_peso(base.round())})';
    }
    return '₱${_peso(amount)} / $suffix';
  }

  /// 2999 -> "2,999", matching the admin website's price display.
  static String _peso(int amount) {
    final digits = '$amount';
    final out = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
      out.write(digits[i]);
    }
    return out.toString();
  }

  String _planCapacityLabel(AppPlan plan) {
    final pricing = _prices[plan.id];
    final cap = pricing?.listingCapacity ?? plan.maxActiveListings;
    if (cap == null) return 'Unlimited active listings';
    return 'Up to $cap active listings';
  }

  Future<void> _pickReceipt() async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _receiptFile = file;
        _receiptBytes = bytes;
      });
    } catch (_) {
      if (!mounted) return;
      showTopMessage(context, 'Could not select receipt image.', isError: true);
    }
  }

  Future<void> _submitRequest() async {
    final plan = _selectedPlan;
    if (plan == null) return;
    // The admin may have started a free launch period since this page
    // loaded: never start a payment while subscriptions are disabled.
    if (!await SubscriptionService.subscriptionsEnabled()) {
      if (!mounted) return;
      showTopMessage(
        context,
        'Plans are paused during the free launch period. Every feature is free.',
      );
      await _load();
      return;
    }
    if (!mounted) return;
    if (_hasPendingRequest) {
      showTopMessage(
        context,
        'You already have a pending subscription request awaiting admin approval.',
        isError: true,
      );
      return;
    }
    final ref = _referenceController.text.trim();
    if (ref.isEmpty) {
      showTopMessage(
        context,
        'Please enter your payment/reference number.',
        isError: true,
      );
      return;
    }
    final bytes = _receiptBytes;
    final file = _receiptFile;
    if (bytes == null || file == null) {
      showTopMessage(
        context,
        'Please attach your receipt or payment proof image.',
        isError: true,
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final filename = file.name.isNotEmpty
          ? file.name
          : file.path.split(RegExp(r'[\\/]')).last;
      final receiptPath = await SubscriptionService.uploadReceipt(
        bytes,
        filename,
      );
      final pricing = _prices[plan.id];
      final err = await SubscriptionService.requestPlan(
        plan,
        receiptPath: receiptPath,
        referenceNumber: ref,
        effectivePrice: pricing?.effectivePrice,
      );
      if (!mounted) return;
      if (err != null) {
        showTopMessage(context, err, isError: true);
        return;
      }
      _referenceController.clear();
      setState(() {
        _receiptFile = null;
        _receiptBytes = null;
      });
      await _load();
      if (!mounted) return;
      showTopMessage(
        context,
        '${plan.label} request submitted. Features unlock after admin approval.',
      );
    } on ReceiptUploadException catch (e) {
      if (!mounted) return;
      showTopMessage(context, e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      showTopMessage(
        context,
        friendlyError(
          e,
          action: 'submit subscription request',
          fallback: 'Could not submit your subscription request.',
        ),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// Plan features in the same order and wording as the admin website's
  /// plan cards. Features a plan lacks are listed too (`included: false`)
  /// and drawn crossed out, so plans are easy to compare.
  List<({String label, bool included})> _benefitsFor(AppPlan plan) {
    return [
      (label: _planCapacityLabel(plan), included: true),
      if (plan.price == 0) (label: '1-month free trial', included: true),
      (
        label: plan.superPremiumBadge
            ? 'Verified + Elite seller badge'
            : 'Verified seller badge',
        included: plan.verifiedBadge,
      ),
      (
        label: switch (plan.analyticsAccess) {
          AnalyticsAccess.basic => 'Basic analytics report',
          AnalyticsAccess.full => 'Full analytics suite',
          AnalyticsAccess.none => 'Analytics report',
        },
        included: plan.analyticsAccess != AnalyticsAccess.none,
      ),
      (
        label: plan.placementTier == PlacementTier.top
            ? 'Top listing placement'
            : 'Priority listing placement',
        included: plan.placementTier != PlacementTier.none,
      ),
      (label: 'Chat support', included: plan.chatSupport),
      (label: 'Featured on homepage banner', included: plan.homepageBanner),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedPlan;
    return Scaffold(
      backgroundColor: const Color(0xFFF4FBF6),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: _dark,
        title: const Text(
          'Subscription Plans',
          style: TextStyle(fontWeight: FontWeight.w700, color: _dark),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _green))
          : RefreshIndicator(
              color: _green,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  _buildCurrentStatusCard(),
                  const SizedBox(height: 14),
                  if (_hasPendingRequest) _buildPendingCard(),
                  if (_hasPendingRequest) const SizedBox(height: 14),
                  // Free launch period: no plan cards, prices or payment.
                  // A pending request stays as it is (shown above).
                  if (_freeMode)
                    _buildFreeLaunchCard()
                  else ...[
                    const Text(
                      'Choose the plan that fits your selling goals',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.black54,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...SubscriptionService.plans.map(_buildPlanCard),
                    const SizedBox(height: 18),
                    if (!_hasPendingRequest) _buildRequestSection(selected),
                    const SizedBox(height: 18),
                    _buildPaymentDetailsCard(),
                  ],
                ],
              ),
            ),
    );
  }

  /// Shown in place of the plan cards while subscriptions are disabled.
  Widget _buildFreeLaunchCard() {
    const items = [
      'Unlimited active listings',
      'Full analytics suite',
      'Chat support',
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFBBE5D2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.celebration_rounded, color: _green, size: 22),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Free launch period',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _dark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Every feature is free while AniMart launches. '
            'No plan or payment is needed. Plans will be available again later.',
            style: TextStyle(fontSize: 13, color: Colors.black54, height: 1.4),
          ),
          const SizedBox(height: 12),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    color: _green,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(item, style: const TextStyle(fontSize: 13)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCurrentStatusCard() {
    final active = _entitlements.isActive;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_green, _greenMid],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.workspace_premium_rounded,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  active ? _entitlements.planLabel : 'No active subscription',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _entitlements.isVip
                      ? 'As a VIP you have every Animart Elite perk.'
                      : _freeMode
                      ? 'Free launch period: every feature is free.'
                      : active
                      ? 'Benefits are active because your subscription is approved.'
                      : 'Features are limited until a plan is admin-approved.',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingCard() {
    final status = (_latestSubscription?['status'] as String?) ?? 'pending';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.hourglass_top_rounded,
            color: Color(0xFFB45309),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Pending request${_pendingPlanLabel.isNotEmpty ? ' for $_pendingPlanLabel' : ''} ($status). '
              'Your selected benefits will be available only after admin approval.',
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF92400E),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanCard(AppPlan plan) {
    final selected = _selectedPlanId == plan.id;
    final isCurrent = _entitlements.isActive && _entitlements.planId == plan.id;
    final benefits = _benefitsFor(plan);
    return GestureDetector(
      onTap: _hasPendingRequest
          ? null
          : () => setState(() => _selectedPlanId = plan.id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? _green : const Color(0xFFE5E7EB),
            width: selected ? 1.6 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              plan.label,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: _dark,
                              ),
                            ),
                          ),
                          if (plan.popular) ...[
                            const SizedBox(width: 8),
                            _pill('POPULAR', const Color(0xFFA7F3D0), _green),
                          ],
                          if (isCurrent) ...[
                            const SizedBox(width: 8),
                            _pill(
                              'CURRENT',
                              const Color(0xFFEFF6FF),
                              const Color(0xFF2563EB),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        plan.description,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: selected ? _green : Colors.black26,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              _planPriceLabel(plan),
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: _dark,
              ),
            ),
            Text(
              'Duration: ${plan.durationLabel}',
              style: const TextStyle(fontSize: 12.5, color: Colors.black54),
            ),
            const SizedBox(height: 12),
            ...benefits.map(
              (b) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      b.included
                          ? Icons.check_circle_rounded
                          : Icons.cancel_outlined,
                      size: 17,
                      color: b.included ? _green : Colors.black26,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        b.label,
                        style: TextStyle(
                          fontSize: 13,
                          color: b.included
                              ? const Color(0xFF1F2937)
                              : Colors.black38,
                          decoration: b.included
                              ? null
                              : TextDecoration.lineThrough,
                          decorationColor: Colors.black38,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'Admin approval required before benefits activate',
              style: TextStyle(fontSize: 11.5, color: Colors.black45),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: fg,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  Widget _buildRequestSection(AppPlan? selected) {
    if (selected == null) return const SizedBox.shrink();
    final isCurrent =
        _entitlements.isActive && _entitlements.planId == selected.id;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Request Subscription',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _dark,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Submit your ${selected.label} request with payment proof and reference number. '
            'Benefits are applied only after admin approval.',
            style: const TextStyle(
              fontSize: 12.5,
              color: Colors.black54,
              height: 1.4,
            ),
          ),
          if (isCurrent) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFA7F3D0),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'This plan is currently active on your account.',
                style: TextStyle(fontSize: 12.5, color: Color(0xFF1A7A55)),
              ),
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: _referenceController,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'GCash Reference Number',
              hintText: 'Enter the reference number from your payment',
              filled: true,
              fillColor: const Color(0xFFF9FAFB),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _green, width: 1.4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: _submitting ? null : _pickReceipt,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFFA7F3D0),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      _receiptFile == null
                          ? Icons.upload_file_rounded
                          : Icons.receipt_long_rounded,
                      color: _green,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _receiptFile == null
                              ? 'Attach receipt or payment proof'
                              : 'Receipt selected',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: _dark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _receiptFile == null
                              ? 'Required for admin approval (including Basic trial)'
                              : (_receiptFile!.name.isNotEmpty
                                    ? _receiptFile!.name
                                    : 'Image ready to upload'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.black38,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: (_submitting || isCurrent) ? null : _submitRequest,
              style: ElevatedButton.styleFrom(
                backgroundColor: _green,
                disabledBackgroundColor: Colors.black12,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              child: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      isCurrent ? 'Current Plan' : 'Submit for Admin Approval',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentDetailsCard() {
    final accounts = _payment.accounts;
    if (accounts.isEmpty && _payment.instructions.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.account_balance_wallet_outlined,
                color: _green,
                size: 20,
              ),
              SizedBox(width: 8),
              Text(
                'Payment Details',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _dark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_payment.instructions.trim().isNotEmpty) ...[
            Text(
              _payment.instructions.trim(),
              style: const TextStyle(
                fontSize: 12.5,
                color: Colors.black54,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 10),
          ],
          ...accounts.map(
            (a) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (a.name.trim().isNotEmpty)
                    Text(
                      a.name.trim(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _dark,
                      ),
                    ),
                  if (a.number.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    SelectableText(
                      a.number.trim(),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _green,
                      ),
                    ),
                  ],
                  if (a.hasQr) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(
                        a.qrUrl,
                        height: 160,
                        width: 160,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const Text(
            'Pay using the details above, then submit your receipt and reference number for admin approval.',
            style: TextStyle(fontSize: 12, color: Colors.black45, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// Full-screen "Edit Profile" page.
///
/// Layout is modeled on a social-app style edit screen: a centered avatar with
/// an "Edit picture or avatar" action on top, followed by label/value rows
/// separated by thin dividers. It edits the same fields as the old popup
/// (name, phone, address, house number) and persists them via [onSave].
class _EditProfilePage extends StatefulWidget {
  final String initialName;
  final String initialPhone;
  final String initialAddress;
  final String initialHouse;
  final String initialAvatarUrl;
  // Details extras (read-only) + shop details (editable, seller-only).
  final String email;
  final String memberSince;
  final bool isSeller;
  final String initialBusinessName;
  final String initialShopCategory;
  final String initialShopDescription;
  final String initialContactPhone;
  final String initialWhatsapp;
  final String initialViber;
  final String initialContactEmail;
  final String initialFacebook;
  final Future<String?> Function({
    required String name,
    required String phone,
    required String address,
    required String houseNumber,
    required String businessName,
    required String shopCategory,
    required String shopDescription,
    String contactPhone,
    String whatsapp,
    String viber,
    String contactEmail,
    String facebook,
    PhCity? location,
  })
  onSave;
  final ValueChanged<String> onAvatarChanged;

  const _EditProfilePage({
    required this.initialName,
    required this.initialPhone,
    required this.initialAddress,
    required this.initialHouse,
    required this.initialAvatarUrl,
    required this.email,
    required this.memberSince,
    required this.isSeller,
    required this.initialBusinessName,
    required this.initialShopCategory,
    required this.initialShopDescription,
    required this.initialContactPhone,
    required this.initialWhatsapp,
    required this.initialViber,
    required this.initialContactEmail,
    required this.initialFacebook,
    required this.onSave,
    required this.onAvatarChanged,
  });

  @override
  State<_EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<_EditProfilePage> {
  static const Color _accent = Color(0xFF16AE4A);
  static const Color _dark = Color(0xFF1F2937);
  static const Color _line = Color(0xFFEAF2EE);

  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _houseCtrl;
  late final TextEditingController _businessCtrl;
  late final TextEditingController _shopDescCtrl;
  late final TextEditingController _contactPhoneCtrl;
  late final TextEditingController _whatsappCtrl;
  late final TextEditingController _viberCtrl;
  late final TextEditingController _contactEmailCtrl;
  late final TextEditingController _facebookCtrl;
  late String _shopCategory;
  late String _avatarUrl;
  // Address is picked from the PH city/municipality gazetteer, not typed.
  late String _address;
  PhCity? _pickedCity;
  bool _isSaving = false;
  bool _uploadingAvatar = false;

  static const List<String> _categories = kShopCategories;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
    _phoneCtrl = TextEditingController(text: widget.initialPhone);
    _address = widget.initialAddress;
    _houseCtrl = TextEditingController(text: widget.initialHouse);
    _businessCtrl = TextEditingController(text: widget.initialBusinessName);
    _shopDescCtrl = TextEditingController(text: widget.initialShopDescription);
    _contactPhoneCtrl = TextEditingController(text: widget.initialContactPhone);
    _whatsappCtrl = TextEditingController(text: widget.initialWhatsapp);
    _viberCtrl = TextEditingController(text: widget.initialViber);
    _contactEmailCtrl = TextEditingController(text: widget.initialContactEmail);
    _facebookCtrl = TextEditingController(text: widget.initialFacebook);
    _shopCategory = widget.initialShopCategory;
    _avatarUrl = widget.initialAvatarUrl;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _houseCtrl.dispose();
    _businessCtrl.dispose();
    _shopDescCtrl.dispose();
    _contactPhoneCtrl.dispose();
    _whatsappCtrl.dispose();
    _viberCtrl.dispose();
    _contactEmailCtrl.dispose();
    _facebookCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    final error = await widget.onSave(
      name: _nameCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      address: _address.trim(),
      location: _pickedCity,
      houseNumber: _houseCtrl.text.trim(),
      businessName: _businessCtrl.text.trim(),
      shopCategory: _shopCategory,
      shopDescription: _shopDescCtrl.text.trim(),
      contactPhone: _contactPhoneCtrl.text.trim(),
      whatsapp: _whatsappCtrl.text.trim(),
      viber: _viberCtrl.text.trim(),
      contactEmail: _contactEmailCtrl.text.trim(),
      facebook: _facebookCtrl.text.trim(),
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() => _isSaving = false);
      showTopMessage(context, error);
    }
  }

  // Lets the user pick a photo source, then uploads and saves it as the avatar.
  Future<void> _changeAvatar() async {
    if (_uploadingAvatar) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFDCEFE6),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined, color: _accent),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined, color: _accent),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null) return;
    await _uploadAvatar(source);
  }

  /// Opens the crop editor so the user can frame their photo as a square
  /// before upload. Returns null if they cancel.
  Future<CroppedFile?> _cropToSquare(String sourcePath) async {
    return ImageCropper().cropImage(
      sourcePath: sourcePath,
      aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: 90,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Adjust photo',
          toolbarColor: _accent,
          toolbarWidgetColor: Colors.white,
          backgroundColor: Colors.black,
          activeControlsWidgetColor: _accent,
          initAspectRatio: CropAspectRatioPreset.square,
          lockAspectRatio: true,
          cropStyle: CropStyle.circle,
          aspectRatioPresets: const [CropAspectRatioPreset.square],
        ),
        IOSUiSettings(
          title: 'Adjust photo',
          aspectRatioLockEnabled: true,
          resetAspectRatioEnabled: false,
          cropStyle: CropStyle.circle,
          aspectRatioPresets: const [CropAspectRatioPreset.square],
        ),
        WebUiSettings(context: context, presentStyle: WebPresentStyle.dialog),
      ],
    );
  }

  Future<void> _uploadAvatar(ImageSource source) async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      showTopMessage(context, 'You are not signed in. Please log in again.');
      return;
    }
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 90,
      );
      if (picked == null) return; // user cancelled
      if (!mounted) return;

      // Let the user crop/adjust to a square before uploading.
      final cropped = await _cropToSquare(picked.path);
      if (cropped == null) return; // user cancelled the crop

      setState(() => _uploadingAvatar = true);
      final bytes = await cropped.readAsBytes();

      // Upload the new profile picture to Cloudinary (folder `user_profile`).
      final url = await uploadToCloudinary(
        bytes,
        '${user.id}.jpg',
        folder: 'user_profile',
      );
      if (url == null) {
        throw Exception('Image upload failed.');
      }

      // Remove the previous picture from Cloudinary so it's truly replaced.
      // Runs while the DB still references the old URL (best-effort).
      await deleteCurrentAvatarImage();

      // Persist the new URL on the user's row.
      await supabase
          .from('users')
          .update({'avatar_url': url})
          .eq('id', user.id);

      if (!mounted) return;
      setState(() {
        _avatarUrl = url;
        _uploadingAvatar = false;
      });
      widget.onAvatarChanged(url);
      showTopMessage(
        context,
        'Profile picture updated!',
        isError: false,
        backgroundColor: _accent,
      );
    } catch (e) {
      debugPrint('Avatar upload failed: $e');
      if (!mounted) return;
      setState(() => _uploadingAvatar = false);
      showTopMessage(
        context,
        friendlyError(
          e,
          action: 'update_avatar',
          fallback: 'Could not update your picture. Please try again.',
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: _dark),
          onPressed: _isSaving ? null : () => Navigator.pop(context),
        ),
        title: const Text(
          'Edit Profile',
          style: TextStyle(
            color: _dark,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          _isSaving
              ? const Padding(
                  padding: EdgeInsets.only(right: 20),
                  child: Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: _accent,
                      ),
                    ),
                  ),
                )
              : TextButton(
                  onPressed: _save,
                  child: const Text(
                    'Save',
                    style: TextStyle(
                      color: _accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: _line),
        ),
      ),
      body: ListView(
        children: [
          const SizedBox(height: 26),
          // ── Avatar + edit action ───────────────────────────────────────
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: _uploadingAvatar ? null : _changeAvatar,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          color: const Color(0xFF4A9B73),
                          shape: BoxShape.circle,
                          border: Border.all(color: _line, width: 2),
                          image: _avatarUrl.isNotEmpty
                              ? DecorationImage(
                                  image: NetworkImage(_avatarUrl),
                                  fit: BoxFit.cover,
                                )
                              : null,
                        ),
                        child: _avatarUrl.isNotEmpty
                            ? null
                            : const Icon(
                                Icons.person,
                                color: Colors.white,
                                size: 48,
                              ),
                      ),
                      // Loading overlay while uploading.
                      if (_uploadingAvatar)
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.black.withOpacity(0.35),
                            ),
                            child: const Center(
                              child: SizedBox(
                                width: 26,
                                height: 26,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      // Camera badge.
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: _accent,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                          ),
                          child: const Icon(
                            Icons.photo_camera,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: _uploadingAvatar ? null : _changeAvatar,
                  child: const Text(
                    'Edit picture or avatar',
                    style: TextStyle(
                      color: _accent,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionHeader('Details'),
          _row('Name', _nameCtrl, 'Your full name'),
          _row(
            'Phone',
            _phoneCtrl,
            'Your phone number',
            type: TextInputType.phone,
            formatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(11),
            ],
          ),
          _addressRow(),
          if (widget.email.isNotEmpty) _readonlyRow('Email', widget.email),
          if (widget.memberSince.isNotEmpty)
            _readonlyRow('Member', widget.memberSince),
          // ── Shop details (sellers only) ──
          if (widget.isSeller) ...[
            _sectionHeader('Shop'),
            _row('Shop Name', _businessCtrl, 'Shop / Farm name'),
            _categoryRow(),
            _row('Description', _shopDescCtrl, 'What you sell', maxLines: 2),
            _sectionHeader('Contact options (optional)'),
            _hintText(
              'Extra ways to reach you, shown as buttons on your public '
              'seller profile. All optional — buyers can always message you '
              'in the app. Leave any blank to hide it.',
            ),
            _row(
              'Phone',
              _contactPhoneCtrl,
              'Public number (call & SMS)',
              type: TextInputType.phone,
              formatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(13),
              ],
            ),
            _row(
              'WhatsApp',
              _whatsappCtrl,
              'WhatsApp number',
              type: TextInputType.phone,
              formatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(13),
              ],
            ),
            _row(
              'Viber',
              _viberCtrl,
              'Viber number',
              type: TextInputType.phone,
              formatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(13),
              ],
            ),
            _row(
              'Email',
              _contactEmailCtrl,
              'Public contact email',
              type: TextInputType.emailAddress,
            ),
            _row(
              'Facebook',
              _facebookCtrl,
              'facebook.com/yourpage',
              type: TextInputType.url,
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // Section heading row (e.g. "Details", "Shop").
  Widget _sectionHeader(String label) {
    return Container(
      width: double.infinity,
      color: const Color(0xFFF7FBF9),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: _accent,
        ),
      ),
    );
  }

  // A small explanatory caption under a section header.
  Widget _hintText(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          color: Colors.black45,
          height: 1.3,
        ),
      ),
    );
  }

  // A read-only label/value row for fields that can't be edited here.
  Widget _readonlyRow(String label, String value) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _line)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          SizedBox(
            width: 104,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 16,
                color: _dark,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 16, color: Colors.black45),
            ),
          ),
        ],
      ),
    );
  }

  // Tappable address row that opens the searchable PH city/municipality
  // picker instead of a free-text box.
  Widget _addressRow() {
    return InkWell(
      onTap: _pickAddress,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: _line)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            const SizedBox(
              width: 104,
              child: Text(
                'Address',
                style: TextStyle(
                  fontSize: 16,
                  color: _dark,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Expanded(
              child: Text(
                _address.isNotEmpty
                    ? _address
                    : 'Select your city/municipality',
                style: TextStyle(
                  fontSize: 16,
                  color: _address.isNotEmpty ? _dark : Colors.black38,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(
              Icons.keyboard_arrow_down,
              color: Colors.black38,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAddress() async {
    final city = await showCityPicker(
      context,
      selectedLabel: _address,
      title: 'Your Address',
      subtitle:
          'Search and select your city or municipality — your listings '
          'and "near you" distances are based on it.',
    );
    if (city == null || !mounted) return;
    setState(() {
      _pickedCity = city;
      _address = city.label;
    });
  }

  // Tappable category row that opens a picker.
  Widget _categoryRow() {
    return InkWell(
      onTap: _pickCategory,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: _line)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            const SizedBox(
              width: 104,
              child: Text(
                'Category',
                style: TextStyle(
                  fontSize: 16,
                  color: _dark,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Expanded(
              child: Text(
                _shopCategory.isNotEmpty ? _shopCategory : 'Select category',
                style: TextStyle(
                  fontSize: 16,
                  color: _shopCategory.isNotEmpty ? _dark : Colors.black38,
                ),
              ),
            ),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: Colors.black38,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickCategory() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFDCEFE6),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 8),
              ..._categories.map(
                (c) => ListTile(
                  title: Text(c),
                  trailing: _shopCategory == c
                      ? const Icon(Icons.check_circle_rounded, color: _accent)
                      : null,
                  onTap: () => Navigator.pop(ctx, c),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (picked != null) setState(() => _shopCategory = picked);
  }

  // A single label/value row: fixed-width label on the left, inline editable
  // text field on the right, with a thin divider beneath.
  Widget _row(
    String label,
    TextEditingController ctrl,
    String hint, {
    TextInputType type = TextInputType.text,
    int maxLines = 1,
    List<TextInputFormatter>? formatters,
  }) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _line)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: SizedBox(
              width: 104,
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  color: _dark,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          Expanded(
            child: TextField(
              controller: ctrl,
              keyboardType: type,
              inputFormatters: formatters,
              maxLines: maxLines,
              style: const TextStyle(fontSize: 16, color: _dark),
              cursorColor: _accent,
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: InputBorder.none,
                hintText: hint,
                hintStyle: const TextStyle(color: Colors.black38, fontSize: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small status dot used in the Customer Service sheet.
class _Dot extends StatelessWidget {
  const _Dot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 7,
      height: 7,
      decoration: const BoxDecoration(
        color: Color(0xFF16AE4A),
        shape: BoxShape.circle,
      ),
    );
  }
}
