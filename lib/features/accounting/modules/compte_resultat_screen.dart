import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_alerts.dart';
import '../../../core/utils/app_config.dart';
import '../../../core/utils/formatters.dart';

class CompteResultatScreen extends StatefulWidget {
  const CompteResultatScreen({super.key});

  @override
  State<CompteResultatScreen> createState() => _CompteResultatScreenState();
}

class _CompteResultatScreenState extends State<CompteResultatScreen> {
  bool _isLoading = true;
  String? _shopId;
  List<Map<String, dynamic>> _entries = [];
  String _selectedPeriod = 'Ce mois';
  final List<String> _periods = ['Ce mois', 'Ce trimestre', 'Cette année', 'Tout'];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;
      final userData = await Supabase.instance.client.from('users').select('shop_id').eq('id', user.id).single();
      _shopId = userData['shop_id'];

      final res = await Supabase.instance.client
          .from('accounting_entries')
          .select()
          .eq('shop_id', _shopId!)
          .order('operation_date', ascending: false);

      if (mounted) setState(() { _entries = List<Map<String, dynamic>>.from(res); _isLoading = false; });
    } catch (e) {
      if (mounted) { setState(() => _isLoading = false); AppAlerts.showToast(context, 'Erreur', isError: true); }
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final now = DateTime.now();
    if (_selectedPeriod == 'Tout') return _entries;
    return _entries.where((e) {
      final dateStr = e['operation_date'] ?? e['created_at'];
      if (dateStr == null) return false;
      final d = DateTime.parse(dateStr).toLocal();
      switch (_selectedPeriod) {
        case 'Ce mois': return d.year == now.year && d.month == now.month;
        case 'Ce trimestre': return d.year == now.year && (d.month - 1) ~/ 3 == (now.month - 1) ~/ 3;
        case 'Cette année': return d.year == now.year;
        default: return true;
      }
    }).toList();
  }

  String _extractCategory(String rawLabel) {
    if (rawLabel.startsWith('[')) {
      final end = rawLabel.indexOf(']');
      if (end != -1) return rawLabel.substring(1, end);
    }
    return 'Général';
  }

  Map<String, double> _groupByCategory(String type) {
    final map = <String, double>{};
    for (final e in _filtered.where((e) => e['operation_type'] == type)) {
      final cat = _extractCategory(e['label'] ?? '');
      map[cat] = (map[cat] ?? 0) + (e['amount'] as num).toDouble();
    }
    return map;
  }

  double get _totalProduits => _filtered
      .where((e) => e['operation_type'] == 'Recette')
      .fold(0.0, (s, e) => s + (e['amount'] as num).toDouble());

  double get _totalCharges => _filtered
      .where((e) => e['operation_type'] == 'Dépense')
      .fold(0.0, (s, e) => s + (e['amount'] as num).toDouble());

  double get _resultatNet => _totalProduits - _totalCharges;

  @override
  Widget build(BuildContext context) {
    final produits = _groupByCategory('Recette');
    final charges = _groupByCategory('Dépense');
    final net = _resultatNet;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
        builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: child)),
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildResultBanner(net),
                          const SizedBox(height: 24),
                          LayoutBuilder(builder: (_, c) {
                            final wide = c.maxWidth > 700;
                            return Flex(
                              direction: wide ? Axis.horizontal : Axis.vertical,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: _buildSection('Produits (Recettes)', produits, _totalProduits, AppColors.success, AppColors.successLight, Icons.trending_up_rounded)),
                                SizedBox(width: wide ? 20 : 0, height: wide ? 0 : 20),
                                Expanded(child: _buildSection('Charges (Dépenses)', charges, _totalCharges, AppColors.error, AppColors.errorLight, Icons.trending_down_rounded)),
                              ],
                            );
                          }),
                          const SizedBox(height: 20),
                          _buildResultLine(net),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
      decoration: const BoxDecoration(color: AppColors.surface, border: Border(bottom: BorderSide(color: AppColors.border))),
      child: Row(
        children: [
          InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 38, height: 38,
              decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.border)),
              child: const Icon(Icons.arrow_back_rounded, size: 18, color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(width: 16),
          Container(
            width: 42, height: 42,
            decoration: BoxDecoration(color: AppColors.success.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.insert_chart_rounded, color: AppColors.success, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Compte de Résultat', style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary, letterSpacing: -0.4)),
                Text('Rentabilité — Produits vs Charges sur la période', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
              ],
            ),
          ),
          Container(
            height: 38, padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.border)),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedPeriod,
                icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 17, color: AppColors.textSecondary),
                style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                items: _periods.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
                onChanged: (v) => setState(() => _selectedPeriod = v!),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultBanner(double net) {
    final isPositive = net >= 0;
    final color = isPositive ? AppColors.success : AppColors.error;
    final label = isPositive ? 'Bénéfice Net' : 'Perte Nette';
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isPositive
              ? [const Color(0xFF10B981), const Color(0xFF059669)]
              : [const Color(0xFFEF4444), const Color(0xFFDC2626)],
          begin: Alignment.topLeft, end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: color.withOpacity(0.3), blurRadius: 20, offset: const Offset(0, 8))],
      ),
      child: Row(
        children: [
          Container(
            width: 56, height: 56,
            decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(14)),
            child: Icon(isPositive ? Icons.emoji_events_rounded : Icons.warning_amber_rounded, color: Colors.white, size: 26),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: GoogleFonts.inter(fontSize: 13, color: Colors.white.withOpacity(0.85), fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text('${AppFormatters.formatAmount(net)} ${AppConfig.currencySymbol}',
                    style: GoogleFonts.inter(fontSize: 28, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.8)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _bannerStat('Produits', _totalProduits),
              const SizedBox(height: 8),
              _bannerStat('Charges', _totalCharges),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bannerStat(String label, double amount) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text('${AppFormatters.formatAmount(amount)} ${AppConfig.currencySymbol}',
            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
        Text(label, style: GoogleFonts.inter(fontSize: 10, color: Colors.white.withOpacity(0.7), fontWeight: FontWeight.w500)),
      ],
    );
  }

  Widget _buildSection(String title, Map<String, double> byCategory, double total, Color color, Color bg, IconData icon) {
    final sorted = byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Container(
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(14))),
            child: Row(
              children: [
                Container(width: 36, height: 36, decoration: BoxDecoration(color: color.withOpacity(0.2), borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: color, size: 18)),
                const SizedBox(width: 12),
                Expanded(child: Text(title, style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700, color: color))),
                Text('${AppFormatters.formatAmount(total)} ${AppConfig.currencySymbol}',
                    style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w800, color: color)),
              ],
            ),
          ),
          if (sorted.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Aucune donnée', style: GoogleFonts.inter(color: AppColors.textDisabled, fontSize: 13)),
            )
          else
            ...sorted.map((entry) {
              final pct = total > 0 ? entry.value / total : 0.0;
              return Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(entry.key, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textPrimary, fontWeight: FontWeight.w500))),
                        Text('${AppFormatters.formatAmount(entry.value)} ${AppConfig.currencySymbol}',
                            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 38,
                          child: Text('${(pct * 100).toStringAsFixed(0)}%',
                              textAlign: TextAlign.right,
                              style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: pct,
                        backgroundColor: bg,
                        valueColor: AlwaysStoppedAnimation<Color>(color),
                        minHeight: 5,
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                ),
              );
            }),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _buildResultLine(double net) {
    final isPositive = net >= 0;
    final color = isPositive ? AppColors.success : AppColors.error;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(isPositive ? Icons.check_circle_outline_rounded : Icons.cancel_outlined, color: color, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Résultat de la période : $_selectedPeriod',
                    style: GoogleFonts.inter(fontSize: 13, color: color, fontWeight: FontWeight.w600)),
                Text(isPositive
                    ? 'La boutique est bénéficiaire sur cette période.'
                    : 'La boutique est déficitaire sur cette période.',
                    style: GoogleFonts.inter(fontSize: 12, color: color.withOpacity(0.7))),
              ],
            ),
          ),
          Text('${AppFormatters.formatAmount(net)} ${AppConfig.currencySymbol}',
              style: GoogleFonts.inter(fontSize: 20, fontWeight: FontWeight.w900, color: color, letterSpacing: -0.5)),
        ],
      ),
    );
  }
}
