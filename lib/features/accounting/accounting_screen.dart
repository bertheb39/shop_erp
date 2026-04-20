import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // Connexion BDD
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alerts.dart';
import '../../core/widgets/app_screen_header.dart';
import '../../core/utils/app_config.dart';
import '../../core/utils/formatters.dart';
import 'modules/bank_movements_screen.dart';
import 'modules/grand_livre_screen.dart';
import 'modules/compte_resultat_screen.dart';
import 'modules/balance_generale_screen.dart';
import 'modules/depenses_screen.dart';
import 'modules/taxes_screen.dart';

class AccountingScreen extends StatefulWidget {
  const AccountingScreen({super.key});

  @override
  State<AccountingScreen> createState() => _AccountingScreenState();
}

class _AccountingScreenState extends State<AccountingScreen> {
  String _selectedPeriod = 'Ce mois';
  final List<String> _periods = ['Aujourd\'hui', 'Cette semaine', 'Ce mois', 'Ce trimestre', 'Cette année', 'Tout'];

  bool _isLoading = true;
  String? _shopId;
  String? _userId;

  List<Map<String, dynamic>> _allTransactions = [];

  @override
  void initState() {
    super.initState();
    _fetchAccountingData();
  }

  // ─── CHARGEMENT DES DONNÉES ────────────────────────────────────────────────
  Future<void> _fetchAccountingData() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;
      _userId = user.id;

      // 1. Récupérer le shop_id
      final userData = await Supabase.instance.client
          .from('users')
          .select('shop_id')
          .eq('id', user.id)
          .single();

      _shopId = userData['shop_id'];

      // 2. Récupérer toutes les écritures comptables
      final response = await Supabase.instance.client
          .from('accounting_entries')
          .select()
          .eq('shop_id', _shopId!)
          .order('created_at', ascending: false);

      if (mounted) {
        setState(() {
          _allTransactions = List<Map<String, dynamic>>.from(response);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        AppAlerts.showToast(context, 'Erreur de chargement du journal', isError: true);
        setState(() => _isLoading = false);
      }
    }
  }

  // ─── FILTRAGE PAR PÉRIODE ──────────────────────────────────────────────────
  List<Map<String, dynamic>> get _transactions {
    if (_selectedPeriod == 'Tout') return _allTransactions;

    final now = DateTime.now();
    return _allTransactions.where((txn) {
      final dateStr = txn['operation_date'] ?? txn['created_at'];
      if (dateStr == null) return false;
      final txnDate = DateTime.parse(dateStr).toLocal();

      switch (_selectedPeriod) {
        case 'Aujourd\'hui':
          return txnDate.year == now.year && txnDate.month == now.month && txnDate.day == now.day;
        case 'Cette semaine':
          final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
          return txnDate.isAfter(startOfWeek.subtract(const Duration(days: 1)));
        case 'Ce mois':
          return txnDate.year == now.year && txnDate.month == now.month;
        case 'Ce trimestre':
          final currentQuarter = (now.month - 1) ~/ 3;
          final txnQuarter = (txnDate.month - 1) ~/ 3;
          return txnDate.year == now.year && currentQuarter == txnQuarter;
        case 'Cette année':
          return txnDate.year == now.year;
        default:
          return true;
      }
    }).toList();
  }

  // ─── DIALOGUE NOUVELLE ÉCRITURE ────────────────────────────────────────────
  void _showAddTransactionDialog() {
    final formKey = GlobalKey<FormState>();
    final libelleCtrl = TextEditingController();
    final montantCtrl = TextEditingController();
    String selectedType = 'Recette';
    String selectedCategorie = 'Ventes';

    final categoriesRecette = ['Ventes', 'Autres recettes'];
    final categoriesDepense = ['Achats', 'Salaires', 'Charges fixes', 'Remboursements', 'Autres charges'];

    bool isSavingDialog = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setStateDialog) {
          final categories = selectedType == 'Recette' ? categoriesRecette : categoriesDepense;
          if (!categories.contains(selectedCategorie)) {
            selectedCategorie = categories.first;
          }
          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 480),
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
                          width: 40, height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.add_card_rounded, color: AppColors.primary, size: 19),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Nouvelle écriture',
                                  style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                              Text('Saisir un mouvement dans le journal',
                                  style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: AppColors.textSecondary),
                          onPressed: () => Navigator.of(dialogContext).pop(),
                        ),
                      ],
                    ),
                  ),
                  // Body
                  SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Form(
                      key: formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label('Type d\'opération'),
                          const SizedBox(height: 8),
                          Row(
                            children: ['Recette', 'Dépense'].map((type) {
                              final isSelected = selectedType == type;
                              final color = type == 'Recette' ? AppColors.success : AppColors.error;
                              return Expanded(
                                child: GestureDetector(
                                  onTap: () => setStateDialog(() => selectedType = type),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    margin: EdgeInsets.only(right: type == 'Recette' ? 8 : 0),
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    decoration: BoxDecoration(
                                      color: isSelected ? color.withOpacity(0.1) : AppColors.surfaceVariant,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: isSelected ? color : AppColors.border,
                                        width: isSelected ? 1.5 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          type == 'Recette' ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                                          size: 15, color: isSelected ? color : AppColors.textSecondary,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(type,
                                            style: GoogleFonts.inter(
                                                fontWeight: FontWeight.w700, fontSize: 13,
                                                color: isSelected ? color : AppColors.textSecondary)),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 18),
                          _label('Libellé'),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: libelleCtrl,
                            decoration: const InputDecoration(
                              hintText: 'ex: Paiement facture',
                              prefixIcon: Icon(Icons.description_outlined, size: 19),
                            ),
                            validator: (v) => v!.trim().isEmpty ? 'Requis' : null,
                          ),
                          const SizedBox(height: 18),
                          _label('Catégorie'),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            value: selectedCategorie,
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.label_outline_rounded, size: 19),
                            ),
                            items: categories.map((c) => DropdownMenuItem(
                              value: c,
                              child: Text(c, style: GoogleFonts.inter(fontSize: 14)),
                            )).toList(),
                            onChanged: (v) => setStateDialog(() => selectedCategorie = v!),
                          ),
                          const SizedBox(height: 18),
                          _label('Montant (${AppConfig.currencySymbol})'),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: montantCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(
                              hintText: 'ex: 125000',
                              prefixIcon: Icon(Icons.payments_outlined, size: 19),
                            ),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) return 'Requis';
                              if (double.tryParse(v.trim().replaceAll(',', '.')) == null) return 'Montant invalide';
                              return null;
                            },
                          ),
                          const SizedBox(height: 28),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: isSavingDialog ? null : () => Navigator.of(dialogContext).pop(),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(vertical: 14),
                                    side: const BorderSide(color: AppColors.border),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  child: Text('Annuler',
                                      style: GoogleFonts.inter(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ElevatedButton.icon(
                                  icon: isSavingDialog
                                      ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                      : const Icon(Icons.check_rounded, size: 17),
                                  label: Text('Valider', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(vertical: 14),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    elevation: 0,
                                  ),
                                  onPressed: isSavingDialog ? null : () async {
                                    if (!formKey.currentState!.validate()) return;
                                    
                                    setStateDialog(() => isSavingDialog = true);

                                    try {
                                      final montant = double.parse(montantCtrl.text.trim().replaceAll(',', '.'));
                                      // Astuce: On intègre la catégorie dans le libellé pour respecter la DB
                                      final finalLabel = '[$selectedCategorie] ${libelleCtrl.text.trim()}';
                                      final ref = 'MANUAL-${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';

                                      await Supabase.instance.client.from('accounting_entries').insert({
                                        'shop_id': _shopId,
                                        'user_id': _userId,
                                        'reference': ref,
                                        'label': finalLabel,
                                        'operation_type': selectedType,
                                        'amount': montant,
                                        'operation_date': DateTime.now().toIso8601String(),
                                      });

                                      if (!mounted) return;
                                      Navigator.of(dialogContext).pop();
                                      AppAlerts.showToast(context, 'Écriture enregistrée avec succès.');
                                      _fetchAccountingData(); // Rafraîchir
                                    } catch (e) {
                                      AppAlerts.showToast(context, 'Erreur lors de l\'enregistrement', isError: true);
                                    } finally {
                                      setStateDialog(() => isSavingDialog = false);
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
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

  void _deleteTransaction(String id, String label) {
    AppAlerts.showConfirmDialog(
      context,
      title: 'Supprimer l\'écriture',
      message: 'Retirer "$label" du journal ? Cette action modifiera votre bilan.',
      onConfirm: () async {
        try {
          await Supabase.instance.client.from('accounting_entries').delete().eq('id', id);
          AppAlerts.showToast(context, 'Écriture supprimée.');
          _fetchAccountingData();
        } catch (e) {
          AppAlerts.showToast(context, 'Erreur lors de la suppression', isError: true);
        }
      },
      isDanger: true,
    );
  }

  Widget _label(String text) => Text(
        text,
        style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
      );

  // ─── UTILS DATE ──────────────────────────────────────────────────────────
  String _formatDate(String isoDate) {
    final date = DateTime.parse(isoDate).toLocal();
    final months = ['jan.', 'fév.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  // ─── KPI helpers ─────────────────────────────────────────────────────────
  double get _totalRecettes => _transactions
      .where((t) => t['operation_type'] == 'Recette')
      .fold(0.0, (sum, t) => sum + (t['amount'] as num).toDouble());

  double get _totalDepenses => _transactions
      .where((t) => t['operation_type'] == 'Dépense')
      .fold(0.0, (sum, t) => sum + (t['amount'] as num).toDouble());

  double get _resultatNet => _totalRecettes - _totalDepenses;

  // Calcul du solde global (indépendant du filtre de période)
  double get _soldeGlobal {
    double total = 0;
    for (var t in _allTransactions) {
      if (t['operation_type'] == 'Recette') {
        total += (t['amount'] as num).toDouble();
      } else {
        total -= (t['amount'] as num).toDouble();
      }
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        builder: (context, v, child) =>
            Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 20 * (1 - v)), child: child)),
        child: Column(
          children: [
            AppScreenHeader(
              icon: Icons.account_balance_wallet_rounded,
              title: 'Comptabilité & Finances',
              subtitle: 'Journal, synthèse financière et modules comptables',
              actions: [
                // Sélecteur de période
                Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedPeriod,
                      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppColors.textSecondary),
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      items: _periods.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
                      onChanged: (v) => setState(() => _selectedPeriod = v!),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  onPressed: _isLoading ? null : _showAddTransactionDialog,
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: Text('Nouvelle écriture',
                      style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                  ),
                ),
              ],
            ),
            Expanded(
              child: _isLoading 
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                : SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── KPIs
                      _buildKpiRow(),
                      const SizedBox(height: 28),

                      // ── Modules comptables
                      Text('Modules Comptables',
                          style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                      const SizedBox(height: 4),
                      Text('Accédez aux outils de gestion financière et d\'édition des états.',
                          style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary)),
                      const SizedBox(height: 16),
                      _buildModulesGrid(),
                      const SizedBox(height: 28),

                      // ── Journal des transactions
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Journal de Caisse',
                                    style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                                Text('${_transactions.length} écriture(s) · $_selectedPeriod',
                                    style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary)),
                              ],
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => AppAlerts.showToast(context, 'Export du journal en cours...'),
                            icon: const Icon(Icons.download_rounded, size: 15),
                            label: Text('Exporter', style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13)),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.textSecondary,
                              side: const BorderSide(color: AppColors.border),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _buildJournalTable(),
                    ],
                  ),
                ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── KPIs ─────────────────────────────────────────────────────────────────
  Widget _buildKpiRow() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 700;
        return Flex(
          direction: isWide ? Axis.horizontal : Axis.vertical,
          children: [
            _kpiCard(
              label: 'Recettes ($_selectedPeriod)',
              amount: _totalRecettes,
              icon: Icons.arrow_downward_rounded,
              color: AppColors.success,
              bg: AppColors.successLight,
              trend: 'Entrées',
              trendUp: true,
            ),
            SizedBox(width: isWide ? 16 : 0, height: isWide ? 0 : 16),
            _kpiCard(
              label: 'Dépenses ($_selectedPeriod)',
              amount: _totalDepenses,
              icon: Icons.arrow_upward_rounded,
              color: AppColors.error,
              bg: AppColors.errorLight,
              trend: 'Sorties',
              trendUp: false,
            ),
            SizedBox(width: isWide ? 16 : 0, height: isWide ? 0 : 16),
            _kpiCard(
              label: 'Résultat Net',
              amount: _resultatNet,
              icon: Icons.analytics_rounded,
              color: AppColors.primary,
              bg: AppColors.primaryLight,
              trend: _resultatNet >= 0 ? 'Bénéficiaire' : 'Déficitaire',
              trendUp: _resultatNet >= 0,
            ),
            SizedBox(width: isWide ? 16 : 0, height: isWide ? 0 : 16),
            _kpiCardSolid(
              label: 'Trésorerie Globale',
              amount: _soldeGlobal,
              icon: Icons.account_balance_rounded,
            ),
          ],
        );
      },
    );
  }

  Widget _kpiCard({
    required String label,
    required double amount,
    required IconData icon,
    required Color color,
    required Color bg,
    required String trend,
    required bool trendUp,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38, height: 38,
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
                  child: Icon(icon, color: color, size: 18),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: trendUp ? AppColors.successLight : AppColors.errorLight,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        trendUp ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                        size: 12,
                        color: trendUp ? AppColors.success : AppColors.error,
                      ),
                      const SizedBox(width: 4),
                      Text(trend,
                          style: GoogleFonts.inter(
                              fontSize: 10, fontWeight: FontWeight.w700,
                              color: trendUp ? AppColors.success : AppColors.error)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              '${AppFormatters.formatAmount(amount)} ${AppConfig.currencySymbol}',
              style: GoogleFonts.inter(
                  fontSize: 20, fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary, letterSpacing: -0.5),
            ),
            const SizedBox(height: 4),
            Text(label,
                style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  Widget _kpiCardSolid({required String label, required num amount, required IconData icon}) {
    const color = Color(0xFF6366F1);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [color, color.withOpacity(0.75)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: color.withOpacity(0.3), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38, height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: Colors.white, size: 18),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('Disponible',
                      style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              '${AppFormatters.formatAmount(amount)} ${AppConfig.currencySymbol}',
              style: GoogleFonts.inter(
                  fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.5),
            ),
            const SizedBox(height: 4),
            Text(label,
                style: GoogleFonts.inter(fontSize: 12, color: Colors.white.withOpacity(0.75), fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  // ─── Modules grid ─────────────────────────────────────────────────────────
  Widget _buildModulesGrid() {
    final modules = [
      {
        'title': 'Mouvements Bancaires',
        'desc': 'Suivi complet de vos opérations et soldes bancaires.',
        'icon': Icons.account_balance_rounded,
        'color': AppColors.primary,
        'screen': const BankMovementsScreen(),
      },
      {
        'title': 'Grand Livre',
        'desc': 'Mouvements détaillés compte par compte.',
        'icon': Icons.library_books_rounded,
        'color': const Color(0xFF6366F1),
        'screen': const GrandLivreScreen(),
      },
      {
        'title': 'Balance Générale',
        'desc': 'Récapitulatif des soldes pour l\'équilibre comptable.',
        'icon': Icons.balance_rounded,
        'color': const Color(0xFF8B5CF6),
        'screen': const BalanceGeneraleScreen(),
      },
      {
        'title': 'Compte de Résultat',
        'desc': 'Rentabilité — Produits vs Charges sur la période.',
        'icon': Icons.insert_chart_rounded,
        'color': AppColors.success,
        'screen': const CompteResultatScreen(),
      },
      {
        'title': 'Gestion des Dépenses',
        'desc': 'Charges, salaires, loyers et factures fournisseurs.',
        'icon': Icons.receipt_long_rounded,
        'color': AppColors.warning,
        'screen': const DepensesScreen(),
      },
      {
        'title': 'Taxes & TVA',
        'desc': 'Déclarations fiscales et suivi TVA collectée.',
        'icon': Icons.percent_rounded,
        'color': AppColors.error,
        'screen': const TaxesScreen(),
      },
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final count = constraints.maxWidth > 900 ? 3 : (constraints.maxWidth > 600 ? 2 : 1);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: count,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            childAspectRatio: 2.6,
          ),
          itemCount: modules.length,
          itemBuilder: (_, i) => _buildModuleCard(modules[i]),
        );
      },
    );
  }

  Widget _buildModuleCard(Map<String, dynamic> module) {
    final color = module['color'] as Color;
    final screen = module['screen'] as Widget?;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          if (screen != null) {
            Navigator.push(context, PageRouteBuilder(
              pageBuilder: (_, __, ___) => screen,
              transitionsBuilder: (_, anim, __, child) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(begin: const Offset(0.03, 0), end: Offset.zero).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
                  child: child,
                ),
              ),
              transitionDuration: const Duration(milliseconds: 280),
            ));
          }
        },
        borderRadius: BorderRadius.circular(14),
        hoverColor: color.withOpacity(0.05),
        child: Ink(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Row(
            children: [
              Container(
                width: 52, height: 52,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(module['icon'] as IconData, color: color, size: 26),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(module['title'] as String,
                        style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                    const SizedBox(height: 5),
                    Text(module['desc'] as String,
                        style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary, height: 1.5),
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 28, height: 28,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.chevron_right_rounded, color: color, size: 17),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Journal table ────────────────────────────────────────────────────────
  Widget _buildJournalTable() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          _buildTableHeader(),
          const Divider(height: 1, color: AppColors.border),
          if (_transactions.isEmpty)
            Padding(
              padding: const EdgeInsets.all(48),
              child: Column(
                children: [
                  const Icon(Icons.inbox_rounded, size: 40, color: AppColors.textDisabled),
                  const SizedBox(height: 12),
                  Text('Aucune écriture pour cette période',
                      style: GoogleFonts.inter(color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
                ],
              ),
            )
          else
            ..._transactions.map((txn) => _buildTransactionRow(txn)),
        ],
      ),
    );
  }

  Widget _buildTableHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          _hCell('DATE', flex: 2),
          _hCell('LIBELLÉ & CATÉGORIE', flex: 5),
          _hCell('RÉF.', flex: 2),
          _hCell('TYPE', flex: 1),
          _hCell('MONTANT', flex: 2, align: TextAlign.right),
          _hCell('STATUT', flex: 2, align: TextAlign.center),
          _hCell('', flex: 1),
        ],
      ),
    );
  }

  Widget _hCell(String text, {int flex = 1, TextAlign align = TextAlign.left}) {
    return Expanded(
      flex: flex,
      child: Text(text,
          textAlign: align,
          style: GoogleFonts.inter(
              fontSize: 11, fontWeight: FontWeight.w700,
              color: AppColors.textSecondary, letterSpacing: 0.6)),
    );
  }

  Widget _buildTransactionRow(Map<String, dynamic> txn) {
    final isRecette = txn['operation_type'] == 'Recette';
    final color = isRecette ? AppColors.success : AppColors.error;
    final bg = isRecette ? AppColors.successLight : AppColors.errorLight;
    
    // Extraction de la catégorie si elle existe dans le libellé ([Catégorie] Libellé)
    String rawLabel = txn['label'] as String;
    String category = 'Général';
    String label = rawLabel;
    
    if (rawLabel.startsWith('[')) {
      final endBracket = rawLabel.indexOf(']');
      if (endBracket != -1) {
        category = rawLabel.substring(1, endBracket);
        label = rawLabel.substring(endBracket + 1).trim();
      }
    }

    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          hoverColor: AppColors.surfaceVariant.withOpacity(0.5),
          onTap: () {},
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                // Date
                Expanded(
                  flex: 2,
                  child: Text(_formatDate(txn['operation_date'] ?? txn['created_at']),
                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                ),
                // Libellé & Catégorie
                Expanded(
                  flex: 5,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(category,
                            style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(label,
                            style: GoogleFonts.inter(fontSize: 13, color: AppColors.textPrimary),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                ),
                // Référence
                Expanded(
                  flex: 2,
                  child: Text(txn['reference'] ?? '-',
                      style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary)),
                ),
                // Type
                Expanded(
                  flex: 1,
                  child: Container(
                    width: 28, height: 28,
                    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
                    child: Icon(
                      isRecette ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                      color: color, size: 14,
                    ),
                  ),
                ),
                // Montant
                Expanded(
                  flex: 2,
                  child: Text(
                    '${isRecette ? '+' : '-'} ${AppFormatters.formatAmount(txn['amount'] as num)}',
                    textAlign: TextAlign.right,
                    style: GoogleFonts.inter(
                        fontSize: 14, fontWeight: FontWeight.w800,
                        color: color, letterSpacing: -0.3),
                  ),
                ),
                // Statut (Toujours validé car en BDD)
                Expanded(
                  flex: 2,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.successLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6, height: 6,
                            decoration: const BoxDecoration(color: AppColors.success, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 5),
                          Text('Validé',
                              style: GoogleFonts.inter(
                                  fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.success)),
                        ],
                      ),
                    ),
                  ),
                ),
                // Action
                Expanded(
                  flex: 1,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Tooltip(
                        message: 'Supprimer',
                        child: InkWell(
                          onTap: () => _deleteTransaction(txn['id'], label),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            width: 30, height: 30,
                            decoration: BoxDecoration(
                              color: AppColors.errorLight,
                              borderRadius: BorderRadius.circular(8),
                            ),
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