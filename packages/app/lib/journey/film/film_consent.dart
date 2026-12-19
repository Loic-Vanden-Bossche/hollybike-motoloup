import 'package:material_ui/material_ui.dart';

class FilmConsentSheet extends StatefulWidget {
  final Map<String, bool> consent;
  final bool publicPhotos;

  const FilmConsentSheet({
    super.key,
    required this.consent,
    required this.publicPhotos,
  });

  @override
  State<FilmConsentSheet> createState() => _FilmConsentSheetState();
}

class _FilmConsentSheetState extends State<FilmConsentSheet> {
  late final values = {...widget.consent};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget choice(
      String key,
      String title,
      String description, {
      bool enabled = true,
    }) => SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(description),
      value: values[key] == true,
      onChanged: enabled ? (v) => setState(() => values[key] = v) : null,
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Text('Ma participation au film', style: theme.textTheme.titleLarge),
            const Text(
              'Pour cette sortie, j’autorise les autres inscrits à inclure ces éléments dans leur film et à le partager en dehors de HollyBike.',
            ),
            choice(
              'photos',
              'Mes photos publiques',
              widget.publicPhotos
                  ? 'Leur emplacement servira à les situer sur le parcours.'
                  : 'Vos photos sont actuellement privées.',
              enabled: widget.publicPhotos,
            ),
            choice(
              'track',
              'Mon trajet GPS',
              'Mon déplacement apparaîtra sur la carte, sans mon nom.',
            ),
            choice('credit', 'Mon pseudo', 'Il figurera au générique.'),
            const Text(
              'Vous pouvez retirer votre accord ici. Les vidéos déjà exportées resteront disponibles chez leurs destinataires.',
            ),
            const SizedBox(height: 4),
            FilledButton(
              onPressed: () => Navigator.pop(context, values),
              child: const Text('Enregistrer mes choix'),
            ),
          ],
        ),
      ),
    );
  }
}
