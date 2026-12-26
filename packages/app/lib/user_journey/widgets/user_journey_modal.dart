/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/app/holly_link.dart';
import 'package:hollybike/app/share_link.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_event.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_state.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/services/participation/event_participation_repository.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/rider/rider_screen.dart';
import 'package:hollybike/shared/widgets/app_toast.dart';
import 'package:hollybike/shared/widgets/bloc_provided_builder.dart';
import 'package:hollybike/user_journey/debrief/ride_debrief.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:hollybike/ui/widgets/modal/glass_bottom_modal.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/user_journey/bloc/user_journey_details_bloc.dart';
import 'package:hollybike/user_journey/bloc/user_journey_details_event.dart';
import 'package:hollybike/user_journey/bloc/user_journey_details_state.dart';
import 'package:hollybike/user_journey/services/user_journey_repository.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:intl/intl.dart';

import '../../event/bloc/event_details_bloc/event_details_bloc.dart';

enum JourneyModalAction {
  share,
  journal,
  resetJourney,
  deleteJourney,
  downloadJourney,
}

class UserJourneyModal extends StatefulWidget {
  final UserJourney journey;
  final bool isCurrentEvent;
  final Widget? personalBalance;
  final int? stepId;
  final MinimalUser? user;
  final void Function()? onDeleted;

  const UserJourneyModal({
    super.key,
    required this.journey,
    required this.isCurrentEvent,
    this.personalBalance,
    this.stepId,
    this.user,
    this.onDeleted,
  });

  Future<void> show(BuildContext context) {
    final event = context.read<EventDetailsBloc?>();
    return showModalBottomSheet<void>(
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      context: context,
      builder: (_) => event == null
          ? this
          : BlocProvider<EventDetailsBloc>.value(value: event, child: this),
    );
  }

  @override
  State<UserJourneyModal> createState() => _UserJourneyModalState();
}

class _UserJourneyModalState extends State<UserJourneyModal> {
  Widget _eventBlocNullable(
    BuildContext context,
    Widget Function(BuildContext, bool isLoading) builder,
  ) {
    final eventDetailsBloc = context.read<EventDetailsBloc?>();

    if (eventDetailsBloc == null) {
      return builder(context, false);
    }

    return BlocConsumer(
      bloc: eventDetailsBloc,
      listener: (context, state) {
        if (state is UserJourneyReset) {
          Navigator.of(context).pop();
          Toast.showSuccessToast(context, 'Parcours réinitialisé');
        }
      },
      builder: (context, state) {
        return builder(context, state is EventOperationInProgress);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => UserJourneyDetailsBloc(
        userJourneyRepository: RepositoryProvider.of<UserJourneyRepository>(
          context,
        ),
        eventParticipationRepository:
            RepositoryProvider.of<EventParticipationRepository>(context),
        eventRepository: RepositoryProvider.of<EventRepository>(context),
        journeyId: widget.journey.id,
      ),
      child: _eventBlocNullable(context, (context, isEventLoading) {
        return BlocConsumer<UserJourneyDetailsBloc, UserJourneyDetailsState>(
          listener: (context, state) {
            if (state is UserJourneyDeleted) {
              widget.onDeleted?.call();
              Navigator.of(context).pop();
              Toast.showSuccessToast(context, 'Parcours supprimé');
            }

            if (state is UserJourneyOperationSuccess) {
              Toast.showSuccessToast(context, state.successMessage);
            }

            if (state is UserJourneyOperationFailure) {
              Toast.showErrorToast(context, state.errorMessage);
            }
          },
          builder: (context, userJourneyState) {
            final isLoading =
                userJourneyState is UserJourneyOperationInProgress ||
                isEventLoading;

            return _buildContent(isLoading);
          },
        );
      }),
    );
  }

  Widget _buildContent(bool isLoading) {
    return GlassBottomModal(
      maxContentHeight: MediaQuery.sizeOf(context).height * .82,
      contentPadding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      child: BlocProvidedBuilder<ProfileBloc, ProfileState>(
        builder: (context, bloc, _) {
          final currentProfileEvent = bloc.currentProfile;
          final currentUserId = (currentProfileEvent is ProfileLoadSuccessEvent
              ? currentProfileEvent.profile.id
              : null);
          final isCurrentUser =
              widget.user?.id == null || (currentUserId == widget.user?.id);

          return Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(context, isCurrentUser, isLoading),
                const SizedBox(height: 10),
                Expanded(
                  child: RideDebrief(
                    journey: widget.journey,
                    rider: isCurrentUser ? null : widget.user?.username,
                    personalBalance: isCurrentUser && widget.isCurrentEvent
                        ? widget.personalBalance
                        : null,
                    load: context.read<UserJourneyRepository>().debrief,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    bool isCurrentUser,
    bool isLoading,
  ) {
    final step = widget.journey.stepName?.trim();
    final rider = isCurrentUser ? null : widget.user?.username;
    final title = step != null && step.isNotEmpty
        ? (rider == null ? step : '$step · $rider')
        : (rider == null ? _getTitle() : 'Trajet de $rider');
    return Row(
      spacing: 8,
      children: [
        if (isCurrentUser)
          _buildActionButton(context, isLoading)
        else
          IconButton(
            tooltip: 'Fermer',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.pop(context),
          ),
        Expanded(
          child: Tooltip(
            message: title,
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        IconButton.filledTonal(
          tooltip: 'Voir sur la carte',
          icon: const Icon(Icons.map_outlined),
          onPressed: () => context.router.push(
            UserJourneyMapRoute(
              fileUrl: widget.journey.file,
              eventId:
                  widget.journey.eventId ??
                  context
                      .read<EventDetailsBloc?>()
                      ?.state
                      .eventDetails
                      ?.event
                      .id,
              stepId: widget.journey.stepId ?? widget.stepId,
              journeyId: widget.journey.id,
              title: _getTitle(),
            ),
          ),
        ),
      ],
    );
  }

  String _getTitle() {
    final titleLabel = widget.journey.titleLabel;
    if (titleLabel != null && titleLabel.isNotEmpty) {
      return titleLabel;
    }
    final date = DateFormat('dd-MM-yyyy')
        .format(widget.journey.createdAt.toLocal());
    return 'Parcours du $date';
  }

  Widget _buildActionButton(BuildContext context, bool isLoading) {
    return SizedBox(
      height: 50,
      child: AnimatedCrossFade(
        firstChild: GlassPopupMenuButton<JourneyModalAction>(
          icon: const GlassPopupMenuTriggerIcon(icon: Icons.tune_rounded),
          onSelected: (action) => _handleModalAction(context, action),
          itemBuilder: (context) => _buildJourneyActions(),
        ),
        secondChild: const Padding(
          padding: EdgeInsets.all(5.0),
          child: AspectRatio(
            aspectRatio: 1,
            child: CircularProgressIndicator(),
          ),
        ),
        crossFadeState: isLoading
            ? CrossFadeState.showSecond
            : CrossFadeState.showFirst,
        duration: const Duration(milliseconds: 300),
      ),
    );
  }

  void _handleModalAction(BuildContext context, JourneyModalAction action) {
    switch (action) {
      case JourneyModalAction.share:
        shareLink(
          context,
          Uri.https(HollyLink.site, '/user-journey/${widget.journey.id}'),
        );
      case JourneyModalAction.journal:
        final me = context.read<ProfileBloc>().currentProfile;
        if (me is ProfileLoadSuccessEvent && widget.user?.id == me.profile.id) {
          RiderEntry.open(
            context,
            owner: me.profile.id,
            journeyId: widget.journey.id,
          );
        }
        break;
      case JourneyModalAction.resetJourney:
        _onResetJourney(context);
        break;
      case JourneyModalAction.deleteJourney:
        _onDeleteJourney(context);
        break;
      case JourneyModalAction.downloadJourney:
        context.read<UserJourneyDetailsBloc>().add(
          DownloadUserJourney(fileName: _getJourneyFileName()),
        );
        break;
    }
  }

  void _onResetJourney(BuildContext context) async {
    final confirmed = await showGlassConfirmationDialog(
      context: context,
      title: 'Réinitialiser le parcours',
      message: 'Le parcours sera dissocié de l\'événement, mais restera disponible dans votre historique.',
      cancelLabel: 'Annuler',
      confirmLabel: 'Confirmer',
    );

    if (confirmed == true && context.mounted) {
      context.read<EventDetailsBloc>().add(
        ResetUserJourney(stepId: widget.stepId),
      );
    }
  }

  void _onDeleteJourney(BuildContext context) async {
    final confirmed = await showGlassConfirmationDialog(
      context: context,
      title: 'Supprimer le parcours',
      message: 'Le parcours sera définitivement supprimé.',
      cancelLabel: 'Annuler',
      confirmLabel: 'Confirmer',
      destructiveConfirm: true,
    );

    if (confirmed == true && context.mounted) {
      context.read<UserJourneyDetailsBloc>().add(DeleteUserJourney());
    }
  }

  String _getJourneyFileName() {
    final date = DateFormat('dd-MM-yyyy')
        .format(widget.journey.createdAt.toLocal());
    final uniqueKey = DateTime.now().microsecondsSinceEpoch.toString();
    return 'parcours_${date}_$uniqueKey.gpx';
  }

  List<PopupMenuItem<JourneyModalAction>> _buildJourneyActions() {
    final actions = <PopupMenuItem<JourneyModalAction>>[];

    if (widget.isCurrentEvent) {
      actions.add(
        glassPopupMenuItem(
          value: JourneyModalAction.resetJourney,
          icon: Icons.restart_alt_rounded,
          label: 'Réinitialiser le parcours',
        ),
      );
    } else {
      actions.add(
        glassPopupMenuItem(
          value: JourneyModalAction.deleteJourney,
          icon: Icons.delete_rounded,
          label: 'Supprimer le parcours',
        ),
      );
    }

    return [
      if (!widget.isCurrentEvent && widget.user != null)
        glassPopupMenuItem(
          value: JourneyModalAction.journal,
          icon: Icons.auto_stories_outlined,
          label: 'Ouvrir dans mon carnet',
        ),
      if (canShareLink(context) &&
          (widget.isCurrentEvent || widget.journey.eventId != null))
        glassPopupMenuItem(
          value: JourneyModalAction.share,
          icon: Icons.share_outlined,
          label: 'Partager le lien du trajet',
        ),
      glassPopupMenuItem(
        value: JourneyModalAction.downloadJourney,
        icon: Icons.download_rounded,
        label: 'Télécharger le parcours',
      ),
      ...actions,
    ];
  }
}
