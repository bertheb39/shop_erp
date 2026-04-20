import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_screen_header.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/app_alerts.dart';

class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  List<Map<String, dynamic>> _suppliers = [];
  List<Map<String, dynamic>> _filtered = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String? _shopId;

  static const _categories = [
    'Tous',
    'Alimentaire',
    'Électronique',
    'Vêtements',
    'Mobilier',
    'Pharmaceutique',
    'Divers',
  ];
  String _selectedCategory = 'Tous';

  @override
  void initState() {
    super.initState();
    _fetchSuppliers();
  }

  Future<void> _fetchSuppliers() async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;
      final userData =
          await client.from('users').select('shop_id').eq('id', user.id).single();
      _shopId = userData['shop_id'];
      final data = await client
          .from('suppliers')
          .select('*')
          .eq('shop_id', _shopId!)
          .order('name', ascending: true);
      if (mounted) {
        setState(() {
          _suppliers = List<Map<String, dynamic>>.from(data);
          _applyFilters();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _applyFilters() {
    List<Map<String, dynamic>> result = List.from(_suppliers);
    if (_selectedCategory != 'Tous') {
      result = result
          .where((s) => (s['category'] ?? '') == _selectedCategory)
          .toList();
    }
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      result = result.where((s) {
        final name = (s['name'] ?? '').toString().toLowerCase();
        final contact = (s['contact_name'] ?? '').toString().toLowerCase();
        return name.contains(q) || contact.contains(q);
      }).toList();
    }
    _filtered = result;
  }

  // ── Computed stats ──────────────────────────────────────────────────────────
  double get _totalDebt => _suppliers.fold(
      0.0, (sum, s) => sum + ((s['balance'] ?? 0) as num).toDouble());

  int get _activeCount =>
      _suppliers.where((s) => (s['is_active'] ?? true) == true).length;

  Set<String> get _categoryCount => _suppliers
      .map((s) => (s['category'] ?? 'Autre').toString())
      .toSet();

  // ── Dialog ──────────────────────────────────────────────────────────────────
  void _showDialog({Map<String, dynamic>? existing}) {
    final nameCtrl = TextEditingController(text: existing?['name'] ?? '');
    final contactCtrl =
        TextEditingController(text: existing?['contact_name'] ?? '');
    final phoneCtrl = TextEditingController(text: existing?['phone'] ?? '');
    final emailCtrl = TextEditingController(text: existing?['email'] ?? '');
    final addressCtrl =
        TextEditingController(text: existing?['address'] ?? '');
    String selCategory =
        existing?['category'] ?? _categories[1];
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDs) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(9)),
                child: const Icon(Icons.local_shipping_rounded,
                    color: Color(0xFF16A34A), size: 20),
              ),
              const SizedBox(width: 12),
              Text(
                existing == null ? 'Nouveau Fournisseur' : 'Modifier',
                style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary),
              ),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(nameCtrl, 'Nom de la société *', Icons.business_rounded),
                const SizedBox(height: 12),
                _field(contactCtrl, 'Personne de contact',
                    Icons.person_rounded),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                        child: _field(phoneCtrl, 'Téléphone',
                            Icons.phone_rounded,
                            type: TextInputType.phone)),
                    const SizedBox(width: 12),
                    Expanded(
                        child: _field(emailCtrl, 'Email',
                            Icons.email_rounded,
                            type: TextInputType.emailAddress)),
                  ],
                ),
                const SizedBox(height: 12),
                _field(addressCtrl, 'Adresse / Ville',
                    Icons.location_on_rounded),
                const SizedBox(height: 12),
                // Category dropdown
                DropdownButtonFormField<String>(
                  value: selCategory,
                  decoration: InputDecoration(
                    labelText: 'Catégorie',
                    prefixIcon: const Icon(Icons.category_rounded,
                        size: 18, color: AppColors.textSecondary),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide:
                            const BorderSide(color: AppColors.border)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide:
                            const BorderSide(color: AppColors.border)),
                    filled: true,
                    fillColor: AppColors.background,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 11),
                  ),
                  items: _categories
                      .where((c) => c != 'Tous')
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDs(() => selCategory = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Annuler',
                  style: GoogleFonts.inter(color: AppColors.textSecondary)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8))),
              onPressed: isSaving
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().isEmpty) return;
                      setDs(() => isSaving = true);
                      try {
                        final payload = {
                          'shop_id': _shopId,
                          'name': nameCtrl.text.trim(),
                          'contact_name': contactCtrl.text.trim(),
                          'phone': phoneCtrl.text.trim(),
                          'email': emailCtrl.text.trim(),
                          'address': addressCtrl.text.trim(),
                          'category': selCategory,
                          'balance': existing?['balance'] ?? 0,
                          'is_active': existing?['is_active'] ?? true,
                        };
                        if (existing == null) {
                          await Supabase.instance.client
                              .from('suppliers')
                              .insert(payload);
                        } else {
                          await Supabase.instance.client
                              .from('suppliers')
                              .update(payload)
                              .eq('id', existing['id']);
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        _fetchSuppliers();
                      } catch (_) {
                        setDs(() => isSaving = false);
                      }
                    },
              child: isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2))
                  : Text(
                      existing == null ? 'Ajouter' : 'Enregistrer',
                      style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController ctrl, String label, IconData icon,
      {TextInputType? type}) {
    return TextField(
      controller: ctrl,
      keyboardType: type,
      style:
          GoogleFonts.inter(fontSize: 14, color: AppColors.textPrimary),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 18, color: AppColors.textSecondary),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: AppColors.border)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: AppColors.border)),
        filled: true,
        fillColor: AppColors.background,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      ),
    );
  }

  void _deleteSupplier(String id) {
    AppAlerts.showConfirmDialog(
      context,
      title: 'Supprimer le Fournisseur',
      message:
          'Cette action est irréversible. Le fournisseur sera définitivement supprimé.',
      onConfirm: () async {
        await Supabase.instance.client
            .from('suppliers')
            .delete()
            .eq('id', id);
        _fetchSuppliers();
      },
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppScreenHeader(
          icon: Icons.local_shipping_rounded,
          title: 'Fournisseurs',
          subtitle:
              '${_suppliers.length} fournisseur${_suppliers.length > 1 ? 's' : ''} enregistré${_suppliers.length > 1 ? 's' : ''}',
          iconColor: const Color(0xFF16A34A),
          iconBgColor: const Color(0xFFF0FDF4),
          actions: [
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
              onPressed: () => _showDialog(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text('Nouveau Fournisseur',
                  style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600, fontSize: 13)),
            ),
          ],
        ),
        Expanded(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.primary))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── KPI row ──────────────────────────────────────────
                      FadeSlideIn(
                        child: Row(
                          children: [
                            _kpiCard(
                              'Total Fournisseurs',
                              _suppliers.length.toDouble(),
                              Icons.local_shipping_rounded,
                              const Color(0xFF16A34A),
                              const Color(0xFFF0FDF4),
                            ),
                            const SizedBox(width: 16),
                            _kpiCard(
                              'Dettes en cours',
                              _totalDebt,
                              Icons.account_balance_rounded,
                              AppColors.warning,
                              AppColors.warningLight,
                              suffix: 'FCFA',
                            ),
                            const SizedBox(width: 16),
                            _kpiCard(
                              'Fournisseurs actifs',
                              _activeCount.toDouble(),
                              Icons.check_circle_rounded,
                              AppColors.primary,
                              AppColors.primaryLight,
                            ),
                            const SizedBox(width: 16),
                            _kpiCard(
                              'Catégories',
                              _categoryCount.length.toDouble(),
                              Icons.category_rounded,
                              const Color(0xFF8B5CF6),
                              const Color(0xFFEDE9FE),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // ── Filters + Search ─────────────────────────────────
                      FadeSlideIn(
                        delayMs: 80,
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                onChanged: (q) => setState(() {
                                  _searchQuery = q;
                                  _applyFilters();
                                }),
                                style: GoogleFonts.inter(
                                    fontSize: 14,
                                    color: AppColors.textPrimary),
                                decoration: InputDecoration(
                                  hintText: 'Rechercher par nom ou contact...',
                                  hintStyle: GoogleFonts.inter(
                                      color: AppColors.textSecondary,
                                      fontSize: 13),
                                  prefixIcon: const Icon(
                                      Icons.search_rounded,
                                      color: AppColors.textSecondary,
                                      size: 20),
                                  filled: true,
                                  fillColor: AppColors.surface,
                                  border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: const BorderSide(
                                          color: AppColors.border)),
                                  enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: const BorderSide(
                                          color: AppColors.border)),
                                  contentPadding: const EdgeInsets.symmetric(
                                      vertical: 13),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            // Category filter chips
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: _categories.map((cat) {
                                  final sel = _selectedCategory == cat;
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 150),
                                      child: FilterChip(
                                        label: Text(cat,
                                            style: GoogleFonts.inter(
                                                fontSize: 12,
                                                fontWeight: sel
                                                    ? FontWeight.w600
                                                    : FontWeight.w400,
                                                color: sel
                                                    ? Colors.white
                                                    : AppColors.textSecondary)),
                                        selected: sel,
                                        onSelected: (_) => setState(() {
                                          _selectedCategory = cat;
                                          _applyFilters();
                                        }),
                                        selectedColor: const Color(0xFF16A34A),
                                        backgroundColor: AppColors.surface,
                                        side: BorderSide(
                                            color: sel
                                                ? const Color(0xFF16A34A)
                                                : AppColors.border),
                                        checkmarkColor: Colors.white,
                                        showCheckmark: false,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 6),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // ── Empty state ──────────────────────────────────────
                      if (_filtered.isEmpty)
                        FadeSlideIn(
                          delayMs: 150,
                          child: Center(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 60),
                              child: Column(
                                children: [
                                  Container(
                                    width: 80,
                                    height: 80,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF0FDF4),
                                      borderRadius:
                                          BorderRadius.circular(20),
                                    ),
                                    child: const Icon(
                                        Icons.local_shipping_outlined,
                                        size: 40,
                                        color: Color(0xFF16A34A)),
                                  ),
                                  const SizedBox(height: 20),
                                  Text(
                                    _searchQuery.isEmpty &&
                                            _selectedCategory == 'Tous'
                                        ? 'Aucun fournisseur enregistré'
                                        : 'Aucun résultat',
                                    style: GoogleFonts.inter(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Ajoutez vos fournisseurs pour gérer vos approvisionnements.',
                                    style: GoogleFonts.inter(
                                        fontSize: 13,
                                        color: AppColors.textSecondary),
                                    textAlign: TextAlign.center,
                                  ),
                                  if (_searchQuery.isEmpty &&
                                      _selectedCategory == 'Tous') ...[
                                    const SizedBox(height: 20),
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xFF16A34A),
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(8)),
                                      ),
                                      onPressed: () => _showDialog(),
                                      icon: const Icon(Icons.add_rounded,
                                          size: 18),
                                      label: Text('Ajouter un Fournisseur',
                                          style: GoogleFonts.inter(
                                              fontWeight: FontWeight.w600)),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        )
                      else
                        // ── Supplier cards ────────────────────────────────
                        ...List.generate(_filtered.length, (i) {
                          final s = _filtered[i];
                          final name = (s['name'] ?? 'N/A').toString();
                          final contact =
                              (s['contact_name'] ?? '').toString();
                          final phone = (s['phone'] ?? '').toString();
                          final cat = (s['category'] ?? 'Divers').toString();
                          final balance =
                              ((s['balance'] ?? 0) as num).toDouble();
                          final isActive =
                              (s['is_active'] ?? true) == true;

                          final catColors = {
                            'Alimentaire': const Color(0xFF16A34A),
                            'Électronique': AppColors.primary,
                            'Vêtements': const Color(0xFFEC4899),
                            'Mobilier': const Color(0xFFB45309),
                            'Pharmaceutique': const Color(0xFF0EA5E9),
                            'Divers': AppColors.textSecondary,
                          };
                          final catColor =
                              catColors[cat] ?? AppColors.textSecondary;

                          final initials = name
                              .split(' ')
                              .where((w) => w.isNotEmpty)
                              .take(2)
                              .map((w) => w[0])
                              .join()
                              .toUpperCase();

                          return FadeSlideIn(
                            key: ValueKey(s['id']),
                            delayMs: 160 + (i * 55).clamp(0, 600),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 18, vertical: 14),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Row(
                                children: [
                                  // Avatar / logo
                                  Container(
                                    width: 46,
                                    height: 46,
                                    decoration: BoxDecoration(
                                      color: catColor.withOpacity(0.12),
                                      borderRadius:
                                          BorderRadius.circular(12),
                                    ),
                                    child: Center(
                                      child: Text(
                                        initials.isEmpty ? '?' : initials,
                                        style: TextStyle(
                                            color: catColor,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 16),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),

                                  // Name + info
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              name,
                                              style: GoogleFonts.inter(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                  color:
                                                      AppColors.textPrimary),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: catColor
                                                    .withOpacity(0.1),
                                                borderRadius:
                                                    BorderRadius.circular(5),
                                              ),
                                              child: Text(
                                                cat,
                                                style: TextStyle(
                                                    color: catColor,
                                                    fontSize: 10,
                                                    fontWeight:
                                                        FontWeight.w600),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            if (contact.isNotEmpty) ...[
                                              const Icon(
                                                  Icons.person_rounded,
                                                  size: 12,
                                                  color: AppColors
                                                      .textSecondary),
                                              const SizedBox(width: 4),
                                              Text(contact,
                                                  style: GoogleFonts.inter(
                                                      fontSize: 12,
                                                      color: AppColors
                                                          .textSecondary)),
                                              const SizedBox(width: 10),
                                            ],
                                            if (phone.isNotEmpty) ...[
                                              const Icon(
                                                  Icons.phone_rounded,
                                                  size: 12,
                                                  color: AppColors
                                                      .textSecondary),
                                              const SizedBox(width: 4),
                                              Text(phone,
                                                  style: GoogleFonts.inter(
                                                      fontSize: 12,
                                                      color: AppColors
                                                          .textSecondary)),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),

                                  // Balance
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${AppFormatters.formatAmount(balance)} FCFA',
                                        style: GoogleFonts.inter(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: balance > 0
                                              ? AppColors.error
                                              : AppColors.success,
                                        ),
                                      ),
                                      Text(
                                        balance > 0
                                            ? 'dette en cours'
                                            : 'balance OK',
                                        style: GoogleFonts.inter(
                                            fontSize: 11,
                                            color: AppColors.textSecondary),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 16),

                                  // Active status
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: isActive
                                          ? AppColors.successLight
                                          : AppColors.errorLight,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      isActive ? 'Actif' : 'Inactif',
                                      style: TextStyle(
                                        color: isActive
                                            ? AppColors.success
                                            : AppColors.error,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),

                                  // Actions
                                  Row(
                                    children: [
                                      _iconBtn(Icons.edit_rounded,
                                          AppColors.primary,
                                          () => _showDialog(existing: s)),
                                      const SizedBox(width: 6),
                                      _iconBtn(
                                          Icons.delete_outlined,
                                          AppColors.error,
                                          () => _deleteSupplier(
                                              s['id'].toString())),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────
  Widget _kpiCard(
    String label,
    double value,
    IconData icon,
    Color color,
    Color bg, {
    String suffix = '',
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration:
                  BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedCounter(
                    value: value,
                    suffix: suffix,
                    style: GoogleFonts.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(label,
                      style: GoogleFonts.inter(
                          fontSize: 11, color: AppColors.textSecondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _iconBtn(IconData icon, Color color, VoidCallback onTap) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
              color: color.withOpacity(0.08),
              borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, color: color, size: 16),
        ),
      ),
    );
  }
}
