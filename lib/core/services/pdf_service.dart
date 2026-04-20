import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PdfService {
  // ── Brand colors ──────────────────────────────────────────────────────────────
  static final _cPrimary = PdfColor.fromHex('#6366F1');
  static final _cText = PdfColor.fromHex('#0F172A');
  static final _cMuted = PdfColor.fromHex('#64748B');
  static final _cBorder = PdfColor.fromHex('#E2E8F0');
  static final _cBg = PdfColor.fromHex('#F8FAFC');
  static final _cWhite = PdfColors.white;
  static final _cSuccess = PdfColor.fromHex('#10B981');

  // ── Actions d'Impression et Partage ───────────────────────────────────────────
  /// Ouvre la boîte de dialogue d'impression native de l'appareil (Windows, Android, iOS)
  static Future<void> printPdf(Uint8List bytes, String documentName) async {
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => bytes,
      name: documentName,
    );
  }

  /// Ouvre le menu de partage natif (pour envoyer par WhatsApp, Email, etc.)
  static Future<void> sharePdf(Uint8List bytes, String filename) async {
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  // ── Charge le logo depuis Supabase Storage ────────────────────────────────────
  /// Retourne null silencieusement si le logo est absent ou inaccessible.
  static Future<Uint8List?> loadLogoBytes(Map<String, dynamic> shopInfo) async {
    final path = shopInfo['logo_path']?.toString();
    if (path == null || path.isEmpty) return null;
    try {
      return await Supabase.instance.client.storage
          .from('shop-logos')
          .download(path);
    } catch (_) {
      return null;
    }
  }

  // ── Facture / Document PDF ────────────────────────────────────────────────────
  static Future<Uint8List> generateInvoicePdf({
    required Map<String, dynamic> invoice,
    required List<Map<String, dynamic>> items,
    required Map<String, dynamic> shopInfo,
    Uint8List? logoBytes,
  }) async {
    pw.Font regular;
    pw.Font bold;
    pw.Font medium;

    try {
      regular = await PdfGoogleFonts.interRegular();
      bold = await PdfGoogleFonts.interBold();
      medium = await PdfGoogleFonts.interMedium();
    } catch (_) {
      regular = pw.Font.helvetica();
      bold = pw.Font.helveticaBold();
      medium = pw.Font.helveticaBold();
    }

    final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(42),
        build: (ctx) => _buildInvoicePage(ctx, invoice, items, shopInfo, regular, bold, medium, logoBytes),
      ),
    );

    return doc.save();
  }

  // ── Rapport PDF ───────────────────────────────────────────────────────────────
  static Future<Uint8List> generateReportPdf({
    required Map<String, dynamic> reportData,
    required Map<String, dynamic> shopInfo,
    required String periodLabel,
    Uint8List? logoBytes,
  }) async {
    pw.Font regular;
    pw.Font bold;

    try {
      regular = await PdfGoogleFonts.interRegular();
      bold = await PdfGoogleFonts.interBold();
    } catch (_) {
      regular = pw.Font.helvetica();
      bold = pw.Font.helveticaBold();
    }

    final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(42),
        build: (ctx) => _buildReportPage(ctx, reportData, shopInfo, periodLabel, regular, bold, logoBytes),
      ),
    );

    return doc.save();
  }

  // ── Constructeur de page facture ──────────────────────────────────────────────
  static pw.Widget _buildInvoicePage(
    pw.Context ctx,
    Map<String, dynamic> invoice,
    List<Map<String, dynamic>> items,
    Map<String, dynamic> shopInfo,
    pw.Font regular,
    pw.Font bold,
    pw.Font medium,
    Uint8List? logoBytes,
  ) {
    final type = invoice['type'] as String? ?? 'definitive';
    final typeLabel = {
      'proforma': 'FACTURE PROFORMA',
      'devis': 'DEVIS',
      'definitive': 'FACTURE',
      'delivery': 'BON DE LIVRAISON',
    }[type] ?? 'FACTURE';

    final subtotal = ((invoice['subtotal'] ?? 0) as num).toDouble();
    final taxRate = ((invoice['tax_rate'] ?? 0) as num).toDouble();
    final taxAmount = subtotal * taxRate / 100;
    final total = subtotal + taxAmount;

    // ── Champs boutique ──────────────────────────────────────────────────────────
    final shopName = shopInfo['name']?.toString() ?? 'ShopERP';
    final shopAddress = shopInfo['address']?.toString() ?? '';
    final shopPhone = shopInfo['phone']?.toString() ?? '';
    final shopEmail = shopInfo['email']?.toString() ?? '';
    final shopWebsite = shopInfo['website']?.toString() ?? '';
    final shopRccm = shopInfo['rccm']?.toString() ?? '';
    final shopNif = shopInfo['nif']?.toString() ?? '';
    final invoiceConditions = shopInfo['invoice_conditions']?.toString() ?? '';
    final invoiceFooter = shopInfo['invoice_footer']?.toString() ?? '';
    final currency = shopInfo['currency']?.toString() ?? 'FCFA'; // Devise dynamique

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // ── En-tête ──────────────────────────────────────────────────────────
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            // Bloc boutique (logo + infos)
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (logoBytes != null)
                  pw.Container(
                    height: 64,
                    constraints: const pw.BoxConstraints(maxWidth: 160),
                    child: pw.Image(pw.MemoryImage(logoBytes), fit: pw.BoxFit.contain),
                  )
                else
                  pw.Container(
                    width: 46,
                    height: 46,
                    decoration: pw.BoxDecoration(
                      color: _cPrimary,
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
                    ),
                    child: pw.Center(
                      child: pw.Text(
                        shopName.isNotEmpty ? shopName[0].toUpperCase() : 'S',
                        style: pw.TextStyle(font: bold, color: _cWhite, fontSize: 22),
                      ),
                    ),
                  ),
                pw.SizedBox(height: 8),
                pw.Text(shopName, style: pw.TextStyle(font: bold, fontSize: 16, color: _cText)),
                if (shopAddress.isNotEmpty)
                  pw.Text(shopAddress, style: pw.TextStyle(font: regular, fontSize: 10, color: _cMuted)),
                if (shopPhone.isNotEmpty)
                  pw.Text('Tél : $shopPhone', style: pw.TextStyle(font: regular, fontSize: 10, color: _cMuted)),
                if (shopEmail.isNotEmpty)
                  pw.Text(shopEmail, style: pw.TextStyle(font: regular, fontSize: 10, color: _cMuted)),
                if (shopWebsite.isNotEmpty)
                  pw.Text(shopWebsite, style: pw.TextStyle(font: regular, fontSize: 10, color: _cMuted)),
                if (shopRccm.isNotEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 3),
                    child: pw.Text('RCCM : $shopRccm', style: pw.TextStyle(font: regular, fontSize: 9, color: _cMuted)),
                  ),
                if (shopNif.isNotEmpty)
                  pw.Text('NIF : $shopNif', style: pw.TextStyle(font: regular, fontSize: 9, color: _cMuted)),
              ],
            ),

            // Bloc document (type + référence + dates)
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: pw.BoxDecoration(
                    color: _cPrimary,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(7)),
                  ),
                  child: pw.Text(typeLabel, style: pw.TextStyle(font: bold, color: _cWhite, fontSize: 11)),
                ),
                pw.SizedBox(height: 10),
                pw.Text(invoice['reference'] ?? '', style: pw.TextStyle(font: bold, fontSize: 14, color: _cText)),
                pw.SizedBox(height: 4),
                pw.Text('Date : ${_fmtDate(invoice['created_at'])}', style: pw.TextStyle(font: regular, fontSize: 10, color: _cMuted)),
                if (invoice['due_date'] != null) ...[
                  pw.SizedBox(height: 2),
                  pw.Text('Échéance : ${_fmtDate(invoice['due_date'])}', style: pw.TextStyle(font: regular, fontSize: 10, color: _cMuted)),
                ],
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 22),

        // ── Bloc client ──────────────────────────────────────────────────────
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
            color: _cBg,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
            border: pw.Border.all(color: _cBorder, width: 0.7),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('FACTURER À', style: pw.TextStyle(font: bold, fontSize: 8, color: _cMuted, letterSpacing: 1.5)),
              pw.SizedBox(height: 5),
              pw.Text(invoice['customer_name'] ?? 'Client divers', style: pw.TextStyle(font: bold, fontSize: 13, color: _cText)),
              if ((invoice['customer_phone'] ?? '').toString().isNotEmpty)
                pw.Text('Tél : ${invoice['customer_phone']}', style: pw.TextStyle(font: regular, fontSize: 10, color: _cMuted)),
              if ((invoice['customer_address'] ?? '').toString().isNotEmpty)
                pw.Text(invoice['customer_address'].toString(), style: pw.TextStyle(font: regular, fontSize: 10, color: _cMuted)),
            ],
          ),
        ),
        pw.SizedBox(height: 20),

        // ── Tableau des lignes ───────────────────────────────────────────────
        _buildItemsTable(items, regular, bold, medium, currency),
        pw.SizedBox(height: 18),

        // ── Totaux ───────────────────────────────────────────────────────────
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.end,
          children: [
            pw.Container(
              width: 260,
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _cBorder, width: 0.7),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
              ),
              child: pw.Column(
                children: [
                  _totalRow('Sous-total HT', '${_fmtAmount(subtotal)} $currency', regular, bold, false),
                  pw.Divider(color: _cBorder, height: 0.5),
                  _totalRow('TVA (${taxRate.toStringAsFixed(0)} %)', '${_fmtAmount(taxAmount)} $currency', regular, bold, false),
                  pw.Divider(color: _cPrimary, height: 0.5),
                  _totalRow('TOTAL TTC', '${_fmtAmount(total)} $currency', regular, bold, true),
                ],
              ),
            ),
          ],
        ),

        // ── Conditions de règlement ──────────────────────────────────────────
        if (invoiceConditions.isNotEmpty) ...[
          pw.SizedBox(height: 16),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: _cBg,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
              border: pw.Border.all(color: _cBorder, width: 0.7),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('CONDITIONS DE RÈGLEMENT', style: pw.TextStyle(font: bold, fontSize: 8, color: _cMuted, letterSpacing: 1.2)),
                pw.SizedBox(height: 4),
                pw.Text(invoiceConditions, style: pw.TextStyle(font: regular, fontSize: 10, color: _cText)),
              ],
            ),
          ),
        ],

        // ── Notes ────────────────────────────────────────────────────────────
        if ((invoice['notes'] ?? '').toString().isNotEmpty) ...[
          pw.SizedBox(height: 12),
          pw.Text('Notes', style: pw.TextStyle(font: bold, fontSize: 10, color: _cText)),
          pw.SizedBox(height: 4),
          pw.Text(invoice['notes'].toString(), style: pw.TextStyle(font: regular, fontSize: 10, color: _cMuted)),
        ],

        // ── Pied de page ─────────────────────────────────────────────────────
        pw.Spacer(),
        pw.Divider(color: _cBorder),
        pw.SizedBox(height: 6),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Expanded(
              child: pw.Text(
                invoiceFooter.isNotEmpty ? invoiceFooter : 'Merci pour votre confiance.',
                style: pw.TextStyle(font: regular, fontSize: 9, color: _cMuted),
              ),
            ),
            pw.Text('Généré par ShopERP', style: pw.TextStyle(font: bold, fontSize: 9, color: _cPrimary)),
          ],
        ),
      ],
    );
  }

  // ── Constructeur de page rapport ──────────────────────────────────────────────
  static pw.Widget _buildReportPage(
    pw.Context ctx,
    Map<String, dynamic> data,
    Map<String, dynamic> shopInfo,
    String periodLabel,
    pw.Font regular,
    pw.Font bold,
    Uint8List? logoBytes,
  ) {
    final revenue = ((data['revenue'] ?? 0) as num).toDouble();
    final sales = (data['sales'] ?? 0) as int;
    final avgBasket = sales > 0 ? revenue / sales : 0.0;
    final topProducts = (data['topProducts'] as List<Map<String, dynamic>>?) ?? [];
    final now = DateTime.now();
    final dateStr = '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
    
    final shopName = shopInfo['name']?.toString() ?? 'ShopERP';
    final currency = shopInfo['currency']?.toString() ?? 'FCFA'; // Devise dynamique

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // En-tête
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Row(
              children: [
                if (logoBytes != null)
                  pw.Container(
                    height: 48,
                    constraints: const pw.BoxConstraints(maxWidth: 80),
                    child: pw.Image(pw.MemoryImage(logoBytes), fit: pw.BoxFit.contain),
                  )
                else
                  pw.Container(
                    width: 40,
                    height: 40,
                    decoration: pw.BoxDecoration(
                      color: _cPrimary,
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                    ),
                    child: pw.Center(
                      child: pw.Text(
                        shopName.isNotEmpty ? shopName[0].toUpperCase() : 'S',
                        style: pw.TextStyle(font: bold, color: _cWhite, fontSize: 20),
                      ),
                    ),
                  ),
                pw.SizedBox(width: 12),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(shopName, style: pw.TextStyle(font: bold, fontSize: 18, color: _cText)),
                    pw.Text('Rapport de performance — $periodLabel', style: pw.TextStyle(font: regular, fontSize: 11, color: _cMuted)),
                  ],
                ),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: pw.BoxDecoration(
                    color: _cPrimary,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                  ),
                  child: pw.Text('RAPPORT', style: pw.TextStyle(font: bold, color: _cWhite, fontSize: 10)),
                ),
                pw.SizedBox(height: 6),
                pw.Text('Généré le $dateStr', style: pw.TextStyle(font: regular, fontSize: 9, color: _cMuted)),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 20),
        pw.Divider(color: _cBorder),
        pw.SizedBox(height: 16),

        // KPIs
        pw.Text('INDICATEURS CLÉS', style: pw.TextStyle(font: bold, fontSize: 8, color: _cMuted, letterSpacing: 1.5)),
        pw.SizedBox(height: 10),
        pw.Row(
          children: [
            _kpiBlock('Chiffre d\'Affaires', '${_fmtAmount(revenue)} $currency', bold, regular, _cPrimary),
            pw.SizedBox(width: 12),
            _kpiBlock('Nombre de Ventes', '$sales', bold, regular, _cSuccess),
            pw.SizedBox(width: 12),
            _kpiBlock('Panier Moyen', '${_fmtAmount(avgBasket)} $currency', bold, regular, PdfColor.fromHex('#F59E0B')),
          ],
        ),
        pw.SizedBox(height: 20),

        // Top produits
        if (topProducts.isNotEmpty) ...[
          pw.Text('TOP PRODUITS', style: pw.TextStyle(font: bold, fontSize: 8, color: _cMuted, letterSpacing: 1.5)),
          pw.SizedBox(height: 10),
          pw.Table(
            border: pw.TableBorder.all(color: _cBorder, width: 0.5),
            columnWidths: {
              0: const pw.FixedColumnWidth(28),
              1: const pw.FlexColumnWidth(5),
              2: const pw.FixedColumnWidth(60),
              3: const pw.FixedColumnWidth(110),
            },
            children: [
              pw.TableRow(
                decoration: pw.BoxDecoration(color: _cPrimary),
                children: [
                  _tableCell('#', bold, _cWhite, isHeader: true, center: true),
                  _tableCell('PRODUIT', bold, _cWhite, isHeader: true),
                  _tableCell('VENTES', bold, _cWhite, isHeader: true, center: true),
                  _tableCell('CHIFFRE D\'AFFAIRES', bold, _cWhite, isHeader: true, center: true),
                ],
              ),
              ...topProducts.asMap().entries.map((e) {
                final i = e.key;
                final p = e.value;
                return pw.TableRow(
                  decoration: i % 2 != 0 ? pw.BoxDecoration(color: _cBg) : null,
                  children: [
                    _tableCell('${i + 1}', regular, _cMuted, center: true),
                    _tableCell(p['name'].toString(), regular, _cText),
                    _tableCell('${p['qty']}', regular, _cText, center: true),
                    _tableCell('${_fmtAmount((p['revenue'] as num).toDouble())} $currency', regular, _cText, center: true),
                  ],
                );
              }),
            ],
          ),
        ],

        pw.Spacer(),
        pw.Divider(color: _cBorder),
        pw.SizedBox(height: 6),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('Rapport confidentiel — Usage interne', style: pw.TextStyle(font: regular, fontSize: 9, color: _cMuted)),
            pw.Text('ShopERP Analytics', style: pw.TextStyle(font: bold, fontSize: 9, color: _cPrimary)),
          ],
        ),
      ],
    );
  }

  // ── Tableau des lignes (Facture) ────────────────────────────────────────────────
  static pw.Widget _buildItemsTable(
    List<Map<String, dynamic>> items,
    pw.Font regular,
    pw.Font bold,
    pw.Font medium,
    String currency,
  ) {
    return pw.Table(
      border: pw.TableBorder.all(color: _cBorder, width: 0.5),
      columnWidths: {
        0: const pw.FlexColumnWidth(5),
        1: const pw.FixedColumnWidth(45),
        2: const pw.FixedColumnWidth(90),
        3: const pw.FixedColumnWidth(90),
      },
      children: [
        pw.TableRow(
          decoration: pw.BoxDecoration(color: _cPrimary),
          children: [
            _tableCell('DÉSIGNATION', bold, _cWhite, isHeader: true),
            _tableCell('QTÉ', bold, _cWhite, isHeader: true, center: true),
            _tableCell('P. UNITAIRE', bold, _cWhite, isHeader: true, center: true),
            _tableCell('TOTAL', bold, _cWhite, isHeader: true, center: true),
          ],
        ),
        ...items.asMap().entries.map((e) {
          final i = e.key;
          final item = e.value;
          final qty = ((item['quantity'] ?? 1) as num).toInt();
          final price = ((item['unit_price'] ?? 0) as num).toDouble();
          final sub = ((item['subtotal'] ?? qty * price) as num).toDouble();
          return pw.TableRow(
            decoration: i % 2 != 0 ? pw.BoxDecoration(color: _cBg) : null,
            children: [
              _tableCell(item['description']?.toString() ?? '', regular, _cText),
              _tableCell('$qty', regular, _cText, center: true),
              _tableCell('${_fmtAmount(price)} $currency', regular, _cText, center: true),
              _tableCell('${_fmtAmount(sub)} $currency', medium, _cText, center: true),
            ],
          );
        }),
      ],
    );
  }

  // ── Widgets partagés ──────────────────────────────────────────────────────────
  static pw.Widget _tableCell(
    String text,
    pw.Font font,
    PdfColor color, {
    bool isHeader = false,
    bool center = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: pw.Text(
        text,
        style: pw.TextStyle(font: font, fontSize: isHeader ? 9 : 10, color: color),
        textAlign: center ? pw.TextAlign.center : pw.TextAlign.left,
      ),
    );
  }

  static pw.Widget _totalRow(
    String label,
    String value,
    pw.Font regular,
    pw.Font bold,
    bool isTotal,
  ) {
    return pw.Container(
      color: isTotal ? _cPrimary : null,
      padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: pw.TextStyle(font: isTotal ? bold : regular, fontSize: isTotal ? 11 : 10, color: isTotal ? _cWhite : _cMuted)),
          pw.Text(value, style: pw.TextStyle(font: bold, fontSize: isTotal ? 12 : 10, color: isTotal ? _cWhite : _cText)),
        ],
      ),
    );
  }

  static pw.Widget _kpiBlock(
    String label,
    String value,
    pw.Font bold,
    pw.Font regular,
    PdfColor color,
  ) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(
          color: _cBg,
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
          border: pw.Border.all(color: _cBorder, width: 0.7),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(value, style: pw.TextStyle(font: bold, fontSize: 14, color: color)),
            pw.SizedBox(height: 3),
            pw.Text(label, style: pw.TextStyle(font: regular, fontSize: 9, color: _cMuted)),
          ],
        ),
      ),
    );
  }

  // ── Utilitaires ───────────────────────────────────────────────────────────────
  static String _fmtAmount(double v) {
    final str = v.toStringAsFixed(0);
    String result = '';
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) result += ' ';
      result += str[i];
    }
    return result;
  }

  static String _fmtDate(dynamic raw) {
    final now = DateTime.now();
    if (raw == null) {
      return '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
    }
    try {
      final d = DateTime.parse(raw.toString()).toLocal();
      return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    } catch (_) {
      return raw.toString();
    }
  }
}