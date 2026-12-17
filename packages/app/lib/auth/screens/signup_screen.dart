/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/

import 'package:hollybike/theme/spacing.dart';
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/signup_dto.dart';
import 'package:hollybike/auth/widgets/account_link.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';

import 'package:hollybike/theme/widgets/brand.dart';
import 'package:hollybike/theme/widgets/theme_button.dart';

@RoutePage()
class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen>
    with SingleTickerProviderStateMixin {
  // ── Form state ────────────────────────────────────────────────────────────
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _usernameController;
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  late final TextEditingController _confirmController;

  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  // ── Entry animation ───────────────────────────────────────────────────────
  late final AnimationController _animController;
  late final Animation<double> _fadeIn;
  late final Animation<Offset> _slideIn;

  @override
  void initState() {
    super.initState();
    _usernameController = TextEditingController();
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
    _confirmController = TextEditingController();

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _fadeIn = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _slideIn = Tween<Offset>(begin: const Offset(0, 0.07), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
        );

    _animController.forward();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _confirmFocus.dispose();
    _animController.dispose();
    super.dispose();
  }

  void _onSubmit(BuildContext context) {
    if (_formKey.currentState!.validate()) {
      final values = Map<dynamic, dynamic>.from(
        context.routeData.queryParams.rawMap,
      );
      values['username'] = _usernameController.text;
      values['email'] = _emailController.text;
      values['password'] = _passwordController.text;

      BlocProvider.of<AuthBloc>(context).add(
        AuthSignup(
          host: context.routeData.queryParams.getString('host'),
          signupDto: SignupDto.fromMap(values),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final popContext = context.routeData.queryParams.getString(
      'popContext',
      '',
    );

    return Scaffold(
      backgroundColor: scheme.primary,
      resizeToAvoidBottomInset: true,
      body: BlocListener<AuthBloc, AuthState>(
        listener: (context, state) {
          if (state is AuthConnected) {
            if (popContext == 'connected') {
              context.router.maybePop();
            } else if (popContext.isEmpty) {
              context.router.replaceAll([const EventsRoute()]);
            }
          }
        },
        child: BlocBuilder<AuthBloc, AuthState>(
          builder: (context, state) {
            final error = state is AuthFailure ? state.message : null;

            return Stack(
              fit: StackFit.expand,
              children: [
                const Positioned.fill(child: RideBackdrop()),
                SafeArea(
                  child: FadeTransition(
                    opacity: _fadeIn,
                    child: SlideTransition(
                      position: _slideIn,
                      child: SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 16,
                        ),
                        child: Center(
                          child: Column(
                            children: [
                              if (popContext == 'connected')
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: BackButton(
                                    onPressed: () => context.router.maybePop(),
                                  ),
                                ),
                              const SizedBox(height: 12),
                              const HollyBrand(),
                              const SizedBox(height: 24),
                              _buildCard(context, error),
                              const SizedBox(height: RideSpacing.inset),
                              const ThemePicker(),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildCard(BuildContext context, String? error) {
    final scheme = Theme.of(context).colorScheme;

    final formContent = Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Text(
            'Inscription',
            style: TextStyle(
              color: scheme.onPrimary,
              fontSize: 22,
              fontVariations: const [FontVariation.weight(750)],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Créez votre compte pour rejoindre votre association.',
            style: TextStyle(
              color: scheme.onPrimaryContainer,
              fontSize: 13,
              fontVariations: const [FontVariation.weight(450)],
            ),
          ),
          const SizedBox(height: 24),

          // Error banner
          if (error != null) ...[
            _buildErrorBanner(context, error),
            const SizedBox(height: 16),
          ],

          // Username
          TextFormField(
            controller: _usernameController,
            keyboardType: TextInputType.name,
            autofillHints: const [AutofillHints.newUsername],
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            autofocus: true,
            style: TextStyle(
              color: scheme.onPrimary,
              fontSize: 14,
              fontVariations: const [FontVariation.weight(500)],
            ),
            onEditingComplete: () => _emailFocus.requestFocus(),
            validator: _inputValidator,
            decoration: buildGlassInputDecoration(
              context,
              labelText: "Nom d'utilisateur",
              suffixIcon: Icon(
                Icons.account_circle_rounded,
                size: 17,
                color: scheme.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(height: RideSpacing.inset),

          // Email
          TextFormField(
            controller: _emailController,
            focusNode: _emailFocus,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.next,
            style: TextStyle(
              color: scheme.onPrimary,
              fontSize: 14,
              fontVariations: const [FontVariation.weight(500)],
            ),
            onEditingComplete: () => _passwordFocus.requestFocus(),
            validator: _emailValidator,
            decoration: buildGlassInputDecoration(
              context,
              labelText: 'Adresse email',
              suffixIcon: Icon(
                Icons.alternate_email_rounded,
                size: 17,
                color: scheme.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(height: RideSpacing.inset),

          // Password
          TextFormField(
            controller: _passwordController,
            focusNode: _passwordFocus,
            obscureText: _obscurePassword,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.next,
            style: TextStyle(
              color: scheme.onPrimary,
              fontSize: 14,
              fontVariations: const [FontVariation.weight(500)],
            ),
            onEditingComplete: () => _confirmFocus.requestFocus(),
            validator: _passwordValidator,
            decoration: buildGlassInputDecoration(
              context,
              labelText: 'Mot de passe',
              suffixIcon: IconButton(
                tooltip: _obscurePassword
                    ? 'Afficher le mot de passe'
                    : 'Masquer le mot de passe',
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                  size: 17,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
          const SizedBox(height: RideSpacing.inset),

          // Confirm password
          TextFormField(
            controller: _confirmController,
            focusNode: _confirmFocus,
            obscureText: _obscureConfirm,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.done,
            style: TextStyle(
              color: scheme.onPrimary,
              fontSize: 14,
              fontVariations: const [FontVariation.weight(500)],
            ),
            onEditingComplete: () => _onSubmit(context),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Ce champ ne peut pas être vide.';
              }
              if (value != _passwordController.text) {
                return 'Les mots de passe ne correspondent pas.';
              }
              return null;
            },
            decoration: buildGlassInputDecoration(
              context,
              labelText: 'Confirmer le mot de passe',
              suffixIcon: IconButton(
                tooltip: _obscureConfirm
                    ? 'Afficher le mot de passe'
                    : 'Masquer le mot de passe',
                onPressed: () =>
                    setState(() => _obscureConfirm = !_obscureConfirm),
                icon: Icon(
                  _obscureConfirm
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                  size: 17,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
          const SizedBox(height: RideSpacing.section),

          AccountLink(host: context.routeData.queryParams.getString('host')),
          FormField<bool>(
            initialValue: false,
            validator: (accepted) => accepted == true
                ? null
                : 'Acceptez les CGU pour vous inscrire.',
            builder: (field) => CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: scheme.secondary,
              checkColor: scheme.onSecondary,
              value: field.value,
              onChanged: field.didChange,
              title: const Text(
                'J’accepte les conditions d’utilisation et les règles de publication.',
                style: TextStyle(fontSize: 14),
              ),
              subtitle: field.hasError
                  ? Text(
                      field.errorText!,
                      style: TextStyle(color: scheme.error),
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 12),
          _buildSubmitButton(context),
        ],
      ),
    );

    return AuthPanel(child: formContent);
  }

  Widget _buildErrorBanner(BuildContext context, String error) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.error.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.error.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: RideSpacing.inset,
        vertical: RideSpacing.gap,
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 16,
            color: scheme.error.withValues(alpha: 0.80),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              error,
              style: TextStyle(
                color: scheme.error.withValues(alpha: 0.85),
                fontSize: 13,
                fontVariations: const [FontVariation.weight(500)],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Submit button ─────────────────────────────────────────────────────────

  Widget _buildSubmitButton(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      onPressed: () => _onSubmit(context),
      icon: const Icon(Icons.person_add_rounded, size: 18),
      label: const Text("S'inscrire"),
    ),
  );

  String? _inputValidator(String? value) {
    if (value == null || value.isEmpty) {
      return 'Ce champ ne peut pas être vide.';
    }
    return null;
  }

  String? _emailValidator(String? value) {
    if (value == null || value.isEmpty) {
      return 'Ce champ ne peut pas être vide.';
    }
    if (!RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$')
        .hasMatch(value)) {
      return 'Adresse email invalide.';
    }
    return null;
  }

  String? _passwordValidator(String? value) {
    if (value == null || value.isEmpty) {
      return 'Ce champ ne peut pas être vide.';
    }
    if (value.length < 8) {
      return 'Le mot de passe doit contenir au moins 8 caractères.';
    }
    if (value == value.toLowerCase()) {
      return 'Le mot de passe doit contenir au moins une lettre majuscule.';
    }
    if (value == value.toUpperCase()) {
      return 'Le mot de passe doit contenir au moins une lettre minuscule.';
    }
    if (!value.contains(RegExp(r'\d'))) {
      return 'Le mot de passe doit contenir au moins un chiffre.';
    }
    return null;
  }
}
