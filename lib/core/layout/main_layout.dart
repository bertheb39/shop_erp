import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // Import Supabase ajouté
import '../theme/app_colors.dart';
import '../widgets/app_alerts.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/pos/pos_screen.dart';
import '../../features/inventory/inventory_screen.dart';
import '../../features/accounting/accounting_screen.dart';
import '../../features/staff/staff_screen.dart';
import '../../features/orders/orders_screen.dart';
import '../../features/invoices/invoices_screen.dart';
import '../../features/customers/customers_screen.dart';
import '../../features/suppliers/suppliers_screen.dart';
import '../../features/reports/reports_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/auth/login_screen.dart';

class MainLayout extends StatefulWidget {
  const MainLayout({super.key});

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> {
  int _selectedIndex = 0;
  int _hoveredIndex = -1;

  late final List<Widget> _screens;

  // Variables d'état pour les données réelles
  String _shopName = 'Chargement...';
  String _userName = 'Chargement...';
  String _userRole = '...';
  bool _isLoadingData = true;

  @override
  void initState() {
    super.initState();
    _screens = [
      DashboardScreen(onNavigate: _navigateTo),
      const PosScreen(),
      const InventoryScreen(),
      const AccountingScreen(),
      const StaffScreen(),
      const OrdersScreen(),
      const InvoicesScreen(),
      const CustomersScreen(),
      const SuppliersScreen(),
      const ReportsScreen(),
      const SettingsScreen(),
    ];
    
    // Chargement des données au démarrage du layout
    _fetchUserData();
  }

  Future<void> _fetchUserData() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      // 1. Récupérer les infos de l'utilisateur
      final userData = await Supabase.instance.client
          .from('users')
          .select('full_name, role, shop_id')
          .eq('id', user.id)
          .single();

      // 2. Récupérer le nom de la boutique liée
      final shopData = await Supabase.instance.client
          .from('shops')
          .select('name')
          .eq('id', userData['shop_id'])
          .single();

      if (mounted) {
        setState(() {
          _userName = userData['full_name'] ?? 'Utilisateur';
          _userRole = userData['role'] == 'admin' ? 'Gérant' : userData['role'].toString();
          _shopName = shopData['name'] ?? 'Boutique';
          _isLoadingData = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _userName = 'Erreur profil';
          _shopName = 'Erreur boutique';
          _isLoadingData = false;
        });
      }
    }
  }

  void _navigateTo(int index) {
    setState(() => _selectedIndex = index);
  }

  void _handleLogout() {
    AppAlerts.showConfirmDialog(
      context,
      title: 'Déconnexion',
      message: 'Voulez-vous vraiment quitter votre espace de gestion ?',
      onConfirm: () async {
        // Véritable déconnexion de Supabase
        await Supabase.instance.client.auth.signOut();
        
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width > 800;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Row(
        children: [
          if (isDesktop) _buildSidebar(),
          Expanded(
            child: IndexedStack(
              index: _selectedIndex,
              children: _screens,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar() {
    return Container(
      width: 260,
      color: AppColors.sidebarBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSidebarHeader(),
          const SizedBox(height: 8),
          _buildSectionLabel('MENU PRINCIPAL'),
          const SizedBox(height: 4),
          _buildNavItem(0, 'Tableau de Bord', Icons.dashboard_rounded),
          _buildNavItem(1, 'Caisse', Icons.point_of_sale_rounded),
          _buildNavItem(2, 'Inventaire & Stocks', Icons.inventory_2_rounded),
          _buildNavItem(3, 'Comptabilité', Icons.account_balance_wallet_rounded),
          _buildNavItem(4, 'Équipe & RH', Icons.people_rounded),
          _buildNavItem(5, 'Commandes', Icons.shopping_bag_rounded),
          _buildNavItem(6, 'Factures', Icons.receipt_long_rounded),
          _buildNavItem(7, 'Clients & CRM', Icons.people_alt_rounded),
          _buildNavItem(8, 'Fournisseurs', Icons.local_shipping_rounded),
          _buildNavItem(9, 'Rapports', Icons.bar_chart_rounded),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Divider(color: Colors.white.withOpacity(0.07), height: 1),
          ),
          const SizedBox(height: 8),
          _buildSectionLabel('SYSTÈME'),
          const SizedBox(height: 4),
          _buildNavItem(10, 'Paramètres', Icons.settings_rounded),
          const Spacer(),
          _buildUserFooter(),
        ],
      ),
    );
  }

  Widget _buildSidebarHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primary, Color(0xFF8B5CF6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.storefront_rounded, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ShopERP',
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                _isLoadingData
                  ? const SizedBox(
                      height: 10, 
                      width: 10, 
                      child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2)
                    )
                  : Text(
                      _shopName,
                      style: GoogleFonts.inter(
                        color: const Color(0xFF475569),
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      child: Text(
        label,
        style: GoogleFonts.inter(
          color: const Color(0xFF475569),
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, String label, IconData icon, {int? badge}) {
    final isSelected = _selectedIndex == index;
    final isHovered = _hoveredIndex == index;

    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredIndex = index),
      onExit: (_) => setState(() => _hoveredIndex = -1),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => _selectedIndex = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.primary.withOpacity(0.15)
                : isHovered
                    ? Colors.white.withOpacity(0.05)
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border(
              left: BorderSide(
                color: isSelected ? AppColors.primary : Colors.transparent,
                width: 2.5,
              ),
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 19,
                color: isSelected ? AppColors.primary : const Color(0xFF64748B),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: GoogleFonts.inter(
                    color: isSelected ? Colors.white : const Color(0xFF94A3B8),
                    fontSize: 13.5,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (badge != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.error,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$badge',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUserFooter() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Colors.white.withOpacity(0.07), width: 1),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primary, Color(0xFF8B5CF6)],
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: _isLoadingData 
                ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : Text(
                    _userName.isNotEmpty ? _userName[0].toUpperCase() : 'U',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _userName,
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  _userRole,
                  style: GoogleFonts.inter(
                    color: const Color(0xFF475569),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: _handleLogout,
              child: Tooltip(
                message: 'Déconnexion',
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.logout_rounded,
                    size: 16,
                    color: Color(0xFF64748B),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}