/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auth/widgets/password_requirements.dart';
import 'package:hollybike/profile/bloc/edit_profile_bloc/edit_profile_bloc.dart';
import 'package:hollybike/profile/bloc/edit_profile_bloc/edit_profile_event.dart';
import 'package:hollybike/profile/bloc/edit_profile_bloc/edit_profile_state.dart';
import 'package:hollybike/profile/services/profile_repository.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';

import 'profile_form.dart';

class UpdatePasswordModal extends StatefulWidget {
  const UpdatePasswordModal({
    super.key,
    required this.email,
    required this.username,
  });
  final String username;
  final String email;

  static Future<String?> show(
    BuildContext context, {
    required String email,
    required String username,
  }) {
    final repository = context.read<ProfileRepository>();
    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => BlocProvider(
          // Profile and password edits share success states. Isolate their listeners.
          create: (_) => EditProfileBloc(profileRepository: repository),
          child: UpdatePasswordModal(email: email, username: username),
        ),
      ),
    );
  }

  @override
  State<UpdatePasswordModal> createState() => _UpdatePasswordModalState();
}

class _UpdatePasswordModalState extends State<UpdatePasswordModal> {
  late final _owner = context.read<AuthBloc>().state.authSession?.key;
  final _form = GlobalKey<FormState>();
  final _feedback = GlobalKey();
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  final _currentFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmationFocus = FocusNode();
  bool _submitted = false;
  bool _busy = false;
  bool _resetting = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _confirmation.dispose();
    _currentFocus.dispose();
    _passwordFocus.dispose();
    _confirmationFocus.dispose();
    super.dispose();
  }

  bool get _active =>
      _owner != null &&
      context.read<AuthBloc>().state.authSession?.key == _owner;

  void _save() {
    if (_busy || !_active) return;
    final valid = _form.currentState!.validate();
    setState(() {
      _busy = valid;
      _submitted = true;
      _error = null;
    });
    if (!valid) {
      if (_current.text.isEmpty) {
        _currentFocus.requestFocus();
      } else if (!validPassword(_password.text)) {
        _passwordFocus.requestFocus();
      } else {
        _confirmationFocus.requestFocus();
      }
      return;
    }
    FocusScope.of(context).unfocus();
    context.read<EditProfileBloc>().add(
      ChangeProfilePassword(
        oldPassword: _current.text,
        newPassword: _password.text,
      ),
    );
  }

  Future<void> _reset() async {
    if (_busy || !_active) return;
    FocusScope.of(context).unfocus();
    final confirmed = await showGlassConfirmationDialog(
      context: context,
      title: 'Mot de passe oublié ?',
      message: 'Envoyer un lien de réinitialisation à ${widget.email} ?',
      confirmLabel: 'Envoyer',
    );
    if (!mounted || confirmed != true || !_active || _busy) return;
    setState(() {
      _busy = true;
      _resetting = true;
      _error = null;
    });
    context.read<EditProfileBloc>().add(
      ResetPassword(email: widget.email, host: _owner?.host),
    );
  }

  void _onResult(BuildContext context, EditProfileState state) {
    if (!_active || state.status == EditProfileStatus.loading) return;
    if (state is EditProfileLoadSuccess || state is ResetPasswordSuccess) {
      if (state is EditProfileLoadSuccess) TextInput.finishAutofillContext();
      if (ModalRoute.isCurrentOf(context) == true) {
        Navigator.pop(
          context,
          state is EditProfileLoadSuccess
              ? state.successMessage
              : 'E-mail de réinitialisation envoyé.',
        );
      }
      return;
    }
    final message = switch (state) {
      EditProfileLoadFailure() => state.errorMessage,
      ResetPasswordFailure() => state.errorMessage,
      ResetPasswordNotAvailable() =>
        'Réinitialisation indisponible. Contactez un administrateur du club.',
      _ => null,
    };
    setState(() {
      _busy = false;
      _resetting = false;
      _error = message;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final feedback = _feedback.currentContext;
      if (feedback != null) Scrollable.ensureVisible(feedback);
    });
  }

  @override
  Widget build(BuildContext context) {
    const title = 'Mot de passe';
    final theme = Theme.of(context);
    final session = context.select<AuthBloc, SessionKey?>(
      (bloc) => bloc.state.authSession?.key,
    );
    if (session == null || session != _owner) {
      return const ProfileFormPage(
        title: title,
        child: Text('Ce compte n’est plus actif.'),
      );
    }

    return BlocListener<EditProfileBloc, EditProfileState>(
      listener: _onResult,
      child: PopScope(
        canPop: !_busy,
        child: ProfileFormPage(
          title: title,
          busy: _busy,
          child: AutofillGroup(
            onDisposeAction: AutofillContextAction.cancel,
            child: Form(
              key: _form,
              autovalidateMode: _submitted
                  ? AutovalidateMode.onUserInteraction
                  : AutovalidateMode.disabled,
              onChanged: () {
                if (_error != null) setState(() => _error = null);
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ProfileFormIdentity(
                    name: widget.username,
                    detail: widget.email,
                    leading: CircleAvatar(
                      radius: 24,
                      backgroundColor: theme.colorScheme.secondaryContainer,
                      child: Icon(
                        Icons.shield_outlined,
                        color: theme.colorScheme.secondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: RideSpacing.section),
                  _PasswordField(
                    label: 'Mot de passe actuel',
                    controller: _current,
                    focus: _currentFocus,
                    onComplete: _passwordFocus.requestFocus,
                    current: true,
                    validator: (value) => value == null || value.isEmpty
                        ? 'Saisissez votre mot de passe actuel.'
                        : null,
                  ),
                  if (_error != null)
                    Padding(
                      key: _feedback,
                      padding: const EdgeInsets.only(top: 12),
                      child: ProfileFormError(_error!),
                    ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _busy ? null : _reset,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      child: Text(
                        _resetting ? 'Envoi du lien…' : 'Mot de passe oublié ?',
                      ),
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: .5,
                    ),
                  ),
                  const SizedBox(height: RideSpacing.section),
                  _PasswordField(
                    label: 'Nouveau mot de passe',
                    controller: _password,
                    focus: _passwordFocus,
                    onComplete: _confirmationFocus.requestFocus,
                    validator: (value) => validPassword(value ?? '')
                        ? null
                        : 'Respectez les quatre critères ci-dessous.',
                  ),
                  const SizedBox(height: RideSpacing.gap),
                  ValueListenableBuilder(
                    valueListenable: _password,
                    builder: (_, value, _) =>
                        PasswordRequirements(password: value.text),
                  ),
                  const SizedBox(height: RideSpacing.section),
                  _PasswordField(
                    label: 'Confirmer le mot de passe',
                    controller: _confirmation,
                    focus: _confirmationFocus,
                    onComplete: _save,
                    last: true,
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Confirmez votre nouveau mot de passe.';
                      }
                      if (value != _password.text) {
                        return 'Les mots de passe ne correspondent pas.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: RideSpacing.section),
                  FilledButton.icon(
                    onPressed: _busy ? null : _save,
                    icon: const Icon(Icons.lock_reset_rounded, size: 22),
                    label: Text(
                      _busy && !_resetting ? 'Mise à jour…' : 'Mettre à jour',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PasswordField extends StatefulWidget {
  const _PasswordField({
    required this.label,
    required this.controller,
    required this.focus,
    required this.onComplete,
    required this.validator,
    this.current = false,
    this.last = false,
  });
  final String label;
  final TextEditingController controller;
  final FocusNode focus;
  final VoidCallback onComplete;
  final FormFieldValidator<String> validator;
  final bool current;
  final bool last;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ProfileField(
      label: widget.label,
      child: TextFormField(
        controller: widget.controller,
        focusNode: widget.focus,
        obscureText: _hidden,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.visiblePassword,
        autofillHints: [
          widget.current ? AutofillHints.password : AutofillHints.newPassword,
        ],
        textInputAction: widget.last
            ? TextInputAction.done
            : TextInputAction.next,
        onEditingComplete: widget.onComplete,
        validator: widget.validator,
        decoration: ProfileField.decoration(
          context,
          suffixIcon: IconButton(
            tooltip: _hidden
                ? 'Afficher le mot de passe'
                : 'Masquer le mot de passe',
            onPressed: () => setState(() => _hidden = !_hidden),
            icon: Icon(
              _hidden
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 22,
              color: scheme.onPrimaryContainer,
            ),
          ),
        ),
      ),
    );
  }
}
