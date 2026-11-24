import 'package:flutter/material.dart';
import 'main.dart';
import 'services/marketplace_service.dart';
import 'services/subscription_service.dart';

/// Sales analytics a seller uses to monitor performance.
///
/// Access is determined by the user's active, admin-approved subscription:
/// - Animart Essential: Basic analytics report
/// - Animart Pro / Animart Elite: Full analytics suite
/// - No active approved subscription: unavailable

/// One month's worth of listing activity for the bar graph.
class MonthlyCount {
  final String label;
  final int count;
  const MonthlyCount(this.label, this.count);
}

class SellerAnalytics {
  final int totalListings;
  final int activeListings;
  final int soldOrHidden;
  final int salesCount;
  final int trustScore;
  final double inventoryValue;
  final double avgPrice;
  final String topCategory;
  final SellerRating rating;

  /// Listings that reached `status = 'sold'`, and the revenue they earned.
  final int soldCount;
  final double soldValue;

  /// How many times buyers favorited this seller's listings (demand signal).
  final int savesCount;

  /// Marketplace-wide average price of *active* listings in [topCategory],
  /// or 0 when it couldn't be computed. Powers the pricing insight.
  final double marketAvgPrice;

  /// Listings posted per month over the last six months (oldest first).
  final List<MonthlyCount> monthlyListings;

  /// Active listings per category, for the breakdown bars.
  final Map<String, int> categoryCounts;

  const SellerAnalytics({
    required this.totalListings,
    required this.activeListings,
    required this.soldOrHidden,
    required this.salesCount,
    required this.trustScore,
    required this.inventoryValue,
    required this.avgPrice,
    required this.topCategory,
    required this.rating,
    this.soldCount = 0,
    this.soldValue = 0,
    this.savesCount = 0,
    this.marketAvgPrice = 0,
    this.monthlyListings = const [],
    this.categoryCounts = const {},
  });

  /// Share of all listings that ended in a sale.
  int get sellThroughPercent =>
      totalListings == 0 ? 0 : ((soldCount / totalListings) * 100).round();

  static const empty = SellerAnalytics(
    totalListings: 0,
    activeListings: 0,
    soldOrHidden: 0,
    salesCount: 0,
    trustScore: 0,
    inventoryValue: 0,
    avgPrice: 0,
    topCategory: 'â€”',
    rating: SellerRating.empty,
  );

  /// Loads analytics for [userId] from the listings + users + reviews tables.
  static Future<SellerAnalytics> load(String userId) async {
    if (userId.isEmpty) return empty;
    int total = 0, active = 0;
    int sold = 0;
    double inventory = 0, soldValue = 0;
    final categoryCounts = <String, int>{};
    int sales = 0, trust = 0;

    final now = DateTime.now();
    final months =
        List.generate(6, (i) => DateTime(now.year, now.month - 5 + i));
    final monthlyBuckets = {for (final m in months) '${m.year}-${m.month}': 0};
    const monthNames = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];

    try {
      final listings = await supabase
          .from('listings')
          .select('price, status, category, created_at')
          .eq('seller_id', userId);
      for (final row in (listings as List)) {
        final r = row as Map<String, dynamic>;
        total++;
        final status = (r['status'] as String?) ?? 'active';
        final price = (r['price'] is num)
            ? (r['price'] as num).toDouble()
            : (double.tryParse('${r['price']}') ?? 0);
        if (status == 'active') {
          active++;
          inventory += price;
          final cat = (r['category'] as String?)?.trim();
          if (cat != null && cat.isNotEmpty) {
            categoryCounts[cat] = (categoryCounts[cat] ?? 0) + 1;
          }
        } else if (status == 'sold') {
          sold++;
          soldValue += price;
        }
        final created = DateTime.tryParse('${r['created_at'] ?? ''}');
        if (created != null) {
          final key = '${created.year}-${created.month}';
          if (monthlyBuckets.containsKey(key)) {
            monthlyBuckets[key] = monthlyBuckets[key]! + 1;
          }
        }
      }

      final profile = await supabase
          .from('users')
          .select('sales_count, trust_score')
          .eq('id', userId)
          .maybeSingle();
      if (profile != null) {
        sales = (profile['sales_count'] as int?) ?? 0;
        trust = (profile['trust_score'] as int?) ?? 0;
      }
    } catch (e) {
      debugPrint('Failed to load seller analytics: $e');
    }

    final rating = await MarketplaceService.fetchSellerRating(userId);
    if (rating.hasTrustSignal) trust = rating.trustPercent;

    String topCat = 'â€”';
    int best = 0;
    categoryCounts.forEach((cat, n) {
      if (n > best) {
        best = n;
        topCat = cat;
      }
    });

    int saves = 0;
    try {
      final res = await supabase
          .rpc('seller_saves_count', params: {'seller': userId});
      saves = res is num ? res.toInt() : int.tryParse('$res') ?? 0;
    } catch (e) {
      debugPrint('Failed to load saves count: $e');
    }

    double marketAvg = 0;
    if (best > 0) {
      try {
        final rows = await supabase
            .from('listings')
            .select('price')
            .eq('status', 'active')
            .eq('category', topCat);
        double sum = 0;
        int n = 0;
        for (final row in (rows as List)) {
          final p = (row['price'] is num)
              ? (row['price'] as num).toDouble()
              : (double.tryParse('${row['price']}') ?? 0);
          if (p > 0) {
            sum += p;
            n++;
          }
        }
        if (n > 0) marketAvg = sum / n;
      } catch (e) {
        debugPrint('Failed to load market average price: $e');
      }
    }

    return SellerAnalytics(
      totalListings: total,
      activeListings: active,
      soldOrHidden: total - active,
      salesCount: sales,
      trustScore: trust,
      inventoryValue: inventory,
      avgPrice: active > 0 ? inventory / active : 0,
      topCategory: topCat,
      rating: rating,
      soldCount: sold,
      soldValue: soldValue,
      savesCount: saves,
      marketAvgPrice: marketAvg,
      monthlyListings: [
        for (final m in months)
          MonthlyCount(
              monthNames[m.month - 1], monthlyBuckets['${m.year}-${m.month}']!),
      ],
      categoryCounts: categoryCounts,
    );
  }
}

/// Backward-compatible helper retained for legacy call sites.
bool isSuperPremiumPlan(String plan) =>
    SubscriptionService.planForLabel(plan)?.id == 'elite';

/// Shows analytics based on the user's active, admin-approved subscription.
/// [plan] is accepted for backward compatibility but entitlements are resolved
/// from the current subscription state.
Future<void> showSellerAnalytics(BuildContext context, [String? plan]) async {
  final user = supabase.auth.currentUser;
  if (user == null) return;

  final entitlements = await SubscriptionService.activeEntitlements();
  if (!context.mounted) return;

  if (!entitlements.hasBasicAnalytics) {
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Analytics unavailable'),
        content: const Text(
          'Seller analytics are available only with an active, admin-approved subscription.\n\n'
          'Animart Essential includes a Basic analytics report.\n'
          'Animart Pro and Animart Elite include the Full analytics suite.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    return;
  }

  final data = await SellerAnalytics.load(user.id);
  if (!context.mounted) return;

  if (entitlements.hasFullAnalytics) {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SellerAnalyticsPage(
          planLabel: entitlements.planLabel,
          entitlements: entitlements,
        ),
      ),
    );
    return;
  }

  showDialog(
    context: context,
    builder: (_) => _SellerAnalyticsDialog(
      planLabel: entitlements.planLabel,
      data: data,
      entitlements: entitlements,
    ),
  );
}

/// Shows a compact analytics snapshot for plans with full analytics access.
Future<void> showAnalyticsSnapshot(BuildContext context, [String? plan]) async {
  final user = supabase.auth.currentUser;
  if (user == null) return;

  final entitlements = await SubscriptionService.activeEntitlements();
  if (!context.mounted) return;
  if (!entitlements.hasFullAnalytics) return;

  final data = await SellerAnalytics.load(user.id);
  if (!context.mounted) return;

  showDialog(
    context: context,
    builder: (_) => _AnalyticsSnapshotDialog(
      planLabel: entitlements.planLabel,
      data: data,
      entitlements: entitlements,
    ),
  );
}
class _AnalyticsSnapshotDialog extends StatelessWidget {
  final String planLabel;
  final SellerAnalytics data;
  final PlanEntitlements entitlements;
  const _AnalyticsSnapshotDialog({
    required this.planLabel,
    required this.data,
    required this.entitlements,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F8F1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.insights_rounded,
                        color: Color(0xFF1D9E75), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Sales Snapshot',
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1A2E22))),
                        Text('$planLabel overview',
                            style: const TextStyle(
                                fontSize: 12, color: Colors.black45)),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const Icon(Icons.close,
                        color: Colors.black45, size: 22),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  _metricCard('${data.totalListings}', 'Total Listings',
                      Icons.inventory_2_outlined, const Color(0xFF3AA876)),
                  const SizedBox(width: 10),
                  _metricCard('${data.activeListings}', 'Active',
                      Icons.check_circle_outline, const Color(0xFF2196F3)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _metricCard('${data.salesCount}', 'Sales',
                      Icons.shopping_bag_outlined, const Color(0xFFFFB300)),
                  const SizedBox(width: 10),
                  _metricCard('${data.trustScore}%', 'Trust Score',
                      Icons.verified_outlined, const Color(0xFF1D9E75)),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton.icon(
                  onPressed: () {
                    final nav = Navigator.of(context);
                    nav.pop();
                    nav.push(
                      MaterialPageRoute(
                        builder: (_) => SellerAnalyticsPage(
                          planLabel: planLabel,
                          entitlements: entitlements,
                        ),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1D9E75),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30)),
                  ),
                  icon: const Icon(Icons.bar_chart_rounded, size: 18),
                  label: const Text('View Full Analytics',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-page analytics experience for plans with the full analytics suite.
class SellerAnalyticsPage extends StatefulWidget {
  final String planLabel;
  final PlanEntitlements entitlements;
  const SellerAnalyticsPage({
    super.key,
    required this.planLabel,
    required this.entitlements,
  });

  @override
  State<SellerAnalyticsPage> createState() => _SellerAnalyticsPageState();
}

class _SellerAnalyticsPageState extends State<SellerAnalyticsPage> {
  SellerAnalytics _data = SellerAnalytics.empty;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = supabase.auth.currentUser;
    final data = user == null
        ? SellerAnalytics.empty
        : await SellerAnalytics.load(user.id);
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4FAF7),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1D9E75),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Sales Analytics',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            Text('${widget.planLabel} · Full analytics suite',
                style: const TextStyle(fontSize: 11, color: Colors.white70)),
          ],
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF1D9E75)))
          : RefreshIndicator(
              color: const Color(0xFF1D9E75),
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
                  _AnalyticsSections(
                    planLabel: widget.planLabel,
                    data: _data,
                    entitlements: widget.entitlements,
                  ),
                ],
              ),
            ),
    );
  }
}

/// Compact analytics dialog for plans with basic analytics access.
class _SellerAnalyticsDialog extends StatelessWidget {
  final String planLabel;
  final SellerAnalytics data;
  final PlanEntitlements entitlements;
  const _SellerAnalyticsDialog({
    required this.planLabel,
    required this.data,
    required this.entitlements,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F8F1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.insights_rounded,
                          color: Color(0xFF1D9E75), size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              entitlements.hasFullAnalytics
                                  ? 'Sales Analytics'
                                  : 'Basic Analytics Report',
                              style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1A2E22))),
                          Text('$planLabel overview',
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.black45)),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: const Icon(Icons.close,
                          color: Colors.black45, size: 22),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _AnalyticsSections(
                  planLabel: planLabel,
                  data: data,
                  entitlements: entitlements,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Metric cards and insights shared by basic and full analytics views.
class _AnalyticsSections extends StatelessWidget {
  final String planLabel;
  final SellerAnalytics data;
  final PlanEntitlements entitlements;
  const _AnalyticsSections({
    required this.planLabel,
    required this.data,
    required this.entitlements,
  });

  String _peso(double value) {
    if (value >= 1000) {
      final k = value / 1000;
      final text = k == k.roundToDouble()
          ? k.toInt().toString()
          : k.toStringAsFixed(1);
      return '₱${text}k';
    }
    return '₱${value == value.roundToDouble() ? value.toInt() : value.toStringAsFixed(0)}';
  }

  @override
  Widget build(BuildContext context) {
    final full = entitlements.hasFullAnalytics;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _metricCard('${data.totalListings}', 'Total Listings',
                Icons.inventory_2_outlined, const Color(0xFF3AA876)),
            const SizedBox(width: 10),
            _metricCard('${data.activeListings}', 'Active',
                Icons.check_circle_outline, const Color(0xFF2196F3)),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _metricCard('${data.salesCount}', 'Sales',
                Icons.shopping_bag_outlined, const Color(0xFFFFB300)),
            const SizedBox(width: 10),
            _metricCard('${data.trustScore}%', 'Trust Score',
                Icons.verified_outlined, const Color(0xFF1D9E75)),
          ],
        ),
        const SizedBox(height: 18),
        const Text('Performance',
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1A2E22))),
        const SizedBox(height: 10),
        Row(
          children: [
            _metricCard(_peso(data.soldValue), 'Revenue (Sold)',
                Icons.payments_outlined, const Color(0xFF3AA876)),
            const SizedBox(width: 10),
            _metricCard('${data.sellThroughPercent}%', 'Sell-through',
                Icons.trending_up_rounded, const Color(0xFF2196F3)),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _metricCard('${data.savesCount}', 'Saves by Buyers',
                Icons.favorite_border_rounded, const Color(0xFFE53E3E)),
            const SizedBox(width: 10),
            _metricCard(
                data.rating.hasReviews
                    ? '${data.rating.average.toStringAsFixed(1)} (${data.rating.count})'
                    : 'No reviews',
                'Avg. Rating',
                Icons.star_outline_rounded,
                const Color(0xFF1D9E75)),
          ],
        ),
        if (full) ...[
          const SizedBox(height: 18),
          const Text('Advanced',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A2E22))),
          const SizedBox(height: 10),
          Row(
            children: [
              _metricCard(_peso(data.inventoryValue), 'Inventory Value',
                  Icons.account_balance_wallet_outlined,
                  const Color(0xFF3AA876)),
              const SizedBox(width: 10),
              _metricCard(_peso(data.avgPrice), 'Avg. Price',
                  Icons.sell_outlined, const Color(0xFF2196F3)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _metricCard(data.topCategory, 'Top Category',
                  Icons.category_outlined, const Color(0xFFFFB300)),
              const SizedBox(width: 10),
              _metricCard(
                  data.marketAvgPrice > 0 ? _peso(data.marketAvgPrice) : '—',
                  'Market Avg. Price',
                  Icons.storefront_outlined,
                  const Color(0xFFFFB300)),
            ],
          ),
          if (data.marketAvgPrice > 0 && data.avgPrice > 0) ...[
            const SizedBox(height: 10),
            _PricingInsight(data: data),
          ],
          const SizedBox(height: 18),
          const Text('Sales Graphs',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A2E22))),
          const SizedBox(height: 10),
          _MonthlyBarChart(data: data.monthlyListings),
          if (data.categoryCounts.isNotEmpty) ...[
            const SizedBox(height: 10),
            _CategoryBars(data: data.categoryCounts),
          ],
          if (entitlements.hasPriorityPlacement) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: entitlements.hasTopPlacement
                      ? const [Color(0xFF8E5BE8), Color(0xFF6A3FD1)]
                      : const [Color(0xFF1D9E75), Color(0xFF3AA876)],
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(
                    entitlements.hasTopPlacement
                        ? Icons.workspace_premium_rounded
                        : Icons.trending_up_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entitlements.hasTopPlacement
                              ? 'Top Listing Placement Active'
                              : 'Priority Listing Placement Active',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13),
                        ),
                        Text(
                          entitlements.hasTopPlacement
                              ? 'Your listings get top placement and homepage banner visibility.'
                              : 'Your listings appear ahead of standard sellers in browse feeds.',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ] else ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F8F1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBFE8D6)),
            ),
            child: const Text(
              'Upgrade to Animart Pro or Animart Elite for the full analytics suite, including advanced insights and sales graphs.',
              style: TextStyle(fontSize: 12, color: Color(0xFF1A2E22)),
            ),
          ),
        ],
      ],
    );
  }
}

/// A single tinted metric card, sized to share a Row with its siblings.
Widget _metricCard(String value, String label, IconData icon, Color c) {
  return Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: c.withOpacity(0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.withOpacity(0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: c, size: 20),
          const SizedBox(height: 8),
          Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.bold, color: c)),
          const SizedBox(height: 2),
          Text(label,
              style: const TextStyle(fontSize: 11, color: Colors.black54)),
        ],
      ),
    ),
  );
}
class _PricingInsight extends StatelessWidget {
  final SellerAnalytics data;
  const _PricingInsight({required this.data});

  @override
  Widget build(BuildContext context) {
    final diff =
        (data.avgPrice - data.marketAvgPrice) / data.marketAvgPrice * 100;
    final String message;
    final IconData icon;
    final Color color;
    if (diff.abs() < 5) {
      message =
          'Your average price is in line with the market for ${data.topCategory}.';
      icon = Icons.price_check_rounded;
      color = const Color(0xFF3AA876);
    } else if (diff < 0) {
      message =
          'Your average price is ${diff.abs().round()}% below the market for ${data.topCategory} â€” room to price up.';
      icon = Icons.trending_down_rounded;
      color = const Color(0xFF2196F3);
    } else {
      message =
          'Your average price is ${diff.round()}% above the market for ${data.topCategory} â€” buyers may find cheaper options.';
      icon = Icons.trending_up_rounded;
      color = const Color(0xFFFFB300);
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message,
                style: const TextStyle(
                    fontSize: 12, color: Color(0xFF1A2E22), height: 1.35)),
          ),
        ],
      ),
    );
  }
}

/// Bar graph of listings posted per month over the last six months.
class _MonthlyBarChart extends StatelessWidget {
  final List<MonthlyCount> data;
  const _MonthlyBarChart({required this.data});

  static const double _maxBarHeight = 64;

  @override
  Widget build(BuildContext context) {
    final maxCount =
        data.fold<int>(0, (m, e) => e.count > m ? e.count : m);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xFF3AA876).withOpacity(0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF3AA876).withOpacity(0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.bar_chart_rounded, color: Color(0xFF3AA876), size: 16),
              SizedBox(width: 6),
              Text('Listings posted',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF1A2E22))),
              Spacer(),
              Text('Last 6 months',
                  style: TextStyle(fontSize: 10, color: Colors.black45)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < data.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(child: _bar(data[i], maxCount, isCurrent: i == data.length - 1)),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _bar(MonthlyCount m, int maxCount, {required bool isCurrent}) {
    // Minimum stub height so empty months still show a baseline.
    final h = maxCount == 0
        ? 4.0
        : 4 + _maxBarHeight * (m.count / maxCount);
    final color = isCurrent ? const Color(0xFF3AA876) : const Color(0xFF3AA876).withOpacity(0.35);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${m.count}',
            style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: isCurrent ? const Color(0xFF3AA876) : Colors.black45)),
        const SizedBox(height: 4),
        Container(
          height: h,
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          ),
        ),
        const SizedBox(height: 6),
        Text(m.label, style: const TextStyle(fontSize: 10, color: Colors.black45)),
      ],
    );
  }
}

/// Horizontal breakdown bars of active listings per category.
class _CategoryBars extends StatelessWidget {
  final Map<String, int> data;
  const _CategoryBars({required this.data});

  static const List<Color> _palette = [
    Color(0xFF3AA876),
    Color(0xFF2196F3),
    Color(0xFFFFB300),
    Color(0xFF8E5BE8),
  ];

  @override
  Widget build(BuildContext context) {
    final entries = data.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = entries.take(4).toList();
    final total = data.values.fold<int>(0, (s, n) => s + n);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xFF2196F3).withOpacity(0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF2196F3).withOpacity(0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.donut_small_rounded, color: Color(0xFF2196F3), size: 16),
              SizedBox(width: 6),
              Text('Active listings by category',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF1A2E22))),
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < top.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _categoryRow(top[i].key, top[i].value, total, _palette[i % _palette.length]),
          ],
        ],
      ),
    );
  }

  Widget _categoryRow(String label, int count, int total, Color color) {
    final fraction = total == 0 ? 0.0 : count / total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF1A2E22))),
            ),
            Text('$count Â· ${(fraction * 100).round()}%',
                style: const TextStyle(fontSize: 10, color: Colors.black45)),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Container(
            height: 7,
            color: color.withOpacity(0.15),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: fraction,
              child: Container(color: color),
            ),
          ),
        ),
      ],
    );
  }
}
