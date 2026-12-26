import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/profile/widgets/profile_journeys.dart';
import 'package:hollybike/ui/widgets/modal/glass_bottom_modal.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:material_ui/material_ui.dart';

class UserJourneyListModal extends StatelessWidget {
  final ValueChanged<String> fileSelected;
  final MinimalUser user;
  final SessionKey session;

  const UserJourneyListModal({
    super.key,
    required this.fileSelected,
    required this.user,
    required this.session,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: GlassBottomModal(
        blur: false,
        maxContentHeight: 540,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Sélectionner un trajet',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Fermer',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Flexible(
              child: BlocSelector<AuthBloc, AuthState, bool>(
                selector: (state) => state.authSession?.key == session,
                builder: (context, active) {
                  if (!active) {
                    return const Text(
                      'Le compte a changé. Rouvrez l’import depuis la sortie.',
                    );
                  }
                  return ProfileJourneys(
                    user: user,
                    isMe: true,
                    isNested: false,
                    onJourneySelected: (journey) {
                      if (context.read<AuthBloc>().state.authSession?.key !=
                          session) {
                        return;
                      }
                      fileSelected(journey.file);
                      Navigator.pop(context);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
