import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_alerts.dart';
import '../../../core/utils/app_config.dart';
import '../../../core/utils/formatters.dart';

class TaxesScreen extends StatefulWidget {
  const TaxesScreen({super.key});

  @override
  State<TaxesScreen> createState() => _TaxesScreenState();
}

class _TaxesScreenState extends State<TaxesScreen> {
  bool _isLoading = true;
  String? _shopId;
  List<Map<String, dynamic>> _entries = [];
  String _selectedPeriod = 'Ce mois';
  final List<String> _periods = ['Ce mois', 'Ce trimestre', 'Cette année', 'Tout'];

  // Taux TVA configurable
  double _tauxTVA = 18.0;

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

      final res = await Supabase.instance.client
          .from('accounting_entries')
          .select()
          .eq('shop_id', _shopId!);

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

  double get _chiffreAffaires => _filtered
      .where((e) => e['operation_type'] == 'Recette')
      .fold(0.0, (s, e) => s + (e['amount'] as num).toDouble());

  double get _totalCharges => _filtered
      .where((e) => e['operation_type'] == 'Dépense')
      .fold(0.0, (s, e) => s + (e['amount'] as num).toDouble());

  double get _tvaCollectee => _chiffreAffaires * (_tauxTVA / 100);
  double get _tvaDeductible => _totalCharges * (_tauxTVA / 100);
  double get _tvaNet => _tvaCollectee - _tvaDeductible;

  // IS simulé à 25%
  double get _beneficeNet => _chiffreAffaires - _totalCharges;
  double get _impotSociete => _beneficeNet > 0 ? _beneficeNet * 0.25 : 0;

  @override
  Widget build(BuildContext context) {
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
                          _buildTvaSection(),
                          const SizedBox(height: 24),
                          _buildISSection(),
                          const SizedBox(height: 24),
                          _buildDeclarationChecklist(),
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
            decoration: BoxDecoration(color: AppColors.errorLight, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.account_balance_rounded, color: AppColors.error, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Taxes & TVA', style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary, letterSpacing: -0.4)),
                Text('Déclarations fiscales et suivi TVA collectée', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
              ],
            ),
          ),
          // Taux TVA
          Container(
            height: 38, padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: AppColors.errorLight, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.error.withOpacity(0.3))),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<double>(
                value: _tauxTVA,
                icon: const Icon(Icons.percent_rounded, size: 15, color: AppColors.error),
                style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.error),
                items: [5.0, 10.0, 18.0, 19.25, 20.0].map((t) => DropdownMenuItem(value: t, child: Text('TVA ${t.toStringAsFixed(0)}%'))).toList(),
                onChanged: (v) => setState(() => _tauxTVA = v!),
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
        ],
      ),
    );
  }

  Widget _buildTvaSection() {
    final isAvoir = _tvaNet >= 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('TVA — Taxe sur la Valeur Ajoutée', style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (_, c) {
          final wide = c.maxWidth > 700;
          return Flex(
            direction: wide ? Axis.horizontal : Axis.vertical,
            children: [
              _taxKpi('TVA Collectée', _tvaCollectee, 'Sur CA : ${AppFormatters.formatAmount(_chiffreAffaires)}', AppColors.error, AppColors.errorLight, Icons.arrow_upward_rounded),
              SizedBox(width: wide ? 16 : 0, height: wide ? 0 : 16),
              _taxKpi('TVA Déductible', _tvaDeductible, 'Sur charges : ${AppFormatters.formatAmount(_totalCharges)}', AppColors.success, AppColors.successLight, Icons.arrow_downward_rounded),
              SizedBox(width: wide ? 16 : 0, height: wide ? 0 : 16),
              _taxKpiSolid(
                label: isAvoir ? 'TVA à reverser' : 'Crédit de TVA',
                amount: _tvaNet.abs(),
                isDebt: isAvoir,
              ),
            ],
          );
        }),
        const SizedBox(height: 16),
        _buildTvaDetails(),
      ],
    );
  }

  Widget _buildTvaDetails() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
      child: Column(
        children: [
          _tvaRow('Chiffre d\'affaires HT', _chiffreAffaires, AppColors.textPrimary),
          const Divider(height: 24, color: AppColors.border),
          _tvaRow('TVA collectée (${_tauxTVA.toStringAsFixed(0)}%)', _tvaCollectee, AppColors.error),
          const SizedBox(height: 8),
          _tvaRow('TVA déductible (${_tauxTVA.toStringAsFixed(0)}%)', _tvaDeductible, AppColors.success),
          const Divider(height: 24, color: AppColors.border),
          _tvaRow(
            _tvaNet >= 0 ? 'TVA nette à reverser' : 'Crédit de TVA',
            _tvaNet.abs(),
            _tvaNet >= 0 ? AppColors.error : AppColors.success,
            isBold: true,
          ),
        ],
      ),
    );
  }

  Widget _tvaRow(String label, double amount, Color color, {bool isBold = false}) {
    return Row(
      children: [
        Expanded(child: Text(label, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary, fontWeight: isBold ? FontWeight.w700 : FontWeight.w500))),
        Text('${AppFormatters.formatAmount(amount)} ${AppConfig.currencySymbol}',
            style: GoogleFonts.inter(fontSize: 14, fontWeight: isBold ? FontWeight.w800 : FontWeight.w600, color: color)),
      ],
    );
  }

  Widget _buildISSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Impôt sur les Sociétés (IS) — Simulation', style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
        const SizedBox(height: 6),
        Text('Estimation indicative à 25% sur le bénéfice net.', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
          child: Column(
            children: [
              _tvaRow('Chiffre d\'affaires', _chiffreAffaires, AppColors.textPrimary),
              const SizedBox(height: 8),
              _tvaRow('Charges déductibles', _totalCharges, AppColors.textPrimary),
              const Divider(height: 24, color: AppColors.border),
              _tvaRow('Bénéfice imposable', _beneficeNet, _beneficeNet >= 0 ? AppColors.success : AppColors.error),
              const SizedBox(height: 8),
              _tvaRow('IS estimé (25%)', _impotSociete, AppColors.error, isBold: true),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDeclarationChecklist() {
    final now = DateTime.now();
    final monthLabel = ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'][now.month - 1];

    final items = [
      {'label': 'Déclaration TVA — $monthLabel ${now.year}', 'done': false, 'date': 'Avant le 15 du mois suivant'},
      {'label': 'Déclaration IS — Exercice ${now.year}', 'done': false, 'date': 'Dans les 3 mois après clôture'},
      {'label': 'Acompte IR — 1er trimestre ${now.year}', 'done': now.month > 3, 'date': 'Avant le 15 avril'},
      {'label': 'Relevé de compte mensuel', 'done': true, 'date': 'Reçu'},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Calendrier Fiscal', style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
          child: Column(
            children: items.asMap().entries.map((entry) {
              final i = entry.key;
              final item = entry.value;
              final done = item['done'] as bool;
              final color = done ? AppColors.success : AppColors.warning;
              final bg = done ? AppColors.successLight : AppColors.warningLight;

              return Container(
                decoration: BoxDecoration(
                  border: i > 0 ? const Border(top: BorderSide(color: AppColors.border)) : null,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Row(
                  children: [
                    Container(
                      width: 36, height: 36,
                      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
                      child: Icon(done ? Icons.check_rounded : Icons.schedule_rounded, color: color, size: 18),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(item['label'] as String, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                        Text(item['date'] as String, style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary)),
                      ]),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
                      child: Text(done ? 'Traité' : 'En attente', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _taxKpi(String label, double amount, String sub, Color color, Color bg, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 40, height: 40, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: color, size: 19)),
          const SizedBox(height: 14),
          Text('${AppFormatters.formatAmount(amount)} ${AppConfig.currencySymbol}', style: GoogleFonts.inter(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textPrimary, letterSpacing: -0.4)),
          const SizedBox(height: 4),
          Text(label, style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
          const SizedBox(height: 2),
          Text(sub, style: GoogleFonts.inter(fontSize: 10, color: AppColors.textDisabled)),
        ]),
      ),
    );
  }

  Widget _taxKpiSolid({required String label, required double amount, required bool isDebt}) {
    final color = isDebt ? AppColors.error : AppColors.success;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: isDebt ? [const Color(0xFFEF4444), const Color(0xFFDC2626)] : [const Color(0xFF10B981), const Color(0xFF059669)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: color.withOpacity(0.3), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 40, height: 40, decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(10)),
              child: Icon(isDebt ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, color: Colors.white, size: 19)),
          const SizedBox(height: 14),
          Text('${AppFormatters.formatAmount(amount)} ${AppConfig.currencySymbol}', style: GoogleFonts.inter(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.4)),
          const SizedBox(height: 4),
          Text(label, style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white.withOpacity(0.85))),
        ]),
      ),
    );
  }
}
