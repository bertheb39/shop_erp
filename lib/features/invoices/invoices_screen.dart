import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/app_config.dart';
import '../../core/widgets/app_screen_header.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/app_alerts.dart';
import '../../core/widgets/pdf_preview_page.dart';
import '../../core/services/pdf_service.dart';

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;

  List<Map<String, dynamic>> _invoices = [];
  bool _isLoading = true;
  String? _shopId;
  Map<String, dynamic> _shopInfo = {};

  static const _types = ['proforma', 'devis', 'definitive', 'delivery'];
  static const _typeLabel = {
    'proforma': 'Proforma',
    'devis': 'Devis',
    'definitive': 'Définitive',
    'delivery': 'Bon de livraison',
  };
  static const _typeIcon = {
    'proforma': Icons.request_quote_rounded,
    'devis': Icons.description_rounded,
    'definitive': Icons.receipt_long_rounded,
    'delivery': Icons.local_shipping_rounded,
  };
  static const _typeColor = {
    'proforma': Color(0xFF8B5CF6),
    'devis': AppColors.warning,
    'definitive': AppColors.success,
    'delivery': Color(0xFF0EA5E9),
  };
  static const _typeBg = {
    'proforma': Color(0xFFEDE9FE),
    'devis': AppColors.warningLight,
    'definitive': AppColors.successLight,
    'delivery': Color(0xFFE0F2FE),
  };

  static const _statusLabel = {
    'draft': 'Brouillon',
    'sent': 'Envoyée',
    'paid': 'Payée',
    'cancelled': 'Annulée',
  };
  static const _statusColor = {
    'draft': AppColors.textSecondary,
    'sent': AppColors.info,
    'paid': AppColors.success,
    'cancelled': AppColors.error,
  };

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 4, vsync: this);
    _tab.addListener(() => setState(() {}));
    _fetchInvoices();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _fetchInvoices() async {
    setState(() => _isLoading = true);
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;

      final userData =
          await client.from('users').select('shop_id').eq('id', user.id).single();
      _shopId = userData['shop_id'];

      final shopData = await client
          .from('shops')
          .select('name, address, phone, email')
          .eq('id', _shopId!)
          .single();
      _shopInfo = Map<String, dynamic>.from(shopData);

      final data = await client
          .from('invoices')
          .select('*, invoice_items(*)')
          .eq('shop_id', _shopId!)
          .order('created_at', ascending: false);

      if (mounted) {
        setState(() {
          _invoices = List<Map<String, dynamic>>.from(data);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Stats ─────────────────────────────────────────────────────────────────────
  int _countByType(String type) =>
      _invoices.where((inv) => inv['type'] == type).length;

  // ── Open PDF preview ──────────────────────────────────────────────────────────
  void _openPreview(Map<String, dynamic> invoice) async {
    final client = Supabase.instance.client;
    final type = invoice['type'] as String? ?? 'definitive';
    final ref = invoice['reference'] as String? ?? 'document';

    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PdfPreviewPage(
          title: '${_typeLabel[type]} — $ref',
          filename: ref,
          pdfBuilder: () async {
            // Load invoice items
            List<Map<String, dynamic>> items = [];
            try {
              if (invoice['invoice_items'] != null) {
                items = List<Map<String, dynamic>>.from(
                    invoice['invoice_items'] as List);
              } else {
                final itemData = await client
                    .from('invoice_items')
                    .select('*')
                    .eq('invoice_id', invoice['id']);
                items = List<Map<String, dynamic>>.from(itemData);
              }
            } catch (_) {}

            final logoBytes = await PdfService.loadLogoBytes(_shopInfo);
            return PdfService.generateInvoicePdf(
              invoice: invoice,
              items: items,
              shopInfo: _shopInfo,
              logoBytes: logoBytes,
            );
          },
        ),
      ),
    );
  }

  // ── Update invoice status ─────────────────────────────────────────────────────
  Future<void> _updateStatus(String id, String status) async {
    try {
      await Supabase.instance.client
          .from('invoices')
          .update({'status': status})
          .eq('id', id);
      _fetchInvoices();
    } catch (_) {
      if (mounted) {
        AppAlerts.showToast(context, 'Erreur mise à jour.', isError: true);
      }
    }
  }

  void _deleteInvoice(String id) {
    AppAlerts.showConfirmDialog(
      context,
      title: 'Supprimer la facture',
      message: 'Cette facture et ses lignes seront supprimées définitivement.',
      isDanger: true,
      onConfirm: () async {
        await Supabase.instance.client
            .from('invoice_items')
            .delete()
            .eq('invoice_id', id);
        await Supabase.instance.client
            .from('invoices')
            .delete()
            .eq('id', id);
        _fetchInvoices();
      },
    );
  }

  // ── New invoice dialog ────────────────────────────────────────────────────────
  void _showNewInvoiceDialog([String? prefillType]) {
    String type = prefillType ?? _types[_tab.index];
    final customerNameCtrl = TextEditingController();
    final customerPhoneCtrl = TextEditingController();
    final customerAddrCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final taxCtrl = TextEditingController(text: '0');
    DateTime? dueDate;

    final items = <Map<String, dynamic>>[_newItemRow()];
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDs) {
          double subtotal = _calcSubtotal(items);
          double taxRate = double.tryParse(taxCtrl.text) ?? 0;
          double taxAmount = subtotal * taxRate / 100;
          double total = subtotal + taxAmount;

          return Dialog(
            backgroundColor: AppColors.surface,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: 680, maxHeight: 760),
              child: Column(
                children: [
                  // ── Header ──────────────────────────────────────────────
                  Container(
                    padding: const EdgeInsets.fromLTRB(22, 20, 16, 16),
                    decoration: const BoxDecoration(
                        border: Border(
                            bottom: BorderSide(color: AppColors.border))),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                              color: AppColors.primaryLight,
                              borderRadius: BorderRadius.circular(9)),
                          child: const Icon(Icons.receipt_long_rounded,
                              color: AppColors.primary, size: 19),
                        ),
                        const SizedBox(width: 12),
                        Text('Nouveau Document',
                            style: GoogleFonts.inter(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary)),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.close_rounded,
                              color: AppColors.textSecondary),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),

                  // ── Scrollable body ──────────────────────────────────────
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Document type selector
                          _sectionLabel('Type de document'),
                          const SizedBox(height: 8),
                          Row(
                            children: _types.map((t) {
                              final sel = type == t;
                              final c = _typeColor[t]!;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: GestureDetector(
                                  onTap: () => setDs(() => type = t),
                                  child: AnimatedContainer(
                                    duration:
                                        const Duration(milliseconds: 150),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: sel ? c : AppColors.surface,
                                      borderRadius:
                                          BorderRadius.circular(8),
                                      border: Border.all(
                                          color:
                                              sel ? c : AppColors.border),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(_typeIcon[t],
                                            size: 15,
                                            color: sel
                                                ? Colors.white
                                                : c),
                                        const SizedBox(width: 6),
                                        Text(_typeLabel[t]!,
                                            style: GoogleFonts.inter(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: sel
                                                  ? Colors.white
                                                  : c,
                                            )),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 20),

                          // Client info
                          _sectionLabel('Informations client'),
                          const SizedBox(height: 8),
                          _dlgField(customerNameCtrl, 'Nom du client *',
                              Icons.person_rounded),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                  child: _dlgField(
                                      customerPhoneCtrl, 'Téléphone',
                                      Icons.phone_rounded,
                                      type: TextInputType.phone)),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: _dlgField(
                                      customerAddrCtrl, 'Adresse',
                                      Icons.location_on_rounded)),
                            ],
                          ),
                          const SizedBox(height: 20),

                          // Due date
                          _sectionLabel('Date d\'échéance'),
                          const SizedBox(height: 8),
                          _datePicker(
                            dueDate,
                            (d) => setDs(() => dueDate = d),
                            () => setDs(() => dueDate = null),
                            ctx,
                          ),
                          const SizedBox(height: 20),

                          // Items
                          Row(
                            mainAxisAlignment:
                                MainAxisAlignment.spaceBetween,
                            children: [
                              _sectionLabel('Lignes'),
                              TextButton.icon(
                                onPressed: () => setDs(() {
                                  items.add(_newItemRow());
                                }),
                                icon: const Icon(Icons.add_rounded,
                                    size: 15),
                                label: Text('Ajouter',
                                    style:
                                        GoogleFonts.inter(fontSize: 12)),
                                style: TextButton.styleFrom(
                                    foregroundColor: AppColors.primary),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),

                          // Items table header
                          _itemsHeader(),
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
                                      onChanged: (v) {
                                        item['description'] = v;
                                        setDs(() {});
                                      },
                                      style: GoogleFonts.inter(
                                          fontSize: 13,
                                          color: AppColors.textPrimary),
                                      decoration:
                                          _itemDeco('Désignation...'),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  SizedBox(
                                    width: 55,
                                    child: TextField(
                                      controller: item['qtyCtrl']
                                          as TextEditingController,
                                      keyboardType:
                                          TextInputType.number,
                                      textAlign: TextAlign.center,
                                      onChanged: (v) {
                                        item['quantity'] =
                                            int.tryParse(v) ?? 1;
                                        setDs(() {});
                                      },
                                      style: GoogleFonts.inter(
                                          fontSize: 13,
                                          color: AppColors.textPrimary),
                                      decoration: _itemDeco('1'),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  SizedBox(
                                    width: 110,
                                    child: TextField(
                                      controller: item['priceCtrl']
                                          as TextEditingController,
                                      keyboardType: const TextInputType
                                          .numberWithOptions(decimal: true),
                                      textAlign: TextAlign.center,
                                      onChanged: (v) {
                                        item['unit_price'] =
                                            double.tryParse(v) ?? 0.0;
                                        setDs(() {});
                                      },
                                      style: GoogleFonts.inter(
                                          fontSize: 13,
                                          color: AppColors.textPrimary),
                                      decoration: _itemDeco('Prix'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  // Subtotal display
                                  SizedBox(
                                    width: 90,
                                    child: Text(
                                      AppFormatters.formatAmount(
                                          (item['quantity'] as int) *
                                              (item['unit_price'] as double)),
                                      style: GoogleFonts.inter(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textPrimary),
                                      textAlign: TextAlign.right,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  items.length > 1
                                      ? IconButton(
                                          icon: const Icon(
                                              Icons.remove_circle_rounded,
                                              color: AppColors.error,
                                              size: 17),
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

                          const SizedBox(height: 12),

                          // TVA + totals
                          Row(
                            children: [
                              const Spacer(),
                              SizedBox(
                                width: 280,
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        Text('TVA (%)',
                                            style: GoogleFonts.inter(
                                                fontSize: 12,
                                                color: AppColors
                                                    .textSecondary)),
                                        const Spacer(),
                                        SizedBox(
                                          width: 80,
                                          child: TextField(
                                            controller: taxCtrl,
                                            keyboardType:
                                                const TextInputType
                                                    .numberWithOptions(
                                                    decimal: true),
                                            textAlign: TextAlign.center,
                                            onChanged: (_) =>
                                                setDs(() {}),
                                            style: GoogleFonts.inter(
                                                fontSize: 13,
                                                color: AppColors.textPrimary),
                                            decoration: _itemDeco('0'),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    _totalLine('Sous-total HT',
                                        '${AppFormatters.formatAmount(subtotal)} FCFA',
                                        false),
                                    _totalLine(
                                        'TVA (${taxRate.toStringAsFixed(0)}%)',
                                        '${AppFormatters.formatAmount(taxAmount)} FCFA',
                                        false),
                                    const Divider(color: AppColors.border),
                                    _totalLine('TOTAL TTC',
                                        '${AppFormatters.formatAmount(total)} FCFA',
                                        true),
                                  ],
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 16),
                          // Notes
                          _sectionLabel('Notes'),
                          const SizedBox(height: 8),
                          TextField(
                            controller: notesCtrl,
                            maxLines: 2,
                            style: GoogleFonts.inter(
                                fontSize: 13,
                                color: AppColors.textPrimary),
                            decoration: InputDecoration(
                              hintText:
                                  'Conditions, remarques, informations complémentaires...',
                              hintStyle: GoogleFonts.inter(
                                  color: AppColors.textSecondary,
                                  fontSize: 12),
                              filled: true,
                              fillColor: AppColors.background,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: const BorderSide(
                                      color: AppColors.border)),
                              enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: const BorderSide(
                                      color: AppColors.border)),
                              contentPadding: const EdgeInsets.all(12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ── Footer ──────────────────────────────────────────────
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 22, vertical: 16),
                    decoration: const BoxDecoration(
                        border: Border(
                            top: BorderSide(color: AppColors.border))),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: OutlinedButton.styleFrom(
                            side:
                                const BorderSide(color: AppColors.border),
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
                            backgroundColor: AppColors.primary,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 12),
                          ),
                          onPressed: isSaving
                              ? null
                              : () async {
                                  if (customerNameCtrl.text
                                      .trim()
                                      .isEmpty) return;
                                  setDs(() => isSaving = true);
                                  try {
                                    final sub = _calcSubtotal(items);
                                    final tRate =
                                        double.tryParse(taxCtrl.text) ??
                                            0;
                                    final tAmt = sub * tRate / 100;
                                    final tot = sub + tAmt;
                                    final prefix = {
                                      'proforma': 'PRO',
                                      'devis': 'DEV',
                                      'definitive': 'FAC',
                                      'delivery': 'BL',
                                    }[type] ?? 'FAC';
                                    final ref =
                                        '$prefix-${DateTime.now().millisecondsSinceEpoch}';

                                    final inv = await Supabase
                                        .instance.client
                                        .from('invoices')
                                        .insert({
                                          'shop_id': _shopId,
                                          'reference': ref,
                                          'type': type,
                                          'status': 'draft',
                                          'customer_name':
                                              customerNameCtrl.text.trim(),
                                          'customer_phone':
                                              customerPhoneCtrl.text
                                                  .trim(),
                                          'customer_address':
                                              customerAddrCtrl.text.trim(),
                                          'subtotal': sub,
                                          'tax_rate': tRate,
                                          'tax_amount': tAmt,
                                          'total': tot,
                                          'notes': notesCtrl.text.trim(),
                                          'invoice_date':
                                              DateTime.now().toIso8601String(),
                                          'due_date':
                                              dueDate?.toIso8601String(),
                                        })
                                        .select()
                                        .single();

                                    final invId = inv['id'];
                                    for (final item in items) {
                                      if ((item['description'] as String)
                                          .trim()
                                          .isEmpty) continue;
                                      final qty = item['quantity'] as int;
                                      final price =
                                          item['unit_price'] as double;
                                      await Supabase.instance.client
                                          .from('invoice_items')
                                          .insert({
                                        'invoice_id': invId,
                                        'description':
                                            item['description'],
                                        'quantity': qty,
                                        'unit_price': price,
                                        'subtotal': qty * price,
                                      });
                                    }

                                    if (ctx.mounted) Navigator.pop(ctx);
                                    _fetchInvoices();
                                    // Optionally open PDF preview
                                  } catch (e) {
                                    setDs(() => isSaving = false);
                                    if (mounted) {
                                      AppAlerts.showToast(
                                          context,
                                          'Erreur: ${e.toString().split(']').last.trim()}',
                                          isError: true);
                                    }
                                  }
                                },
                          icon: isSaving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2))
                              : const Icon(Icons.check_rounded, size: 17),
                          label: Text('Créer le document',
                              style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w600)),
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

  // ── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppScreenHeader(
          icon: Icons.receipt_long_rounded,
          title: 'Factures & Documents',
          subtitle:
              '${_invoices.length} document${_invoices.length > 1 ? 's' : ''} au total',
          iconColor: AppColors.primary,
          iconBgColor: AppColors.primaryLight,
          actions: [
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
              onPressed: () => _showNewInvoiceDialog(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text('Nouveau Document',
                  style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600, fontSize: 13)),
            ),
          ],
        ),
        // ── TabBar ──────────────────────────────────────────────────────────
        Container(
          color: AppColors.surface,
          child: Column(
            children: [
              TabBar(
                controller: _tab,
                labelStyle: GoogleFonts.inter(
                    fontWeight: FontWeight.w600, fontSize: 13),
                unselectedLabelStyle:
                    GoogleFonts.inter(fontWeight: FontWeight.w400, fontSize: 13),
                labelColor: AppColors.primary,
                unselectedLabelColor: AppColors.textSecondary,
                indicatorColor: AppColors.primary,
                indicatorWeight: 2.5,
                tabs: _types.map((t) {
                  final count = _countByType(t);
                  return Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_typeIcon[t], size: 16),
                        const SizedBox(width: 6),
                        Text(_typeLabel[t]!),
                        if (count > 0) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: _typeColor[t]!.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text('$count',
                                style: TextStyle(
                                    fontSize: 10,
                                    color: _typeColor[t],
                                    fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ],
                    ),
                  );
                }).toList(),
              ),
              const Divider(height: 1, color: AppColors.border),
            ],
          ),
        ),

        // ── Tab content ──────────────────────────────────────────────────────
        Expanded(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.primary))
              : TabBarView(
                  controller: _tab,
                  children: _types.map((type) => _buildTabContent(type)).toList(),
                ),
        ),
      ],
    );
  }

  Widget _buildTabContent(String type) {
    final list = _invoices.where((inv) => inv['type'] == type).toList();
    final tColor = _typeColor[type]!;
    final tBg = _typeBg[type]!;

    if (list.isEmpty) {
      return FadeSlideIn(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 60),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                      color: tBg, borderRadius: BorderRadius.circular(20)),
                  child: Icon(_typeIcon[type], size: 40, color: tColor),
                ),
                const SizedBox(height: 20),
                Text(
                  'Aucun ${_typeLabel[type]}',
                  style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary),
                ),
                const SizedBox(height: 6),
                Text(
                  'Créez votre premier document depuis le bouton ci-dessus.',
                  style: GoogleFonts.inter(
                      fontSize: 13, color: AppColors.textSecondary),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: tColor,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => _showNewInvoiceDialog(type),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: Text('Créer un ${_typeLabel[type]}',
                      style:
                          GoogleFonts.inter(fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: List.generate(list.length, (i) {
          final inv = list[i];
          final status = inv['status'] as String? ?? 'draft';
          final sColor = _statusColor[status] ?? AppColors.textSecondary;
          final total = ((inv['total'] ?? 0) as num).toDouble();
          final createdAt = inv['created_at']?.toString();
          final dueDate = inv['due_date']?.toString();

          return FadeSlideIn(
            key: ValueKey(inv['id']),
            delayMs: 60 + (i * 50).clamp(0, 500),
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
                  // Type icon
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                        color: tBg,
                        borderRadius: BorderRadius.circular(11)),
                    child: Icon(_typeIcon[type], color: tColor, size: 21),
                  ),
                  const SizedBox(width: 14),

                  // Reference + customer
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          inv['reference'] ?? '',
                          style: GoogleFonts.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(Icons.person_rounded,
                                size: 12,
                                color: AppColors.textSecondary),
                            const SizedBox(width: 4),
                            Text(
                              inv['customer_name'] ?? '',
                              style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: AppColors.textSecondary),
                            ),
                            if (createdAt != null) ...[
                              const SizedBox(width: 10),
                              const Icon(Icons.calendar_today_rounded,
                                  size: 11,
                                  color: AppColors.textSecondary),
                              const SizedBox(width: 4),
                              Text(
                                _fmtDate(createdAt),
                                style: GoogleFonts.inter(
                                    fontSize: 12,
                                    color: AppColors.textSecondary),
                              ),
                            ],
                            if (dueDate != null) ...[
                              const SizedBox(width: 10),
                              const Icon(Icons.alarm_rounded,
                                  size: 11,
                                  color: AppColors.warning),
                              const SizedBox(width: 4),
                              Text(
                                _fmtDate(dueDate),
                                style: GoogleFonts.inter(
                                    fontSize: 12,
                                    color: AppColors.warning),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Status badge
                  PopupMenuButton<String>(
                    tooltip: 'Changer le statut',
                    onSelected: (s) =>
                        _updateStatus(inv['id'].toString(), s),
                    itemBuilder: (_) => _statusLabel.entries
                        .map((e) => PopupMenuItem(
                              value: e.key,
                              child: Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: _statusColor[e.key],
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(e.value,
                                      style: GoogleFonts.inter(
                                          fontSize: 13)),
                                ],
                              ),
                            ))
                        .toList(),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: sColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                            color: sColor.withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _statusLabel[status] ?? status,
                            style: TextStyle(
                                color: sColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(width: 4),
                          Icon(Icons.arrow_drop_down_rounded,
                              color: sColor, size: 16),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),

                  // Total
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${AppFormatters.formatAmount(total)} ${AppConfig.currencySymbol}',
                        style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary),
                      ),
                      Text('TTC',
                          style: GoogleFonts.inter(
                              fontSize: 10,
                              color: AppColors.textSecondary)),
                    ],
                  ),
                  const SizedBox(width: 12),

                  // Actions
                  Row(
                    children: [
                      // Print / Preview
                      _iconBtn(Icons.print_rounded, AppColors.primary,
                          () => _openPreview(inv)),
                      const SizedBox(width: 6),
                      // Delete
                      _iconBtn(Icons.delete_outlined, AppColors.error,
                          () => _deleteInvoice(inv['id'].toString())),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────
  Map<String, dynamic> _newItemRow() => {
        'description': '',
        'quantity': 1,
        'unit_price': 0.0,
        'descCtrl': TextEditingController(),
        'qtyCtrl': TextEditingController(text: '1'),
        'priceCtrl': TextEditingController(text: '0'),
      };

  double _calcSubtotal(List<Map<String, dynamic>> items) => items.fold(
      0.0,
      (sum, item) =>
          sum +
          (item['quantity'] as int) * (item['unit_price'] as double));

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

  Widget _itemsHeader() => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.sidebarBg,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          children: [
            Expanded(
                flex: 5,
                child: _hdrText('Désignation')),
            SizedBox(width: 55, child: _hdrText('Qté', center: true)),
            SizedBox(width: 110, child: _hdrText('Prix HT', center: true)),
            SizedBox(width: 90, child: _hdrText('Total', center: true)),
            const SizedBox(width: 28),
          ],
        ),
      );

  Widget _hdrText(String text, {bool center = false}) => Text(
        text,
        style: GoogleFonts.inter(
            fontSize: 11,
            color: const Color(0xFF94A3B8),
            fontWeight: FontWeight.w600),
        textAlign: center ? TextAlign.center : TextAlign.left,
      );

  InputDecoration _itemDeco(String hint) => InputDecoration(
        hintText: hint,
        hintStyle:
            GoogleFonts.inter(color: AppColors.textDisabled, fontSize: 12),
        filled: true,
        fillColor: AppColors.background,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: AppColors.border)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: AppColors.border)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide:
                const BorderSide(color: AppColors.primary, width: 1.5)),
      );

  Widget _totalLine(String label, String value, bool bold) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: GoogleFonts.inter(
                    fontSize: bold ? 13 : 12,
                    fontWeight:
                        bold ? FontWeight.w700 : FontWeight.w400,
                    color: bold
                        ? AppColors.textPrimary
                        : AppColors.textSecondary)),
            Text(value,
                style: GoogleFonts.inter(
                    fontSize: bold ? 14 : 12,
                    fontWeight:
                        bold ? FontWeight.w700 : FontWeight.w500,
                    color: bold
                        ? AppColors.primary
                        : AppColors.textPrimary)),
          ],
        ),
      );

  Widget _datePicker(
    DateTime? date,
    void Function(DateTime) onPick,
    VoidCallback onClear,
    BuildContext ctx,
  ) {
    final hasDate = date != null;
    return InkWell(
      onTap: () async {
        final picked = await showDatePicker(
          context: ctx,
          locale: Localizations.localeOf(ctx),
          initialDate: date ?? DateTime.now().add(const Duration(days: 30)),
          firstDate: DateTime.now(),
          lastDate: DateTime.now().add(const Duration(days: 730)),
        );
        if (picked != null) onPick(picked);
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: hasDate ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.event_rounded,
              size: 17,
              color: hasDate ? AppColors.primary : AppColors.textSecondary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                date != null
                    ? '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}'
                    : 'Sélectionner une date d\'échéance',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: hasDate
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                ),
              ),
            ),
            if (hasDate)
              GestureDetector(
                onTap: onClear,
                child: const Icon(Icons.close_rounded,
                    size: 16, color: AppColors.textSecondary),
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

  String _fmtDate(String? raw) {
    if (raw == null) return '';
    try {
      final d = DateTime.parse(raw).toLocal();
      return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    } catch (_) {
      return raw;
    }
  }
}
