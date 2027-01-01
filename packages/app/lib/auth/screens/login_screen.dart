/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/theme/widgets/brand.dart';
import 'package:hollybike/theme/widgets/theme_button.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/widgets/auth_notice.dart';
import 'package:hollybike/offline/ride_pause.dart';
import 'package:hollybike/auth/types/login_dto.dart';
import 'package:hollybike/auth/widgets/auth_server_field.dart';
import 'package:hollybike/auth/widgets/forgot_password_modal.dart';
import 'package:hollybike/auth/widgets/signup_link_dialog.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:shared_preferences/shared_preferences.dart';

@RoutePage()
class LoginScreen extends StatefulWidget {
  final Function() onAuthSuccess;
  final bool canPop;

  const LoginScreen({
    super.key,
    required this.onAuthSuccess,
    this.canPop = false,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  // ── Saved defaults ────────────────────────────────────────────────────────
  static const String _defaultHost = "api.hollybike.chbrx.com";
  static const String _lastHostKey = "last-login-host";
  static const String _lastEmailKey = "last-login-email";

  String? _pendingHost;
  String? _pendingEmail;

  // ── Form state ────────────────────────────────────────────────────────────
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _hostController;
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  late final FocusNode _passwordFocus;
  bool _obscurePassword = true;

  bool _submitting = false;
  String? _error;
  bool _resetSent = false;
  RidePause? _paused;

  @override
  void initState() {
    super.initState();
    _hostController = TextEditingController(text: _defaultHost);
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
    _passwordFocus = FocusNode();

    _loadSavedLoginDefaults();
  }

  @override
  void dispose() {
    _hostController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _loadSavedLoginDefaults() async {
    final preferences = await SharedPreferences.getInstance();
    final host = preferences.getString(_lastHostKey)?.trim();
    final email = preferences.getString(_lastEmailKey);

    if (!mounted) return;
    setState(() {
      if (_hostController.text == _defaultHost &&
          host != null &&
          host.isNotEmpty) {
        _hostController.text = host;
      }
      if (_emailController.text.isEmpty && email != null) {
        _emailController.text = email;
      }
    });
  }

  Future<void> _saveLoginDefaults() async {
    final pendingHost = _pendingHost;
    final pendingEmail = _pendingEmail;
    if (pendingHost == null || pendingEmail == null) return;

    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_lastHostKey, pendingHost);
    await preferences.setString(_lastEmailKey, pendingEmail);
  }

  Future<void> _onSubmit() async {
    if (_submitting) return;
    if (_formKey.currentState!.validate()) {
      FocusScope.of(context).unfocus();
      _pendingHost = _hostController.text.trim();
      _pendingEmail = _emailController.text.trim();

      setState(() {
        _submitting = true;
        _error = null;
        _resetSent = false;
        _obscurePassword = true;
      });
      _paused = RidePause.capture(context);
      final allowed = await prepareSessionChange(context);
      if (!mounted) return;
      if (!allowed) {
        setState(() => _submitting = false);
        return;
      }
      BlocProvider.of<AuthBloc>(context).add(
        AuthLogin(
          host: _formatHostFromInput(_pendingHost!),
          loginDto: LoginDto(
            email: _pendingEmail!,
            password: _passwordController.text,
          ),
        ),
      );
    }
  }

  String _formatHostFromInput(String input) {
    if (kReleaseMode && input.startsWith("http://")) {
      return input.replaceFirst("http://", "https://");
    }
    if (!input.startsWith("http")) {
      if (!kReleaseMode &&
          RegExp(r"^\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}").hasMatch(input)) {
        return "http://$input";
      }
      return "https://$input";
    }
    return input;
  }

  String? _inputValidator(String? value) {
    if (value == null || value.isEmpty) {
      return "Ce champ ne peut pas être vide.";
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.primary,
      resizeToAvoidBottomInset: true,
      body: BlocListener<AuthBloc, AuthState>(
        listener: (context, state) {
          if (_submitting && state is AuthFailure && state is! SignupFailure) {
            _paused?.offerRecovery(context, state.message);
            setState(() {
              _submitting = false;
              _error = state.message;
            });
          }
          if (state is AuthConnected) {
            if (_submitting) _saveLoginDefaults();
            setState(() => _submitting = false);
            widget.onAuthSuccess();
            if (widget.canPop) {
              context.router.maybePop();
            }
          }
        },
        child: Stack(
          children: [
            const Positioned.fill(child: RideBackdrop()),
            // ── Scrollable content ────────────────────────────────────────
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.symmetric(
                      horizontal: constraints.maxWidth < 360
                          ? RideSpacing.gap
                          : RideSpacing.section,
                    ),
                    child: ConstrainedBox(
                      // constraints.maxHeight shrinks when the keyboard
                      // appears (Scaffold resizeToAvoidBottomInset:true),
                      // so the column naturally scrolls to keep form visible
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(height: 32),
                          const HollyBrand(),
                          const SizedBox(height: 24),
                          _buildCard(context, _submitting),
                          const SizedBox(height: RideSpacing.inset),
                          const ThemePicker(),
                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            // ── canPop back button ────────────────────────────────────────
            if (widget.canPop)
              Positioned(
                top: MediaQuery.of(context).padding.top + 12,
                left: 16,
                child: BackButton(
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.primaryContainer.withValues(
                      alpha: .9,
                    ),
                    foregroundColor: scheme.onPrimary,
                  ),
                  onPressed: () => context.router.maybePop(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ── Glass card ────────────────────────────────────────────────────────────

  Widget _buildCard(BuildContext context, bool isLoading) {
    final scheme = Theme.of(context).colorScheme;

    final floatLabels =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(14) > 18;
    final labels = floatLabels
        ? FloatingLabelBehavior.always
        : FloatingLabelBehavior.auto;

    final formContent = Form(
      key: _formKey,
      onChanged: () {
        if (_error != null || _resetSent) {
          setState(() {
            _error = null;
            _resetSent = false;
          });
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ───────────────────────────────────────────────────────
          Text(
            'Connexion',
            style: TextStyle(
              color: scheme.onPrimary,
              fontSize: 22,
              fontVariations: const [FontVariation.weight(750)],
            ),
          ),
          const SizedBox(height: RideSpacing.section),

          if (_error case final message?) ...[
            AuthNotice(message),
            const SizedBox(height: RideSpacing.inset),
          ] else if (_resetSent) ...[
            const AuthNotice(
              'Si un compte correspond à l’adresse indiquée, vous recevrez un lien par e-mail.',
              success: true,
            ),
            const SizedBox(height: RideSpacing.inset),
          ],

          // ── Email field ───────────────────────────────────────────────────
          TextFormField(
            controller: _emailController,
            readOnly: isLoading,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.next,
            style: TextStyle(
              color: scheme.onPrimary,
              fontSize: 14,
              fontVariations: const [FontVariation.weight(500)],
            ),
            onEditingComplete: () => _passwordFocus.requestFocus(),
            validator: (value) => _inputValidator(value?.trim()),
            decoration: buildGlassInputDecoration(
              context,
              labelText: 'Adresse e-mail',
              suffixIcon: Icon(
                Icons.alternate_email_rounded,
                size: 17,
                color: scheme.onPrimaryContainer,
              ),
            ).copyWith(floatingLabelBehavior: labels),
          ),
          const SizedBox(height: RideSpacing.inset),

          // ── Password field ────────────────────────────────────────────────
          TextFormField(
            controller: _passwordController,
            readOnly: isLoading,
            focusNode: _passwordFocus,
            obscureText: _obscurePassword,
            autofillHints: const [AutofillHints.password],
            textInputAction: TextInputAction.done,
            style: TextStyle(
              color: scheme.onPrimary,
              fontSize: 14,
              fontVariations: const [FontVariation.weight(500)],
            ),
            onEditingComplete: isLoading ? null : _onSubmit,
            validator: _inputValidator,
            decoration: buildGlassInputDecoration(
              context,
              labelText: 'Mot de passe',
              suffixIcon: IconButton(
                tooltip: _obscurePassword
                    ? 'Afficher le mot de passe'
                    : 'Masquer le mot de passe',
                onPressed: isLoading
                    ? null
                    : () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                  size: 17,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ).copyWith(floatingLabelBehavior: labels),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: isLoading
                  ? null
                  : () => _showForgotPasswordModal(context),
              child: const Text('Mot de passe oublié ?'),
            ),
          ),
          const Divider(height: RideSpacing.inset),
          SizedBox(
            width: double.infinity,
            child: AuthServerField(
              controller: _hostController,
              enabled: !isLoading,
            ),
          ),
          const SizedBox(height: RideSpacing.inset),
          _buildSubmitButton(context, isLoading),
          const SizedBox(height: RideSpacing.gap),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: isLoading
                  ? null
                  : () => _signupLinkDialogBuilder(context),
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text(
                'J’ai une invitation',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );

    return AuthPanel(child: formContent);
  }

  // ── Submit button ─────────────────────────────────────────────────────────

  Widget _buildSubmitButton(BuildContext context, bool isLoading) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: isLoading ? null : _onSubmit,
        child: isLoading && !MediaQuery.disableAnimationsOf(context)
            ? SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  color: scheme.onPrimary,
                  semanticsLabel: "Connexion en cours",
                  strokeWidth: 2,
                ),
              )
            : Text(isLoading ? 'Connexion…' : 'Se connecter'),
      ),
    );
  }

  // ── Dialogs ───────────────────────────────────────────────────────────────

  Future<void> _showForgotPasswordModal(BuildContext context) async {
    // Keep the keyboard closed when the dialog restores the login route.
    FocusScope.of(context).focusedChild?.unfocus();
    setState(() {
      _obscurePassword = true;
      _resetSent = false;
    });
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => ForgotPasswordModal(
        formatHostFromInput: _formatHostFromInput,
        initialHost: _hostController.text.trim(),
        initialEmail: _emailController.text.trim(),
      ),
    );
    if (sent == true && mounted) {
      setState(() {
        _error = null;
        _resetSent = true;
      });
    }
  }

  Future<void> _signupLinkDialogBuilder(BuildContext context) {
    return showDialog(
      context: context,
      builder: (BuildContext context) =>
          SignupLinkDialog(canPop: widget.canPop),
    );
  }
}
