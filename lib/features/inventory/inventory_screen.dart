import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // Connexion BDD
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alerts.dart';
import '../../core/widgets/app_screen_header.dart';
import '../../core/utils/app_config.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  String _searchQuery = '';
  String _selectedCategory = 'Tous';
  
  bool _isLoading = true;
  String? _shopId;

  List<Map<String, dynamic>> _inventory = [];

  @override
  void initState() {
    super.initState();
    _fetchInventory();
  }

  // ─── CHARGEMENT DES DONNÉES ────────────────────────────────────────────────
  Future<void> _fetchInventory() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      // 1. Récupérer le shop_id de l'utilisateur
      final userData = await Supabase.instance.client
          .from('users')
          .select('shop_id')
          .eq('id', user.id)
          .single();

      _shopId = userData['shop_id'];

      // 2. Récupérer les produits de la boutique
      final response = await Supabase.instance.client
          .from('products')
          .select()
          .eq('shop_id', _shopId!)
          .order('name', ascending: true);

      if (mounted) {
        setState(() {
          _inventory = response.map((p) => {
            'id': p['id'],
            'code': p['barcode'] ?? '-',
            'name': p['name'],
            'category': p['category'] ?? 'Général',
            'price': p['price'],
            'stock': p['stock_quantity'],
          }).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        AppAlerts.showToast(context, 'Erreur de chargement de l\'inventaire', isError: true);
        setState(() => _isLoading = false);
      }
    }
  }

  List<String> get _categories {
    if (_inventory.isEmpty) return ['Tous'];
    final cats = _inventory.map((e) => e['category'] as String).toSet().toList()..sort();
    return ['Tous', ...cats];
  }

  List<Map<String, dynamic>> get _filteredInventory {
    return _inventory.where((item) {
      final matchCat = _selectedCategory == 'Tous' || item['category'] == _selectedCategory;
      final matchSearch = _searchQuery.isEmpty ||
          (item['name'] as String).toLowerCase().contains(_searchQuery.toLowerCase()) ||
          (item['code'] as String).toLowerCase().contains(_searchQuery.toLowerCase());
      return matchCat && matchSearch;
    }).toList();
  }

  // ─── DIALOGUE AJOUT / MODIFICATION ──────────────────────────────────────────
  void _showArticleDialog({int? editIndex}) {
    final isEdit = editIndex != null;
    final realEditIndex = isEdit ? _realIndex(editIndex) : null;
    final existing = isEdit ? _inventory[realEditIndex!] : null;

    final formKey = GlobalKey<FormState>();
    final codeCtrl = TextEditingController(text: existing?['code'] ?? '');
    final nameCtrl = TextEditingController(text: existing?['name'] ?? '');
    final categoryCtrl = TextEditingController(text: existing?['category'] ?? '');
    final priceCtrl = TextEditingController(text: isEdit ? '${existing!['price']}' : '');
    final stockCtrl = TextEditingController(text: isEdit ? '${existing!['stock']}' : '');

    bool isSavingDialog = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (ctx, setStateDialog) {
            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Dialog header
                    Container(
                      padding: const EdgeInsets.fromLTRB(24, 20, 16, 20),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: AppColors.border)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isEdit ? AppColors.warningLight : AppColors.primaryLight,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              isEdit ? Icons.edit_rounded : Icons.add_rounded,
                              color: isEdit ? AppColors.warning : AppColors.primary,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isEdit ? 'Modifier l\'article' : 'Nouvel article',
                                  style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                                ),
                                Text(
                                  isEdit ? 'Mettez à jour les informations' : 'Renseignez les informations du produit',
                                  style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary),
                                ),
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
                    // Form body
                    SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Form(
                        key: formKey,
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _formField(
                                    controller: codeCtrl,
                                    label: 'Code / Code-barres',
                                    hint: 'ex: ART-006',
                                    icon: Icons.qr_code_2_rounded,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: _formField(
                                    controller: categoryCtrl,
                                    label: 'Catégorie',
                                    hint: 'ex: Construction',
                                    icon: Icons.category_rounded,
                                    validator: (v) => v!.trim().isEmpty ? 'Requis' : null,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            _formField(
                              controller: nameCtrl,
                              label: 'Nom du produit',
                              hint: 'ex: Ciment Portland 50kg',
                              icon: Icons.inventory_2_rounded,
                              validator: (v) => v!.trim().isEmpty ? 'Requis' : null,
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: _formField(
                                    controller: priceCtrl,
                                    label: 'Prix unitaire (${AppConfig.currencySymbol})',
                                    hint: '0',
                                    icon: Icons.payments_rounded,
                                    isNumber: true,
                                    validator: (v) => v!.trim().isEmpty ? 'Requis' : null,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: _formField(
                                    controller: stockCtrl,
                                    label: 'Quantité en stock',
                                    hint: '0',
                                    icon: Icons.layers_rounded,
                                    isNumber: true,
                                    validator: (v) => v!.trim().isEmpty ? 'Requis' : null,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),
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
                                        : Icon(isEdit ? Icons.save_rounded : Icons.add_rounded, size: 17),
                                    label: Text(
                                      isEdit ? 'Enregistrer' : 'Ajouter l\'article',
                                      style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: isEdit ? AppColors.warning : AppColors.primary,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 14),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      elevation: 0,
                                    ),
                                    onPressed: isSavingDialog ? null : () async {
                                      if (!formKey.currentState!.validate()) return;
                                      
                                      setStateDialog(() => isSavingDialog = true);

                                      try {
                                        final productData = {
                                          'shop_id': _shopId,
                                          'barcode': codeCtrl.text.trim(),
                                          'name': nameCtrl.text.trim(),
                                          'category': categoryCtrl.text.trim(),
                                          'price': num.tryParse(priceCtrl.text) ?? 0,
                                          'stock_quantity': int.tryParse(stockCtrl.text) ?? 0,
                                        };

                                        if (isEdit) {
                                          await Supabase.instance.client
                                              .from('products')
                                              .update(productData)
                                              .eq('id', existing!['id']);
                                          AppAlerts.showToast(context, 'Article mis à jour !');
                                        } else {
                                          await Supabase.instance.client
                                              .from('products')
                                              .insert(productData);
                                          AppAlerts.showToast(context, 'Article ajouté avec succès !');
                                        }

                                        if (!mounted) return;
                                        Navigator.of(dialogContext).pop();
                                        _fetchInventory(); // Rafraîchir la liste complète
                                      } catch (e) {
                                        AppAlerts.showToast(context, 'Erreur lors de l\'enregistrement.', isError: true);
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
        );
      },
    );
  }

  Widget _formField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool isNumber = false,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          keyboardType: isNumber ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
          validator: validator,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, size: 17),
          ),
        ),
      ],
    );
  }

  int _realIndex(int filteredIndex) {
    final item = _filteredInventory[filteredIndex];
    return _inventory.indexWhere((e) => e['id'] == item['id']);
  }

  // ─── SUPPRESSION ──────────────────────────────────────────────────────────
  void _deleteArticle(int filteredIndex) {
    final realIndex = _realIndex(filteredIndex);
    final item = _inventory[realIndex];

    AppAlerts.showConfirmDialog(
      context,
      title: 'Supprimer l\'article',
      message: 'Retirer "${item['name']}" de l\'inventaire définitivement ?',
      isDanger: true,
      onConfirm: () async {
        try {
          await Supabase.instance.client
              .from('products')
              .delete()
              .eq('id', item['id']);
              
          setState(() => _inventory.removeAt(realIndex));
          AppAlerts.showToast(context, 'Article supprimé de la base de données.');
        } catch (e) {
          AppAlerts.showToast(context, 'Impossible de supprimer. Cet article figure déjà sur un ticket de caisse.', isError: true);
        }
      },
    );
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
              icon: Icons.inventory_2_rounded,
              title: 'Inventaire & Stocks',
              subtitle: '${_filteredInventory.length} / ${_inventory.length} article(s)',
              actions: [
                ElevatedButton.icon(
                  onPressed: _isLoading ? null : () => _showArticleDialog(),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: Text('Nouvel Article', style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                  ),
                ),
              ],
            ),
            // ── Barre de recherche + filtres catégorie
            Container(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
              color: AppColors.background,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    onChanged: (v) => setState(() => _searchQuery = v),
                    decoration: InputDecoration(
                      hintText: 'Rechercher par nom ou code article...',
                      hintStyle: GoogleFonts.inter(fontSize: 13, color: AppColors.textDisabled),
                      prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary, size: 18),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 16, color: AppColors.textSecondary),
                              onPressed: () => setState(() => _searchQuery = ''),
                            )
                          : null,
                      filled: true,
                      fillColor: AppColors.surface,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _categories.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, i) {
                        final cat = _categories[i];
                        final selected = _selectedCategory == cat;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedCategory = cat),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: selected ? AppColors.primary : AppColors.surface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: selected ? AppColors.primary : AppColors.border),
                            ),
                            child: Text(
                              cat,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: selected ? Colors.white : AppColors.textSecondary,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
              ),
            ),
            Expanded(
              child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: _filteredInventory.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(48),
                              child: Column(
                                children: [
                                  const Icon(Icons.search_off_rounded, size: 48, color: AppColors.textDisabled),
                                  const SizedBox(height: 12),
                                  Text('Aucun article trouvé',
                                      style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                                  const SizedBox(height: 4),
                                  Text('Essayez un autre terme ou ajoutez un produit',
                                      style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary)),
                                ],
                              ),
                            )
                          : LayoutBuilder(
                        builder: (context, constraints) {
                          return SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minWidth: constraints.maxWidth),
                              child: DataTable(
                                headingRowColor: WidgetStateProperty.all(AppColors.surfaceVariant),
                                headingTextStyle: GoogleFonts.inter(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                  letterSpacing: 0.5,
                                ),
                                dataTextStyle: GoogleFonts.inter(fontSize: 13, color: AppColors.textPrimary),
                                showCheckboxColumn: false,
                                columnSpacing: 24,
                                columns: const [
                                  DataColumn(label: Text('CODE')),
                                  DataColumn(label: Text('ARTICLE')),
                                  DataColumn(label: Text('CATÉGORIE')),
                                  DataColumn(label: Text('PRIX UNIT.')),
                                  DataColumn(label: Text('STOCK')),
                                  DataColumn(label: Text('STATUT')),
                                  DataColumn(label: Text('ACTIONS')),
                                ],
                                rows: _filteredInventory.asMap().entries.map((entry) {
                                  final index = entry.key;
                                  final item = entry.value;
                                  final stock = ((item['stock'] ?? 0) as num).toInt();

                                  // L'alerte se déclenche visuellement à <= 5 désormais
                                  Color statusColor = stock <= 0
                                      ? AppColors.error
                                      : (stock <= 5 ? AppColors.warning : AppColors.success);
                                  Color statusBg = stock <= 0
                                      ? AppColors.errorLight
                                      : (stock <= 5 ? AppColors.warningLight : AppColors.successLight);
                                  String statusText =
                                      stock <= 0 ? 'Rupture' : (stock <= 5 ? 'Alerte Stock' : 'En Stock');

                                  return DataRow(
                                    onSelectChanged: (_) {},
                                    cells: [
                                      DataCell(Text(item['code'],
                                          style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: AppColors.textSecondary, fontSize: 12))),
                                      DataCell(Text(item['name'],
                                          style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: AppColors.textPrimary))),
                                      DataCell(
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: AppColors.primaryLight,
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(item['category'],
                                              style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.primary)),
                                        ),
                                      ),
                                      DataCell(Text('${item['price']} ${AppConfig.currencySymbol}',
                                          style: GoogleFonts.inter(fontWeight: FontWeight.w600))),
                                      DataCell(Text(
                                        '$stock',
                                        style: GoogleFonts.inter(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                          color: stock <= 5 ? AppColors.error : AppColors.textPrimary,
                                        ),
                                      )),
                                      DataCell(
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: statusBg,
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(statusText,
                                              style: GoogleFonts.inter(
                                                  color: statusColor, fontWeight: FontWeight.w700, fontSize: 11)),
                                        ),
                                      ),
                                      DataCell(
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            // Edit button
                                            Tooltip(
                                              message: 'Modifier',
                                              child: InkWell(
                                                onTap: () => _showArticleDialog(editIndex: index),
                                                borderRadius: BorderRadius.circular(6),
                                                child: Container(
                                                  width: 32,
                                                  height: 32,
                                                  decoration: BoxDecoration(
                                                    color: AppColors.warningLight,
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: const Icon(Icons.edit_rounded, size: 15, color: AppColors.warning),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            // Delete button
                                            Tooltip(
                                              message: 'Supprimer',
                                              child: InkWell(
                                                onTap: () => _deleteArticle(index),
                                                borderRadius: BorderRadius.circular(6),
                                                child: Container(
                                                  width: 32,
                                                  height: 32,
                                                  decoration: BoxDecoration(
                                                    color: AppColors.errorLight,
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: const Icon(Icons.delete_outline_rounded, size: 15, color: AppColors.error),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  );
                                }).toList(),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
            ),
          ],
        ),
      ),
    );
  }
}