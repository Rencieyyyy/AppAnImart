import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../friendly_error.dart';
import '../main.dart';

/// Analytics access level granted by an active subscription.
enum AnalyticsAccess { none, basic, full }

/// Listing placement tier used for feed ranking.
/// Higher value means higher placement.
enum PlacementTier { none, priority, top }

/// One purchasable subscription plan shown in the AniMart app.
class AppPlan {
  /// Stable app-facing id used inside the Flutter UI.
  final String id; // 'basic' | 'essential' | 'pro' | 'elite'

  /// Display name shown to the user AND stored in `subscriptions.plan`.
  final String label;

  /// Short description shown under the plan name.
  final String description;

  /// Base price in PHP for the plan's billing period.
  final int price;

  /// Human-readable duration (e.g. "1 month", "1 week", "1 year").
  final String durationLabel;

  /// Subscription duration in days used by the app for display/logic.
  final int durationDays;

  /// Billing cycle stored with the subscription request.
  /// 'monthly' (30d), 'weekly' (7d), or 'yearly' (365d).
  final String billingCycle;

  /// Maximum number of active listings allowed. `null` means unlimited.
  final int? maxActiveListings;

  /// Whether the plan grants a standard verified seller badge.
  final bool verifiedBadge;

  /// Whether the plan grants the Super Premium badge (in addition to verified).
  final bool superPremiumBadge;

  /// Analytics access included with the plan.
  final AnalyticsAccess analyticsAccess;

  /// Listing placement priority included with the plan.
  final PlacementTier placementTier;

  /// Whether the plan includes in-app chat support.
  final bool chatSupport;

  /// Whether the plan includes featured placement on the homepage banner.
  final bool homepageBanner;

  /// Optional highlight tag for UI emphasis.
  final bool popular;

  const AppPlan({
    required this.id,
    required this.label,
    required this.description,
    required this.price,
    required this.durationLabel,
    required this.durationDays,
    required this.billingCycle,
    required this.maxActiveListings,
    required this.verifiedBadge,
    required this.superPremiumBadge,
    required this.analyticsAccess,
    required this.placementTier,
    required this.chatSupport,
    required this.homepageBanner,
    this.popular = false,
  });

  bool get hasUnlimitedListings => maxActiveListings == null;

  /// Price label including duration, e.g. "₱99 / week", "Free for 1 month".
  String get priceLabel {
    if (price == 0) return 'Free for $durationLabel';
    final period = switch (billingCycle) {
      'weekly' => 'week',
      'yearly' => 'year',
      _ => 'month',
    };
    return '₱$price / $period';
  }

  /// Short plan period suffix for compact UI.
  String get periodSuffix => switch (billingCycle) {
        'weekly' => '/ week',
        'yearly' => '/ year',
        _ => '/ month',
      };

  /// Human-readable listing limit label.
  String get listingLimitLabel => hasUnlimitedListings
      ? 'Unlimited active listings'
      : 'Up to $maxActiveListings active listings';
}

/// Feature entitlements resolved from the user's active, admin-approved
/// subscription. A user without an active approved subscription gets [none].
class PlanEntitlements {
  final String planId;
  final String planLabel;
  final bool isActive;
  final int? maxActiveListings; // null => unlimited
  final bool verifiedBadge;
  final bool superPremiumBadge;
  final AnalyticsAccess analyticsAccess;
  final PlacementTier placementTier;
  final bool chatSupport;
  final bool homepageBanner;
  final int durationDays;

  /// The perks come from the VIP role, not (only) a subscription. [planId] /
  /// [planLabel] still name the user's real plan, or 'vip' / 'VIP' if none.
  final bool isVip;

  /// The admin has turned subscriptions off (free launch period). Set for
  /// every user while it lasts, VIP or not; [isVip] still tells VIPs apart.
  final bool isFreeMode;

  const PlanEntitlements({
    required this.planId,
    required this.planLabel,
    required this.isActive,
    required this.maxActiveListings,
    required this.verifiedBadge,
    required this.superPremiumBadge,
    required this.analyticsAccess,
    required this.placementTier,
    required this.chatSupport,
    required this.homepageBanner,
    required this.durationDays,
    this.isVip = false,
    this.isFreeMode = false,
  });

  /// No active, admin-approved subscription: no plan features are available.
  static const none = PlanEntitlements(
    planId: 'none',
    planLabel: 'No Active Plan',
    isActive: false,
    maxActiveListings: 0,
    verifiedBadge: false,
    superPremiumBadge: false,
    analyticsAccess: AnalyticsAccess.none,
    placementTier: PlacementTier.none,
    chatSupport: false,
    homepageBanner: false,
    durationDays: 0,
  );

  bool get hasUnlimitedListings => isActive && maxActiveListings == null;
  bool get canCreateListings => isActive && (maxActiveListings == null || (maxActiveListings ?? 0) > 0);
  bool get hasBasicAnalytics => isActive && analyticsAccess != AnalyticsAccess.none;
  bool get hasFullAnalytics => isActive && analyticsAccess == AnalyticsAccess.full;
  bool get hasPriorityPlacement => isActive && placementTier != PlacementTier.none;
  bool get hasTopPlacement => isActive && placementTier == PlacementTier.top;

  /// Numeric rank for feed ordering (higher = shown earlier).
  int get placementRank => switch (placementTier) {
        PlacementTier.top => 3,
        PlacementTier.priority => 2,
        PlacementTier.none => 1,
      };

  /// Seller-tier label understood by UI/feed code.
  String get sellerTierLabel {
    if (!isActive) return 'None';
    return switch (planId) {
      'elite' => 'Animart Elite',
      'pro' => 'Animart Pro',
      'essential' => 'Animart Essential',
      'basic' => 'Animart Basic',
      _ => 'None',
    };
  }

  static PlanEntitlements fromPlan(AppPlan plan) => PlanEntitlements(
        planId: plan.id,
        planLabel: plan.label,
        isActive: true,
        maxActiveListings: plan.maxActiveListings,
        verifiedBadge: plan.verifiedBadge,
        superPremiumBadge: plan.superPremiumBadge,
        analyticsAccess: plan.analyticsAccess,
        placementTier: plan.placementTier,
        chatSupport: plan.chatSupport,
        homepageBanner: plan.homepageBanner,
        durationDays: plan.durationDays,
      );

  /// Elite perks for a VIP user, keeping their real plan's name (if any).
  static PlanEntitlements forVip(AppPlan? realPlan, {bool freeMode = false}) {
    final elite = SubscriptionService.planById('elite');
    return PlanEntitlements(
      planId: realPlan?.id ?? 'vip',
      planLabel: realPlan?.label ?? 'VIP',
      isActive: true,
      maxActiveListings: elite.maxActiveListings,
      verifiedBadge: elite.verifiedBadge,
      superPremiumBadge: elite.superPremiumBadge,
      analyticsAccess: elite.analyticsAccess,
      placementTier: elite.placementTier,
      chatSupport: elite.chatSupport,
      homepageBanner: elite.homepageBanner,
      durationDays: realPlan?.durationDays ?? 0,
      isVip: true,
      isFreeMode: freeMode,
    );
  }

  /// Free launch period: every feature that works on the user's own account
  /// (listings, analytics, chat support) at the Elite level.
  ///
  /// Badges, placement and the homepage banner stay on the real plan: other
  /// users' feeds rank sellers by their real tier (`seller_tiers`), so
  /// granting them here would only make the app claim a boost nobody sees.
  static PlanEntitlements forFreeMode(AppPlan? realPlan) {
    final elite = SubscriptionService.planById('elite');
    return PlanEntitlements(
      planId: realPlan?.id ?? 'free',
      planLabel: realPlan?.label ?? 'Free launch',
      isActive: true,
      maxActiveListings: elite.maxActiveListings,
      verifiedBadge: realPlan?.verifiedBadge ?? false,
      superPremiumBadge: realPlan?.superPremiumBadge ?? false,
      analyticsAccess: elite.analyticsAccess,
      placementTier: realPlan?.placementTier ?? PlacementTier.none,
      chatSupport: elite.chatSupport,
      homepageBanner: realPlan?.homepageBanner ?? false,
      durationDays: realPlan?.durationDays ?? 0,
      isFreeMode: true,
    );
  }
}

/// Live pricing for one plan from the admin-managed `prices` table.
class PlanPricing {
  /// Base price in PHP before any discount for the plan's period.
  final double price;

  /// Live admin-set discount percent (0 = none).
  final double discountPercent;

  /// Optional admin-configured listing capacity override.
  final int? listingCapacity;

  const PlanPricing({
    required this.price,
    this.discountPercent = 0,
    this.listingCapacity,
  });

  bool get discounted => discountPercent > 0 && price > 0;

  /// Effective price with discount applied.
  double get effectivePrice =>
      discounted ? price * (1 - discountPercent / 100) : price;
}

/// One GCash receiving account from the admin-managed `payment_methods` table.
class PaymentAccount {
  final String id;
  final String name;
  final String number;
  final String qrUrl;

  const PaymentAccount({
    required this.id,
    this.name = '',
    this.number = '',
    this.qrUrl = '',
  });

  bool get hasQr => qrUrl.startsWith('http');
}

/// GCash payment details for the "Pay with GCash" sheet.
class PaymentDetails {
  final List<PaymentAccount> accounts;
  final String instructions;

  const PaymentDetails({this.accounts = const [], this.instructions = ''});

  bool get hasGcash => accounts.isNotEmpty;
}

/// Thrown by [SubscriptionService.uploadReceipt] with a user-facing message.
class ReceiptUploadException implements Exception {
  final String message;
  const ReceiptUploadException(this.message);
  @override
  String toString() => message;
}

/// The user's resolved active subscription state.
class ActivePlan {
  /// Canonical plan label, or 'None' when there is no active approved plan.
  final String label;

  /// 'monthly' | 'weekly' | 'yearly' (informational; 'monthly' when none).
  final String billingCycle;

  const ActivePlan(this.label, this.billingCycle);

  bool get hasActiveSubscription =>
      label != 'None' && SubscriptionService.planForLabel(label) != null;
  AppPlan? get plan => SubscriptionService.planForLabel(label);
}

/// Reads and writes the `subscriptions` table that the admin website manages.
class SubscriptionService {
  SubscriptionService._();

  /// Subscription plans offered in-app, in display order.
  static const List<AppPlan> plans = [
    AppPlan(
      id: 'basic',
      label: 'Animart Basic',
      description: '1-month free trial for new sellers',
      price: 0,
      durationLabel: '1 month',
      durationDays: 30,
      billingCycle: 'monthly',
      maxActiveListings: 3,
      verifiedBadge: false,
      superPremiumBadge: false,
      analyticsAccess: AnalyticsAccess.none,
      placementTier: PlacementTier.none,
      chatSupport: false,
      homepageBanner: false,
    ),
    AppPlan(
      id: 'essential',
      label: 'Animart Essential',
      description: 'Starter plan for growing sellers',
      price: 99,
      durationLabel: '1 week',
      durationDays: 7,
      billingCycle: 'weekly',
      maxActiveListings: 10,
      verifiedBadge: true,
      superPremiumBadge: false,
      analyticsAccess: AnalyticsAccess.basic,
      placementTier: PlacementTier.priority,
      chatSupport: true,
      homepageBanner: false,
    ),
    AppPlan(
      id: 'pro',
      label: 'Animart Pro',
      description: 'For serious livestock traders',
      price: 299,
      durationLabel: '1 month',
      durationDays: 30,
      billingCycle: 'monthly',
      maxActiveListings: null,
      verifiedBadge: true,
      superPremiumBadge: false,
      analyticsAccess: AnalyticsAccess.full,
      placementTier: PlacementTier.priority,
      chatSupport: true,
      homepageBanner: false,
      popular: true,
    ),
    AppPlan(
      id: 'elite',
      label: 'Animart Elite',
      description: 'Maximum visibility and premium benefits',
      price: 2999,
      durationLabel: '1 year',
      durationDays: 365,
      billingCycle: 'yearly',
      maxActiveListings: null,
      verifiedBadge: true,
      superPremiumBadge: true,
      analyticsAccess: AnalyticsAccess.full,
      placementTier: PlacementTier.top,
      chatSupport: true,
      homepageBanner: true,
    ),
  ];

  static AppPlan planById(String id) =>
      plans.firstWhere((p) => p.id == id, orElse: () => plans.first);

  /// Returns the plan matching a canonical/legacy label, or null if unknown.
  static AppPlan? planForLabel(String? label) {
    final canonical = labelForDbPlan(label);
    if (canonical == 'None') return null;
    for (final p in plans) {
      if (p.label == canonical) return p;
    }
    return null;
  }

  /// Live prices and promo discounts keyed by app-facing plan id.
  /// Tries new plan names first, then legacy names for compatibility.
  static Future<Map<String, PlanPricing>> fetchPricing() async {
    const idByPlan = {
      'Animart Basic': 'basic',
      'Basic': 'basic',
      'Free': 'basic',
      'Animart Essential': 'essential',
      'Essential': 'essential',
      'Animart Pro': 'pro',
      'Pro': 'pro',
      'Premium': 'pro',
      'Animart Elite': 'elite',
      'Elite': 'elite',
      'Super Premium': 'elite',
    };
    try {
      final rows = await supabase
          .from('prices')
          .select('plan, price, discount_percent, promo_deadline, listing_capacity');
      final pricing = <String, PlanPricing>{};
      for (final row in (rows as List)) {
        final r = row as Map<String, dynamic>;
        final id = idByPlan[(r['plan'] as String?)?.trim()];
        if (id == null) continue;
        // Prefer the first (or most specific) match; do not overwrite if set.
        if (pricing.containsKey(id)) continue;
        final deadline = DateTime.tryParse('${r['promo_deadline'] ?? ''}');
        final promoLive = deadline == null || deadline.isAfter(DateTime.now());
        final fallback = planById(id).price.toDouble();
        pricing[id] = PlanPricing(
          price: (r['price'] as num?)?.toDouble() ?? fallback,
          discountPercent:
              promoLive ? (r['discount_percent'] as num?)?.toDouble() ?? 0 : 0,
          listingCapacity: (r['listing_capacity'] as num?)?.toInt(),
        );
      }
      return pricing;
    } catch (_) {
      return const {};
    }
  }

  /// Normalises a stored plan value to the app-facing canonical label.
  ///
  /// Legacy values are mapped forward:
  /// - Free/Basic -> Animart Basic
  /// - Premium/Pro -> Animart Pro
  /// - Super Premium/Elite -> Animart Elite
  /// Unknown/empty means no active plan label context.
  static String labelForDbPlan(String? dbPlan) {
    final key = (dbPlan ?? '').toLowerCase().trim();
    switch (key) {
      case '':
      case 'none':
      case 'no active plan':
        return 'None';
      case 'animart basic':
      case 'basic':
      case 'free':
        return 'Animart Basic';
      case 'animart essential':
      case 'essential':
        return 'Animart Essential';
      case 'animart pro':
      case 'pro':
      case 'premium':
        return 'Animart Pro';
      case 'animart elite':
      case 'elite':
      case 'super premium':
        return 'Animart Elite';
      default:
        // Title-case unknown values for readability.
        return key[0].toUpperCase() + key.substring(1);
    }
  }

  /// Subscription statuses that count as a live subscription.
  static const Set<String> _activeStatuses = {'approved', 'active'};

  /// Returns the canonical active plan label, or 'None' when unavailable.
  static Future<String> activePlanLabel() async => (await activePlan()).label;

  /// Latest known state of the admin's subscriptions switch (true = normal,
  /// false = free launch period). Every [subscriptionsEnabled] call updates
  /// it; open screens listen so they pick up a change on app resume.
  static final ValueNotifier<bool> enabledNotifier = ValueNotifier(true);

  /// Reads the admin's switch (`rpc('subscriptions_enabled')`). Never cached:
  /// the admin can flip it at any time. On any error returns true (normal
  /// plan rules), so a network failure neither hands out free features nor
  /// blocks paying users. Only the admin website writes the setting.
  static Future<bool> subscriptionsEnabled() async {
    var enabled = true;
    try {
      final result = await supabase.rpc('subscriptions_enabled');
      enabled = result != false; // only an explicit false means free mode
    } catch (_) {}
    enabledNotifier.value = enabled;
    return enabled;
  }

  /// Whether [userId] has `role = 'vip'`. VIP users get Elite perks (see
  /// [activeEntitlements]) but keep their own plan. False on any error.
  static Future<bool> isVip(String userId) async {
    if (userId.isEmpty) return false;
    try {
      final row = await supabase
          .from('public_profiles')
          .select('role')
          .eq('id', userId)
          .maybeSingle();
      return '${row?['role'] ?? ''}'.trim().toLowerCase() == 'vip';
    } catch (_) {
      return false;
    }
  }

  /// Returns the user's currently active, admin-approved, non-expired plan.
  /// If there is none, returns [ActivePlan]('None', 'monthly'). The VIP role
  /// does not change this — it only changes [activeEntitlements].
  static Future<ActivePlan> activePlan() async {
    const none = ActivePlan('None', 'monthly');
    final user = supabase.auth.currentUser;
    if (user == null) return none;
    try {
      final rows = await supabase
          .from('subscriptions')
          .select('plan, status, expires_at, started_at, billing_cycle')
          .eq('user_id', user.id)
          .order('started_at', ascending: false);

      final now = DateTime.now().toUtc();
      for (final row in (rows as List)) {
        final r = row as Map<String, dynamic>;
        final status = (r['status'] as String?)?.toLowerCase().trim() ?? '';
        if (!_activeStatuses.contains(status)) continue;
        final expires = DateTime.tryParse('${r['expires_at']}')?.toUtc();
        if (expires != null && !expires.isAfter(now)) continue;

        final label = labelForDbPlan(r['plan'] as String?);
        final plan = planForLabel(label);
        if (plan == null) continue;

        final cycle = (r['billing_cycle'] as String?)?.toLowerCase().trim();
        final normalizedCycle = switch (cycle) {
          'weekly' => 'weekly',
          'yearly' => 'yearly',
          _ => 'monthly',
        };
        return ActivePlan(plan.label, normalizedCycle);
      }
      return none;
    } catch (_) {
      return none;
    }
  }

  /// Resolves feature entitlements from the user's active approved
  /// subscription. VIP users get the Elite plan's perks whatever their plan;
  /// while subscriptions are disabled everyone gets [PlanEntitlements.forFreeMode].
  /// Subscriptions rows are never touched: free mode sits on top of plans.
  static Future<PlanEntitlements> activeEntitlements() async {
    final user = supabase.auth.currentUser;
    final results = await Future.wait<Object>([
      activePlan(),
      if (user != null) isVip(user.id) else Future.value(false),
      subscriptionsEnabled(),
    ]);
    final active = results[0] as ActivePlan;
    final vip = results[1] == true;
    final freeMode = results[2] == false;
    final plan = active.hasActiveSubscription ? active.plan : null;
    if (vip) return PlanEntitlements.forVip(plan, freeMode: freeMode);
    if (freeMode) return PlanEntitlements.forFreeMode(plan);
    if (plan == null) {
      return PlanEntitlements.none;
    }
    return PlanEntitlements.fromPlan(plan);
  }

  /// Returns a placement rank for a canonical seller tier label.
  static int placementRankForTier(String? tierLabel) {
    final plan = planForLabel(tierLabel);
    if (plan == null) return 0;
    return PlanEntitlements.fromPlan(plan).placementRank;
  }

  /// Whether the tier label represents an Elite (top placement) seller.
  static bool isEliteTier(String? tierLabel) =>
      planForLabel(tierLabel)?.id == 'elite';

  /// Whether the tier label should show a verified seller badge.
  static bool tierHasVerifiedBadge(String? tierLabel) =>
      planForLabel(tierLabel)?.verifiedBadge == true;

  /// Whether the tier label should show the Super Premium badge.
  static bool tierHasSuperPremiumBadge(String? tierLabel) =>
      planForLabel(tierLabel)?.superPremiumBadge == true;

  /// The signed-in user's most recent subscription row, or null.
  static Future<Map<String, dynamic>?> currentSubscription() async {
    final user = supabase.auth.currentUser;
    if (user == null) return null;
    try {
      return await supabase
          .from('subscriptions')
          .select()
          .eq('user_id', user.id)
          .order('requested_at', ascending: false)
          .limit(1)
          .maybeSingle();
    } catch (_) {
      return null;
    }
  }

  /// Whether the user already has a request awaiting admin approval.
  static Future<bool> hasPendingRequest() async {
    final sub = await currentSubscription();
    return sub != null && '${sub['status']}' == 'pending';
  }

  /// Admin-editable payment instructions shown after a plan request.
  static Future<String> fetchPaymentInstructions() async {
    return (await fetchPaymentDetails()).instructions;
  }

  /// Active GCash payment details and global instructions.
  static Future<PaymentDetails> fetchPaymentDetails() async {
    var accounts = const <PaymentAccount>[];
    try {
      final rows = await supabase
          .from('payment_methods')
          .select('id, account_name, account_number, qr_url')
          .eq('is_active', true)
          .order('sort_order', ascending: true);
      accounts = [
        for (final r in (rows as List))
          PaymentAccount(
            id: '${(r as Map)['id']}',
            name: ((r['account_name'] as String?) ?? '').trim(),
            number: ((r['account_number'] as String?) ?? '').trim(),
            qrUrl: ((r['qr_url'] as String?) ?? '').trim(),
          ),
      ].where((a) => a.number.isNotEmpty).toList();
    } catch (_) {}

    var instructions = '';
    try {
      final row = await supabase
          .from('app_settings')
          .select('value')
          .eq('key', 'premium_payment_instructions')
          .maybeSingle();
      instructions = ((row?['value'] as String?) ?? '').trim();
    } catch (_) {}

    return PaymentDetails(accounts: accounts, instructions: instructions);
  }

  // ── Receipt upload (pay-first flow) ─────────────────────────────────────

  static const String receiptBucket = 'payment-receipts';
  static const int maxReceiptBytes = 5 * 1024 * 1024;

  static const Map<String, String> _receiptContentTypes = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
  };

  /// Uploads a GCash receipt screenshot and returns the storage object path.
  static Future<String> uploadReceipt(Uint8List bytes, String filename) async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      throw const ReceiptUploadException(
          'You must be signed in to attach a receipt.');
    }
    final dot = filename.lastIndexOf('.');
    final ext = dot < 0 ? '' : filename.substring(dot + 1).toLowerCase();
    final contentType = _receiptContentTypes[ext];
    if (contentType == null) {
      throw const ReceiptUploadException(
          'Please attach a JPG, PNG or WebP image.');
    }
    if (bytes.length > maxReceiptBytes) {
      throw const ReceiptUploadException(
          'Receipt image is too large — max 5 MB.');
    }
    final path = '${user.id}/${DateTime.now().millisecondsSinceEpoch}.$ext';
    try {
      await supabase.storage.from(receiptBucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType),
          );
      return path;
    } catch (e) {
      throw ReceiptUploadException(friendlyError(e,
          action: 'upload_receipt',
          fallback: 'Could not upload your receipt. Please try again.'));
    }
  }

  /// Signed URL for one of the user's own receipts.
  static Future<String?> receiptSignedUrl(String? path) async {
    final p = (path ?? '').trim();
    if (p.isEmpty) return null;
    try {
      return await supabase.storage.from(receiptBucket).createSignedUrl(p, 3600);
    } catch (_) {
      return null;
    }
  }

  /// Support contact details the super admin configured in `app_settings`.
  static Future<Map<String, String>> fetchSupportContacts() async {
    try {
      final rows = await supabase
          .from('app_settings')
          .select('key, value')
          .inFilter('key', ['support_phone', 'support_email']);
      return {
        for (final r in (rows as List))
          '${(r as Map)['key']}': ((r['value'] as String?) ?? '').trim(),
      };
    } catch (_) {
      return const {};
    }
  }

  /// Submits a subscription request for [plan] (pay-first flow).
  ///
  /// All plans require admin approval before features are granted, including
  /// the free 1-month Animart Basic trial. A valid GCash receipt/proof and
  /// reference number must be attached so the request can be reviewed.
  ///
  /// [effectivePrice] is the final amount the user is paying for this plan's
  /// period (after any admin discount shown in-app). When omitted, the plan's
  /// base [AppPlan.price] is used.
  static Future<String?> requestPlan(
    AppPlan plan, {
    required String receiptPath,
    String referenceNumber = '',
    bool yearly = false, // kept for call-site compatibility; ignored for fixed-duration plans
    double? effectivePrice,
  }) async {
    final user = supabase.auth.currentUser;
    if (user == null) return 'You must be signed in to choose a plan.';
    if (receiptPath.trim().isEmpty) {
      return 'Please attach your GCash receipt or payment proof first.';
    }
    if (referenceNumber.trim().isEmpty) {
      return 'Please enter the reference number from your payment receipt.';
    }

    final due = (effectivePrice != null && effectivePrice >= 0)
        ? effectivePrice
        : plan.price.toDouble();
    final price = double.parse(due.toStringAsFixed(2));

    try {
      final existing = await supabase
          .from('subscriptions')
          .select('id')
          .eq('user_id', user.id)
          .eq('status', 'pending')
          .maybeSingle();
      if (existing != null) {
        return 'You already have a request awaiting admin approval.';
      }

      await supabase.from('subscriptions').insert({
        'user_id': user.id,
        'plan': plan.label,
        'price': price,
        'billing_cycle': plan.billingCycle,
        'status': 'pending',
        'requested_at': DateTime.now().toUtc().toIso8601String(),
        'receipt_url': receiptPath.trim(),
        'reference_number': referenceNumber.trim(),
      });
      return null;
    } catch (e) {
      return friendlyError(
        e,
        action: 'request_plan',
        fallback: 'Could not send your request. Please try again.',
      );
    }
  }
}
