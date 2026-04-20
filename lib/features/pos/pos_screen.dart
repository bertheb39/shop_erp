import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // Connexion BDD
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alerts.dart';
import '../../core/utils/app_config.dart';
import '../../core/utils/formatters.dart';

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  int _selectedCategory = 0;
  String _searchQuery = '';
  
  bool _isLoading = true;
  bool _isProcessing = false; // Pour bloquer le bouton d'encaissement
  
  String? _shopId;
  String? _cashierId;
  double _taxRate = 0.0;

  List<String> _categories = ['Tous'];
  List<Map<String, dynamic>> _products = [];
  final List<Map<String, dynamic>> _cart = [];

  @override
  void initState() {
    super.initState();
    _initPos();
  }

  // ─── CHARGEMENT DES DONNÉES ────────────────────────────────────────────────
  Future<void> _initPos() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;
      _cashierId = user.id;

      // 1. Récupérer les infos du caissier et de la boutique
      final userData = await Supabase.instance.client
          .from('users')
          .select('shop_id')
          .eq('id', user.id)
          .single();
      _shopId = userData['shop_id'];

      final shopData = await Supabase.instance.client
          .from('shops')
          .select('tax_rate')
          .eq('id', _shopId!)
          .single();
      _taxRate = (shopData['tax_rate'] ?? 0.0) * 1.0;

      // 2. Charger les produits
      await _fetchProducts();

    } catch (e) {
      if (mounted) AppAlerts.showToast(context, 'Erreur d\'initialisation de la caisse', isError: true);
    }
  }

  Future<void> _fetchProducts() async {
    if (_shopId == null) return;
    
    try {
      final response = await Supabase.instance.client
          .from('products')
          .select()
          .eq('shop_id', _shopId!)
          .order('name', ascending: true);

      // Extraire les catégories uniques pour les filtres
      final Set<String> uniqueCats = {};
      final List<Map<String, dynamic>> loadedProducts = [];

      for (var p in response) {
        String cat = p['category'] ?? 'Général';
        uniqueCats.add(cat);
        loadedProducts.add({
          'id': p['id'],
          'name': p['name'] ?? '',
          'price': ((p['price'] ?? 0) as num).toDouble(),
          'stock': ((p['stock_quantity'] ?? 0) as num).toInt(),
          'cat': cat,
          'icon': _getCategoryIcon(cat),
        });
      }

      if (mounted) {
        setState(() {
          _products = loadedProducts;
          _categories = ['Tous', ...uniqueCats.toList()..sort()];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Fonction pour attribuer une icône selon la catégorie
  IconData _getCategoryIcon(String category) {
    final catLower = category.toLowerCase();
    if (catLower.contains('construction') || catLower.contains('gros œuvre')) return Icons.construction;
    if (catLower.contains('électri')) return Icons.electrical_services;
    if (catLower.contains('peinture')) return Icons.format_paint;
    if (catLower.contains('vis') || catLower.contains('clou')) return Icons.hardware;
    if (catLower.contains('plomberie')) return Icons.plumbing;
    return Icons.inventory_2_outlined;
  }

  // ─── LOGIQUE DU PANIER ─────────────────────────────────────────────────────
  List<Map<String, dynamic>> get _filteredProducts {
    List<Map<String, dynamic>> base = _selectedCategory == 0
        ? _products
        : _products.where((p) => p['cat'] == _categories[_selectedCategory]).toList();
        
    if (_searchQuery.isNotEmpty) {
      base = base
          .where((p) => (p['name'] as String).toLowerCase().contains(_searchQuery.toLowerCase()))
          .toList();
    }
    return base;
  }

  void _addToCart(Map<String, dynamic> product) {
    if (((product['stock'] ?? 0) as num).toInt() <= 0) {
      AppAlerts.showToast(context, 'Ce produit est en rupture de stock.', isError: true);
      return;
    }
    
    setState(() {
      final idx = _cart.indexWhere((item) => item['id'] == product['id']);
      if (idx >= 0) {
        if (_cart[idx]['quantity'] >= product['stock']) {
          AppAlerts.showToast(context, 'Stock maximum atteint pour ce produit.', isError: true);
          return;
        }
        _cart[idx]['quantity'] += 1;
      } else {
        _cart.add({
          'id': product['id'], 
          'name': product['name'], 
          'price': product['price'], 
          'stock': product['stock'], // Gardé en mémoire pour vérif
          'quantity': 1
        });
      }
    });
  }

  void _updateQuantity(int index, int delta) {
    setState(() {
      final newQty = _cart[index]['quantity'] + delta;
      if (newQty > _cart[index]['stock']) {
        AppAlerts.showToast(context, 'Pas assez de stock.', isError: true);
        return;
      }
      _cart[index]['quantity'] = newQty;
      if (_cart[index]['quantity'] <= 0) _cart.removeAt(index);
    });
  }

  num get _cartTotal =>
      _cart.fold(0, (sum, item) => sum + ((item['price'] as num) * (item['quantity'] as int)));

  int get _cartItemCount =>
      _cart.fold(0, (sum, item) => sum + (item['quantity'] as int));

  void _clearCart() {
    if (_cart.isEmpty) return;
    AppAlerts.showConfirmDialog(
      context,
      title: 'Annuler la vente',
      message: 'Voulez-vous vraiment vider le panier ?',
      isDanger: true,
      onConfirm: () => setState(() => _cart.clear()),
    );
  }

  // ─── ENCAISSEMENT (TRANSACTION BDD) ────────────────────────────────────────
  Future<void> _checkout() async {
    if (_cart.isEmpty) return;

    AppAlerts.showConfirmDialog(
      context,
      title: 'Confirmer l\'encaissement',
      message: 'Encaisser ${AppFormatters.formatAmount(_cartTotal)} ${AppConfig.currencySymbol} pour $_cartItemCount article(s) ?',
      confirmLabel: 'Encaisser',
      onConfirm: () async {
        setState(() => _isProcessing = true);
        
        try {
          final client = Supabase.instance.client;
          final String ref = 'FAC-${DateTime.now().millisecondsSinceEpoch}';

          // 1. Créer la vente globale
          final saleResponse = await client.from('sales').insert({
            'shop_id': _shopId,
            'cashier_id': _cashierId,
            'reference': ref,
            'total_amount': _cartTotal,
            'sale_date': DateTime.now().toIso8601String(),
          }).select().single();
          
          final saleId = saleResponse['id'];

          // 2. Enregistrer chaque ligne de produit et MAJ des stocks
          for (var item in _cart) {
            // Insérer ligne de vente
            await client.from('sale_items').insert({
              'sale_id': saleId,
              'product_id': item['id'],
              'quantity': item['quantity'],
              'unit_price': item['price'],
              'subtotal': (item['price'] as num) * (item['quantity'] as int),
            });
            
            // Déduire le stock
            final newStock = (item['stock'] as int) - (item['quantity'] as int);
            await client.from('products')
                .update({'stock_quantity': newStock})
                .eq('id', item['id']);
          }

          // 3. Ajouter l'écriture comptable
          await client.from('accounting_entries').insert({
            'shop_id': _shopId,
            'user_id': _cashierId,
            'reference': ref,
            'label': 'Vente au comptoir ($ref)',
            'operation_type': 'Recette',
            'amount': _cartTotal,
            'operation_date': DateTime.now().toIso8601String(),
          });

          if (!mounted) return;
          
          setState(() => _cart.clear());
          AppAlerts.showToast(context, 'Paiement validé ! Ticket enregistré.');
          
          // Rafraîchir l'inventaire pour afficher les nouveaux stocks
          _fetchProducts();

        } catch (e) {
          if (mounted) AppAlerts.showToast(context, 'Erreur lors de l\'encaissement.', isError: true);
        } finally {
          if (mounted) setState(() => _isProcessing = false);
        }
      },
    );
  }

  // ─── UI ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
        builder: (context, v, child) =>
            Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: child)),
        child: Row(
          children: [
            // ── LEFT: Products (60%)
            Expanded(
              flex: 6,
              child: Column(
                children: [
                  _buildSearchBar(),
                  _buildCategoryChips(),
                  Expanded(
                    child: _isLoading 
                      ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                      : _buildProductList()
                  ),
                ],
              ),
            ),
            Container(width: 1, color: AppColors.border),
            // ── RIGHT: Cart (40%)
            Expanded(
              flex: 4,
              child: Container(
                color: AppColors.surface,
                child: Column(
                  children: [
                    _buildCartHeader(),
                    Expanded(child: _buildCartBody()),
                    _buildCartFooter(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── SEARCH BAR ──────────────────────────────────────────────────────────────
  Widget _buildSearchBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(8)),
            child: const Icon(Icons.point_of_sale_rounded, color: AppColors.primary, size: 18),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Caisse · Point de Vente',
                  style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
              Text('Vente en cours',
                  style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary)),
            ],
          ),
          const SizedBox(width: 20),
          Expanded(
            child: TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: 'Rechercher un produit...',
                hintStyle: GoogleFonts.inter(fontSize: 13, color: AppColors.textDisabled),
                prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary, size: 18),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 16, color: AppColors.textSecondary),
                        onPressed: () => setState(() => _searchQuery = ''),
                      )
                    : null,
                filled: true,
                fillColor: AppColors.surfaceVariant,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          ElevatedButton.icon(
            onPressed: () => AppAlerts.showToast(context, 'Scanner en cours d\'intégration...'),
            icon: const Icon(Icons.qr_code_scanner_rounded, size: 17),
            label: Text('Scanner', style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              elevation: 0,
            ),
          ),
        ],
      ),
    );
  }

  // ─── CATEGORY CHIPS ───────────────────────────────────────────────────────────
  Widget _buildCategoryChips() {
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final selected = _selectedCategory == index;
                return Center(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedCategory = index),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: selected ? AppColors.primary : AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: selected ? AppColors.primary : AppColors.border),
                      ),
                      child: Text(
                        _categories[index],
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: selected ? Colors.white : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '${_filteredProducts.length} art.',
            style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  // ─── PRODUCT LIST ─────────────────────────────────────────────────────────────
  Widget _buildProductList() {
    final products = _filteredProducts;

    if (products.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.inventory_2_outlined, size: 48, color: AppColors.textDisabled),
            const SizedBox(height: 12),
            Text('Inventaire vide ou introuvable',
                style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
            const SizedBox(height: 4),
            Text('Ajoutez d\'abord des produits dans l\'inventaire.',
                style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary)),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: products.length,
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 20, endIndent: 20, color: AppColors.border),
      itemBuilder: (context, index) => _buildProductRow(products[index]),
    );
  }

  Widget _buildProductRow(Map<String, dynamic> product) {
    final stock = ((product['stock'] ?? 0) as num).toInt();
    final isOutOfStock = stock <= 0;
    final isLowStock = stock > 0 && stock <= 5;

    Color stockColor = isOutOfStock ? AppColors.error : (isLowStock ? AppColors.warning : AppColors.success);
    Color stockBg = isOutOfStock ? AppColors.errorLight : (isLowStock ? AppColors.warningLight : AppColors.successLight);
    String stockLabel = isOutOfStock ? 'Rupture' : '$stock u.';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _addToCart(product),
        hoverColor: AppColors.primary.withOpacity(0.03),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isOutOfStock ? AppColors.surfaceVariant : AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  product['icon'] as IconData,
                  size: 22,
                  color: isOutOfStock ? AppColors.textDisabled : AppColors.primary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product['name'] as String,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isOutOfStock ? AppColors.textDisabled : AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      product['cat'] as String,
                      style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: stockBg, borderRadius: BorderRadius.circular(6)),
                child: Text(
                  stockLabel,
                  style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: stockColor),
                ),
              ),
              const SizedBox(width: 16),
              SizedBox(
                width: 100,
                child: Text(
                  '${AppFormatters.formatAmount(product['price'] as num)} ${AppConfig.currencySymbol}',
                  textAlign: TextAlign.right,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: isOutOfStock ? AppColors.textDisabled : AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isOutOfStock ? AppColors.surfaceVariant : AppColors.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.add_rounded,
                  size: 20,
                  color: isOutOfStock ? AppColors.textDisabled : Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── CART HEADER ──────────────────────────────────────────────────────────────
  Widget _buildCartHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          const Icon(Icons.receipt_long_rounded, color: AppColors.primary, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Ticket en cours',
                style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
          ),
          if (_cart.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(10)),
              child: Text('$_cartItemCount art.',
                  style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary)),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _clearCart,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: AppColors.errorLight, borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.delete_outline_rounded, color: AppColors.error, size: 16),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ─── CART BODY ────────────────────────────────────────────────────────────────
  Widget _buildCartBody() {
    if (_cart.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(color: AppColors.surfaceVariant, shape: BoxShape.circle),
              child: const Icon(Icons.shopping_cart_outlined, size: 34, color: AppColors.textDisabled),
            ),
            const SizedBox(height: 16),
            Text('Panier vide',
                style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
            const SizedBox(height: 4),
            Text('Sélectionnez un produit\npour démarrer',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary, height: 1.5)),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: _cart.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (context, index) => _buildCartItem(index),
    );
  }

  Widget _buildCartItem(int index) {
    final item = _cart[index];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(10)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item['name'] as String,
                    style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13, color: AppColors.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text('${AppFormatters.formatAmount(item['price'] as num)} ${AppConfig.currencySymbol}',
                    style: GoogleFonts.inter(color: AppColors.textSecondary, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            decoration: BoxDecoration(
                color: AppColors.surface, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.border)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _qtyBtn(Icons.remove_rounded, () => _updateQuantity(index, -1)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text('${item['quantity']}',
                      style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700)),
                ),
                _qtyBtn(Icons.add_rounded, () => _updateQuantity(index, 1)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 76,
            child: Text(
              AppFormatters.formatAmount((item['price'] as num) * (item['quantity'] as int)),
              textAlign: TextAlign.right,
              style: GoogleFonts.inter(fontWeight: FontWeight.w800, color: AppColors.primary, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _qtyBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(width: 28, height: 28, child: Icon(icon, size: 15, color: AppColors.textSecondary)),
    );
  }

  // ─── CART FOOTER ──────────────────────────────────────────────────────────────
  Widget _buildCartFooter() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 12, offset: const Offset(0, -4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_cart.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Sous-total HT', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary)),
                Text('${AppFormatters.formatAmount(_cartTotal)} ${AppConfig.currencySymbol}',
                    style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary)),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('TVA (${_taxRate.toStringAsFixed(1)}%)', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary)),
                Text('${AppFormatters.formatAmount(_cartTotal * (_taxRate / 100))} ${AppConfig.currencySymbol}',
                    style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary)),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(color: AppColors.border, height: 1),
            const SizedBox(height: 12),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('TOTAL TTC',
                  style: GoogleFonts.inter(
                      fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary, letterSpacing: 0.8)),
              Text(
                '${AppFormatters.formatAmount(_cartTotal + (_cartTotal * (_taxRate / 100)))} ${AppConfig.currencySymbol}',
                style: GoogleFonts.inter(
                    fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.textPrimary, letterSpacing: -0.5),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _cart.isEmpty || _isProcessing ? null : _checkout,
              icon: _isProcessing 
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.check_circle_outline_rounded, size: 20),
              label: Text(_isProcessing ? 'TRAITEMENT...' : 'ENCAISSER',
                  style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
              style: ElevatedButton.styleFrom(
                backgroundColor: _cart.isEmpty ? AppColors.textDisabled : AppColors.success,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}