import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // Import de Supabase
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alerts.dart';
import 'login_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _shopNameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController(); // Nouveau champ requis par la BDD
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();
  
  bool _isPasswordVisible = false;
  bool _isLoading = false; // Gestion de l'état de chargement

  Future<void> _handleRegister() async {
    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);
      
      try {
        // 1. Inscription dans le système d'authentification sécurisé de Supabase
        final AuthResponse res = await Supabase.instance.client.auth.signUp(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );

        final user = res.user;
        if (user == null) throw Exception('Erreur lors de la création du compte');

        // 2. Création de la boutique dans la table 'shops'
        final shopData = await Supabase.instance.client.from('shops').insert({
          'name': _shopNameController.text.trim(),
          'manager_name': 'Admin', // Par défaut
        }).select().single();

        final shopId = shopData['id'];

        // 3. Création du profil utilisateur lié à la boutique dans la table 'users'
        await Supabase.instance.client.from('users').insert({
          'id': user.id, // On synchronise l'ID avec l'authentification
          'shop_id': shopId,
          'full_name': 'Admin Principal',
          'phone': _phoneController.text.trim(),
          'password_hash': 'SUPABASE_MANAGED', // Supabase gère déjà le hash réel
          'role': 'admin',
        });

        if (!mounted) return;
        
        AppAlerts.showConfirmDialog(
          context,
          title: 'Inscription réussie',
          message: 'Votre boutique "${_shopNameController.text}" a été créée. Votre période d\'essai de 30 jours commence aujourd\'hui.',
          onConfirm: () {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (context) => const LoginScreen()),
            );
          },
        );
      } on AuthException catch (e) {
        if (!mounted) return;
        AppAlerts.showToast(context, 'Erreur d\'authentification : ${e.message}', isError: true);
      } catch (e) {
        if (!mounted) return;
        AppAlerts.showToast(context, 'Impossible de créer la boutique. Vérifiez vos informations.', isError: true);
      } finally {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    } else {
      AppAlerts.showToast(context, 'Veuillez corriger les erreurs dans le formulaire.', isError: true);
    }
  }

  @override
  void dispose() {
    _shopNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Créer une boutique'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 500), 
              padding: const EdgeInsets.all(32.0),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Démarrer votre essai gratuit de 30 jours',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Nom de la boutique
                    TextFormField(
                      controller: _shopNameController,
                      decoration: const InputDecoration(
                        labelText: 'Nom de la boutique',
                        prefixIcon: Icon(Icons.storefront),
                      ),
                      validator: (value) => value == null || value.isEmpty ? 'Champ obligatoire' : null,
                    ),
                    const SizedBox(height: 16),

                    // Email du gérant
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email du gérant',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) return 'Champ obligatoire';
                        if (!value.contains('@')) return 'Veuillez entrer un email valide';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Téléphone (Nouveau champ)
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Numéro de téléphone',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                      validator: (value) => value == null || value.isEmpty ? 'Champ obligatoire' : null,
                    ),
                    const SizedBox(height: 16),

                    // Mot de passe
                    TextFormField(
                      controller: _passwordController,
                      obscureText: !_isPasswordVisible,
                      decoration: InputDecoration(
                        labelText: 'Mot de passe',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _isPasswordVisible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                            color: AppColors.textSecondary,
                          ),
                          onPressed: () {
                            setState(() {
                              _isPasswordVisible = !_isPasswordVisible;
                            });
                          },
                        ),
                      ),
                      validator: (value) => value != null && value.length < 6 ? 'Minimum 6 caractères' : null,
                    ),
                    const SizedBox(height: 16),

                    // Confirmation Mot de passe
                    TextFormField(
                      controller: _confirmPasswordController,
                      obscureText: !_isPasswordVisible,
                      decoration: const InputDecoration(
                        labelText: 'Confirmer le mot de passe',
                        prefixIcon: Icon(Icons.lock_reset),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) return 'Champ obligatoire';
                        if (value != _passwordController.text) return 'Les mots de passe ne correspondent pas';
                        return null;
                      },
                    ),
                    const SizedBox(height: 32),

                    ElevatedButton(
                      onPressed: _isLoading ? null : _handleRegister,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: _isLoading 
                        ? const SizedBox(
                            width: 20, 
                            height: 20, 
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)
                          )
                        : const Text(
                            'Créer mon espace de gestion',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}