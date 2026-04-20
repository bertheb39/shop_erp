import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_alerts.dart';
import '../../../core/utils/app_config.dart';
import '../../../core/utils/formatters.dart';

class DepensesScreen extends StatefulWidget {
  const DepensesScreen({super.key});

  @override
  State<DepensesScreen> createState() => _DepensesScreenState();
}

class _DepensesScreenState extends State<DepensesScreen> {
  bool _isLoading = true;
  String? _shopId;
  String? _userId;
  List<Map<String, dynamic>> _allDepenses = [];
  String _selectedPeriod = 'Ce mois';
  String _selectedCategory = 'Toutes';
  final List<String> _periods = ['Aujourd\'hui', 'Cette semaine', 'Ce mois', 'Ce trimestre', 'Cette année', 'Tout'];
  final List<String> _categories = ['Toutes', 'Achats', 'Salaires', 'Charges fixes', 'Remboursements', 'Autres charges'];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;
      _userId = user.id;
      final ud = await Supabase.instance.client.from('users').select('shop_id').eq('id', user.id).single();
      _shopId = ud['shop_id'];

      final res = await Supabase.instance.client
          .from('accounting_entries')
          .select()
          .eq('shop_id', _shopId!)
          .eq('operation_type', 'Dépense')
          .order('operation_date', ascending: false);

      if (mounted) setState(() { _allDepenses = List<Map<String, dynamic>>.from(res); _isLoading = false; });
    } catch (e) {
      if (mounted) { setState(() => _isLoading = false); AppAlerts.showToast(context, 'Erreur', isError: true); }
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final now = DateTime.now();
    var list = _allDepenses.where((e) {
      final ds = e['operation_date'] ?? e['created_at'];
      if (ds == null) return false;
      final d = DateTime.parse(ds).toLocal();
      bool periodOk;
      switch (_selectedPeriod) {
        case 'Aujourd\'hui': periodOk = d.year == now.year && d.month == now.month && d.day == now.day; break;
        case 'Cette semaine':
          final start = now.subtract(Duration(days: now.weekday - 1));
          periodOk = d.isAfter(start.subtract(const Duration(days: 1))); break;
        case 'Ce mois': periodOk = d.year == now.year && d.month == now.month; break;
        case 'Ce trimestre': periodOk = d.year == now.year && (d.month - 1) ~/ 3 == (now.month - 1) ~/ 3; break;
        case 'Cette année': periodOk = d.year == now.year; break;
        default: periodOk = true;
      }
      if (!periodOk) return false;
      if (_selectedCategory != 'Toutes') {
        final cat = _extractCategory(e['label'] ?? '');
        return cat == _selectedCategory;
      }
      return true;
    }).toList();
    return list;
  }

  String _extractCategory(String rawLabel) {
    if (rawLabel.startsWith('[')) {
      final end = rawLabel.indexOf(']');
      if (end != -1) return rawLabel.substring(1, end);
    }
    return 'Autres charges';
  }

  String _cleanLabel(String rawLabel) {
    if (rawLabel.startsWith('[')) {
      final end = rawLabel.indexOf(']');
      if (end != -1) return rawLabel.substring(end + 1).trim();
    }
    return rawLabel;
  }

  double get _totalFiltered => _filtered.fold(0.0, (s, e) => s + (e['amount'] as num).toDouble());
  double get _totalAll => _allDepenses.fold(0.0, (s, e) => s + (e['amount'] as num).toDouble());

  Map<String, double> get _byCategory {
    final map = <String, double>{};
    for (final e in _filtered) {
      final cat = _extractCategory(e['label'] ?? '');
      map[cat] = (map[cat] ?? 0) + (e['amount'] as num).toDouble();
    }
    return map;
  }

  String _formatDate(String iso) {
    final d = DateTime.parse(iso).toLocal();
    const m = ['jan.', 'fév.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  void _showAddExpense() {
    final labelCtrl = TextEditingController();
    final montantCtrl = TextEditingController();
    String cat = 'Achats';
    bool saving = false;
    final cats = ['Achats', 'Salaires', 'Charges fixes', 'Remboursements', 'Autres charges'];

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dCtx) => StatefulBuilder(builder: (ctx, setD) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(24, 20, 16, 20),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.border))),
                child: Row(children: [
                  Container(width: 40, height: 40, decoration: BoxDecoration(color: AppColors.errorLight, borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.receipt_long_rounded, color: AppColors.error, size: 19)),
                  const SizedBox(width: 14),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Nouvelle dépense', style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                    Text('Enregistrer une charge ou décaissement', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
                  ])),
                  IconButton(icon: const Icon(Icons.close_rounded, color: AppColors.textSecondary), onPressed: () => Navigator.pop(dCtx)),
                ]),
              ),
              SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _lbl('Catégorie'),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: cat,
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.label_outline_rounded, size: 18)),
                    items: cats.map((c) => DropdownMenuItem(value: c, child: Text(c, style: GoogleFonts.inter(fontSize: 13)))).toList(),
                    onChanged: (v) => setD(() => cat = v!),
                  ),
                  const SizedBox(height: 18),
                  _lbl('Description'),
                  const SizedBox(height: 8),
                  TextFormField(controller: labelCtrl, decoration: const InputDecoration(prefixIcon: Icon(Icons.description_outlined, size: 18), hintText: 'ex: Achat matériel bureau')),
                  const SizedBox(height: 18),
                  _lbl('Montant (${AppConfig.currencySymbol})'),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: montantCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.payments_outlined, size: 18), hintText: 'ex: 75 000'),
                  ),
                  const SizedBox(height: 28),
                  Row(children: [
                    Expanded(child: OutlinedButton(
                      onPressed: saving ? null : () => Navigator.pop(dCtx),
                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), side: const BorderSide(color: AppColors.border), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                      child: Text('Annuler', style: GoogleFonts.inter(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                    )),
                    const SizedBox(width: 12),
                    Expanded(child: ElevatedButton.icon(
                      icon: saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.check_rounded, size: 17),
                      label: Text('Enregistrer', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), elevation: 0),
                      onPressed: saving ? null : () async {
                        if (labelCtrl.text.trim().isEmpty) { AppAlerts.showToast(ctx, 'Description requise', isError: true); return; }
                        final montant = double.tryParse(montantCtrl.text.trim().replaceAll(',', '.'));
                        if (montant == null || montant <= 0) { AppAlerts.showToast(ctx, 'Montant invalide', isError: true); return; }
                        setD(() => saving = true);
                        try {
                          await Supabase.instance.client.from('accounting_entries').insert({
                            'shop_id': _shopId,
                            'user_id': _userId,
                            'reference': 'DEP-${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}',
                            'label': '[$cat] ${labelCtrl.text.trim()}',
                            'operation_type': 'Dépense',
                            'amount': montant,
                            'operation_date': DateTime.now().toIso8601String(),
                          });
                          if (!mounted) return;
                          Navigator.pop(dCtx);
                          AppAlerts.showToast(context, 'Dépense enregistrée.');
                          _loadData();
                        } catch (e) {
                          AppAlerts.showToast(ctx, 'Erreur', isError: true);
                        } finally {
                          setD(() => saving = false);
                        }
                      },
                    )),
                  ]),
                ]),
              ),
            ],
          ),
        ),
      )),
    );
  }

  Widget _lbl(String t) => Text(t, style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary));

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    final byCategory = _byCategory;
    final sorted = byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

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
                          _buildKpis(),
                          const SizedBox(height: 24),
                          if (sorted.isNotEmpty) ...[
                            Text('Répartition par catégorie', style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                            const SizedBox(height: 14),
                            _buildCategoryBars(sorted),
                            const SizedBox(height: 24),
                          ],
                          Text('Détail des dépenses', style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                          const SizedBox(height: 14),
                          _buildList(filtered),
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
            decoration: BoxDecoration(color: AppColors.warningLight, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.receipt_long_rounded, color: AppColors.warning, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Gestion des Dépenses', style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary, letterSpacing: -0.4)),
                Text('Charges, salaires et décaissements', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
              ],
            ),
          ),
          // Category filter
          Container(
            height: 38, padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.border)),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedCategory,
                icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 17, color: AppColors.textSecondary),
                style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.textPrimary),
                items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                onChanged: (v) => setState(() => _selectedCategory = v!),
              ),
            ),
          ),
          const SizedBox(width: 10),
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
          const SizedBox(width: 10),
          ElevatedButton.icon(
            onPressed: _showAddExpense,
            icon: const Icon(Icons.add_rounded, size: 17),
            label: Text('Ajouter', style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13)),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), elevation: 0),
          ),
        ],
      ),
    );
  }

  Widget _buildKpis() {
    return LayoutBuilder(builder: (_, c) {
      final wide = c.maxWidth > 600;
      return Flex(
        direction: wide ? Axis.horizontal : Axis.vertical,
        children: [
          _kpiCard('Total dépenses', _totalFiltered, '${_filtered.length} entrée(s)', AppColors.error, AppColors.errorLight, Icons.trending_up_rounded),
          SizedBox(width: wide ? 16 : 0, height: wide ? 0 : 16),
          _kpiCard('Moyenne par dépense', _filtered.isEmpty ? 0 : _totalFiltered / _filtered.length, 'Sur $_selectedPeriod', AppColors.warning, AppColors.warningLight, Icons.calculate_rounded),
          SizedBox(width: wide ? 16 : 0, height: wide ? 0 : 16),
          _kpiCard('Cumul global', _totalAll, 'Toutes périodes', AppColors.primary, AppColors.primaryLight, Icons.account_balance_wallet_rounded),
        ],
      );
    });
  }

  Widget _kpiCard(String label, double amount, String sub, Color color, Color bg, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: color, size: 19)),
              const Spacer(),
              Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)), child: Text(sub, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w600, color: color))),
            ]),
            const SizedBox(height: 14),
            Text('${AppFormatters.formatAmount(amount)} ${AppConfig.currencySymbol}', style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary, letterSpacing: -0.4)),
            const SizedBox(height: 4),
            Text(label, style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryBars(List<MapEntry<String, double>> sorted) {
    final maxVal = sorted.first.value;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
      child: Column(
        children: sorted.map((entry) {
          final pct = maxVal > 0 ? entry.value / maxVal : 0.0;
          final totalPct = _totalFiltered > 0 ? entry.value / _totalFiltered * 100 : 0.0;
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(children: [
              Row(children: [
                Expanded(child: Text(entry.key, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary))),
                Text('${totalPct.toStringAsFixed(1)}%', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
                const SizedBox(width: 12),
                Text('${AppFormatters.formatAmount(entry.value)} ${AppConfig.currencySymbol}', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.error)),
              ]),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: pct, backgroundColor: AppColors.errorLight, valueColor: const AlwaysStoppedAnimation<Color>(AppColors.error), minHeight: 8),
              ),
            ]),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildList(List<Map<String, dynamic>> filtered) {
    return Container(
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(children: [
              Expanded(flex: 2, child: _hCell('DATE')),
              Expanded(flex: 4, child: _hCell('DESCRIPTION')),
              Expanded(flex: 2, child: _hCell('CATÉGORIE')),
              Expanded(flex: 2, child: _hCell('RÉFÉRENCE')),
              Expanded(flex: 2, child: _hCell('MONTANT', align: TextAlign.right)),
            ]),
          ),
          const Divider(height: 1, color: AppColors.border),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.all(40),
              child: Column(children: [
                const Icon(Icons.receipt_long_outlined, size: 36, color: AppColors.textDisabled),
                const SizedBox(height: 12),
                Text('Aucune dépense pour cette période', style: GoogleFonts.inter(color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
              ]),
            )
          else
            ...filtered.map((e) {
              final cat = _extractCategory(e['label'] ?? '');
              final label = _cleanLabel(e['label'] ?? '');
              final ds = e['operation_date'] ?? e['created_at'];
              final amount = (e['amount'] as num).toDouble();
              return Container(
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                  child: Row(children: [
                    Expanded(flex: 2, child: Text(ds != null ? _formatDate(ds) : '-', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary))),
                    Expanded(flex: 4, child: Text(label, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textPrimary, fontWeight: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    Expanded(flex: 2, child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: AppColors.warningLight, borderRadius: BorderRadius.circular(4)),
                      child: Text(cat, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.warning)),
                    )),
                    Expanded(flex: 2, child: Text(e['reference'] ?? '-', style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary))),
                    Expanded(flex: 2, child: Text('- ${AppFormatters.formatAmount(amount)} ${AppConfig.currencySymbol}', textAlign: TextAlign.right,
                        style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.error))),
                  ]),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _hCell(String t, {TextAlign align = TextAlign.left}) =>
      Text(t, textAlign: align, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textSecondary, letterSpacing: 0.5));
}
