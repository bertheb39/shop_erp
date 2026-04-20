import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_alerts.dart';
import '../../../core/utils/app_config.dart';
import '../../../core/utils/formatters.dart';

class BankMovementsScreen extends StatefulWidget {
  const BankMovementsScreen({super.key});

  @override
  State<BankMovementsScreen> createState() => _BankMovementsScreenState();
}

class _BankMovementsScreenState extends State<BankMovementsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  String _selectedPeriod = 'Ce mois';
  final List<String> _periods = [
    'Aujourd\'hui',
    'Cette semaine',
    'Ce mois',
    'Ce trimestre',
    'Cette année',
    'Tout',
  ];

  bool _isLoading = true;
  String? _shopId;
  String? _userId;
  List<Map<String, dynamic>> _allMovements = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this, initialIndex: 0);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;
      _userId = user.id;

      final userData = await Supabase.instance.client
          .from('users')
          .select('shop_id')
          .eq('id', user.id)
          .single();
      _shopId = userData['shop_id'];

      final response = await Supabase.instance.client
          .from('bank_transactions')
          .select()
          .eq('shop_id', _shopId!)
          .order('date', ascending: false);

      if (mounted) {
        setState(() {
          _allMovements = List<Map<String, dynamic>>.from(response);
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
    List<Map<String, dynamic>> list = _allMovements;

    if (_selectedPeriod != 'Tout') {
      final now = DateTime.now();
      list = list.where((m) {
        final d = DateTime.parse(m['date']).toLocal();
        switch (_selectedPeriod) {
          case 'Aujourd\'hui':
            return d.year == now.year && d.month == now.month && d.day == now.day;
          case 'Cette semaine':
            final start = now.subtract(Duration(days: now.weekday - 1));
            return d.isAfter(start.subtract(const Duration(days: 1)));
          case 'Ce mois':
            return d.year == now.year && d.month == now.month;
          case 'Ce trimestre':
            return d.year == now.year &&
                (d.month - 1) ~/ 3 == (now.month - 1) ~/ 3;
          case 'Cette année':
            return d.year == now.year;
          default:
            return true;
        }
      }).toList();
    }

    final tab = _tabController.index;
    if (tab == 1) return list.where((m) => m['type'] == 'Crédit').toList();
    if (tab == 2) return list.where((m) => m['type'] == 'Débit').toList();
    return list;
  }

  double get _totalCredits => _allMovements
      .where((m) => m['type'] == 'Crédit')
      .fold(0.0, (s, m) => s + (m['amount'] as num).toDouble());

  double get _totalDebits => _allMovements
      .where((m) => m['type'] == 'Débit')
      .fold(0.0, (s, m) => s + (m['amount'] as num).toDouble());

  double get _solde => _totalCredits - _totalDebits;

  // ─── Dialogue Ajout/Édition ────────────────────────────────────────────────
  void _showDialog({Map<String, dynamic>? existing}) {
    final isEdit = existing != null;
    final descCtrl = TextEditingController(text: existing?['description'] ?? '');
    final montantCtrl = TextEditingController(
        text: existing != null ? '${existing['amount']}' : '');
    final refCtrl = TextEditingController(text: existing?['reference'] ?? '');
    final bankCtrl = TextEditingController(
        text: existing?['bank_name'] ?? 'Banque principale');
    String type = existing?['type'] ?? 'Crédit';
    String category = existing?['category'] ?? 'Virement';
    DateTime selectedDate = existing != null
        ? DateTime.parse(existing['date']).toLocal()
        : DateTime.now();
    bool saving = false;

    final categoriesCredit = ['Virement reçu', 'Dépôt espèces', 'Chèque reçu', 'Ventes', 'Remboursement', 'Autre crédit'];
    final categoriesDebit = ['Virement émis', 'Retrait espèces', 'Chèque émis', 'Achat', 'Charges', 'Frais bancaires', 'Autre débit'];

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dCtx) => StatefulBuilder(
        builder: (ctx, setD) {
          final cats = type == 'Crédit' ? categoriesCredit : categoriesDebit;
          if (!cats.contains(category)) category = cats.first;

          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Header
                  Container(
                    padding: const EdgeInsets.fromLTRB(24, 20, 16, 20),
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: AppColors.border)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42, height: 42,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [AppColors.primary, const Color(0xFF8B5CF6)],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.account_balance_rounded, color: Colors.white, size: 20),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isEdit ? 'Modifier le mouvement' : 'Nouveau mouvement',
                                style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                              ),
                              Text(
                                isEdit ? 'Mettre à jour les informations' : 'Enregistrer une opération bancaire',
                                style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: AppColors.textSecondary),
                          onPressed: () => Navigator.pop(dCtx),
                        ),
                      ],
                    ),
                  ),
                  // Body
                  SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Type toggle
                        _dlgLabel('Type de mouvement'),
                        const SizedBox(height: 8),
                        Row(
                          children: ['Crédit', 'Débit'].map((t) {
                            final sel = type == t;
                            final color = t == 'Crédit' ? AppColors.success : AppColors.error;
                            return Expanded(
                              child: GestureDetector(
                                onTap: () => setD(() => type = t),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  margin: EdgeInsets.only(right: t == 'Crédit' ? 8 : 0),
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  decoration: BoxDecoration(
                                    color: sel ? color.withOpacity(0.1) : AppColors.surfaceVariant,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: sel ? color : AppColors.border, width: sel ? 1.5 : 1),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        t == 'Crédit' ? Icons.add_circle_outline_rounded : Icons.remove_circle_outline_rounded,
                                        size: 16, color: sel ? color : AppColors.textSecondary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(t, style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 13, color: sel ? color : AppColors.textSecondary)),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 18),

                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _dlgLabel('Catégorie'),
                                  const SizedBox(height: 8),
                                  DropdownButtonFormField<String>(
                                    value: category,
                                    decoration: const InputDecoration(prefixIcon: Icon(Icons.label_outline_rounded, size: 18)),
                                    items: cats.map((c) => DropdownMenuItem(value: c, child: Text(c, style: GoogleFonts.inter(fontSize: 13)))).toList(),
                                    onChanged: (v) => setD(() => category = v!),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _dlgLabel('Montant (${AppConfig.currencySymbol})'),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    controller: montantCtrl,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    decoration: const InputDecoration(prefixIcon: Icon(Icons.payments_outlined, size: 18), hintText: 'ex: 250 000'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        _dlgLabel('Description'),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: descCtrl,
                          decoration: const InputDecoration(prefixIcon: Icon(Icons.description_outlined, size: 18), hintText: 'ex: Paiement loyer janvier'),
                        ),
                        const SizedBox(height: 18),

                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _dlgLabel('Banque'),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    controller: bankCtrl,
                                    decoration: const InputDecoration(prefixIcon: Icon(Icons.account_balance_outlined, size: 18)),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _dlgLabel('Référence'),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    controller: refCtrl,
                                    decoration: const InputDecoration(prefixIcon: Icon(Icons.tag_rounded, size: 18), hintText: 'ex: CHQ-0042'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        _dlgLabel('Date de l\'opération'),
                        const SizedBox(height: 8),
                        InkWell(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: selectedDate,
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100),
                            );
                            if (picked != null) setD(() => selectedDate = picked);
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                            decoration: BoxDecoration(
                              border: Border.all(color: AppColors.border),
                              borderRadius: BorderRadius.circular(10),
                              color: AppColors.surfaceVariant,
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.calendar_today_rounded, size: 17, color: AppColors.textSecondary),
                                const SizedBox(width: 10),
                                Text(_formatDate(selectedDate.toIso8601String()),
                                    style: GoogleFonts.inter(fontSize: 13, color: AppColors.textPrimary, fontWeight: FontWeight.w500)),
                                const Spacer(),
                                const Icon(Icons.keyboard_arrow_down_rounded, size: 17, color: AppColors.textSecondary),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),

                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: saving ? null : () => Navigator.pop(dCtx),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  side: const BorderSide(color: AppColors.border),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                child: Text('Annuler', style: GoogleFonts.inter(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: ElevatedButton.icon(
                                icon: saving
                                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                    : Icon(isEdit ? Icons.save_rounded : Icons.check_rounded, size: 17),
                                label: Text(isEdit ? 'Modifier' : 'Enregistrer', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  elevation: 0,
                                ),
                                onPressed: saving ? null : () async {
                                  if (descCtrl.text.trim().isEmpty) {
                                    AppAlerts.showToast(ctx, 'Description requise', isError: true);
                                    return;
                                  }
                                  final montant = double.tryParse(montantCtrl.text.trim().replaceAll(',', '.'));
                                  if (montant == null || montant <= 0) {
                                    AppAlerts.showToast(ctx, 'Montant invalide', isError: true);
                                    return;
                                  }
                                  setD(() => saving = true);
                                  try {
                                    final payload = {
                                      'shop_id': _shopId,
                                      'user_id': _userId,
                                      'date': selectedDate.toIso8601String(),
                                      'description': descCtrl.text.trim(),
                                      'category': category,
                                      'reference': refCtrl.text.trim().isEmpty
                                          ? 'BNK-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}'
                                          : refCtrl.text.trim(),
                                      'amount': montant,
                                      'type': type,
                                      'bank_name': bankCtrl.text.trim().isEmpty ? 'Banque principale' : bankCtrl.text.trim(),
                                    };

                                    if (isEdit) {
                                      await Supabase.instance.client
                                          .from('bank_transactions')
                                          .update(payload)
                                          .eq('id', existing!['id']);
                                    } else {
                                      await Supabase.instance.client
                                          .from('bank_transactions')
                                          .insert(payload);
                                    }

                                    if (!mounted) return;
                                    Navigator.pop(dCtx);
                                    AppAlerts.showToast(context, isEdit ? 'Mouvement modifié.' : 'Mouvement enregistré.');
                                    _loadData();
                                  } catch (e) {
                                    AppAlerts.showToast(ctx, 'Erreur d\'enregistrement', isError: true);
                                  } finally {
                                    setD(() => saving = false);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _deleteMovement(String id, String desc) {
    AppAlerts.showConfirmDialog(
      context,
      title: 'Supprimer le mouvement',
      message: 'Retirer "$desc" ? Cette action est irréversible.',
      onConfirm: () async {
        try {
          await Supabase.instance.client.from('bank_transactions').delete().eq('id', id);
          AppAlerts.showToast(context, 'Mouvement supprimé.');
          _loadData();
        } catch (e) {
          AppAlerts.showToast(context, 'Erreur de suppression', isError: true);
        }
      },
      isDanger: true,
    );
  }

  // ─── Helpers ───────────────────────────────────────────────────────────────
  Widget _dlgLabel(String t) => Text(t,
      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary));

  String _formatDate(String iso) {
    final d = DateTime.parse(iso).toLocal();
    const m = ['jan.', 'fév.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        builder: (_, v, child) =>
            Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: child)),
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
                          _buildKpiRow(),
                          const SizedBox(height: 28),
                          _buildTableCard(),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Header ────────────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [AppColors.primary, Color(0xFF8B5CF6)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.account_balance_rounded, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Mouvements Bancaires',
                        style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary, letterSpacing: -0.4)),
                    Text('Suivi de toutes vos opérations bancaires',
                        style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
                  ],
                ),
              ),
              // Period filter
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
              const SizedBox(width: 10),
              ElevatedButton.icon(
                onPressed: _isLoading ? null : () => _showDialog(),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: Text('Nouveau mouvement', style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TabBar(
            controller: _tabController,
            onTap: (_) => setState(() {}),
            labelStyle: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700),
            unselectedLabelStyle: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500),
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorColor: AppColors.primary,
            indicatorWeight: 2.5,
            tabs: const [
              Tab(text: 'Tous les mouvements'),
              Tab(text: 'Crédits'),
              Tab(text: 'Débits'),
            ],
          ),
        ],
      ),
    );
  }

  // ─── KPIs ──────────────────────────────────────────────────────────────────
  Widget _buildKpiRow() {
    return LayoutBuilder(
      builder: (_, c) {
        final wide = c.maxWidth > 700;
        return Flex(
          direction: wide ? Axis.horizontal : Axis.vertical,
          children: [
            _kpiGradient(
              label: 'Solde Bancaire',
              amount: _solde,
              icon: Icons.account_balance_wallet_rounded,
              isPositive: _solde >= 0,
            ),
            SizedBox(width: wide ? 16 : 0, height: wide ? 0 : 16),
            _kpiSimple(
              label: 'Total Crédits',
              amount: _totalCredits,
              icon: Icons.add_circle_outline_rounded,
              color: AppColors.success,
              bg: AppColors.successLight,
              count: _allMovements.where((m) => m['type'] == 'Crédit').length,
            ),
            SizedBox(width: wide ? 16 : 0, height: wide ? 0 : 16),
            _kpiSimple(
              label: 'Total Débits',
              amount: _totalDebits,
              icon: Icons.remove_circle_outline_rounded,
              color: AppColors.error,
              bg: AppColors.errorLight,
              count: _allMovements.where((m) => m['type'] == 'Débit').length,
            ),
          ],
        );
      },
    );
  }

  Widget _kpiGradient({required String label, required double amount, required IconData icon, required bool isPositive}) {
    final color = isPositive ? AppColors.success : AppColors.error;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [const Color(0xFF6366F1), const Color(0xFF8B5CF6)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: const Color(0xFF6366F1).withOpacity(0.3), blurRadius: 20, offset: const Offset(0, 8))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42, height: 42,
                  decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: Colors.white, size: 20),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(8)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(isPositive ? Icons.trending_up_rounded : Icons.trending_down_rounded, size: 13, color: Colors.white),
                      const SizedBox(width: 4),
                      Text(isPositive ? 'Positif' : 'Négatif',
                          style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('${AppFormatters.formatAmount(amount)} ${AppConfig.currencySymbol}',
                style: GoogleFonts.inter(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.5)),
            const SizedBox(height: 4),
            Text(label, style: GoogleFonts.inter(fontSize: 12, color: Colors.white.withOpacity(0.8), fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  Widget _kpiSimple({required String label, required double amount, required IconData icon, required Color color, required Color bg, required int count}) {
    return Expanded(
      child: Container(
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
                Container(width: 42, height: 42, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: color, size: 20)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
                  child: Text('$count opér.', style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: color)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('${AppFormatters.formatAmount(amount)} ${AppConfig.currencySymbol}',
                style: GoogleFonts.inter(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.textPrimary, letterSpacing: -0.5)),
            const SizedBox(height: 4),
            Text(label, style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  // ─── Table ─────────────────────────────────────────────────────────────────
  Widget _buildTableCard() {
    final list = _filtered;
    // Compute running balance (oldest first)
    double running = 0;
    final withBalance = List<Map<String, dynamic>>.from(list.reversed.toList());
    for (var m in withBalance) {
      if (m['type'] == 'Crédit') {
        running += (m['amount'] as num).toDouble();
      } else {
        running -= (m['amount'] as num).toDouble();
      }
      m['_running'] = running;
    }
    final display = withBalance.reversed.toList();

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          // Table header row
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                Expanded(flex: 2, child: _hCell('DATE')),
                Expanded(flex: 4, child: _hCell('DESCRIPTION & CATÉGORIE')),
                Expanded(flex: 2, child: _hCell('BANQUE')),
                Expanded(flex: 2, child: _hCell('RÉF.')),
                Expanded(flex: 2, child: _hCell('DÉBIT', align: TextAlign.right)),
                Expanded(flex: 2, child: _hCell('CRÉDIT', align: TextAlign.right)),
                Expanded(flex: 2, child: _hCell('SOLDE', align: TextAlign.right)),
                Expanded(flex: 1, child: _hCell('')),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          if (display.isEmpty)
            Padding(
              padding: const EdgeInsets.all(56),
              child: Column(
                children: [
                  Container(
                    width: 64, height: 64,
                    decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(16)),
                    child: const Icon(Icons.account_balance_outlined, size: 30, color: AppColors.textDisabled),
                  ),
                  const SizedBox(height: 16),
                  Text('Aucun mouvement bancaire', style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: AppColors.textSecondary, fontSize: 14)),
                  const SizedBox(height: 6),
                  Text('Commencez par enregistrer votre premier mouvement.', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textDisabled)),
                ],
              ),
            )
          else
            ...display.map((m) => _buildRow(m)),
        ],
      ),
    );
  }

  Widget _hCell(String t, {TextAlign align = TextAlign.left}) => Text(t,
      textAlign: align,
      style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textSecondary, letterSpacing: 0.5));

  Widget _buildRow(Map<String, dynamic> m) {
    final isCredit = m['type'] == 'Crédit';
    final color = isCredit ? AppColors.success : AppColors.error;
    final bg = isCredit ? AppColors.successLight : AppColors.errorLight;
    final amount = (m['amount'] as num).toDouble();
    final running = (m['_running'] as double?) ?? 0.0;
    final runningColor = running >= 0 ? AppColors.success : AppColors.error;

    return Container(
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          hoverColor: AppColors.surfaceVariant.withOpacity(0.4),
          onTap: () => _showDialog(existing: m),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            child: Row(
              children: [
                // Date
                Expanded(
                  flex: 2,
                  child: Text(_formatDate(m['date']),
                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                ),
                // Description & Catégorie
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(m['description'] ?? '',
                          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.textPrimary),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
                        child: Text(m['category'] ?? '',
                            style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w600, color: color)),
                      ),
                    ],
                  ),
                ),
                // Banque
                Expanded(
                  flex: 2,
                  child: Text(m['bank_name'] ?? '-',
                      style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                // Ref
                Expanded(
                  flex: 2,
                  child: Text(m['reference'] ?? '-',
                      style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary)),
                ),
                // Débit
                Expanded(
                  flex: 2,
                  child: Text(
                    isCredit ? '-' : '- ${AppFormatters.formatAmount(amount)}',
                    textAlign: TextAlign.right,
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700,
                        color: isCredit ? AppColors.textDisabled : AppColors.error),
                  ),
                ),
                // Crédit
                Expanded(
                  flex: 2,
                  child: Text(
                    isCredit ? '+ ${AppFormatters.formatAmount(amount)}' : '-',
                    textAlign: TextAlign.right,
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700,
                        color: isCredit ? AppColors.success : AppColors.textDisabled),
                  ),
                ),
                // Solde
                Expanded(
                  flex: 2,
                  child: Text(
                    '${AppFormatters.formatAmount(running)} ${AppConfig.currencySymbol}',
                    textAlign: TextAlign.right,
                    style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700, color: runningColor),
                  ),
                ),
                // Actions
                Expanded(
                  flex: 1,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Tooltip(
                        message: 'Supprimer',
                        child: InkWell(
                          onTap: () => _deleteMovement(m['id'], m['description'] ?? ''),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            width: 30, height: 30,
                            decoration: BoxDecoration(color: AppColors.errorLight, borderRadius: BorderRadius.circular(8)),
                            child: const Icon(Icons.delete_outline_rounded, size: 14, color: AppColors.error),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
