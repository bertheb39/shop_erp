import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // Connexion BDD
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alerts.dart';
import '../../core/widgets/app_screen_header.dart';

class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  List<Map<String, dynamic>> _staffList = [];
  bool _isLoading = true;
  String? _shopId;
  String? _currentUserId;

  @override
  void initState() {
    super.initState();
    _fetchStaff();
  }

  // ─── Récupération des employés depuis Supabase ─────────────────────────────
  Future<void> _fetchStaff() async {
    setState(() => _isLoading = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;
      _currentUserId = user.id;

      // 1. Récupérer le shop_id du gérant
      final currentUserData = await Supabase.instance.client
          .from('users')
          .select('shop_id')
          .eq('id', user.id)
          .single();

      _shopId = currentUserData['shop_id'];

      // 2. Récupérer tout le personnel de CETTE boutique
      final response = await Supabase.instance.client
          .from('users')
          .select()
          .eq('shop_id', _shopId!)
          .order('created_at', ascending: true);

      if (mounted) {
        setState(() {
          _staffList = List<Map<String, dynamic>>.from(response);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        AppAlerts.showToast(context, 'Erreur de chargement de l\'équipe', isError: true);
        setState(() => _isLoading = false);
      }
    }
  }

  // ─── Convertisseurs de Rôles (Interface <-> Base de données) ──────────────
  String _getUIRole(String dbRole) {
    switch (dbRole) {
      case 'admin': return 'Gérant (Admin)';
      case 'supervisor': return 'Superviseur';
      case 'accountant': return 'Comptable';
      case 'cashier': default: return 'Caissier';
    }
  }

  String _getDBRole(String uiRole) {
    switch (uiRole) {
      case 'Gérant (Admin)': return 'admin';
      case 'Superviseur': return 'supervisor';
      case 'Comptable': return 'accountant';
      case 'Caissier': default: return 'cashier';
    }
  }

  // ─── Couleur et icône selon le rôle ───────────────────────────────────────
  Color _roleColor(String role) {
    switch (role) {
      case 'Gérant (Admin)': return AppColors.primary;
      case 'Superviseur':    return AppColors.info;
      case 'Comptable':      return AppColors.success;
      default:               return AppColors.textSecondary;
    }
  }

  Color _roleBg(String role) {
    switch (role) {
      case 'Gérant (Admin)': return AppColors.primaryLight;
      case 'Superviseur':    return AppColors.infoLight;
      case 'Comptable':      return AppColors.successLight;
      default:               return AppColors.surfaceVariant;
    }
  }

  // ─── Dialog unifié Ajouter / Modifier ─────────────────────────────────────
  void _showStaffDialog({int? editIndex}) {
    final isEdit = editIndex != null;
    final existing = isEdit ? _staffList[editIndex] : null;

    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: existing?['full_name'] ?? '');
    final phoneCtrl = TextEditingController(text: existing?['phone'] ?? '');
    final passwordCtrl = TextEditingController();
    String selectedRole = isEdit ? _getUIRole(existing!['role']) : 'Caissier';
    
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
                constraints: const BoxConstraints(maxWidth: 500),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // ── Header du dialog
                    Container(
                      padding: const EdgeInsets.fromLTRB(24, 20, 16, 20),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: AppColors.border)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: isEdit ? AppColors.warningLight : AppColors.primaryLight,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              isEdit ? Icons.edit_rounded : Icons.person_add_rounded,
                              color: isEdit ? AppColors.warning : AppColors.primary,
                              size: 19,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isEdit ? 'Modifier le profil' : 'Ajouter un employé',
                                  style: GoogleFonts.inter(
                                      fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                                ),
                                Text(
                                  isEdit ? 'Modifiez les informations de ${existing!['full_name']}' : 'Créer un nouveau compte d\'accès',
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

                    // ── Corps du formulaire
                    SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Form(
                        key: formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _dialogLabel('Nom complet'),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: nameCtrl,
                              decoration: const InputDecoration(
                                hintText: 'ex: Kaboré Ali',
                                prefixIcon: Icon(Icons.person_outline_rounded, size: 19),
                              ),
                              validator: (v) => v!.trim().isEmpty ? 'Requis' : null,
                            ),
                            const SizedBox(height: 18),
                            _dialogLabel('Rôle & Permissions'),
                            const SizedBox(height: 8),
                            DropdownButtonFormField<String>(
                              value: selectedRole,
                              decoration: const InputDecoration(
                                prefixIcon: Icon(Icons.security_rounded, size: 19),
                              ),
                              items: ['Caissier', 'Superviseur', 'Comptable', 'Gérant (Admin)']
                                  .map((v) => DropdownMenuItem(
                                        value: v,
                                        child: Text(v, style: GoogleFonts.inter(fontSize: 14)),
                                      ))
                                  .toList(),
                              onChanged: (v) => setStateDialog(() => selectedRole = v!),
                            ),
                            const SizedBox(height: 18),
                            _dialogLabel('Numéro de téléphone (Identifiant)'),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: phoneCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                hintText: 'ex: +226 70 00 00 00',
                                prefixIcon: Icon(Icons.phone_outlined, size: 19),
                              ),
                              validator: (v) => v!.trim().isEmpty ? 'Requis' : null,
                            ),
                            if (!isEdit) ...[
                              const SizedBox(height: 18),
                              _dialogLabel('Mot de passe provisoire'),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: passwordCtrl,
                                obscureText: true,
                                decoration: const InputDecoration(
                                  hintText: '••••••••',
                                  prefixIcon: Icon(Icons.lock_outline_rounded, size: 19),
                                ),
                                validator: (v) => v!.isEmpty || v.length < 6 ? 'Min 6 caractères' : null,
                              ),
                            ],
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
                                        style: GoogleFonts.inter(
                                            color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    icon: isSavingDialog 
                                        ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                        : Icon(isEdit ? Icons.save_rounded : Icons.check_rounded, size: 17),
                                    label: Text(
                                      isEdit ? 'Enregistrer' : 'Créer le compte',
                                      style: GoogleFonts.inter(fontWeight: FontWeight.w700),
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
                                        if (isEdit) {
                                          await Supabase.instance.client.from('users').update({
                                            'full_name': nameCtrl.text.trim(),
                                            'phone': phoneCtrl.text.trim(),
                                            'role': _getDBRole(selectedRole),
                                          }).eq('id', existing!['id']);
                                          AppAlerts.showToast(context, 'Profil mis à jour.');
                                        } else {
                                          await Supabase.instance.client.from('users').insert({
                                            'shop_id': _shopId,
                                            'full_name': nameCtrl.text.trim(),
                                            'phone': phoneCtrl.text.trim(),
                                            'role': _getDBRole(selectedRole),
                                            'password_hash': passwordCtrl.text, // À hacher dans une vraie prod
                                            'is_active': true,
                                          });
                                          AppAlerts.showToast(context, 'Employé ajouté avec succès.');
                                        }
                                        if (!mounted) return;
                                        Navigator.of(dialogContext).pop();
                                        _fetchStaff(); // Rafraîchir la liste
                                      } catch (e) {
                                        AppAlerts.showToast(context, 'Erreur. Le numéro existe peut-être déjà.', isError: true);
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

  Widget _dialogLabel(String text) {
    return Text(
      text,
      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
    );
  }

  // ─── Actions DB (Activer/Désactiver & Supprimer) ──────────────────────────
  Future<void> _toggleStatus(int index) async {
    final item = _staffList[index];
    if (item['id'] == _currentUserId) {
      AppAlerts.showToast(context, 'Vous ne pouvez pas désactiver votre propre compte.', isError: true);
      return;
    }

    final newStatus = !(item['is_active'] ?? true);
    
    try {
      await Supabase.instance.client
          .from('users')
          .update({'is_active': newStatus})
          .eq('id', item['id']);
          
      setState(() {
        _staffList[index]['is_active'] = newStatus;
      });
      AppAlerts.showToast(context, 'Statut mis à jour.');
    } catch (e) {
      AppAlerts.showToast(context, 'Erreur lors de la mise à jour du statut.', isError: true);
    }
  }

  Future<void> _deleteEmployee(int index) async {
    final item = _staffList[index];
    if (item['id'] == _currentUserId) {
      AppAlerts.showToast(context, 'Vous ne pouvez pas supprimer votre propre compte.', isError: true);
      return;
    }

    AppAlerts.showConfirmDialog(
      context,
      title: 'Supprimer l\'employé',
      message: 'Retirer "${item['full_name']}" de l\'équipe définitivement ?',
      isDanger: true,
      onConfirm: () async {
        try {
          await Supabase.instance.client
              .from('users')
              .delete()
              .eq('id', item['id']);
              
          setState(() => _staffList.removeAt(index));
          AppAlerts.showToast(context, 'Employé supprimé de la base de données.');
        } catch (e) {
          AppAlerts.showToast(context, 'Impossible de supprimer. Cet utilisateur a peut-être déjà effectué des ventes.', isError: true);
        }
      },
    );
  }

  // ─── Build ────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final activeCount = _staffList.where((s) => s['is_active'] == true).length;
    final inactiveCount = _staffList.length - activeCount;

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
            // ── Header
            AppScreenHeader(
              icon: Icons.people_rounded,
              title: 'Équipe & Ressources Humaines',
              subtitle: '$activeCount actif(s) · $inactiveCount inactif(s) · ${_staffList.length} au total',
              actions: [
                ElevatedButton.icon(
                  onPressed: _isLoading ? null : () => _showStaffDialog(),
                  icon: const Icon(Icons.person_add_rounded, size: 17),
                  label: Text('Ajouter',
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

            // ── Contenu
            Expanded(
              child: _isLoading 
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                : SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Stats row
                      _buildStatsRow(activeCount, inactiveCount),
                      const SizedBox(height: 24),

                      // Liste des employés
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          children: [
                            _buildTableHeader(),
                            const Divider(height: 1, color: AppColors.border),
                            if (_staffList.isEmpty)
                               Padding(
                                 padding: const EdgeInsets.all(40),
                                 child: Text('Aucun employé trouvé.', style: GoogleFonts.inter(color: AppColors.textSecondary)),
                               ),
                            ..._staffList.asMap().entries.map(
                                  (entry) => _buildEmployeeRow(entry.key, entry.value),
                                ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Stats row ────────────────────────────────────────────────────────────
  Widget _buildStatsRow(int active, int inactive) {
    return Row(
      children: [
        _statCard('Effectif Total', '${_staffList.length}', Icons.groups_rounded, AppColors.primary, AppColors.primaryLight),
        const SizedBox(width: 16),
        _statCard('Employés Actifs', '$active', Icons.check_circle_rounded, AppColors.success, AppColors.successLight),
        const SizedBox(width: 16),
        _statCard('Accès Suspendus', '$inactive', Icons.block_rounded, AppColors.error, AppColors.errorLight),
      ],
    );
  }

  Widget _statCard(String label, String value, IconData icon, Color color, Color bg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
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
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value,
                    style: GoogleFonts.inter(
                        fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.textPrimary, letterSpacing: -0.5)),
                Text(label,
                    style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ─── Entête du tableau ────────────────────────────────────────────────────
  Widget _buildTableHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          _headerCell('EMPLOYÉ', flex: 3),
          _headerCell('RÔLE', flex: 2),
          _headerCell('TÉLÉPHONE', flex: 2),
          _headerCell('STATUT', flex: 1),
          _headerCell('ACTIONS', flex: 1, align: TextAlign.right),
        ],
      ),
    );
  }

  Widget _headerCell(String text, {int flex = 1, TextAlign align = TextAlign.left}) {
    return Expanded(
      flex: flex,
      child: Text(
        text,
        textAlign: align,
        style: GoogleFonts.inter(
            fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textSecondary, letterSpacing: 0.6),
      ),
    );
  }

  // ─── Ligne employé ────────────────────────────────────────────────────────
  Widget _buildEmployeeRow(int index, Map<String, dynamic> item) {
    final isActive = item['is_active'] == true;
    final uiRole = _getUIRole(item['role']);
    final isAdmin = item['role'] == 'admin';
    
    final fullName = item['full_name'] as String? ?? 'Inconnu';
    final initials = fullName
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
        
    final rColor = _roleColor(uiRole);
    final rBg = _roleBg(uiRole);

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
                // Employé (avatar + nom + ID tronqué)
                Expanded(
                  flex: 3,
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isAdmin
                                ? [AppColors.primary, const Color(0xFF8B5CF6)]
                                : [rColor.withOpacity(0.7), rColor],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: Text(initials.isEmpty ? 'U' : initials,
                              style: GoogleFonts.inter(
                                  color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(fullName,
                                style: GoogleFonts.inter(
                                    fontWeight: FontWeight.w600, fontSize: 14, color: AppColors.textPrimary),
                                overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 2),
                            Text((item['id'] as String).substring(0, 8).toUpperCase(),
                                style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Rôle
                Expanded(
                  flex: 2,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: rBg, borderRadius: BorderRadius.circular(6)),
                      child: Text(uiRole,
                          style: GoogleFonts.inter(
                              color: rColor, fontWeight: FontWeight.w700, fontSize: 11)),
                    ),
                  ),
                ),

                // Téléphone
                Expanded(
                  flex: 2,
                  child: Row(
                    children: [
                      const Icon(Icons.phone_outlined, size: 14, color: AppColors.textDisabled),
                      const SizedBox(width: 6),
                      Text(item['phone'] ?? '-',
                          style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary)),
                    ],
                  ),
                ),

                // Statut
                Expanded(
                  flex: 1,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: isActive ? AppColors.successLight : AppColors.errorLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: isActive ? AppColors.success : AppColors.error,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(isActive ? 'Actif' : 'Inactif',
                              style: GoogleFonts.inter(
                                  color: isActive ? AppColors.success : AppColors.error,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11)),
                        ],
                      ),
                    ),
                  ),
                ),

                // Actions
                Expanded(
                  flex: 1,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      // Modifier
                      _actionBtn(
                        icon: Icons.edit_rounded,
                        color: AppColors.primary,
                        bg: AppColors.primaryLight,
                        tooltip: 'Modifier le profil',
                        onTap: () => _showStaffDialog(editIndex: index),
                      ),
                      const SizedBox(width: 8),
                      // Activer / Désactiver
                      _actionBtn(
                        icon: isActive ? Icons.pause_circle_outline_rounded : Icons.play_circle_outline_rounded,
                        color: isActive ? AppColors.warning : AppColors.success,
                        bg: isActive ? AppColors.warningLight : AppColors.successLight,
                        tooltip: isActive ? 'Suspendre l\'accès' : 'Réactiver l\'accès',
                        onTap: () => _toggleStatus(index),
                      ),
                      const SizedBox(width: 8),
                      // Supprimer
                      _actionBtn(
                        icon: Icons.delete_outline_rounded,
                        color: AppColors.error,
                        bg: AppColors.errorLight,
                        tooltip: 'Supprimer l\'employé',
                        onTap: () => _deleteEmployee(index),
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

  Widget _actionBtn({
    required IconData icon,
    required Color color,
    required Color bg,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, size: 15, color: color),
        ),
      ),
    );
  }
}