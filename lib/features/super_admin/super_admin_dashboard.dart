import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // Connexion BDD
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alerts.dart';
import '../../core/utils/formatters.dart'; // Si tu as un formateur pour les dates/monnaies

class SuperAdminDashboard extends StatefulWidget {
  const SuperAdminDashboard({super.key});

  @override
  State<SuperAdminDashboard> createState() => _SuperAdminDashboardState();
}

class _SuperAdminDashboardState extends State<SuperAdminDashboard> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _shopsList = [];
  
  // Simulation du revenu SaaS (ex: 15 000 FCFA / mois / boutique)
  final double _subscriptionPrice = 15000; 

  @override
  void initState() {
    super.initState();
    _fetchPlatformData();
  }

  Future<void> _fetchPlatformData() async {
    setState(() => _isLoading = true);
    try {
      // On récupère toutes les boutiques enregistrées sur le SaaS
      final response = await Supabase.instance.client
          .from('shops')
          .select()
          .order('created_at', ascending: false);

      if (mounted) {
        setState(() {
          _shopsList = List<Map<String, dynamic>>.from(response);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        AppAlerts.showToast(context, 'Erreur lors du chargement des locataires', isError: true);
        setState(() => _isLoading = false);
      }
    }
  }

  void _deleteShop(String shopId, String shopName) {
    AppAlerts.showConfirmDialog(
      context,
      title: 'Suppression définitive',
      message: 'ATTENTION : Voulez-vous vraiment supprimer la boutique "$shopName" ?\nToutes ses données (ventes, produits, employés) seront irrémédiablement effacées.',
      isDanger: true,
      confirmLabel: 'Supprimer',
      onConfirm: () async {
        try {
          // La règle ON DELETE CASCADE en SQL va s'occuper de nettoyer toutes les autres tables
          await Supabase.instance.client.from('shops').delete().eq('id', shopId);
          
          if (mounted) {
            AppAlerts.showToast(context, 'Boutique supprimée avec succès.');
            _fetchPlatformData(); // Rafraîchir la liste
          }
        } catch (e) {
          if (mounted) AppAlerts.showToast(context, 'Erreur lors de la suppression', isError: true);
        }
      },
    );
  }

  String _formatDate(String? isoDate) {
    if (isoDate == null) return '-';
    final date = DateTime.parse(isoDate).toLocal();
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final activeShopsCount = _shopsList.length;
    final monthlyRevenue = activeShopsCount * _subscriptionPrice;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Administration Globale (SaaS)', style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 18)),
        backgroundColor: const Color(0xFF1A237E), // Bleu autorité
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _fetchPlatformData,
            tooltip: 'Rafraîchir les données',
          ),
        ],
      ),
      drawer: _buildSuperAdminDrawer(context),
      body: _isLoading 
        ? const Center(child: CircularProgressIndicator(color: Color(0xFF1A237E)))
        : SafeArea(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutCubic,
            builder: (context, v, child) =>
                Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 20 * (1 - v)), child: child)),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Vue d\'ensemble des Revenus et Licences',
                    style: GoogleFonts.inter(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 24),
                  
                  // Grille des statistiques de monétisation
                  LayoutBuilder(
                    builder: (context, constraints) {
                      int crossAxisCount = constraints.maxWidth > 900 ? 4 : (constraints.maxWidth > 600 ? 2 : 1);
                      return GridView.count(
                        crossAxisCount: crossAxisCount,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                        childAspectRatio: 2.5,
                        children: [
                          _buildStatCard('Revenu Mensuel Estimé', '${AppFormatters.formatAmount(monthlyRevenue)} FCFA', Icons.monetization_on_rounded, AppColors.success),
                          _buildStatCard('Boutiques Actives', '$activeShopsCount', Icons.storefront_rounded, AppColors.primary),
                          _buildStatCard('Serveur PostgreSQL', 'En ligne (Francfort)', Icons.dns_rounded, AppColors.info),
                          _buildStatCard('Abonnements Suspendus', '0', Icons.block_rounded, AppColors.error),
                        ],
                      );
                    },
                  ),
                  
                  const SizedBox(height: 40),
                  
                  // Liste des locataires (Boutiques)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.02),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Locataires enregistrés (${_shopsList.length})',
                              style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        
                        if (_shopsList.isEmpty)
                           Padding(
                             padding: const EdgeInsets.all(32.0),
                             child: Center(
                               child: Text('Aucune boutique enregistrée pour le moment.', style: GoogleFonts.inter(color: AppColors.textSecondary)),
                             ),
                           )
                        else
                          LayoutBuilder(
                            builder: (context, constraints) {
                              return SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(minWidth: constraints.maxWidth),
                                  child: DataTable(
                                    headingRowColor: WidgetStateProperty.all(AppColors.surfaceVariant),
                                    headingTextStyle: GoogleFonts.inter(fontWeight: FontWeight.w700, color: AppColors.textSecondary, fontSize: 12),
                                    dataTextStyle: GoogleFonts.inter(fontSize: 13, color: AppColors.textPrimary),
                                    columns: const [
                                      DataColumn(label: Text('NOM DE LA BOUTIQUE')),
                                      DataColumn(label: Text('GÉRANT')),
                                      DataColumn(label: Text('CONTACT')),
                                      DataColumn(label: Text('DATE D\'INSCRIPTION')),
                                      DataColumn(label: Text('ACTIONS')),
                                    ],
                                    rows: _shopsList.map((shop) => _buildShopRow(shop)).toList(),
                                  ),
                                ),
                              );
                            }
                          ),
                      ],
                    ),
                  )
                ],
              ),
            ),
          ),
        ),
    );
  }

  // Ligne de la table des boutiques
  DataRow _buildShopRow(Map<String, dynamic> shop) {
    final shopId = shop['id'] as String;
    final shopName = shop['name'] ?? 'Inconnu';
    final manager = shop['manager_name'] ?? '-';
    final phone = shop['phone'] ?? '-';
    final date = _formatDate(shop['created_at']);

    return DataRow(
      cells: [
        DataCell(Text(shopName, style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: AppColors.primary))),
        DataCell(Text(manager)),
        DataCell(Text(phone)),
        DataCell(Text(date, style: GoogleFonts.inter(color: AppColors.textSecondary))),
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: 'Modifier',
                child: IconButton(
                  icon: const Icon(Icons.edit_rounded, color: AppColors.secondary, size: 18),
                  onPressed: () => AppAlerts.showToast(context, 'Fonction d\'édition à venir'),
                  splashRadius: 20,
                ),
              ),
              Tooltip(
                message: 'Supprimer',
                child: IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error, size: 18),
                  onPressed: () => _deleteShop(shopId, shopName),
                  splashRadius: 20,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // Menu latéral exclusif au Super-Admin
  Widget _buildSuperAdminDrawer(BuildContext context) {
    return Drawer(
      backgroundColor: AppColors.surface,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: const BoxDecoration(color: Color(0xFF1A237E)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const Icon(Icons.admin_panel_settings_rounded, size: 48, color: Colors.white),
                const SizedBox(height: 16),
                Text(
                  'Espace SaaS',
                  style: GoogleFonts.inter(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.dashboard_rounded, color: AppColors.primary),
            title: Text('Tableau de Bord', style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
            onTap: () => Navigator.pop(context),
          ),
          ListTile(
            leading: const Icon(Icons.storefront_rounded, color: AppColors.textSecondary),
            title: Text('Gestion des Locataires', style: GoogleFonts.inter(color: AppColors.textPrimary)),
            onTap: () {},
          ),
          ListTile(
            leading: const Icon(Icons.monetization_on_rounded, color: AppColors.textSecondary),
            title: Text('Facturation & Revenus', style: GoogleFonts.inter(color: AppColors.textPrimary)),
            onTap: () {},
          ),
          ListTile(
            leading: const Icon(Icons.settings_rounded, color: AppColors.textSecondary),
            title: Text('Configuration globale', style: GoogleFonts.inter(color: AppColors.textPrimary)),
            onTap: () {},
          ),
        ],
      ),
    );
  }

  // Carte de statistique réutilisable
  Widget _buildStatCard(String title, String value, IconData icon, Color iconColor) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Text(
                  value,
                  style: GoogleFonts.inter(color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}