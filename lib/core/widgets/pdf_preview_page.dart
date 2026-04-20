import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart'; // Nécessaire pour PdfPageFormat
import '../theme/app_colors.dart';

/// Page de prévisualisation et d'impression de documents PDF.
/// Reçoit un builder asynchrone pour générer les bytes du PDF à la demande.
class PdfPreviewPage extends StatefulWidget {
  final String title;
  final String filename;
  final Future<Uint8List> Function() pdfBuilder;

  const PdfPreviewPage({
    super.key,
    required this.title,
    required this.filename,
    required this.pdfBuilder,
  });

  @override
  State<PdfPreviewPage> createState() => _PdfPreviewPageState();
}

class _PdfPreviewPageState extends State<PdfPreviewPage> {
  bool _isPrinting = false;
  bool _isSharing = false;
  Uint8List? _cachedBytes;

  Future<Uint8List> _getBytes() async {
    _cachedBytes ??= await widget.pdfBuilder();
    return _cachedBytes!;
  }

  Future<void> _print() async {
    setState(() => _isPrinting = true);
    try {
      final bytes = await _getBytes();
      await Printing.layoutPdf(
        onLayout: (_) => bytes,
        name: widget.filename,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur d\'impression : $e', style: GoogleFonts.inter(fontSize: 13)),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _share() async {
    setState(() => _isSharing = true);
    try {
      final bytes = await _getBytes();
      await Printing.sharePdf(bytes: bytes, filename: '${widget.filename}.pdf');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur de partage : $e', style: GoogleFonts.inter(fontSize: 13)),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.title,
          style: GoogleFonts.inter(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: AppColors.border),
        ),
        actions: [
          // Bouton Partager / Télécharger
          _isSharing
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2)),
                )
              : IconButton(
                  tooltip: 'Partager / Télécharger',
                  icon: const Icon(Icons.share_rounded, color: AppColors.textSecondary),
                  onPressed: _share,
                ),
          const SizedBox(width: 4),
          // Bouton Imprimer
          _isPrinting
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2)),
                )
              : Padding(
                  padding: const EdgeInsets.only(right: 12, top: 8, bottom: 8),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    onPressed: _print,
                    icon: const Icon(Icons.print_rounded, size: 17),
                    label: Text('Imprimer', style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13)),
                  ),
                ),
        ],
      ),
      body: PdfPreview(
        build: (_) => _getBytes(),
        initialPageFormat: PdfPageFormat.a4, // Format A4 par défaut
        allowPrinting: false, // Désactive l'UI par défaut pour utiliser l'AppBar
        allowSharing: false,
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
        pdfFileName: '${widget.filename}.pdf',
        loadingWidget: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(color: AppColors.primary),
              const SizedBox(height: 16),
              Text('Génération du document...', style: GoogleFonts.inter(color: AppColors.textSecondary)),
            ],
          ),
        ),
        onError: (ctx, err) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline_rounded, size: 48, color: AppColors.error),
              const SizedBox(height: 12),
              Text('Erreur de génération',
                  style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
              const SizedBox(height: 6),
              Text(err.toString(), style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}