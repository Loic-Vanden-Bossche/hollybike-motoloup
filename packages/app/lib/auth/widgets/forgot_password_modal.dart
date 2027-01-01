import 'package:hollybike/auth/widgets/auth_server_field.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/profile/bloc/edit_profile_bloc/edit_profile_bloc.dart';
import 'package:hollybike/profile/bloc/edit_profile_bloc/edit_profile_event.dart';
import 'package:hollybike/profile/bloc/edit_profile_bloc/edit_profile_state.dart';
import 'package:hollybike/profile/services/profile_repository.dart';
import 'package:hollybike/auth/widgets/auth_notice.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:hollybike/ui/widgets/modal/glass_dialog.dart';

class ForgotPasswordModal extends StatefulWidget {
  final String Function(String) formatHostFromInput;

  final String initialHost;
  final String initialEmail;

  const ForgotPasswordModal({
    super.key,
    required this.formatHostFromInput,
    required this.initialHost,
    required this.initialEmail,
  });

  @override
  State<ForgotPasswordModal> createState() => _ForgotPasswordModalState();
}

class _ForgotPasswordModalState extends State<ForgotPasswordModal> {
  final _formKey = GlobalKey<FormState>();
  bool _sending = false;
  String? _error;
  late final TextEditingController _hostController;
  late final TextEditingController _emailController;

  @override
  void initState() {
    super.initState();
    _hostController = TextEditingController(text: widget.initialHost);
    _emailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _hostController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _onSubmit(BuildContext context) {
    if (_sending || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _error = null;
    });
    context.read<EditProfileBloc>().add(
      ResetPassword(
        email: _emailController.text.trim(),
        host: widget.formatHostFromInput(_hostController.text.trim()),
      ),
    );
  }

  void _onResult(BuildContext context, EditProfileState state) {
    if (state is ResetPasswordSuccess) {
      if (ModalRoute.isCurrentOf(context) == true) Navigator.pop(context, true);
      return;
    }
    final message = switch (state) {
      ResetPasswordNotAvailable() =>
        'Réinitialisation indisponible. Contactez un administrateur du club.',
      ResetPasswordFailure() => 'Envoi impossible. Vérifiez votre connexion et le serveur, puis réessayez.',
      _ => null,
    };
    if (message == null) return;
    setState(() {
      _sending = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          EditProfileBloc(profileRepository: context.read<ProfileRepository>()),
      child: BlocListener<EditProfileBloc, EditProfileState>(
        listener: _onResult,
        child: Builder(builder: _dialog),
      ),
    );
  }

  Widget _dialog(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GlassDialog(
      title: 'Mot de passe oublié',
      onClose: () => Navigator.of(context).pop(),
      body: Form(
        key: _formKey,
        onChanged: () {
          if (_error != null) setState(() => _error = null);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_error case final message?)
              AuthNotice(message, alignment: .45)
            else
              Text(
                'Recevez un lien de réinitialisation à cette adresse.',
                style: TextStyle(
                  color: scheme.onPrimaryContainer,
                  fontSize: 13,
                  fontVariations: const [FontVariation.weight(450)],
                ),
              ),
            const SizedBox(height: 20),

            // Email field
            TextFormField(
              controller: _emailController,
              readOnly: _sending,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.done,
              style: TextStyle(
                color: scheme.onPrimary,
                fontSize: 14,
                fontVariations: const [FontVariation.weight(500)],
              ),
              onEditingComplete: _sending ? null : () => _onSubmit(context),
              validator: (value) => _emailValidator(value?.trim()),
              decoration: buildGlassInputDecoration(
                context,
                labelText: 'Adresse e-mail',
                suffixIcon: Icon(
                  Icons.alternate_email_rounded,
                  size: 17,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: AuthServerField(
                controller: _hostController,
                enabled: !_sending,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _sending ? null : () => _onSubmit(context),
          child: Text(_sending ? 'Envoi…' : 'Envoyer'),
        ),
      ],
    );
  }

  String? _emailValidator(String? inputText) {
    if (inputText == null || inputText.isEmpty) {
      return "Ce champ ne peut pas être vide.";
    }
    if (!RegExp(r"^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$")
        .hasMatch(inputText)) {
      return "Adresse e-mail invalide.";
    }
    return null;
  }
}
