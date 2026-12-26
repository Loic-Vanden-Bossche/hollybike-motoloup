/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:io';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auth/widgets/account_link.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/profile/bloc/edit_profile_bloc/edit_profile_bloc.dart';
import 'package:hollybike/profile/bloc/edit_profile_bloc/edit_profile_event.dart';
import 'package:hollybike/profile/bloc/edit_profile_bloc/edit_profile_state.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/services/profile_repository.dart';
import 'package:hollybike/profile/types/profile.dart';
import 'package:hollybike/profile/widgets/edit_profile/profile_form.dart';
import 'package:hollybike/profile/widgets/edit_profile/update_password_modal.dart';
import 'package:hollybike/profile/widgets/profile_picture_image_picker.dart';
import 'package:hollybike/shared/widgets/profile_pictures/profile_picture.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';

@RoutePage()
class EditProfileScreen extends StatefulWidget implements AutoRouteWrapper {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();

  @override
  Widget wrappedRoute(context) => BlocProvider(
    create: (context) =>
        EditProfileBloc(profileRepository: context.read<ProfileRepository>()),
    child: this,
  );
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final _owner = context.read<AuthBloc>().state.authSession?.key;
  Profile? _profile;
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _descriptionFocus = FocusNode();
  File? _photo;
  bool _dirty = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _descriptionFocus.dispose();
    super.dispose();
  }

  void _changed() {
    final dirty =
        _photo != null ||
        _name.text.trim() != _profile!.username.trim() ||
        _description.text.trim() != (_profile!.role ?? '').trim();
    if (dirty != _dirty || _error != null) {
      setState(() {
        _dirty = dirty;
        _error = null;
      });
    }
  }

  void _save() {
    if (_saving || !_dirty || !_formKey.currentState!.validate()) return;
    if (context.read<AuthBloc>().state.authSession?.key != _owner) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _saving = true;
    });
    final description = _description.text.trim();
    context.read<EditProfileBloc>().add(
      SaveProfileChanges(
        username: _name.text.trim(),
        description: description.isEmpty ? null : description,
        image: _photo,
      ),
    );
  }

  void _saved(BuildContext context, EditProfileState state) {
    if (state is EditProfileLoadFailure) {
      setState(() {
        _saving = false;
        _error = state.errorMessage;
      });
    } else if (state is EditProfileLoadSuccess &&
        ModalRoute.isCurrentOf(context) == true) {
      _notify(state.successMessage);
      Navigator.pop(context);
    }
  }

  void _notify(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmExit() async {
    if (_saving || ModalRoute.isCurrentOf(context) != true) return;
    FocusScope.of(context).unfocus();
    final confirmed = await showGlassConfirmationDialog(
      context: context,
      title: 'Quitter sans enregistrer ?',
      message: 'Les modifications du profil seront perdues.',
      cancelLabel: 'Rester',
      confirmLabel: 'Quitter',
      destructiveConfirm: true,
    );
    if (confirmed == true && mounted) Navigator.pop(context);
  }

  Future<void> _password() async {
    FocusScope.of(context).unfocus();
    final message = await UpdatePasswordModal.show(
      context,
      email: _profile!.email,
      username: _profile!.username,
    );
    if (mounted && message != null) _notify(message);
  }

  void _choosePhoto() {
    showPhotoSheet<void>(
      context,
      builder: (_) => ProfilePictureImagePickerModal(
        onImageSelected: (file) {
          if (!mounted) return;
          setState(() {
            _photo = file;
            _dirty = true;
            _error = null;
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const title = 'Modifier mon profil';
    final session = context.select<AuthBloc, SessionKey?>(
      (bloc) => bloc.state.authSession?.key,
    );
    if (session == null || session != _owner) {
      return const ProfileFormPage(
        title: title,
        child: Text('Ce compte n’est plus actif.'),
      );
    }

    // Populate once so refreshing the profile cannot overwrite unsaved edits.
    if (_profile == null) {
      final bloc = context.watch<ProfileBloc>();
      final load = bloc.currentProfile;
      if (load is! ProfileLoadSuccessEvent || load.session.key != session) {
        return ProfileFormPage(
          title: title,
          child: load is ProfileLoadErrorEvent
              ? Column(
                  children: [
                    const Text('Impossible de charger le profil.'),
                    TextButton.icon(
                      onPressed: () => bloc.add(RetryProfileLoads()),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Réessayer'),
                    ),
                  ],
                )
              : const Center(child: CircularProgressIndicator()),
        );
      }
      _profile = load.profile;
      _name.text = load.profile.username;
      _description.text = load.profile.role ?? '';
    }

    final theme = Theme.of(context);
    return PopScope(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: BlocListener<EditProfileBloc, EditProfileState>(
        listener: _saved,
        child: ProfileFormPage(
          title: title,
          busy: _saving,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ValueListenableBuilder(
                valueListenable: _name,
                child: CircleAvatar(
                  radius: 38,
                  backgroundColor: theme.colorScheme.secondary,
                  child: ProfilePicture(
                    user: _profile!.toMinimalUser(),
                    file: _photo,
                    size: 72,
                  ),
                ),
                builder: (_, value, picture) => ProfileFormIdentity(
                  leading: picture!,
                  name: value.text.trim().isEmpty
                      ? _profile!.username
                      : value.text.trim(),
                  detail: _profile!.association.name,
                  onPhoto: _choosePhoto,
                ),
              ),
              if (_photo != null)
                TextButton.icon(
                  onPressed: () {
                    setState(() => _photo = null);
                    _changed();
                  },
                  icon: const Icon(Icons.undo_rounded),
                  label: const Text('Annuler le changement de photo'),
                ),
              const SizedBox(height: RideSpacing.section),
              Form(
                key: _formKey,
                onChanged: _changed,
                child: Column(
                  children: [
                    ProfileField(
                      label: 'Nom d’utilisateur',
                      child: TextFormField(
                        controller: _name,
                        readOnly: _saving,
                        keyboardType: TextInputType.name,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        onEditingComplete: _descriptionFocus.requestFocus,
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Indiquez un nom d’utilisateur.';
                          }
                          if (value.length > 1000) {
                            return 'Limite de 1 000 caractères.';
                          }
                          return null;
                        },
                        decoration: ProfileField.decoration(context),
                      ),
                    ),
                    const SizedBox(height: RideSpacing.inset),
                    ProfileField(
                      label: 'Description',
                      detail: ValueListenableBuilder(
                        valueListenable: _description,
                        builder: (context, value, _) => Text(
                          value.text.isEmpty
                              ? 'Facultatif'
                              : '${value.text.length} / 255',
                        ),
                      ),
                      child: TextFormField(
                        controller: _description,
                        focusNode: _descriptionFocus,
                        readOnly: _saving,
                        minLines: 2,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.done,
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        validator: (value) => (value?.length ?? 0) > 255
                            ? 'Limite de 255 caractères.'
                            : null,
                        decoration: ProfileField.decoration(
                          context,
                          hint: 'Quelques mots sur vous',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: RideSpacing.inset),
              if (_error != null) ProfileFormError(_error!),
              FilledButton.icon(
                onPressed: _dirty && !_saving ? _save : null,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_rounded, size: 20),
                label: Text(_saving ? 'Enregistrement…' : 'Enregistrer'),
              ),
              const SizedBox(height: 28),
              Semantics(
                header: true,
                child: Text(
                  'Compte et sécurité',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: RideSpacing.gap),
              _AccountActions(host: session.host, onPassword: _password),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountActions extends StatelessWidget {
  const _AccountActions({required this.host, required this.onPassword});
  final String host;
  final VoidCallback onPassword;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final privacy = accountPage(host, delete: false);
    final delete = accountPage(host, delete: true);
    Widget action(
      IconData icon,
      String label, {
      Uri? url,
      bool destructive = false,
    }) {
      final ink = destructive ? scheme.error : scheme.secondary;
      return InkWell(
        onTap: url == null
            ? onPassword
            : () {
                FocusScope.of(context).unfocus();
                openAccountPage(context, url);
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(
            children: [
              Icon(icon, size: 22, color: ink),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: destructive ? ink : scheme.onPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                url == null
                    ? Icons.chevron_right_rounded
                    : Icons.open_in_new_rounded,
                size: url == null ? 22 : 18,
                color: scheme.onPrimaryContainer,
                semanticLabel: url == null ? null : 'Ouvrir dans le navigateur',
              ),
            ],
          ),
        ),
      );
    }

    final divider = Divider(
      indent: 50,
      height: 1,
      color: scheme.outlineVariant.withValues(alpha: .5),
    );
    return Material(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          action(Icons.lock_outline_rounded, 'Changer le mot de passe'),
          if (privacy != null) ...[
            divider,
            action(
              Icons.privacy_tip_outlined,
              'Confidentialité et CGU',
              url: privacy,
            ),
          ],
          if (delete != null) ...[
            divider,
            action(
              Icons.delete_outline_rounded,
              'Supprimer mon compte',
              url: delete,
              destructive: true,
            ),
          ],
        ],
      ),
    );
  }
}
