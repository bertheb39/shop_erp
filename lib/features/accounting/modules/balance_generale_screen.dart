import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_alerts.dart';
import '../../../core/utils/app_config.dart';
import '../../../core/utils/formatters.dart';

class BalanceGeneraleScreen extends StatefulWidget {
  const BalanceGeneraleScreen({super.key});

  @override
  State<BalanceGeneraleScreen> createState() => _BalanceGeneraleScreenState();
}

class _BalanceGeneraleScreenState extends State<BalanceGeneraleScreen> {
  bool _isLoading = true;
  String? _shopId;
  List<Map<String, dynamic>> _entries = [];
  String _selectedPeriod = 'Tout';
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
      final ud = await Supabase.instance.client.from('users').select('shop_id').eq('id', user.id).single();
      _shopId = ud['shop_id'];
      final res = await Supabase.instance.client.from('accounting_entries').select().eq('shop_id', _shopId!);
      if (mounted) setState(() { _entries = List<Map<String, dynamic>>.from(res); _isLoading = false; });
    } catch (e) {
      if (mounted) { setState(() => _isLoading = false); AppAlerts.showToast(context, 'Erreur', isError: true); }
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final now = DateTime.now();
    if (_selectedPeriod == 'Tout') return _entries;
    return _entries.where((e) {
      final ds = e['operation_date'] ?? e['created_at'];
      if (ds == null) return false;
      final d = DateTime.parse(ds).toLocal();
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

  // Calcule les totaux débit/crédit par compte
  List<_BalanceLine> _computeBalance() {
    final map = <String, _BalanceLine>{};
    for (final e in _filtered) {
      final cat = _extractCategory(e['label'] ?? '');
      final amt = (e['amount'] as num).toDouble();
      final isRecette = e['operation_type'] == 'Recette';
      map.putIfAbsent(cat, () => _BalanceLine(cat));
      if (isRecette) map[cat]!.credit += amt;
      else map[cat]!.debit += amt;
    }
    final lines = map.values.toList()..sort((a, b) => a.account.compareTo(b.account));
    return lines;
  }

  @override
  Widget build(BuildContext context) {
    final lines = _computeBalance();
    final totalDebit = lines.fold(0.0, (s, l) => s + l.debit);
    final totalCredit = lines.fold(0.0, (s, l) => s + l.credit);
    final isBalanced = (totalDebit - totalCredit).abs() < 0.01;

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
                          _buildStatusBanner(isBalanced, totalDebit, totalCredit),
                          const SizedBox(height: 24),
                          _buildTable(lines, totalDebit, totalCredit),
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
            decoration: BoxDecoration(color: const Color(0xFF8B5CF6).withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.balance_rounded, color: Color(0xFF8B5CF6), size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Balance Générale', style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary, letterSpacing: -0.4)),
                Text('Récapitulatif des soldes pour l\'équilibre comptable', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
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

  Widget _buildStatusBanner(bool balanced, double totalD, double totalC) {
    final color = balanced ? AppColors.success : AppColors.warning;
    final bg = balanced ? AppColors.successLight : AppColors.warningLight;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: color.withOpacity(0.3))),
      child: Row(
        children: [
          Container(
            width: 46, height: 46,
            decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(12)),
            child: Icon(balanced ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded, color: color, size: 22),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(balanced ? 'Balance équilibrée' : 'Balance déséquilibrée',
                    style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: color)),
                Text(balanced
                    ? 'Total Débits = Total Crédits — vos écritures sont cohérentes.'
                    : 'Écart détecté — vérifiez vos écritures comptables.',
                    style: GoogleFonts.inter(fontSize: 12, color: color.withOpacity(0.8))),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('D : ${AppFormatters.formatAmount(totalD)}', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.error)),
              Text('C : ${AppFormatters.formatAmount(totalC)}', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.success)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTable(List<_BalanceLine> lines, double totalD, double totalC) {
    return Container(
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: const BorderRadius.vertical(top: Radius.circular(14))),
            child: Row(
              children: [
                _hCell('COMPTE', flex: 4),
                _hCell('DÉBIT', flex: 2, align: TextAlign.right),
                _hCell('CRÉDIT', flex: 2, align: TextAlign.right),
                _hCell('SOLDE DÉBITEUR', flex: 2, align: TextAlign.right),
                _hCell('SOLDE CRÉDITEUR', flex: 2, align: TextAlign.right),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          if (lines.isEmpty)
            Padding(
              padding: const EdgeInsets.all(40),
              child: Text('Aucune écriture', style: GoogleFonts.inter(color: AppColors.textDisabled)),
            )
          else ...[
            ...lines.map((l) {
              final soldeDeb = l.debit > l.credit ? l.debit - l.credit : 0.0;
              final soldeCred = l.credit > l.debit ? l.credit - l.debit : 0.0;
              return Container(
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                  child: Row(
                    children: [
                      Expanded(flex: 4, child: Row(children: [
                        Container(width: 8, height: 8, decoration: BoxDecoration(color: AppColors.primary, shape: BoxShape.circle)),
                        const SizedBox(width: 10),
                        Text(l.account, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                      ])),
                      Expanded(flex: 2, child: Text(AppFormatters.formatAmount(l.debit), textAlign: TextAlign.right,
                          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.error))),
                      Expanded(flex: 2, child: Text(AppFormatters.formatAmount(l.credit), textAlign: TextAlign.right,
                          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.success))),
                      Expanded(flex: 2, child: Text(soldeDeb > 0 ? AppFormatters.formatAmount(soldeDeb) : '-', textAlign: TextAlign.right,
                          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: soldeDeb > 0 ? AppColors.error : AppColors.textDisabled))),
                      Expanded(flex: 2, child: Text(soldeCred > 0 ? AppFormatters.formatAmount(soldeCred) : '-', textAlign: TextAlign.right,
                          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: soldeCred > 0 ? AppColors.success : AppColors.textDisabled))),
                    ],
                  ),
                ),
              );
            }),
            // Totals row
            Container(
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                border: const Border(top: BorderSide(color: AppColors.border, width: 2)),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                children: [
                  Expanded(flex: 4, child: Text('TOTAUX', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textPrimary))),
                  Expanded(flex: 2, child: Text(AppFormatters.formatAmount(totalD), textAlign: TextAlign.right,
                      style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.error))),
                  Expanded(flex: 2, child: Text(AppFormatters.formatAmount(totalC), textAlign: TextAlign.right,
                      style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.success))),
                  Expanded(flex: 2, child: Text(totalD > totalC ? AppFormatters.formatAmount(totalD - totalC) : '-', textAlign: TextAlign.right,
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.error))),
                  Expanded(flex: 2, child: Text(totalC > totalD ? AppFormatters.formatAmount(totalC - totalD) : '-', textAlign: TextAlign.right,
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.success))),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _hCell(String t, {int flex = 1, TextAlign align = TextAlign.left}) =>
      Text(t, textAlign: align, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textSecondary, letterSpacing: 0.5));
}

class _BalanceLine {
  final String account;
  double debit = 0;
  double credit = 0;
  _BalanceLine(this.account);
}
