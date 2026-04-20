import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alerts.dart';
import '../../core/widgets/app_screen_header.dart';
import '../../core/utils/app_config.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();

  // ── Champs boutique de base ──────────────────────────────────────────────────
  final _shopNameCtrl = TextEditingController();
  final _managerNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _taxRateCtrl = TextEditingController();
  String _selectedCurrency = 'FCFA';

  // ── Champs entête des factures ───────────────────────────────────────────────
  final _emailCtrl = TextEditingController();
  final _websiteCtrl = TextEditingController();
  final _rccmCtrl = TextEditingController();
  final _nifCtrl = TextEditingController();
  final _conditionsCtrl = TextEditingController();
  final _footerCtrl = TextEditingController();

  // ── Logo ─────────────────────────────────────────────────────────────────────
  String? _logoUrl;
  String? _logoPath;
  Uint8List? _localLogoBytes; // Preview avant upload
  bool _isUploadingLogo = false;

  // ── État général ─────────────────────────────────────────────────────────────
  bool _isLoading = true;
  bool _isSaving = false;
  String? _shopId;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _shopNameCtrl.dispose();
    _managerNameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _taxRateCtrl.dispose();
    _emailCtrl.dispose();
    _websiteCtrl.dispose();
    _rccmCtrl.dispose();
    _nifCtrl.dispose();
    _conditionsCtrl.dispose();
    _footerCtrl.dispose();
    super.dispose();
  }

  // ── Chargement ───────────────────────────────────────────────────────────────
  Future<void> _loadSettings() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      final userData = await Supabase.instance.client
          .from('users')
          .select('shop_id')
          .eq('id', user.id)
          .single();
      _shopId = userData['shop_id'];

      final shop = await Supabase.instance.client
          .from('shops')
          .select()
          .eq('id', _shopId!)
          .single();

      if (mounted) {
        setState(() {
          _shopNameCtrl.text = shop['name'] ?? '';
          _managerNameCtrl.text = shop['manager_name'] ?? '';
          _phoneCtrl.text = shop['phone'] ?? '';
          _addressCtrl.text = shop['address'] ?? '';
          _taxRateCtrl.text = (shop['tax_rate'] ?? 18.0).toString();
          _selectedCurrency = shop['currency'] ?? 'FCFA';
          _emailCtrl.text = shop['email'] ?? '';
          _websiteCtrl.text = shop['website'] ?? '';
          _rccmCtrl.text = shop['rccm'] ?? '';
          _nifCtrl.text = shop['nif'] ?? '';
          _conditionsCtrl.text = shop['invoice_conditions'] ?? '';
          _footerCtrl.text = shop['invoice_footer'] ?? '';
          _logoUrl = shop['logo_url']?.toString();
          _logoPath = shop['logo_path']?.toString();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        AppAlerts.showToast(context, 'Erreur lors du chargement.', isError: true);
        setState(() => _isLoading = false);
      }
    }
  }

  // ── Sauvegarde ───────────────────────────────────────────────────────────────
  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate() || _shopId == null) return;
    setState(() => _isSaving = true);
    try {
      await Supabase.instance.client.from('shops').update({
        'name': _shopNameCtrl.text.trim(),
        'manager_name': _managerNameCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
        'address': _addressCtrl.text.trim(),
        'currency': _selectedCurrency,
        'tax_rate': double.tryParse(
                _taxRateCtrl.text.replaceAll(',', '.')) ??
            0.0,
        'email': _emailCtrl.text.trim(),
        'website': _websiteCtrl.text.trim(),
        'rccm': _rccmCtrl.text.trim(),
        'nif': _nifCtrl.text.trim(),
        'invoice_conditions': _conditionsCtrl.text.trim(),
        'invoice_footer': _footerCtrl.text.trim(),
      }).eq('id', _shopId!);

      AppConfig.currencySymbol = _selectedCurrency;
      if (mounted) {
        AppAlerts.showToast(context, 'Configuration enregistrée.');
      }
    } catch (_) {
      if (mounted) {
        AppAlerts.showToast(context, 'Erreur lors de la sauvegarde.',
            isError: true);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ── Upload logo ───────────────────────────────────────────────────────────────
  Future<void> _pickAndUploadLogo() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
      allowMultiple: false,
      withData: true,
    );

    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    if (file.bytes == null) return;

    // Vérif taille (max 2 MB)
    if (file.size > 2 * 1024 * 1024) {
      if (mounted) {
        AppAlerts.showToast(context,
            'Le fichier est trop volumineux (max 2 MB).',
            isError: true);
      }
      return;
    }

    setState(() {
      _isUploadingLogo = true;
      _localLogoBytes = file.bytes;
    });

    try {
      final ext = (file.extension ?? 'png').toLowerCase();
      final storagePath = '$_shopId/logo.$ext';

      // Upload vers Supabase Storage (bucket : shop-logos)
      await Supabase.instance.client.storage
          .from('shop-logos')
          .uploadBinary(
            storagePath,
            file.bytes!,
            fileOptions: FileOptions(
              contentType: 'image/$ext',
              upsert: true,
            ),
          );

      final publicUrl = Supabase.instance.client.storage
          .from('shop-logos')
          .getPublicUrl(storagePath);

      // Sauvegarde de l'URL et du chemin dans la table shops
      await Supabase.instance.client.from('shops').update({
        'logo_url': publicUrl,
        'logo_path': storagePath,
      }).eq('id', _shopId!);

      if (mounted) {
        setState(() {
          _logoUrl = publicUrl;
          _logoPath = storagePath;
        });
        AppAlerts.showToast(context, 'Logo importé avec succès.');
      }
    } catch (e) {
      if (mounted) {
        AppAlerts.showToast(
            context, 'Erreur d\'upload. Vérifiez votre bucket Supabase.',
            isError: true);
        // Annuler l'aperçu local si l'upload a échoué
        setState(() => _localLogoBytes = null);
      }
    } finally {
      if (mounted) setState(() => _isUploadingLogo = false);
    }
  }

  // ── Supprimer le logo ─────────────────────────────────────────────────────────
  Future<void> _removeLogo() async {
    AppAlerts.showConfirmDialog(
      context,
      title: 'Supprimer le logo',
      message: 'Le logo de la boutique sera supprimé définitivement.',
      isDanger: true,
      onConfirm: () async {
        try {
          if (_logoPath != null && _logoPath!.isNotEmpty) {
            await Supabase.instance.client.storage
                .from('shop-logos')
                .remove([_logoPath!]);
          }
          await Supabase.instance.client.from('shops').update({
            'logo_url': null,
            'logo_path': null,
          }).eq('id', _shopId!);
          if (mounted) {
            setState(() {
              _logoUrl = null;
              _logoPath = null;
              _localLogoBytes = null;
            });
            AppAlerts.showToast(context, 'Logo supprimé.');
          }
        } catch (_) {
          if (mounted) {
            AppAlerts.showToast(context, 'Erreur lors de la suppression.',
                isError: true);
          }
        }
      },
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        builder: (ctx, v, child) => Opacity(
            opacity: v,
            child: Transform.translate(
                offset: Offset(0, 20 * (1 - v)), child: child)),
        child: Column(
          children: [
            AppScreenHeader(
              icon: Icons.settings_rounded,
              title: 'Paramètres',
              subtitle: 'Configuration de la boutique',
              iconColor: AppColors.textSecondary,
              iconBgColor: AppColors.surfaceVariant,
              actions: [
                ElevatedButton.icon(
                  onPressed:
                      _isLoading || _isSaving ? null : _saveSettings,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.save_rounded, size: 17),
                  label: Text(
                    _isSaving
                        ? 'Enregistrement...'
                        : 'Enregistrer',
                    style: GoogleFonts.inter(
                        fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.success,
                    disabledBackgroundColor:
                        AppColors.success.withValues(alpha: 0.5),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                  ),
                ),
              ],
            ),
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                          color: AppColors.primary))
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Form(
                        key: _formKey,
                        child: LayoutBuilder(
                          builder: (ctx, box) {
                            final isWide = box.maxWidth > 800;
                            return Column(
                              children: [
                                // ── Ligne 1 : Infos générales + Financiers ──
                                _responsiveRow(
                                  isWide: isWide,
                                  left: _card(
                                    title: 'Informations Générales',
                                    icon: Icons.storefront_rounded,
                                    children: [
                                      _field(_shopNameCtrl,
                                          'Nom de la Boutique',
                                          Icons.business_rounded),
                                      const SizedBox(height: 16),
                                      _field(_managerNameCtrl,
                                          'Nom du Gérant',
                                          Icons.person_outline_rounded),
                                      const SizedBox(height: 16),
                                      _field(_phoneCtrl,
                                          'Téléphone de contact',
                                          Icons.phone_outlined),
                                      const SizedBox(height: 16),
                                      _field(_addressCtrl,
                                          'Adresse complète',
                                          Icons.location_on_outlined,
                                          maxLines: 3),
                                    ],
                                  ),
                                  right: Column(
                                    children: [
                                      // Paramètres financiers
                                      _card(
                                        title: 'Paramètres Financiers',
                                        icon: Icons
                                            .monetization_on_outlined,
                                        children: [
                                          DropdownButtonFormField<String>(
                                            value: _selectedCurrency,
                                            decoration:
                                                const InputDecoration(
                                              labelText: 'Devise principale',
                                              prefixIcon: Icon(Icons
                                                  .currency_exchange_rounded),
                                            ),
                                            items: [
                                              'FCFA',
                                              'EUR',
                                              'USD',
                                              'GNF',
                                              'XOF'
                                            ]
                                                .map((v) =>
                                                    DropdownMenuItem(
                                                        value: v,
                                                        child: Text(v,
                                                            style: GoogleFonts
                                                                .inter(
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w600))))
                                                .toList(),
                                            onChanged: (v) => setState(
                                                () =>
                                                    _selectedCurrency =
                                                        v!),
                                          ),
                                          const SizedBox(height: 16),
                                          _field(
                                              _taxRateCtrl,
                                              'Taux de TVA par défaut (%)',
                                              Icons.percent_rounded,
                                              isNumber: true),
                                        ],
                                      ),
                                      const SizedBox(height: 20),

                                      // Logo
                                      _card(
                                        title: 'Logo de la Boutique',
                                        icon: Icons.image_rounded,
                                        iconColor: const Color(0xFF8B5CF6),
                                        iconBg: const Color(0xFFEDE9FE),
                                        children: [
                                          _buildLogoSection(),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 20),

                                // ── Ligne 2 : Entête factures (pleine largeur) ──
                                _card(
                                  title: 'Personnalisation des Factures',
                                  icon: Icons.receipt_long_rounded,
                                  iconColor: AppColors.primary,
                                  iconBg: AppColors.primaryLight,
                                  children: [
                                    _invoiceCustomSection(isWide),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Section logo ──────────────────────────────────────────────────────────────
  Widget _buildLogoSection() {
    final hasLogo = _localLogoBytes != null || (_logoUrl != null && _logoUrl!.isNotEmpty);

    if (hasLogo) {
      return Column(
        children: [
          // Aperçu du logo
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                Container(
                  height: 100,
                  constraints:
                      const BoxConstraints(maxWidth: 200),
                  child: _localLogoBytes != null
                      ? Image.memory(_localLogoBytes!,
                          fit: BoxFit.contain)
                      : Image.network(
                          _logoUrl!,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) =>
                              const Icon(Icons.broken_image_rounded,
                                  size: 48,
                                  color: AppColors.textDisabled),
                        ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Logo actuel',
                  style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(
                        color: AppColors.border),
                    shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(
                        vertical: 11),
                  ),
                  onPressed: _isUploadingLogo
                      ? null
                      : _pickAndUploadLogo,
                  icon: _isUploadingLogo
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primary))
                      : const Icon(
                          Icons.upload_rounded,
                          size: 17,
                          color: AppColors.primary),
                  label: Text(
                    _isUploadingLogo
                        ? 'Upload en cours...'
                        : 'Changer le logo',
                    style: GoogleFonts.inter(
                        fontSize: 13,
                        color: AppColors.primary),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton(
                tooltip: 'Supprimer le logo',
                onPressed: _removeLogo,
                style: IconButton.styleFrom(
                  backgroundColor:
                      AppColors.errorLight,
                  shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(8)),
                ),
                icon: const Icon(Icons.delete_rounded,
                    color: AppColors.error, size: 18),
              ),
            ],
          ),
        ],
      );
    }

    // Zone de dépôt vide
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: _isUploadingLogo ? null : _pickAndUploadLogo,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
              vertical: 32, horizontal: 20),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppColors.border,
              style: BorderStyle.solid,
            ),
          ),
          child: Column(
            children: [
              _isUploadingLogo
                  ? const SizedBox(
                      width: 36,
                      height: 36,
                      child: CircularProgressIndicator(
                          color: AppColors.primary,
                          strokeWidth: 2.5))
                  : Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius:
                            BorderRadius.circular(12),
                      ),
                      child: const Icon(
                          Icons.cloud_upload_rounded,
                          size: 28,
                          color: AppColors.primary),
                    ),
              const SizedBox(height: 12),
              Text(
                _isUploadingLogo
                    ? 'Upload en cours...'
                    : 'Cliquer pour importer un logo',
                style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary),
              ),
              const SizedBox(height: 4),
              Text(
                'PNG, JPG ou WEBP · Max 2 MB\nApparaîtra sur toutes les factures',
                style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                    height: 1.5),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Section personnalisation factures ─────────────────────────────────────────
  Widget _invoiceCustomSection(bool isWide) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Intro
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.primaryLight,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              const Icon(Icons.info_outline_rounded,
                  size: 16, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Ces informations apparaîtront dans l\'en-tête et le pied de page de toutes les factures, devis et bons de livraison générés.',
                  style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AppColors.primary,
                      height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Grille 2 colonnes sur desktop
        if (isWide) ...[
          Row(
            children: [
              Expanded(
                  child: _field(_emailCtrl, 'Email de la boutique',
                      Icons.email_rounded,
                      type: TextInputType.emailAddress)),
              const SizedBox(width: 16),
              Expanded(
                  child: _field(_websiteCtrl, 'Site web (facultatif)',
                      Icons.language_rounded)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                  child: _field(
                      _rccmCtrl, 'N° RCCM', Icons.business_center_rounded)),
              const SizedBox(width: 16),
              Expanded(
                  child: _field(_nifCtrl, 'N° NIF / Identifiant Fiscal',
                      Icons.tag_rounded)),
            ],
          ),
        ] else ...[
          _field(_emailCtrl, 'Email de la boutique', Icons.email_rounded,
              type: TextInputType.emailAddress),
          const SizedBox(height: 14),
          _field(_websiteCtrl, 'Site web (facultatif)',
              Icons.language_rounded),
          const SizedBox(height: 14),
          _field(_rccmCtrl, 'N° RCCM', Icons.business_center_rounded),
          const SizedBox(height: 14),
          _field(_nifCtrl, 'N° NIF / Identifiant Fiscal',
              Icons.tag_rounded),
        ],
        const SizedBox(height: 20),
        const Divider(color: AppColors.border),
        const SizedBox(height: 16),

        // Conditions de règlement
        Text('Conditions de règlement',
            style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary)),
        const SizedBox(height: 6),
        Text(
          'Affiché dans un encadré sous le tableau des lignes.',
          style: GoogleFonts.inter(
              fontSize: 11, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _conditionsCtrl,
          maxLines: 3,
          style: GoogleFonts.inter(
              fontSize: 13, color: AppColors.textPrimary),
          decoration: InputDecoration(
            hintText:
                'Ex : Paiement à 30 jours. Tout retard entraîne des pénalités de 1,5% par mois...',
            hintStyle: GoogleFonts.inter(
                color: AppColors.textSecondary, fontSize: 12),
            prefixIcon: const Padding(
              padding: EdgeInsets.only(bottom: 40),
              child: Icon(Icons.handshake_rounded,
                  size: 18, color: AppColors.textSecondary),
            ),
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
            contentPadding: const EdgeInsets.symmetric(
                horizontal: 12, vertical: 12),
          ),
        ),
        const SizedBox(height: 16),

        // Pied de page
        Text('Pied de page des factures',
            style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary)),
        const SizedBox(height: 6),
        Text(
          'Texte affiché tout en bas de chaque document PDF.',
          style: GoogleFonts.inter(
              fontSize: 11, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _footerCtrl,
          maxLines: 2,
          style: GoogleFonts.inter(
              fontSize: 13, color: AppColors.textPrimary),
          decoration: InputDecoration(
            hintText:
                'Ex : Merci pour votre confiance. Pour toute réclamation, contactez-nous sous 48h.',
            hintStyle: GoogleFonts.inter(
                color: AppColors.textSecondary, fontSize: 12),
            prefixIcon: const Padding(
              padding: EdgeInsets.only(bottom: 26),
              child: Icon(Icons.notes_rounded,
                  size: 18, color: AppColors.textSecondary),
            ),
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
            contentPadding: const EdgeInsets.symmetric(
                horizontal: 12, vertical: 12),
          ),
        ),

        // Aperçu de l'entête
        const SizedBox(height: 20),
        _headerPreview(),
      ],
    );
  }

  // ── Aperçu en direct de l'entête ─────────────────────────────────────────────
  Widget _headerPreview() {
    final hasLogo = _localLogoBytes != null ||
        (_logoUrl != null && _logoUrl!.isNotEmpty);
    final name = _shopNameCtrl.text.isNotEmpty
        ? _shopNameCtrl.text
        : 'Nom de la boutique';
    final phone = _phoneCtrl.text;
    final address = _addressCtrl.text;
    final email = _emailCtrl.text;
    final website = _websiteCtrl.text;
    final rccm = _rccmCtrl.text;
    final nif = _nifCtrl.text;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.preview_rounded,
                size: 15, color: AppColors.textSecondary),
            const SizedBox(width: 6),
            Text('Aperçu de l\'en-tête',
                style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary)),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFFF0F4FF),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Logo ou initiale
              if (hasLogo)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: _localLogoBytes != null
                      ? Image.memory(_localLogoBytes!,
                          width: 56, height: 56, fit: BoxFit.contain)
                      : Image.network(_logoUrl!,
                          width: 56,
                          height: 56,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => _logoPlaceholder(name)),
                )
              else
                _logoPlaceholder(name),
              const SizedBox(width: 14),

              // Infos boutique
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary)),
                    if (address.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(address,
                          style: GoogleFonts.inter(
                              fontSize: 11,
                              color: AppColors.textSecondary)),
                    ],
                    if (phone.isNotEmpty || email.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          [if (phone.isNotEmpty) 'Tél : $phone', if (email.isNotEmpty) email].join('  ·  '),
                          style: GoogleFonts.inter(
                              fontSize: 11,
                              color: AppColors.textSecondary),
                        ),
                      ),
                    if (website.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(website,
                          style: GoogleFonts.inter(
                              fontSize: 11,
                              color: AppColors.primary)),
                    ],
                    if (rccm.isNotEmpty || nif.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            if (rccm.isNotEmpty)
                              _badge('RCCM : $rccm'),
                            if (rccm.isNotEmpty && nif.isNotEmpty)
                              const SizedBox(width: 6),
                            if (nif.isNotEmpty)
                              _badge('NIF : $nif'),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

              // Côté droit : simulacre de type facture
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('FACTURE',
                    style: GoogleFonts.inter(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _logoPlaceholder(String name) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, Color(0xFF8B5CF6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Center(
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : 'S',
          style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 22),
        ),
      ),
    );
  }

  Widget _badge(String text) {
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(text,
          style: GoogleFonts.inter(
              fontSize: 10,
              color: AppColors.primary,
              fontWeight: FontWeight.w600)),
    );
  }

  // ── Helpers layout ────────────────────────────────────────────────────────────
  Widget _responsiveRow({
    required bool isWide,
    required Widget left,
    required Widget right,
  }) {
    if (isWide) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            const SizedBox(width: 24),
            Expanded(child: right),
          ],
        ),
      );
    }
    return Column(children: [left, const SizedBox(height: 20), right]);
  }

  Widget _card({
    required String title,
    required IconData icon,
    required List<Widget> children,
    Color? iconColor,
    Color? iconBg,
  }) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconBg ?? AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon,
                    color: iconColor ?? AppColors.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Text(title,
                  style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary)),
            ],
          ),
          const SizedBox(height: 20),
          const Divider(color: AppColors.border, height: 1),
          const SizedBox(height: 20),
          ...children,
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController ctrl,
    String label,
    IconData icon, {
    bool isNumber = false,
    int maxLines = 1,
    TextInputType? type,
  }) {
    return TextFormField(
      controller: ctrl,
      keyboardType: type ??
          (isNumber
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text),
      maxLines: maxLines,
      style: GoogleFonts.inter(
          fontSize: 14, color: AppColors.textPrimary),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Padding(
          padding: EdgeInsets.only(bottom: maxLines > 1 ? 40 : 0),
          child: Icon(icon),
        ),
        alignLabelWithHint: maxLines > 1,
      ),
      validator: (v) {
        // Seuls les champs de base sont obligatoires
        if ((label.contains('Nom de la Boutique') ||
                label.contains('Gérant')) &&
            (v == null || v.trim().isEmpty)) {
          return 'Requis';
        }
        return null;
      },
    );
  }
}
