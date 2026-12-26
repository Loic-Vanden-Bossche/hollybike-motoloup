import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/image/type/geolocated_event_image.dart';
import 'package:hollybike/journey/utils/replay_memories.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/user_journey/screens/user_journey_map.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

/// Match against published stage geometry only. The player independently
/// re-fetches the permitted album before seeking to the selected moment.
class PhotoPassage extends StatefulWidget {
  final int eventId;
  final GeolocatedEventImage photo;
  const PhotoPassage({super.key, required this.eventId, required this.photo});

  @override
  State<PhotoPassage> createState() => _PhotoPassageState();
}

bool _matches((Uint8List, GeolocatedEventImage) input) =>
    photoStops((prepareReplay(utf8.decode(input.$1)), [input.$2])).isNotEmpty;

class _PhotoPassageState extends State<PhotoPassage> {
  late final _details = context
      .read<EventRepository>()
      .currentOrFetchEventDetails(widget.eventId);
  http.Client? _client;

  @override
  void dispose() {
    _client?.close();
    super.dispose();
  }

  Uri? _trackUrl(String? file) {
    final url = file == null ? null : Uri.tryParse(file);
    if (url == null ||
        url.host.isEmpty ||
        !{'https', 'http'}.contains(url.scheme)) {
      return null;
    }
    return url;
  }

  Future<void> _open(EventDetails details) async {
    if (_client != null) return;
    final client = http.Client();
    setState(() => _client = client);
    try {
      for (final step in details.journeySteps) {
        if (!mounted) return;
        final file = step.journey.file;
        final url = _trackUrl(file);
        if (file == null || url == null) continue;
        try {
          final response = await client
              .get(url)
              .timeout(const Duration(seconds: 8));
          if (response.statusCode != 200 ||
              response.bodyBytes.length > 16000000) {
            continue;
          }
          if (!await compute(_matches, (response.bodyBytes, widget.photo))) {
            continue;
          }
        } catch (_) {
          if (!mounted) return;
          continue;
        }
        if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            settings: PhotoReplaySettings(widget.photo.id),
            builder: (_) => UserJourneyMapScreen(
              eventId: details.event.id,
              stepId: step.id,
              fileUrl: file,
              title: step.name ?? details.event.name,
            ),
          ),
        );
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Aucun passage disponible près de cette photo.'),
          ),
        );
      }
    } finally {
      client.close();
      if (mounted) setState(() => _client = null);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<EventDetails>(
    future: _details,
    builder: (context, snapshot) {
      final details = snapshot.data;
      final available =
          details != null &&
          details.event.id == widget.eventId &&
          details.event.status == EventStatusState.finished &&
          details.journeySteps.any(
            (step) => _trackUrl(step.journey.file) != null,
          );
      return ContentReveal(
        ready: available,
        resize: true,
        child: available
            ? Padding(
                padding: const EdgeInsets.only(top: 10),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: _client == null ? () => _open(details) : null,
                    icon: _client == null
                        ? const Icon(Icons.threed_rotation_rounded)
                        : const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                    label: const Text(
                      'Revivre ce passage en 3D',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              )
            : const SizedBox.shrink(),
      );
    },
  );
}
