import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_screen_header.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/pdf_preview_page.dart';
import '../../core/services/pdf_service.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  bool _isLoading = true;
  String? _shopId;

  // Period selection
  int _periodDays = 30;
  static const _periods = [
    (label: '7 jours', days: 7),
    (label: '30 jours', days: 30),
    (label: '3 mois', days: 90),
    (label: '1 an', days: 365),
  ];

  // KPIs
  double _totalRevenue = 0;
  int _totalSales = 0;
  double _avgBasket = 0;
  double _growthPercent = 0;

  // Chart data (revenue per day)
  List<FlSpot> _revenueSpots = [];
  List<String> _chartLabels = [];

  // Top products
  List<Map<String, dynamic>> _topProducts = [];
  Map<String, dynamic> _shopInfo = {};

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;
      final userData =
          await client.from('users').select('shop_id').eq('id', user.id).single();
      _shopId = userData['shop_id'];

      try {
        final shopData = await client
            .from('shops')
            .select('name, address, phone, email')
            .eq('id', _shopId!)
            .single();
        _shopInfo = Map<String, dynamic>.from(shopData);
      } catch (_) {}

      final now = DateTime.now();
      final periodStart =
          DateTime(now.year, now.month, now.day).subtract(Duration(days: _periodDays));
      final prevPeriodStart =
          periodStart.subtract(Duration(days: _periodDays));

      // ── Current period sales ────────────────────────────────────────────────
      final salesData = await client
          .from('sales')
          .select('total_amount, sale_date')
          .eq('shop_id', _shopId!)
          .gte('sale_date', periodStart.toIso8601String())
          .order('sale_date', ascending: true);

      // ── Previous period sales (for growth %) ───────────────────────────────
      final prevData = await client
          .from('sales')
          .select('total_amount')
          .eq('shop_id', _shopId!)
          .gte('sale_date', prevPeriodStart.toIso8601String())
          .lt('sale_date', periodStart.toIso8601String());

      // ── Top products ────────────────────────────────────────────────────────
      // Stratégie : récupérer les IDs des ventes de la boutique sur la période,
      // puis joindre sale_items → products pour obtenir les noms.
      List<Map<String, dynamic>> topProds = [];
      try {
        // 1. Récupérer les IDs de ventes pour la boutique sur la période
        final salesInPeriod = await client
            .from('sales')
            .select('id')
            .eq('shop_id', _shopId!)
            .gte('sale_date', periodStart.toIso8601String());

        final saleIds = (salesInPeriod as List)
            .map((s) => s['id'].toString())
            .toList();

        if (saleIds.isNotEmpty) {
          // 2. Récupérer les lignes de vente avec le nom du produit
          final itemData = await client
              .from('sale_items')
              .select('quantity, unit_price, products!inner(name)')
              .inFilter('sale_id', saleIds);

          // 3. Agréger par nom de produit
          final Map<String, Map<String, dynamic>> agg = {};
          for (final item in itemData) {
            final pname =
                ((item['products'] as Map?)?['name'] ?? 'Inconnu').toString();
            final qty = ((item['quantity'] ?? 0) as num).toInt();
            final price = ((item['unit_price'] ?? 0) as num).toDouble();
            if (agg.containsKey(pname)) {
              agg[pname]!['qty'] = (agg[pname]!['qty'] as int) + qty;
              agg[pname]!['revenue'] =
                  (agg[pname]!['revenue'] as double) + qty * price;
            } else {
              agg[pname] = {'name': pname, 'qty': qty, 'revenue': qty * price};
            }
          }
          topProds = agg.values.toList()
            ..sort((a, b) =>
                (b['revenue'] as double).compareTo(a['revenue'] as double));
          topProds = topProds.take(8).toList();
        }
      } catch (_) {}

      // ── Compute KPIs ────────────────────────────────────────────────────────
      double revenue = 0;
      for (final s in salesData) {
        revenue += ((s['total_amount'] ?? 0) as num).toDouble();
      }
      double prevRevenue = 0;
      for (final s in prevData) {
        prevRevenue += ((s['total_amount'] ?? 0) as num).toDouble();
      }

      // ── Build chart spots ───────────────────────────────────────────────────
      final Map<String, double> dayRevenue = {};
      for (final s in salesData) {
        try {
          final d = DateTime.parse(s['sale_date'].toString()).toLocal();
          final key = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
          dayRevenue[key] = (dayRevenue[key] ?? 0) +
              ((s['total_amount'] ?? 0) as num).toDouble();
        } catch (_) {}
      }

      // Generate all days in the period
      final spots = <FlSpot>[];
      final labels = <String>[];
      for (int i = 0; i < _periodDays; i++) {
        final day = periodStart.add(Duration(days: i));
        final key =
            '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
        spots.add(FlSpot(i.toDouble(), dayRevenue[key] ?? 0));
        if (_periodDays <= 30 || i % 7 == 0) {
          labels.add('${day.day}/${day.month}');
        } else {
          labels.add('');
        }
      }

      if (mounted) {
        setState(() {
          _totalRevenue = revenue;
          _totalSales = salesData.length;
          _avgBasket = salesData.isEmpty ? 0 : revenue / salesData.length;
          _growthPercent = prevRevenue == 0
              ? 0
              : ((revenue - prevRevenue) / prevRevenue) * 100;
          _revenueSpots = spots;
          _chartLabels = labels;
          _topProducts = topProds;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppScreenHeader(
          icon: Icons.bar_chart_rounded,
          title: 'Rapports & Analytiques',
          subtitle: 'Vue d\'ensemble des performances de votre boutique',
          iconColor: const Color(0xFF8B5CF6),
          iconBgColor: const Color(0xFFEDE9FE),
          actions: [
            // Period selector
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: _periods.map((p) {
                  final sel = _periodDays == p.days;
                  return GestureDetector(
                    onTap: () {
                      setState(() => _periodDays = p.days);
                      _fetchData();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: sel ? AppColors.primary : Colors.transparent,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        p.label,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: sel
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: sel
                              ? Colors.white
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.border),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
              onPressed: () {
                final periodLabel = _periods
                    .firstWhere((p) => p.days == _periodDays)
                    .label;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    fullscreenDialog: true,
                    builder: (_) => PdfPreviewPage(
                      title: 'Rapport — $periodLabel',
                      filename:
                          'rapport_${_periodDays}j_${DateTime.now().millisecondsSinceEpoch}',
                      pdfBuilder: () async {
                        final logoBytes =
                            await PdfService.loadLogoBytes(_shopInfo);
                        return PdfService.generateReportPdf(
                          periodLabel: periodLabel,
                          shopInfo: _shopInfo,
                          reportData: {
                            'revenue': _totalRevenue,
                            'sales': _totalSales,
                            'topProducts': _topProducts,
                          },
                          logoBytes: logoBytes,
                        );
                      },
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.print_rounded,
                  size: 17, color: AppColors.textSecondary),
              label: Text('Imprimer',
                  style: GoogleFonts.inter(
                      fontSize: 13, color: AppColors.textSecondary)),
            ),
          ],
        ),
        Expanded(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.primary))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── KPI cards ─────────────────────────────────────────
                      FadeSlideIn(
                        child: Row(
                          children: [
                            _kpiCard(
                              'Chiffre d\'Affaires',
                              _totalRevenue,
                              Icons.trending_up_rounded,
                              AppColors.primary,
                              AppColors.primaryLight,
                              suffix: 'FCFA',
                            ),
                            const SizedBox(width: 16),
                            _kpiCard(
                              'Nombre de Ventes',
                              _totalSales.toDouble(),
                              Icons.receipt_long_rounded,
                              const Color(0xFF0EA5E9),
                              const Color(0xFFE0F2FE),
                            ),
                            const SizedBox(width: 16),
                            _kpiCard(
                              'Panier Moyen',
                              _avgBasket,
                              Icons.shopping_cart_rounded,
                              AppColors.warning,
                              AppColors.warningLight,
                              suffix: 'FCFA',
                            ),
                            const SizedBox(width: 16),
                            _growthCard(),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // ── Revenue chart ──────────────────────────────────────
                      FadeSlideIn(
                        delayMs: 100,
                        child: _buildChartCard(),
                      ),
                      const SizedBox(height: 24),

                      // ── Top products + Perf summary ────────────────────────
                      FadeSlideIn(
                        delayMs: 200,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 3, child: _buildTopProducts()),
                            const SizedBox(width: 20),
                            Expanded(flex: 2, child: _buildPerfSummary()),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  // ── Revenue chart ─────────────────────────────────────────────────────────────
  Widget _buildChartCard() {
    final maxY = _revenueSpots.isEmpty
        ? 100.0
        : _revenueSpots.map((s) => s.y).reduce((a, b) => a > b ? a : b) * 1.2;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Évolution du Chiffre d\'Affaires',
                style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary),
              ),
              const Spacer(),
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text('Recettes journalières',
                  style: GoogleFonts.inter(
                      fontSize: 12, color: AppColors.textSecondary)),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 200,
            child: _revenueSpots.isEmpty ||
                    _revenueSpots.every((s) => s.y == 0)
                ? Center(
                    child: Text('Aucune vente sur cette période.',
                        style: GoogleFonts.inter(
                            color: AppColors.textSecondary)))
                : LineChart(
                    LineChartData(
                      minX: 0,
                      maxX: (_periodDays - 1).toDouble(),
                      minY: 0,
                      maxY: maxY,
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: maxY / 4,
                        getDrawingHorizontalLine: (_) => const FlLine(
                          color: AppColors.border,
                          strokeWidth: 1,
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 56,
                            interval: maxY / 4,
                            getTitlesWidget: (v, _) => Text(
                              AppFormatters.formatAmount(v),
                              style: GoogleFonts.inter(
                                  fontSize: 10,
                                  color: AppColors.textSecondary),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 24,
                            interval: _periodDays <= 30
                                ? 6
                                : _periodDays <= 90
                                    ? 14
                                    : 30,
                            getTitlesWidget: (v, _) {
                              final idx = v.toInt();
                              if (idx < 0 || idx >= _chartLabels.length) {
                                return const SizedBox();
                              }
                              final label = _chartLabels[idx];
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  label,
                                  style: GoogleFonts.inter(
                                      fontSize: 10,
                                      color: AppColors.textSecondary),
                                ),
                              );
                            },
                          ),
                        ),
                        rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: _revenueSpots,
                          isCurved: true,
                          curveSmoothness: 0.35,
                          color: AppColors.primary,
                          barWidth: 2.5,
                          isStrokeCapRound: true,
                          dotData: const FlDotData(show: false),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              colors: [
                                AppColors.primary.withOpacity(0.18),
                                AppColors.primary.withOpacity(0.01),
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                      ],
                      lineTouchData: LineTouchData(
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipColor: (_) => AppColors.sidebarBg,
                          getTooltipItems: (spots) => spots
                              .map((s) => LineTooltipItem(
                                    '${AppFormatters.formatAmount(s.y)} FCFA',
                                    GoogleFonts.inter(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600),
                                  ))
                              .toList(),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // ── Top products ──────────────────────────────────────────────────────────────
  Widget _buildTopProducts() {
    final maxRevenue = _topProducts.isEmpty
        ? 1.0
        : (_topProducts.first['revenue'] as double);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Top Produits',
            style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary),
          ),
          const SizedBox(height: 4),
          Text('Classés par chiffre d\'affaires',
              style: GoogleFonts.inter(
                  fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 20),
          if (_topProducts.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 30),
                child: Text('Aucune donnée disponible.',
                    style: GoogleFonts.inter(
                        color: AppColors.textSecondary, fontSize: 13)),
              ),
            )
          else
            ...List.generate(_topProducts.length, (i) {
              final p = _topProducts[i];
              final revenue = p['revenue'] as double;
              final qty = p['qty'] as int;
              final ratio = maxRevenue > 0 ? revenue / maxRevenue : 0.0;
              final rankColors = [
                AppColors.warning,
                AppColors.textSecondary,
                const Color(0xFFB45309),
              ];
              final barColor = i < 3 ? rankColors[i] : AppColors.primary;

              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: i < 3
                                ? barColor.withOpacity(0.12)
                                : AppColors.surfaceVariant,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              '${i + 1}',
                              style: TextStyle(
                                  color: i < 3
                                      ? barColor
                                      : AppColors.textSecondary,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            p['name'].toString(),
                            style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textPrimary),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          '${AppFormatters.formatAmount(revenue)} FCFA',
                          style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '· $qty vte${qty > 1 ? 's' : ''}',
                          style: GoogleFonts.inter(
                              fontSize: 11,
                              color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    LayoutBuilder(builder: (ctx, box) {
                      return Stack(
                        children: [
                          Container(
                            height: 5,
                            width: box.maxWidth,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceVariant,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          AnimatedContainer(
                            duration: Duration(
                                milliseconds: 600 + i * 80),
                            curve: Curves.easeOutCubic,
                            height: 5,
                            width: box.maxWidth * ratio,
                            decoration: BoxDecoration(
                              color: barColor,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ],
                      );
                    }),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  // ── Performance summary ───────────────────────────────────────────────────────
  Widget _buildPerfSummary() {
    final periodLabel = _periods
        .firstWhere((p) => p.days == _periodDays,
            orElse: () => _periods[1])
        .label;

    final metrics = [
      (
        label: 'Ventes / jour',
        value: _periodDays > 0
            ? (_totalSales / _periodDays).toStringAsFixed(1)
            : '0',
        icon: Icons.today_rounded,
        color: AppColors.primary,
        bg: AppColors.primaryLight,
      ),
      (
        label: 'Meilleur jour',
        value: _revenueSpots.isEmpty
            ? '0 FCFA'
            : '${AppFormatters.formatAmount(_revenueSpots.map((s) => s.y).reduce((a, b) => a > b ? a : b))} FCFA',
        icon: Icons.emoji_events_rounded,
        color: AppColors.warning,
        bg: AppColors.warningLight,
      ),
      (
        label: 'Période analysée',
        value: periodLabel,
        icon: Icons.date_range_rounded,
        color: const Color(0xFF8B5CF6),
        bg: const Color(0xFFEDE9FE),
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Résumé de Performance',
            style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary),
          ),
          const SizedBox(height: 4),
          Text('Indicateurs clés sur la période',
              style: GoogleFonts.inter(
                  fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 20),
          ...metrics.map((m) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                          color: m.bg,
                          borderRadius: BorderRadius.circular(9)),
                      child: Icon(m.icon, color: m.color, size: 19),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(m.value,
                              style: GoogleFonts.inter(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary)),
                          Text(m.label,
                              style: GoogleFonts.inter(
                                  fontSize: 11,
                                  color: AppColors.textSecondary)),
                        ],
                      ),
                    ),
                  ],
                ),
              )),
          const Divider(color: AppColors.border, height: 28),
          // Growth indicator
          Row(
            children: [
              Icon(
                _growthPercent >= 0
                    ? Icons.trending_up_rounded
                    : Icons.trending_down_rounded,
                color: _growthPercent >= 0
                    ? AppColors.success
                    : AppColors.error,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_growthPercent >= 0 ? '+' : ''}${_growthPercent.toStringAsFixed(1)}%',
                      style: GoogleFonts.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: _growthPercent >= 0
                            ? AppColors.success
                            : AppColors.error,
                      ),
                    ),
                    Text(
                      'vs période précédente',
                      style: GoogleFonts.inter(
                          fontSize: 11,
                          color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── KPI card ─────────────────────────────────────────────────────────────────
  Widget _kpiCard(
    String label,
    double value,
    IconData icon,
    Color color,
    Color bg, {
    String suffix = '',
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration:
                  BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedCounter(
                    value: value,
                    suffix: suffix,
                    style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(label,
                      style: GoogleFonts.inter(
                          fontSize: 11, color: AppColors.textSecondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Growth KPI card ───────────────────────────────────────────────────────────
  Widget _growthCard() {
    final isPos = _growthPercent >= 0;
    final color = isPos ? AppColors.success : AppColors.error;
    final bg = isPos ? AppColors.successLight : AppColors.errorLight;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration:
                  BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
              child: Icon(
                isPos
                    ? Icons.trending_up_rounded
                    : Icons.trending_down_rounded,
                color: color,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${isPos ? '+' : ''}${_growthPercent.toStringAsFixed(1)}%',
                    style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: color),
                  ),
                  const SizedBox(height: 2),
                  Text('Croissance CA',
                      style: GoogleFonts.inter(
                          fontSize: 11,
                          color: AppColors.textSecondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
