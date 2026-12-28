/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/

import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/app/holly_link.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/services/auth_repository.dart';
import 'package:hollybike/offline/ride_pause.dart';
import 'package:hollybike/auth/types/signup_dto.dart';
import 'package:hollybike/auth/types/invitation_preview.dart';
import 'package:hollybike/auth/widgets/password_requirements.dart';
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

class _SignupScreenState extends State<SignupScreen> {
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

  bool _submitting = false;
  SignupFailure? _failure;
  RidePause? _paused;
  final _errorKey = GlobalKey();
  late Future<InvitationPreview?> _preview = _loadPreview();

  Future<InvitationPreview?> _loadPreview() => context
      .read<AuthRepository>()
      .previewInvitation(context.routeData.queryParams.rawMap);

  void _login() {
    if (context.routeData.queryParams.getString('popContext', '') == 'guard') {
      context.router.maybePop();
    } else {
      context.router.replace(LoginRoute(canPop: true, onAuthSuccess: () {}));
    }
  }

  @override
  void initState() {
    super.initState();
    _usernameController = TextEditingController();
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
    _confirmController = TextEditingController();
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
    super.dispose();
  }

  Future<void> _onSubmit(BuildContext context) async {
    if (_submitting) return;
    if (_formKey.currentState!.validate()) {
      FocusScope.of(context).unfocus();
      final values = Map<dynamic, dynamic>.from(
        context.routeData.queryParams.rawMap,
      );
      values['username'] = _usernameController.text;
      values['email'] = _emailController.text;
      values['password'] = _passwordController.text;

      setState(() {
        _submitting = true;
        _failure = null;
      });
      _paused = RidePause.capture(context);
      final allowed = await prepareSessionChange(context);
      if (!context.mounted) return;
      if (!allowed) {
        setState(() => _submitting = false);
        return;
      }
      BlocProvider.of<AuthBloc>(context).add(
        AuthSignup(
          host: context.routeData.queryParams.getString('host'),
          signupDto: SignupDto.fromMap(values),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<InvitationPreview?>(
    future: _preview,
    builder: (context, snapshot) {
      final club = snapshot.connectionState == ConnectionState.done
          ? snapshot.data?.club
          : null;
      // An invitation opened from another account has its own identity.
      final themed = club != null || ClubScope.customOf(context) != null;
      if (!themed) return _screen(context, snapshot);
      return Theme(
        data: HollyTheme.forClub(Theme.of(context).brightness, club),
        child: ClubScope(
          club: club,
          child: Builder(builder: (context) => _screen(context, snapshot)),
        ),
      );
    },
  );

  Widget _screen(
    BuildContext context,
    AsyncSnapshot<InvitationPreview?> snapshot,
  ) {
    final club = ClubScope.customOf(context);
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
          if (_submitting && state is AuthFailure) {
            _paused?.offerRecovery(context, state.message);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              final error = _errorKey.currentContext;
              if (error != null) Scrollable.ensureVisible(error);
            });
          }
          if (_submitting && (state is AuthFailure || state is AuthConnected)) {
            setState(() {
              _submitting = false;
              _failure = state is SignupFailure ? state : null;
            });
          }
          if (state is AuthConnected) {
            if (popContext == 'connected') {
              context.router.maybePop();
            } else if (popContext.isEmpty) {
              context.router.replaceAll([const EventsRoute()]);
            }
          }
        },
        child: Builder(
          builder: (context) {
            return Stack(
              fit: StackFit.expand,
              children: [
                if (club == null) const Positioned.fill(child: RideBackdrop()),
                SafeArea(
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
                          if (popContext.isNotEmpty)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: BackButton(
                                onPressed: () => context.router.maybePop(),
                              ),
                            ),
                          const SizedBox(height: 12),
                          if (club == null)
                            const HollyBrand()
                          else ...[
                            if (club.logo(
                                  scheme.brightness == Brightness.dark,
                                ) !=
                                null)
                              ClubLogo(club, size: 184),
                            const SizedBox(height: 12),
                            Text(
                              club.tagline?.isNotEmpty == true
                                  ? club.tagline!
                                  : club.name,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ],
                          const SizedBox(height: 24),
                          _invitation(context, snapshot),
                          const SizedBox(height: RideSpacing.inset),
                          const ThemePicker(),
                        ],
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

  Widget _invitation(
    BuildContext context,
    AsyncSnapshot<InvitationPreview?> snapshot,
  ) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const AuthPanel(
        child: Center(
          child: CircularProgressIndicator(
            semanticsLabel: 'Vérification de l’invitation',
          ),
        ),
      );
    }
    if (snapshot.hasError) {
      final invalid = snapshot.error is InvalidInvitation;
      return AuthPanel(
        child: Column(
          children: [
            _buildErrorBanner(
              context,
              invalid
                  ? 'Cette invitation est invalide ou a expiré. Demandez un nouveau lien au club.'
                  : 'Impossible de vérifier l’invitation. Vérifiez votre connexion.',
            ),
            if (!invalid)
              TextButton.icon(
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Réessayer'),
                onPressed: () => setState(() => _preview = _loadPreview()),
              ),
            TextButton(onPressed: _login, child: const Text('Se connecter')),
          ],
        ),
      );
    }
    return _buildCard(context, _failure, snapshot.data);
  }

  Widget _buildCard(
    BuildContext context,
    SignupFailure? error,
    InvitationPreview? preview,
  ) {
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
          if (preview != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (preview.club == null && preview.logo != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      preview.logo!,
                      width: 52,
                      height: 52,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.groups_outlined, size: 36),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        preview.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        preview.role,
                        style: TextStyle(color: scheme.secondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ] else
            const Text('Ce serveur ne propose pas encore l’aperçu du club.'),
          if (!HollyLink.hosted(
            context.routeData.queryParams.getString('host'),
          ))
            Text(
              context.routeData.queryParams.getString('host'),
              style: TextStyle(color: scheme.onPrimary),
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
            KeyedSubtree(
              key: _errorKey,
              child: _buildErrorBanner(context, error.message),
            ),
            if (error.suggestLogin)
              TextButton(onPressed: _login, child: const Text('Se connecter')),
            const SizedBox(height: 16),
          ],

          // Username
          TextFormField(
            controller: _usernameController,
            keyboardType: TextInputType.name,
            autofillHints: const [AutofillHints.newUsername],
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,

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
            validator: (value) => validPassword(value ?? '')
                ? null
                : 'Respectez les quatre critères ci-dessous.',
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
          const SizedBox(height: RideSpacing.gap),
          ValueListenableBuilder(
            valueListenable: _passwordController,
            builder: (_, value, _) =>
                PasswordRequirements(password: value.text),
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
      onPressed: _submitting ? null : () => _onSubmit(context),
      icon: const Icon(Icons.person_add_rounded, size: 18),
      label: Text(
        _submitting
            ? "Inscription…"
            : ClubScope.customOf(context) != null
            ? "Créer mon compte"
            : "S'inscrire",
      ),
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
}
