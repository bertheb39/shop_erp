import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // Connexion BDD
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/app_config.dart';

class DashboardScreen extends StatefulWidget {
  final void Function(int)? onNavigate;
  const DashboardScreen({super.key, this.onNavigate});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _isLoading = true;
  
  String _userName = 'Admin';
  double _revenueToday = 0;
  double _cashBalance = 0;
  int _salesCountToday = 0;
  int _lowStockCount = 0;
  
  List<Map<String, dynamic>> _recentTransactions = [];

  @override
  void initState() {
    super.initState();
    _fetchDashboardData();
  }

  Future<void> _fetchDashboardData() async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;

      // 1. Récupérer les infos de l'utilisateur (Prénom et Shop ID)
      final userData = await client.from('users').select('shop_id, full_name').eq('id', user.id).single();
      final shopId = userData['shop_id'];
      
      final fullName = userData['full_name'] as String;
      _userName = fullName.contains(' ') ? fullName.split(' ')[0] : fullName; // Garder juste le prénom

      // Définir le début de la journée pour les stats du jour
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day).toIso8601String();

      // 2. Chiffre d'Affaires du jour & Nombre de ventes
      final salesData = await client.from('sales')
          .select('total_amount, sale_date')
          .eq('shop_id', shopId)
          .gte('sale_date', todayStart);
      
      double revenue = 0;
      for (var s in salesData) {
        revenue += (s['total_amount'] as num).toDouble();
      }
      _revenueToday = revenue;
      _salesCountToday = salesData.length;

      // 3. Solde de Caisse global (Recettes - Dépenses)
      final accountingData = await client.from('accounting_entries')
          .select('amount, operation_type')
          .eq('shop_id', shopId);
      
      double balance = 0;
      for (var a in accountingData) {
        if (a['operation_type'] == 'Recette') {
          balance += (a['amount'] as num).toDouble();
        } else {
          balance -= (a['amount'] as num).toDouble();
        }
      }
      _cashBalance = balance;

      // 4. Articles en Rupture ou Alerte (Stock <= 5)
      final productsData = await client.from('products')
          .select('id')
          .eq('shop_id', shopId)
          .lte('stock_quantity', 5);
      _lowStockCount = productsData.length;

      // 5. Les 5 dernières transactions
      final recentData = await client.from('sales')
          .select('reference, total_amount, sale_date')
          .eq('shop_id', shopId)
          .order('sale_date', ascending: false)
          .limit(5);
      
      if (mounted) {
        setState(() {
          _recentTransactions = List<Map<String, dynamic>>.from(recentData);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _formattedDate() {
    final now = DateTime.now();
    const jours = ['Dimanche', 'Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi'];
    const mois = ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'];
    return '${jours[now.weekday % 7]}, ${now.day} ${mois[now.month - 1]} ${now.year}';
  }

  String _formatTime(String isoDate) {
    final date = DateTime.parse(isoDate).toLocal();
    final h = date.hour.toString().padLeft(2, '0');
    final m = date.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: _isLoading 
              ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
              : TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, child) =>
                      Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 20 * (1 - v)), child: child)),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildKpiRow(),
                        const SizedBox(height: 24),
                        _buildBottomSection(),
                      ],
                    ),
                  ),
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Bonjour, $_userName 👋',
                style: GoogleFonts.inter(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _formattedDate(),
                style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary),
              ),
            ],
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.successLight,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: AppColors.success,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  'Boutique ouverte',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.success,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          IconButton(
            onPressed: () => _fetchDashboardData(), // Permet de rafraîchir manuellement
            icon: const Icon(Icons.refresh_rounded),
            color: AppColors.textSecondary,
            tooltip: 'Rafraîchir les données',
            splashRadius: 20,
          ),
          const SizedBox(width: 4),
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primary, Color(0xFF8B5CF6)],
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                _userName.isNotEmpty ? _userName[0].toUpperCase() : 'U',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiRow() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 700;
        if (isWide) {
          return Row(
            children: [
              Expanded(
                child: _buildKpiCard(
                  title: "Chiffre d'Affaires (Auj.)",
                  value: AppFormatters.formatAmount(_revenueToday),
                  suffix: AppConfig.currencySymbol,
                  icon: Icons.trending_up_rounded,
                  gradientColors: const [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                  trend: 'Temps réel',
                  trendUp: true,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildKpiCard(
                  title: 'Solde de Caisse',
                  value: AppFormatters.formatAmount(_cashBalance),
                  suffix: AppConfig.currencySymbol,
                  icon: Icons.account_balance_wallet_rounded,
                  gradientColors: const [Color(0xFF10B981), Color(0xFF059669)],
                  trend: 'Global',
                  trendUp: true,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildKpiCard(
                  title: 'Ventes du Jour',
                  value: '$_salesCountToday',
                  suffix: 'tickets',
                  icon: Icons.receipt_long_rounded,
                  gradientColors: const [Color(0xFFF59E0B), Color(0xFFD97706)],
                  trend: 'Aujourd\'hui',
                  trendUp: true,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildKpiCard(
                  title: 'Alerte Stock',
                  value: '$_lowStockCount',
                  suffix: 'articles',
                  icon: Icons.warning_amber_rounded,
                  gradientColors: const [Color(0xFFEF4444), Color(0xFFDC2626)],
                  trend: 'À vérifier',
                  trendUp: false,
                ),
              ),
            ],
          );
        }
        return GridView.count(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            _buildKpiCard(
              title: "Chiffre d'Affaires (Auj.)",
              value: AppFormatters.formatAmount(_revenueToday),
              suffix: AppConfig.currencySymbol,
              icon: Icons.trending_up_rounded,
              gradientColors: const [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              trend: 'Temps réel',
              trendUp: true,
            ),
            _buildKpiCard(
              title: 'Solde de Caisse',
              value: AppFormatters.formatAmount(_cashBalance),
              suffix: AppConfig.currencySymbol,
              icon: Icons.account_balance_wallet_rounded,
              gradientColors: const [Color(0xFF10B981), Color(0xFF059669)],
              trend: 'Global',
              trendUp: true,
            ),
            _buildKpiCard(
              title: 'Ventes du Jour',
              value: '$_salesCountToday',
              suffix: 'tickets',
              icon: Icons.receipt_long_rounded,
              gradientColors: const [Color(0xFFF59E0B), Color(0xFFD97706)],
              trend: 'Aujourd\'hui',
              trendUp: true,
            ),
            _buildKpiCard(
              title: 'Alerte Stock',
              value: '$_lowStockCount',
              suffix: 'articles',
              icon: Icons.warning_amber_rounded,
              gradientColors: const [Color(0xFFEF4444), Color(0xFFDC2626)],
              trend: 'À vérifier',
              trendUp: false,
            ),
          ],
        );
      },
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required String suffix,
    required IconData icon,
    required List<Color> gradientColors,
    required String trend,
    required bool trendUp,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: gradientColors.first.withOpacity(0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      trendUp ? Icons.arrow_upward_rounded : Icons.priority_high_rounded,
                      color: Colors.white,
                      size: 11,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      trend,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            value,
            style: GoogleFonts.inter(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            suffix,
            style: TextStyle(
              color: Colors.white.withOpacity(0.7),
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(
              color: Colors.white.withOpacity(0.85),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildBottomSection() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 700;
        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: _buildRecentTransactions()),
              const SizedBox(width: 20),
              Expanded(flex: 2, child: _buildQuickActions()),
            ],
          );
        }
        return Column(
          children: [
            _buildRecentTransactions(),
            const SizedBox(height: 20),
            _buildQuickActions(),
          ],
        );
      },
    );
  }

  Widget _buildRecentTransactions() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Dernières Ventes',
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                TextButton(
                  onPressed: () => widget.onNavigate?.call(3), // Vers Compta
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  child: Text(
                    'Voir tout →',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          if (_recentTransactions.isEmpty)
            Padding(
              padding: const EdgeInsets.all(40),
              child: Center(
                child: Text('Aucune vente enregistrée aujourd\'hui.', 
                  style: GoogleFonts.inter(color: AppColors.textSecondary)
                ),
              ),
            ),
          ..._recentTransactions.map((t) => _buildTransactionRow(t)),
        ],
      ),
    );
  }

  Widget _buildTransactionRow(Map<String, dynamic> t) {
    final amount = t['total_amount'] as num;
    final ref = t['reference'] as String;
    final time = _formatTime(t['sale_date']);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.successLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.check_rounded, color: AppColors.success, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Vente au comptoir',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '$ref · $time',
                  style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '${AppFormatters.formatAmount(amount)} ${AppConfig.currencySymbol}',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
    final actions = [
      {'label': 'Nouvelle Vente', 'icon': Icons.point_of_sale_rounded, 'color': AppColors.primary, 'index': 1},
      {'label': 'Gérer l\'Inventaire', 'icon': Icons.inventory_2_rounded, 'color': AppColors.success, 'index': 2},
      {'label': 'Voir la Comptabilité', 'icon': Icons.account_balance_wallet_rounded, 'color': AppColors.info, 'index': 3},
      {'label': 'Ajouter un Employé', 'icon': Icons.person_add_rounded, 'color': AppColors.warning, 'index': 4},
    ];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Actions Rapides',
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          ...actions.map(
            (action) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => widget.onNavigate?.call(action['index'] as int),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    decoration: BoxDecoration(
                      color: (action['color'] as Color).withOpacity(0.07),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(action['icon'] as IconData, color: action['color'] as Color, size: 19),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            action['label'] as String,
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textDisabled),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}