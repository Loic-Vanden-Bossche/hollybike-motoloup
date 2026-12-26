import 'package:hollybike/auth/widgets/auth_server_field.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/profile/bloc/edit_profile_bloc/edit_profile_bloc.dart';
import 'package:hollybike/profile/bloc/edit_profile_bloc/edit_profile_event.dart';
import 'package:hollybike/profile/bloc/edit_profile_bloc/edit_profile_state.dart';
import 'package:hollybike/profile/services/profile_repository.dart';
import 'package:hollybike/shared/widgets/app_toast.dart';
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

  void _onSubmit(BuildContext blocContext) {
    if (_formKey.currentState!.validate()) {
      BlocProvider.of<EditProfileBloc>(blocContext).add(
        ResetPassword(
          email: _emailController.text.trim(),
          host: widget.formatHostFromInput(_hostController.text.trim()),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => EditProfileBloc(
        profileRepository: RepositoryProvider.of<ProfileRepository>(context),
      ),
      child: Builder(
        builder: (blocContext) {
          return BlocConsumer<EditProfileBloc, EditProfileState>(
            listener: (context, state) {
              if (state is ResetPasswordSuccess) {
                Toast.showSuccessToast(
                  context,
                  "Un email de réinitialisation vous a été envoyé.",
                );
                Navigator.of(context).pop();
              }
              if (state is ResetPasswordFailure) {
                Toast.showErrorToast(context, state.errorMessage);
              }
              if (state is ResetPasswordNotAvailable) {
                Toast.showErrorToast(
                  context,
                  "La réinitialisation de mot de passe n'est pas disponible, veuillez contacter votre administrateur.",
                );
              }
            },
            builder: (context, state) {
              final isLoading = state is ResetPasswordInProgress;
              final scheme = Theme.of(context).colorScheme;

              return GlassDialog(
                title: 'Mot de passe oublié',
                onClose: () => Navigator.of(context).pop(),
                body: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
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
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.done,
                        style: TextStyle(
                          color: scheme.onPrimary,
                          fontSize: 14,
                          fontVariations: const [FontVariation.weight(500)],
                        ),
                        onEditingComplete: isLoading
                            ? null
                            : () => _onSubmit(blocContext),
                        validator: (value) => _emailValidator(value?.trim()),
                        decoration: buildGlassInputDecoration(
                          context,
                          labelText: 'Adresse e-mail',
                          suffixIcon: Icon(
                            Icons.alternate_email_rounded,
                            size: 17,
                            color: scheme.onPrimary.withValues(alpha: 0.30),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: AuthServerField(
                          controller: _hostController,
                          enabled: !isLoading,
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
                    onPressed: isLoading ? null : () => _onSubmit(blocContext),
                    child: Text(isLoading ? 'Envoi…' : 'Envoyer'),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  String? _emailValidator(String? inputText) {
    if (inputText == null || inputText.isEmpty) {
      return "Ce champ ne peut pas être vide.";
    }
    if (!RegExp(r"^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$")
        .hasMatch(inputText)) {
      return "Adresse email invalide.";
    }
    return null;
  }
}
