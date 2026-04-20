import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_alerts.dart';
import '../../../core/utils/app_config.dart';
import '../../../core/utils/formatters.dart';

class GrandLivreScreen extends StatefulWidget {
  const GrandLivreScreen({super.key});

  @override
  State<GrandLivreScreen> createState() => _GrandLivreScreenState();
}

class _GrandLivreScreenState extends State<GrandLivreScreen> {
  bool _isLoading = true;
  String? _shopId;
  List<Map<String, dynamic>> _entries = [];
  String _selectedPeriod = 'Ce mois';
  String? _selectedAccount;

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

      final userData = await Supabase.instance.client
          .from('users')
          .select('shop_id')
          .eq('id', user.id)
          .single();
      _shopId = userData['shop_id'];

      final response = await Supabase.instance.client
          .from('accounting_entries')
          .select()
          .eq('shop_id', _shopId!)
          .order('operation_date', ascending: true);

      if (mounted) {
        setState(() {
          _entries = List<Map<String, dynamic>>.from(response);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        AppAlerts.showToast(context, 'Erreur de chargement', isError: true);
      }
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final now = DateTime.now();
    return _entries.where((e) {
      final dateStr = e['operation_date'] ?? e['created_at'];
      if (dateStr == null) return false;
      final d = DateTime.parse(dateStr).toLocal();
      switch (_selectedPeriod) {
        case 'Ce mois':
          return d.year == now.year && d.month == now.month;
        case 'Ce trimestre':
          return d.year == now.year && (d.month - 1) ~/ 3 == (now.month - 1) ~/ 3;
        case 'Cette année':
          return d.year == now.year;
        default:
          return true;
      }
    }).toList();
  }

  // Regroupe par compte (catégorie extraite du libellé)
  Map<String, List<Map<String, dynamic>>> get _groupedByAccount {
    final map = <String, List<Map<String, dynamic>>>{};
    for (final e in _filtered) {
      String cat = _extractCategory(e['label'] ?? '');
      map.putIfAbsent(cat, () => []).add(e);
    }
    return map;
  }

  String _extractCategory(String rawLabel) {
    if (rawLabel.startsWith('[')) {
      final end = rawLabel.indexOf(']');
      if (end != -1) return rawLabel.substring(1, end);
    }
    return 'Général';
  }

  String _cleanLabel(String rawLabel) {
    if (rawLabel.startsWith('[')) {
      final end = rawLabel.indexOf(']');
      if (end != -1) return rawLabel.substring(end + 1).trim();
    }
    return rawLabel;
  }

  String _formatDate(String iso) {
    final d = DateTime.parse(iso).toLocal();
    const m = ['jan.', 'fév.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final grouped = _groupedByAccount;
    final accounts = grouped.keys.toList()..sort();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
        builder: (_, v, child) =>
            Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: child)),
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          _buildSummaryKpis(grouped),
                          const SizedBox(height: 24),
                          if (accounts.isEmpty)
                            _buildEmptyState()
                          else
                            ...accounts.map((acc) => Padding(
                              padding: const EdgeInsets.only(bottom: 20),
                              child: _buildAccountBlock(acc, grouped[acc]!),
                            )),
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
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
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
            decoration: BoxDecoration(color: const Color(0xFF6366F1).withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.library_books_rounded, color: Color(0xFF6366F1), size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Grand Livre', style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary, letterSpacing: -0.4)),
                Text('Mouvements détaillés compte par compte', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
              ],
            ),
          ),
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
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

  Widget _buildSummaryKpis(Map<String, List<Map<String, dynamic>>> grouped) {
    double totalDebit = 0, totalCredit = 0;
    for (final list in grouped.values) {
      for (final e in list) {
        final amt = (e['amount'] as num).toDouble();
        if (e['operation_type'] == 'Recette') totalCredit += amt;
        else totalDebit += amt;
      }
    }
    final solde = totalCredit - totalDebit;

    return LayoutBuilder(builder: (_, c) {
      final wide = c.maxWidth > 600;
      return Flex(
        direction: wide ? Axis.horizontal : Axis.vertical,
        children: [
          _kpi('Total Crédits', totalCredit, AppColors.success, AppColors.successLight, Icons.add_circle_outline_rounded),
          SizedBox(width: wide ? 16 : 0, height: wide ? 0 : 16),
          _kpi('Total Débits', totalDebit, AppColors.error, AppColors.errorLight, Icons.remove_circle_outline_rounded),
          SizedBox(width: wide ? 16 : 0, height: wide ? 0 : 16),
          _kpi('Solde Net', solde, solde >= 0 ? AppColors.primary : AppColors.error,
              solde >= 0 ? AppColors.primaryLight : AppColors.errorLight, Icons.balance_rounded),
        ],
      );
    });
  }

  Widget _kpi(String label, double amount, Color color, Color bg, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
        child: Row(
          children: [
            Container(width: 42, height: 42, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: color, size: 20)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${AppFormatters.formatAmount(amount)} ${AppConfig.currencySymbol}',
                      style: GoogleFonts.inter(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textPrimary, letterSpacing: -0.4)),
                  Text(label, style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.all(56),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
      child: Column(
        children: [
          Container(width: 64, height: 64, decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(16)),
              child: const Icon(Icons.library_books_outlined, size: 30, color: AppColors.textDisabled)),
          const SizedBox(height: 16),
          Text('Aucune écriture pour cette période', style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: AppColors.textSecondary, fontSize: 14)),
        ],
      ),
    );
  }

  Widget _buildAccountBlock(String account, List<Map<String, dynamic>> entries) {
    double credit = 0, debit = 0;
    for (final e in entries) {
      final amt = (e['amount'] as num).toDouble();
      if (e['operation_type'] == 'Recette') credit += amt;
      else debit += amt;
    }
    final solde = credit - debit;
    final soldeColor = solde >= 0 ? AppColors.success : AppColors.error;

    return Container(
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
      child: Column(
        children: [
          // Account header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            ),
            child: Row(
              children: [
                Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.folder_outlined, color: AppColors.primary, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Compte : $account', style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                      Text('${entries.length} écriture(s)', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
                    ],
                  ),
                ),
                _accountBadge('Crédit', credit, AppColors.success, AppColors.successLight),
                const SizedBox(width: 10),
                _accountBadge('Débit', debit, AppColors.error, AppColors.errorLight),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: soldeColor.withOpacity(0.1), borderRadius: BorderRadius.circular(8), border: Border.all(color: soldeColor.withOpacity(0.3))),
                  child: Text('Solde : ${AppFormatters.formatAmount(solde)} ${AppConfig.currencySymbol}',
                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700, color: soldeColor)),
                ),
              ],
            ),
          ),
          // Column headers
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(
              children: [
                _hCell('DATE', flex: 2),
                _hCell('LIBELLÉ', flex: 5),
                _hCell('RÉFÉRENCE', flex: 2),
                _hCell('DÉBIT', flex: 2, align: TextAlign.right),
                _hCell('CRÉDIT', flex: 2, align: TextAlign.right),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          ...entries.map((e) {
            final isRecette = e['operation_type'] == 'Recette';
            final amt = (e['amount'] as num).toDouble();
            final label = _cleanLabel(e['label'] ?? '');
            final dateStr = e['operation_date'] ?? e['created_at'];
            return Container(
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(
                  children: [
                    Expanded(flex: 2, child: Text(dateStr != null ? _formatDate(dateStr) : '-',
                        style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary))),
                    Expanded(flex: 5, child: Text(label, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    Expanded(flex: 2, child: Text(e['reference'] ?? '-', style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary))),
                    Expanded(flex: 2, child: Text(
                      isRecette ? '-' : AppFormatters.formatAmount(amt),
                      textAlign: TextAlign.right,
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: isRecette ? AppColors.textDisabled : AppColors.error),
                    )),
                    Expanded(flex: 2, child: Text(
                      isRecette ? AppFormatters.formatAmount(amt) : '-',
                      textAlign: TextAlign.right,
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: isRecette ? AppColors.success : AppColors.textDisabled),
                    )),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _accountBadge(String label, double amount, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Column(
        children: [
          Text(AppFormatters.formatAmount(amount), style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
          Text(label, style: GoogleFonts.inter(fontSize: 9, color: color.withOpacity(0.7), fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _hCell(String t, {int flex = 1, TextAlign align = TextAlign.left}) =>
      Text(t, textAlign: align, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textSecondary, letterSpacing: 0.5));
}
