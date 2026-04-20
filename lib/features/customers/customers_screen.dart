import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_screen_header.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/app_alerts.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  List<Map<String, dynamic>> _customers = [];
  List<Map<String, dynamic>> _filtered = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String? _shopId;

  @override
  void initState() {
    super.initState();
    _fetchCustomers();
  }

  Future<void> _fetchCustomers() async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;
      final userData = await client.from('users').select('shop_id').eq('id', user.id).single();
      _shopId = userData['shop_id'];
      final data = await client
          .from('customers')
          .select('*')
          .eq('shop_id', _shopId!)
          .order('created_at', ascending: false);
      if (mounted) {
        setState(() {
          _customers = List<Map<String, dynamic>>.from(data);
          _applySearch(_searchQuery);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _applySearch(String q) {
    _searchQuery = q;
    if (q.isEmpty) {
      _filtered = List.from(_customers);
    } else {
      final lower = q.toLowerCase();
      _filtered = _customers.where((c) {
        final name = (c['full_name'] ?? '').toString().toLowerCase();
        final phone = (c['phone'] ?? '').toString();
        return name.contains(lower) || phone.contains(lower);
      }).toList();
    }
  }

  // ── Computed stats ──────────────────────────────────────────────────────────
  double get _totalRevenue => _customers.fold(
      0.0, (sum, c) => sum + ((c['total_spent'] ?? 0) as num).toDouble());

  int get _loyalCount =>
      _customers.where((c) => ((c['loyalty_points'] ?? 0) as num) >= 100).length;

  int get _newThisMonth {
    final monthStart = DateTime(DateTime.now().year, DateTime.now().month, 1);
    return _customers.where((c) {
      try {
        return DateTime.parse(c['created_at'].toString()).isAfter(monthStart);
      } catch (_) {
        return false;
      }
    }).length;
  }

  // ── Loyalty helpers ─────────────────────────────────────────────────────────
  String _tier(int pts) {
    if (pts >= 500) return 'Platinum';
    if (pts >= 200) return 'Or';
    if (pts >= 100) return 'Argent';
    return 'Bronze';
  }

  Color _tierColor(int pts) {
    if (pts >= 500) return const Color(0xFF8B5CF6);
    if (pts >= 200) return const Color(0xFFF59E0B);
    if (pts >= 100) return const Color(0xFF64748B);
    return const Color(0xFFB45309);
  }

  // ── Add / Edit dialog ────────────────────────────────────────────────────────
  void _showDialog({Map<String, dynamic>? existing}) {
    final nameCtrl = TextEditingController(text: existing?['full_name'] ?? '');
    final phoneCtrl = TextEditingController(text: existing?['phone'] ?? '');
    final emailCtrl = TextEditingController(text: existing?['email'] ?? '');
    final addrCtrl = TextEditingController(text: existing?['address'] ?? '');
    final notesCtrl = TextEditingController(text: existing?['notes'] ?? '');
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
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(9)),
                child: const Icon(Icons.person_add_rounded,
                    color: AppColors.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Text(
                existing == null ? 'Nouveau Client' : 'Modifier le Client',
                style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary),
              ),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(nameCtrl, 'Nom complet *', Icons.person_rounded),
                const SizedBox(height: 12),
                _field(phoneCtrl, 'Téléphone', Icons.phone_rounded,
                    type: TextInputType.phone),
                const SizedBox(height: 12),
                _field(emailCtrl, 'Email', Icons.email_rounded,
                    type: TextInputType.emailAddress),
                const SizedBox(height: 12),
                _field(addrCtrl, 'Adresse', Icons.location_on_rounded),
                const SizedBox(height: 12),
                _field(notesCtrl, 'Notes', Icons.notes_rounded, maxLines: 2),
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
                  backgroundColor: AppColors.primary,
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
                          'full_name': nameCtrl.text.trim(),
                          'phone': phoneCtrl.text.trim(),
                          'email': emailCtrl.text.trim(),
                          'address': addrCtrl.text.trim(),
                          'notes': notesCtrl.text.trim(),
                          'loyalty_points': existing?['loyalty_points'] ?? 0,
                          'total_spent': existing?['total_spent'] ?? 0,
                        };
                        if (existing == null) {
                          await Supabase.instance.client
                              .from('customers')
                              .insert(payload);
                        } else {
                          await Supabase.instance.client
                              .from('customers')
                              .update(payload)
                              .eq('id', existing['id']);
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        _fetchCustomers();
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
      {TextInputType? type, int maxLines = 1}) {
    return TextField(
      controller: ctrl,
      keyboardType: type,
      maxLines: maxLines,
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

  void _deleteCustomer(String id) {
    AppAlerts.showConfirmDialog(
      context,
      title: 'Supprimer le Client',
      message:
          'Cette action est irréversible. Le client et ses données seront définitivement supprimés.',
      onConfirm: () async {
        await Supabase.instance.client
            .from('customers')
            .delete()
            .eq('id', id);
        _fetchCustomers();
      },
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppScreenHeader(
          icon: Icons.people_alt_rounded,
          title: 'Gestion Clients & CRM',
          subtitle:
              '${_customers.length} client${_customers.length > 1 ? 's' : ''} enregistré${_customers.length > 1 ? 's' : ''}',
          iconColor: const Color(0xFF0EA5E9),
          iconBgColor: const Color(0xFFE0F2FE),
          actions: [
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
              onPressed: () => _showDialog(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text('Nouveau Client',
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
                            _kpiCard('Total Clients', _customers.length.toDouble(),
                                Icons.people_rounded,
                                const Color(0xFF0EA5E9),
                                const Color(0xFFE0F2FE)),
                            const SizedBox(width: 16),
                            _kpiCard('Chiffre d\'Affaires',
                                _totalRevenue,
                                Icons.trending_up_rounded,
                                AppColors.success,
                                AppColors.successLight,
                                suffix: 'FCFA'),
                            const SizedBox(width: 16),
                            _kpiCard('Clients Fidèles',
                                _loyalCount.toDouble(),
                                Icons.star_rounded,
                                AppColors.warning,
                                AppColors.warningLight),
                            const SizedBox(width: 16),
                            _kpiCard('Nouveaux ce mois',
                                _newThisMonth.toDouble(),
                                Icons.person_add_rounded,
                                AppColors.primary,
                                AppColors.primaryLight),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // ── Search ───────────────────────────────────────────
                      FadeSlideIn(
                        delayMs: 80,
                        child: TextField(
                          onChanged: (q) =>
                              setState(() => _applySearch(q)),
                          style: GoogleFonts.inter(
                              fontSize: 14, color: AppColors.textPrimary),
                          decoration: InputDecoration(
                            hintText:
                                'Rechercher par nom, téléphone ou email...',
                            hintStyle: GoogleFonts.inter(
                                color: AppColors.textSecondary,
                                fontSize: 13),
                            prefixIcon: const Icon(Icons.search_rounded,
                                color: AppColors.textSecondary, size: 20),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear_rounded,
                                        size: 18,
                                        color: AppColors.textSecondary),
                                    onPressed: () => setState(() {
                                      _applySearch('');
                                    }),
                                  )
                                : null,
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
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 13),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // ── List header ──────────────────────────────────────
                      if (_filtered.isNotEmpty)
                        FadeSlideIn(
                          delayMs: 120,
                          child: Padding(
                            padding: const EdgeInsets.only(
                                left: 4, bottom: 10),
                            child: Text(
                              _searchQuery.isNotEmpty
                                  ? '${_filtered.length} résultat${_filtered.length > 1 ? 's' : ''} pour "$_searchQuery"'
                                  : 'Liste des clients',
                              style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary),
                            ),
                          ),
                        ),

                      // ── Empty state ──────────────────────────────────────
                      if (_filtered.isEmpty)
                        FadeSlideIn(
                          delayMs: 160,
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
                                      color: AppColors.primaryLight,
                                      borderRadius:
                                          BorderRadius.circular(20),
                                    ),
                                    child: const Icon(
                                        Icons.people_outline_rounded,
                                        size: 40,
                                        color: AppColors.primary),
                                  ),
                                  const SizedBox(height: 20),
                                  Text(
                                    _searchQuery.isEmpty
                                        ? 'Aucun client enregistré'
                                        : 'Aucun résultat',
                                    style: GoogleFonts.inter(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _searchQuery.isEmpty
                                        ? 'Ajoutez votre premier client pour commencer à suivre vos ventes.'
                                        : 'Essayez un autre nom ou numéro de téléphone.',
                                    style: GoogleFonts.inter(
                                        fontSize: 13,
                                        color: AppColors.textSecondary),
                                    textAlign: TextAlign.center,
                                  ),
                                  if (_searchQuery.isEmpty) ...[
                                    const SizedBox(height: 20),
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppColors.primary,
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(8)),
                                      ),
                                      onPressed: () => _showDialog(),
                                      icon: const Icon(Icons.add_rounded,
                                          size: 18),
                                      label: Text('Ajouter un Client',
                                          style: GoogleFonts.inter(
                                              fontWeight:
                                                  FontWeight.w600)),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        )
                      else
                        // ── Customer cards ─────────────────────────────────
                        ...List.generate(_filtered.length, (i) {
                          final c = _filtered[i];
                          final name =
                              (c['full_name'] ?? 'N/A').toString();
                          final pts =
                              ((c['loyalty_points'] ?? 0) as num).toInt();
                          final spent =
                              ((c['total_spent'] ?? 0) as num).toDouble();
                          final tier = _tier(pts);
                          final tColor = _tierColor(pts);
                          final initials = name
                              .split(' ')
                              .where((s) => s.isNotEmpty)
                              .take(2)
                              .map((s) => s[0])
                              .join()
                              .toUpperCase();
                          final avatarColors = [
                            AppColors.primary,
                            const Color(0xFF0EA5E9),
                            AppColors.success,
                            AppColors.warning,
                            const Color(0xFFEC4899),
                          ];
                          final aColor = avatarColors[i % avatarColors.length];

                          return FadeSlideIn(
                            key: ValueKey(c['id']),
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
                                  // Avatar
                                  Container(
                                    width: 46,
                                    height: 46,
                                    decoration: BoxDecoration(
                                      color: aColor.withOpacity(0.12),
                                      borderRadius:
                                          BorderRadius.circular(12),
                                    ),
                                    child: Center(
                                      child: Text(
                                        initials.isEmpty ? '?' : initials,
                                        style: TextStyle(
                                            color: aColor,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 16),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),

                                  // Name + contact
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          style: GoogleFonts.inter(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.textPrimary),
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            if (c['phone'] != null &&
                                                c['phone']
                                                    .toString()
                                                    .isNotEmpty) ...[
                                              const Icon(
                                                  Icons.phone_rounded,
                                                  size: 12,
                                                  color: AppColors
                                                      .textSecondary),
                                              const SizedBox(width: 4),
                                              Text(
                                                c['phone'].toString(),
                                                style: GoogleFonts.inter(
                                                    fontSize: 12,
                                                    color: AppColors
                                                        .textSecondary),
                                              ),
                                              const SizedBox(width: 10),
                                            ],
                                            if (c['email'] != null &&
                                                c['email']
                                                    .toString()
                                                    .isNotEmpty) ...[
                                              const Icon(
                                                  Icons.email_rounded,
                                                  size: 12,
                                                  color: AppColors
                                                      .textSecondary),
                                              const SizedBox(width: 4),
                                              Flexible(
                                                child: Text(
                                                  c['email'].toString(),
                                                  style: GoogleFonts.inter(
                                                      fontSize: 12,
                                                      color: AppColors
                                                          .textSecondary),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),

                                  // Total spent
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${AppFormatters.formatAmount(spent)} FCFA',
                                        style: GoogleFonts.inter(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary),
                                      ),
                                      Text('achat total',
                                          style: GoogleFonts.inter(
                                              fontSize: 11,
                                              color:
                                                  AppColors.textSecondary)),
                                    ],
                                  ),
                                  const SizedBox(width: 16),

                                  // Loyalty tier badge
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.end,
                                    children: [
                                      Container(
                                        padding:
                                            const EdgeInsets.symmetric(
                                                horizontal: 9, vertical: 4),
                                        decoration: BoxDecoration(
                                          color:
                                              tColor.withOpacity(0.12),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          tier,
                                          style: TextStyle(
                                              color: tColor,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '$pts pts',
                                        style: GoogleFonts.inter(
                                            fontSize: 11,
                                            color: AppColors.textSecondary),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 12),

                                  // Action buttons
                                  Row(
                                    children: [
                                      _iconBtn(Icons.edit_rounded,
                                          AppColors.primary,
                                          () => _showDialog(existing: c)),
                                      const SizedBox(width: 6),
                                      _iconBtn(
                                          Icons.delete_outlined,
                                          AppColors.error,
                                          () => _deleteCustomer(
                                              c['id'].toString())),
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

  // ── Helper widgets ───────────────────────────────────────────────────────────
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
