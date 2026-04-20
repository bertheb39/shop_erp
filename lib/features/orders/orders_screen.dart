import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/app_config.dart';
import '../../core/widgets/app_screen_header.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/app_alerts.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _filtered = [];
  bool _isLoading = true;
  String? _shopId;
  String _statusFilter = 'all';
  int? _expandedIndex;

  // ── Status config ────────────────────────────────────────────────────────────
  static const _statusFlow = [
    'pending',
    'confirmed',
    'in_delivery',
    'delivered',
  ];

  static const _statusLabel = {
    'pending': 'En attente',
    'confirmed': 'Confirmée',
    'in_delivery': 'En livraison',
    'delivered': 'Livrée',
    'cancelled': 'Annulée',
    'all': 'Toutes',
  };

  static const _statusColor = {
    'pending': AppColors.warning,
    'confirmed': AppColors.info,
    'in_delivery': Color(0xFF8B5CF6),
    'delivered': AppColors.success,
    'cancelled': AppColors.error,
  };

  static const _statusBg = {
    'pending': AppColors.warningLight,
    'confirmed': AppColors.infoLight,
    'in_delivery': Color(0xFFEDE9FE),
    'delivered': AppColors.successLight,
    'cancelled': AppColors.errorLight,
  };

  @override
  void initState() {
    super.initState();
    _fetchOrders();
  }

  Future<void> _fetchOrders() async {
    setState(() => _isLoading = true);
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;
      final userData =
          await client.from('users').select('shop_id').eq('id', user.id).single();
      _shopId = userData['shop_id'];

      final data = await client
          .from('orders')
          .select('*, order_items(*)')
          .eq('shop_id', _shopId!)
          .order('created_at', ascending: false);

      if (mounted) {
        setState(() {
          _orders = List<Map<String, dynamic>>.from(data);
          _applyFilter();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _applyFilter() {
    if (_statusFilter == 'all') {
      _filtered = List.from(_orders);
    } else {
      _filtered = _orders
          .where((o) => o['status'] == _statusFilter)
          .toList();
    }
  }

  // ── Stats ─────────────────────────────────────────────────────────────────────
  int _countByStatus(String s) =>
      _orders.where((o) => o['status'] == s).length;

  double get _totalValue =>
      _orders.fold(0.0, (sum, o) => sum + ((o['total_amount'] ?? 0) as num).toDouble());

  // ── Supabase actions ──────────────────────────────────────────────────────────
  Future<void> _updateStatus(String orderId, String newStatus) async {
    try {
      await Supabase.instance.client
          .from('orders')
          .update({'status': newStatus})
          .eq('id', orderId);
      _fetchOrders();
    } catch (_) {
      if (mounted) {
        AppAlerts.showToast(context, 'Erreur lors de la mise à jour.', isError: true);
      }
    }
  }

  Future<void> _deleteOrder(String orderId) async {
    AppAlerts.showConfirmDialog(
      context,
      title: 'Supprimer la commande',
      message: 'Cette commande et ses lignes seront définitivement supprimées.',
      isDanger: true,
      onConfirm: () async {
        await Supabase.instance.client
            .from('order_items')
            .delete()
            .eq('order_id', orderId);
        await Supabase.instance.client
            .from('orders')
            .delete()
            .eq('id', orderId);
        _fetchOrders();
      },
    );
  }

  // ── New order dialog ──────────────────────────────────────────────────────────
  void _showNewOrderDialog() {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    DateTime? deliveryDate;

    final items = <Map<String, dynamic>>[
      _newItemRow(),
    ];
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDs) => Dialog(
          backgroundColor: AppColors.surface,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620, maxHeight: 700),
            child: Column(
              children: [
                // ── Dialog header ──────────────────────────────────────────
                Container(
                  padding: const EdgeInsets.fromLTRB(22, 20, 16, 16),
                  decoration: const BoxDecoration(
                    border: Border(
                        bottom: BorderSide(color: AppColors.border)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(9)),
                        child: const Icon(Icons.add_shopping_cart_rounded,
                            color: Color(0xFF16A34A), size: 19),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Nouvelle Commande',
                        style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close_rounded,
                            color: AppColors.textSecondary),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),

                // ── Scrollable content ─────────────────────────────────────
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Customer
                        _sectionLabel('Client'),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                                child: _dlgField(
                                    nameCtrl, 'Nom du client *',
                                    Icons.person_rounded)),
                            const SizedBox(width: 12),
                            Expanded(
                                child: _dlgField(
                                    phoneCtrl, 'Téléphone',
                                    Icons.phone_rounded,
                                    type: TextInputType.phone)),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Delivery date
                        Row(
                          children: [
                            _sectionLabel('Date de livraison souhaitée'),
                            const SizedBox(width: 12),
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                onTap: () async {
                                  final picked = await showDatePicker(
                                    context: ctx,
                                    initialDate: DateTime.now()
                                        .add(const Duration(days: 3)),
                                    firstDate: DateTime.now(),
                                    lastDate: DateTime.now()
                                        .add(const Duration(days: 365)),
                                  );
                                  if (picked != null) {
                                    setDs(() => deliveryDate = picked);
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: deliveryDate != null
                                        ? AppColors.primaryLight
                                        : AppColors.surfaceVariant,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                        color: deliveryDate != null
                                            ? AppColors.primary
                                            : AppColors.border),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.calendar_today_rounded,
                                          size: 14,
                                          color: deliveryDate != null
                                              ? AppColors.primary
                                              : AppColors.textSecondary),
                                      const SizedBox(width: 6),
                                      Text(
                                        deliveryDate != null
                                            ? '${deliveryDate!.day.toString().padLeft(2, '0')}/${deliveryDate!.month.toString().padLeft(2, '0')}/${deliveryDate!.year}'
                                            : 'Sélectionner',
                                        style: GoogleFonts.inter(
                                          fontSize: 12,
                                          color: deliveryDate != null
                                              ? AppColors.primary
                                              : AppColors.textSecondary,
                                          fontWeight: deliveryDate != null
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Items
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _sectionLabel('Lignes de commande'),
                            TextButton.icon(
                              onPressed: () =>
                                  setDs(() => items.add(_newItemRow())),
                              icon: const Icon(Icons.add_rounded, size: 16),
                              label: Text('Ajouter une ligne',
                                  style: GoogleFonts.inter(fontSize: 12)),
                              style: TextButton.styleFrom(
                                  foregroundColor: AppColors.primary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Items header
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: AppColors.sidebarBg,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                  flex: 5,
                                  child: Text('Désignation',
                                      style: GoogleFonts.inter(
                                          fontSize: 11,
                                          color: const Color(0xFF94A3B8),
                                          fontWeight: FontWeight.w600))),
                              SizedBox(
                                  width: 60,
                                  child: Text('Qté',
                                      style: GoogleFonts.inter(
                                          fontSize: 11,
                                          color: const Color(0xFF94A3B8),
                                          fontWeight: FontWeight.w600),
                                      textAlign: TextAlign.center)),
                              SizedBox(
                                  width: 100,
                                  child: Text('Prix unit.',
                                      style: GoogleFonts.inter(
                                          fontSize: 11,
                                          color: const Color(0xFF94A3B8),
                                          fontWeight: FontWeight.w600),
                                      textAlign: TextAlign.center)),
                              const SizedBox(width: 32),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),

                        // Item rows
                        ...items.asMap().entries.map((e) {
                          final i = e.key;
                          final item = e.value;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: TextField(
                                    controller: item['descCtrl']
                                        as TextEditingController,
                                    onChanged: (v) => item['description'] = v,
                                    style: GoogleFonts.inter(
                                        fontSize: 13,
                                        color: AppColors.textPrimary),
                                    decoration: _itemFieldDeco(
                                        'Description...'),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                SizedBox(
                                  width: 60,
                                  child: TextField(
                                    controller: item['qtyCtrl']
                                        as TextEditingController,
                                    keyboardType: TextInputType.number,
                                    textAlign: TextAlign.center,
                                    onChanged: (v) {
                                      item['quantity'] =
                                          int.tryParse(v) ?? 1;
                                      _recalcItemTotal(item, setDs);
                                    },
                                    style: GoogleFonts.inter(
                                        fontSize: 13,
                                        color: AppColors.textPrimary),
                                    decoration: _itemFieldDeco('1'),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                SizedBox(
                                  width: 100,
                                  child: TextField(
                                    controller: item['priceCtrl']
                                        as TextEditingController,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    textAlign: TextAlign.center,
                                    onChanged: (v) {
                                      item['unit_price'] =
                                          double.tryParse(v) ?? 0.0;
                                      _recalcItemTotal(item, setDs);
                                    },
                                    style: GoogleFonts.inter(
                                        fontSize: 13,
                                        color: AppColors.textPrimary),
                                    decoration: _itemFieldDeco('Prix'),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                items.length > 1
                                    ? IconButton(
                                        icon: const Icon(
                                            Icons.remove_circle_rounded,
                                            color: AppColors.error,
                                            size: 18),
                                        onPressed: () =>
                                            setDs(() => items.removeAt(i)),
                                        padding: EdgeInsets.zero,
                                        constraints:
                                            const BoxConstraints(
                                                minWidth: 28,
                                                minHeight: 28),
                                      )
                                    : const SizedBox(width: 28),
                              ],
                            ),
                          );
                        }),

                        // Total line
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text('Total commande :',
                                  style: GoogleFonts.inter(
                                      fontSize: 13,
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w600)),
                              const SizedBox(width: 12),
                              Text(
                                '${AppFormatters.formatAmount(_calcTotal(items))} ${AppConfig.currencySymbol}',
                                style: GoogleFonts.inter(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Notes
                        _sectionLabel('Notes internes'),
                        const SizedBox(height: 8),
                        TextField(
                          controller: notesCtrl,
                          maxLines: 2,
                          style: GoogleFonts.inter(
                              fontSize: 13, color: AppColors.textPrimary),
                          decoration: InputDecoration(
                            hintText: 'Remarques, conditions, instructions...',
                            hintStyle: GoogleFonts.inter(
                                color: AppColors.textSecondary, fontSize: 12),
                            filled: true,
                            fillColor: AppColors.background,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide:
                                    const BorderSide(color: AppColors.border)),
                            enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide:
                                    const BorderSide(color: AppColors.border)),
                            contentPadding: const EdgeInsets.all(12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Footer actions ─────────────────────────────────────────
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: AppColors.border)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 12),
                        ),
                        child: Text('Annuler',
                            style: GoogleFonts.inter(
                                color: AppColors.textSecondary)),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF16A34A),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 12),
                        ),
                        onPressed: isSaving
                            ? null
                            : () async {
                                if (nameCtrl.text.trim().isEmpty) return;
                                setDs(() => isSaving = true);
                                try {
                                  final total = _calcTotal(items);
                                  final ref =
                                      'CMD-${DateTime.now().millisecondsSinceEpoch}';
                                  final order = await Supabase.instance.client
                                      .from('orders')
                                      .insert({
                                        'shop_id': _shopId,
                                        'reference': ref,
                                        'customer_name':
                                            nameCtrl.text.trim(),
                                        'customer_phone':
                                            phoneCtrl.text.trim(),
                                        'status': 'pending',
                                        'total_amount': total,
                                        'notes': notesCtrl.text.trim(),
                                        'delivery_date':
                                            deliveryDate?.toIso8601String(),
                                      })
                                      .select()
                                      .single();

                                  final orderId = order['id'];
                                  for (final item in items) {
                                    if ((item['description'] as String)
                                        .trim()
                                        .isEmpty) continue;
                                    final qty = item['quantity'] as int;
                                    final price =
                                        item['unit_price'] as double;
                                    await Supabase.instance.client
                                        .from('order_items')
                                        .insert({
                                      'order_id': orderId,
                                      'description': item['description'],
                                      'quantity': qty,
                                      'unit_price': price,
                                      'subtotal': qty * price,
                                    });
                                  }

                                  if (ctx.mounted) Navigator.pop(ctx);
                                  _fetchOrders();
                                } catch (_) {
                                  setDs(() => isSaving = false);
                                  if (mounted) {
                                    AppAlerts.showToast(context,
                                        'Erreur lors de la création.',
                                        isError: true);
                                  }
                                }
                              },
                        icon: isSaving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.check_rounded, size: 17),
                        label: Text('Enregistrer la commande',
                            style: GoogleFonts.inter(
                                fontWeight: FontWeight.w600)),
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

  Map<String, dynamic> _newItemRow() => {
        'description': '',
        'quantity': 1,
        'unit_price': 0.0,
        'descCtrl': TextEditingController(),
        'qtyCtrl': TextEditingController(text: '1'),
        'priceCtrl': TextEditingController(text: '0'),
      };

  void _recalcItemTotal(Map<String, dynamic> item, StateSetter setDs) {
    setDs(() {
      item['subtotal'] =
          (item['quantity'] as int) * (item['unit_price'] as double);
    });
  }

  double _calcTotal(List<Map<String, dynamic>> items) => items.fold(
      0.0,
      (sum, item) =>
          sum +
          (item['quantity'] as int) * (item['unit_price'] as double));

  // ── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final pending = _countByStatus('pending');
    final confirmed = _countByStatus('confirmed');
    final delivered = _countByStatus('delivered');

    return Column(
      children: [
        AppScreenHeader(
          icon: Icons.shopping_bag_rounded,
          title: 'Commandes',
          subtitle:
              '${_orders.length} commande${_orders.length > 1 ? 's' : ''} au total',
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
              onPressed: _showNewOrderDialog,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text('Nouvelle Commande',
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
                      // ── KPIs ──────────────────────────────────────────────
                      FadeSlideIn(
                        child: Row(
                          children: [
                            _kpiCard('Total Commandes',
                                _orders.length.toDouble(),
                                Icons.shopping_bag_rounded,
                                const Color(0xFF16A34A),
                                const Color(0xFFF0FDF4)),
                            const SizedBox(width: 16),
                            _kpiCard('En attente', pending.toDouble(),
                                Icons.hourglass_empty_rounded,
                                AppColors.warning,
                                AppColors.warningLight),
                            const SizedBox(width: 16),
                            _kpiCard('Confirmées', confirmed.toDouble(),
                                Icons.verified_rounded,
                                AppColors.info,
                                AppColors.infoLight),
                            const SizedBox(width: 16),
                            _kpiCard('Livrées', delivered.toDouble(),
                                Icons.local_shipping_rounded,
                                AppColors.success,
                                AppColors.successLight),
                            const SizedBox(width: 16),
                            _kpiCard('Valeur totale', _totalValue,
                                Icons.payments_rounded,
                                AppColors.primary,
                                AppColors.primaryLight,
                                suffix: AppConfig.currencySymbol),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // ── Status filter ──────────────────────────────────────
                      FadeSlideIn(
                        delayMs: 80,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              'all',
                              'pending',
                              'confirmed',
                              'in_delivery',
                              'delivered',
                              'cancelled',
                            ].map((s) {
                              final sel = _statusFilter == s;
                              final color = s == 'all'
                                  ? AppColors.primary
                                  : _statusColor[s]!;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  child: FilterChip(
                                    label: Text(
                                      _statusLabel[s]!,
                                      style: GoogleFonts.inter(
                                          fontSize: 12,
                                          fontWeight: sel
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                          color: sel ? Colors.white : color),
                                    ),
                                    selected: sel,
                                    onSelected: (_) => setState(() {
                                      _statusFilter = s;
                                      _applyFilter();
                                    }),
                                    selectedColor: color,
                                    backgroundColor: AppColors.surface,
                                    side: BorderSide(
                                        color:
                                            sel ? color : AppColors.border),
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
                      ),
                      const SizedBox(height: 16),

                      // ── Orders list ────────────────────────────────────────
                      if (_filtered.isEmpty)
                        FadeSlideIn(
                          delayMs: 140,
                          child: _emptyState(),
                        )
                      else
                        ...List.generate(_filtered.length, (i) {
                          final o = _filtered[i];
                          final status = o['status'] as String? ?? 'pending';
                          final sColor = _statusColor[status] ?? AppColors.textSecondary;
                          final sBg = _statusBg[status] ?? AppColors.surfaceVariant;
                          final items = (o['order_items'] as List?) ?? [];
                          final total = ((o['total_amount'] ?? 0) as num).toDouble();
                          final isExpanded = _expandedIndex == i;
                          final delDate = o['delivery_date'];

                          return FadeSlideIn(
                            key: ValueKey(o['id']),
                            delayMs: 150 + (i * 50).clamp(0, 500),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: isExpanded
                                        ? AppColors.primary.withOpacity(0.4)
                                        : AppColors.border),
                              ),
                              child: Column(
                                children: [
                                  // ── Card header ─────────────────────────
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => setState(() =>
                                        _expandedIndex =
                                            isExpanded ? null : i),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 18, vertical: 14),
                                      child: Row(
                                        children: [
                                          // Icon
                                          Container(
                                            width: 42,
                                            height: 42,
                                            decoration: BoxDecoration(
                                                color: sBg,
                                                borderRadius:
                                                    BorderRadius.circular(10)),
                                            child: Icon(
                                                Icons.shopping_bag_rounded,
                                                color: sColor,
                                                size: 20),
                                          ),
                                          const SizedBox(width: 14),

                                          // Ref + customer
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  o['reference'] ?? '',
                                                  style: GoogleFonts.inter(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: AppColors
                                                          .textPrimary),
                                                ),
                                                const SizedBox(height: 3),
                                                Row(
                                                  children: [
                                                    const Icon(
                                                        Icons.person_rounded,
                                                        size: 12,
                                                        color: AppColors
                                                            .textSecondary),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      o['customer_name'] ??
                                                          '',
                                                      style: GoogleFonts.inter(
                                                          fontSize: 12,
                                                          color: AppColors
                                                              .textSecondary),
                                                    ),
                                                    if (delDate != null) ...[
                                                      const SizedBox(width: 10),
                                                      const Icon(
                                                          Icons.event_rounded,
                                                          size: 12,
                                                          color: AppColors
                                                              .textSecondary),
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        _fmtDate(delDate),
                                                        style: GoogleFonts.inter(
                                                            fontSize: 12,
                                                            color: AppColors
                                                                .textSecondary),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),

                                          // Status badge
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 9, vertical: 4),
                                            decoration: BoxDecoration(
                                                color: sBg,
                                                borderRadius:
                                                    BorderRadius.circular(7)),
                                            child: Text(
                                              _statusLabel[status] ?? status,
                                              style: TextStyle(
                                                  color: sColor,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600),
                                            ),
                                          ),
                                          const SizedBox(width: 14),

                                          // Total
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: [
                                              Text(
                                                '${AppFormatters.formatAmount(total)} FCFA',
                                                style: GoogleFonts.inter(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        AppColors.textPrimary),
                                              ),
                                              Text(
                                                '${items.length} article${items.length > 1 ? 's' : ''}',
                                                style: GoogleFonts.inter(
                                                    fontSize: 11,
                                                    color: AppColors
                                                        .textSecondary),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(width: 12),

                                          // Expand arrow
                                          AnimatedRotation(
                                            turns: isExpanded ? 0.5 : 0,
                                            duration: const Duration(
                                                milliseconds: 200),
                                            child: const Icon(
                                                Icons.keyboard_arrow_down_rounded,
                                                color:
                                                    AppColors.textSecondary),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),

                                  // ── Expanded section ────────────────────
                                  AnimatedCrossFade(
                                    firstChild: const SizedBox.shrink(),
                                    secondChild: Container(
                                      decoration: const BoxDecoration(
                                        border: Border(
                                            top: BorderSide(
                                                color: AppColors.border)),
                                      ),
                                      child: Column(
                                        children: [
                                          // Items
                                          if (items.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.all(16),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text('Lignes de commande',
                                                      style: GoogleFonts.inter(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: AppColors
                                                              .textSecondary)),
                                                  const SizedBox(height: 8),
                                                  ...items.map((item) =>
                                                      _orderItemRow(item)),
                                                ],
                                              ),
                                            ),

                                          // Status actions + delete
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 16, vertical: 12),
                                            decoration: const BoxDecoration(
                                              color: AppColors.surfaceVariant,
                                              borderRadius: BorderRadius.only(
                                                  bottomLeft:
                                                      Radius.circular(12),
                                                  bottomRight:
                                                      Radius.circular(12)),
                                            ),
                                            child: Row(
                                              children: [
                                                // Pipeline buttons
                                                if (status != 'delivered' &&
                                                    status != 'cancelled') ...[
                                                  Text('Avancer :',
                                                      style: GoogleFonts.inter(
                                                          fontSize: 12,
                                                          color: AppColors
                                                              .textSecondary)),
                                                  const SizedBox(width: 8),
                                                  ...(_nextStatuses(status)
                                                      .map((ns) => Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .only(
                                                                    right: 6),
                                                            child: _statusBtn(
                                                              _statusLabel[ns]!,
                                                              _statusColor[ns]!,
                                                              () => _updateStatus(
                                                                  o['id']
                                                                      .toString(),
                                                                  ns),
                                                            ),
                                                          ))),
                                                  const SizedBox(width: 4),
                                                  _statusBtn(
                                                    'Annuler',
                                                    AppColors.error,
                                                    () => _updateStatus(
                                                        o['id'].toString(),
                                                        'cancelled'),
                                                    outlined: true,
                                                  ),
                                                ],
                                                const Spacer(),
                                                _iconBtn(
                                                    Icons.delete_outlined,
                                                    AppColors.error,
                                                    () => _deleteOrder(
                                                        o['id'].toString())),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    crossFadeState: isExpanded
                                        ? CrossFadeState.showSecond
                                        : CrossFadeState.showFirst,
                                    duration:
                                        const Duration(milliseconds: 200),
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

  // ── Helper widgets ────────────────────────────────────────────────────────────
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
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration:
                  BoxDecoration(color: bg, borderRadius: BorderRadius.circular(9)),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedCounter(
                    value: value,
                    suffix: suffix,
                    style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary),
                  ),
                  Text(label,
                      style: GoogleFonts.inter(
                          fontSize: 10, color: AppColors.textSecondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _orderItemRow(Map<String, dynamic> item) {
    final qty = ((item['quantity'] ?? 1) as num).toInt();
    final price = ((item['unit_price'] ?? 0) as num).toDouble();
    final sub = ((item['subtotal'] ?? qty * price) as num).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(item['description']?.toString() ?? '',
                style: GoogleFonts.inter(
                    fontSize: 13, color: AppColors.textPrimary)),
          ),
          Text('$qty ×',
              style: GoogleFonts.inter(
                  fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(width: 8),
          Text('${AppFormatters.formatAmount(price)} FCFA',
              style: GoogleFonts.inter(
                  fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(width: 16),
          Text('${AppFormatters.formatAmount(sub)} FCFA',
              style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary)),
        ],
      ),
    );
  }

  Widget _statusBtn(String label, Color color, VoidCallback onTap,
      {bool outlined = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: outlined ? Colors.transparent : color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
              color: outlined ? color.withOpacity(0.5) : Colors.transparent),
        ),
        child: Text(label,
            style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600)),
      ),
    );
  }

  Widget _iconBtn(IconData icon, Color color, VoidCallback onTap) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
              color: color.withOpacity(0.08),
              borderRadius: BorderRadius.circular(7)),
          child: Icon(icon, color: color, size: 15),
        ),
      ),
    );
  }

  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 60),
        child: Column(
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(Icons.shopping_bag_outlined,
                  size: 40, color: Color(0xFF16A34A)),
            ),
            const SizedBox(height: 20),
            Text(
              _statusFilter == 'all'
                  ? 'Aucune commande enregistrée'
                  : 'Aucune commande "${_statusLabel[_statusFilter]}"',
              style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary),
            ),
            const SizedBox(height: 6),
            Text(
              'Créez votre première commande client.',
              style: GoogleFonts.inter(
                  fontSize: 13, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String label) => Text(
        label,
        style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary),
      );

  Widget _dlgField(
    TextEditingController ctrl,
    String label,
    IconData icon, {
    TextInputType? type,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: type,
      style: GoogleFonts.inter(fontSize: 13, color: AppColors.textPrimary),
      decoration: InputDecoration(
        labelText: label,
        labelStyle:
            GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary),
        prefixIcon: Icon(icon, size: 17, color: AppColors.textSecondary),
        filled: true,
        fillColor: AppColors.background,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: AppColors.border)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: AppColors.border)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      ),
    );
  }

  InputDecoration _itemFieldDeco(String hint) => InputDecoration(
        hintText: hint,
        hintStyle:
            GoogleFonts.inter(color: AppColors.textDisabled, fontSize: 12),
        filled: true,
        fillColor: AppColors.background,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(7),
            borderSide: const BorderSide(color: AppColors.border)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(7),
            borderSide: const BorderSide(color: AppColors.border)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(7),
            borderSide:
                const BorderSide(color: AppColors.primary, width: 1.5)),
      );

  List<String> _nextStatuses(String current) {
    final idx = _statusFlow.indexOf(current);
    if (idx == -1 || idx >= _statusFlow.length - 1) return [];
    return [_statusFlow[idx + 1]];
  }

  String _fmtDate(dynamic raw) {
    try {
      final d = DateTime.parse(raw.toString()).toLocal();
      return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    } catch (_) {
      return raw.toString();
    }
  }
}
