part of 'grand_trip.dart';

Future<void> openFamily(
  BuildContext context,
  String path,
  JsonMap day,
  List<JsonMap> services,
) => openClubPage(
  context,
  (api) => ClubPage(
    title: 'Prévenir un proche',
    request: api.at('$path/family'),
    content: (data, send) => FamilyView(
      day: day,
      services: services,
      host: api.session.host,
      data: data,
      submit: send,
    ),
  ),
);

Uri? familyLink(String host, String token) {
  final base = Uri.tryParse(host);
  if (base == null ||
      !base.isScheme('https') ||
      base.host.isEmpty ||
      base.userInfo.isNotEmpty ||
      !RegExp(r'^[a-zA-Z0-9-]{16,80}$').hasMatch(token)) {
    return null;
  }
  return base.resolve('/proche#$token');
}

class FamilyView extends StatefulWidget {
  final JsonMap day, data;
  final List<JsonMap> services;
  final String host;
  final ClubSubmit submit;
  final DateTime Function() now;
  const FamilyView({
    super.key,
    required this.day,
    required this.data,
    required this.services,
    required this.host,
    required this.submit,
    this.now = DateTime.now,
  });
  @override
  State<FamilyView> createState() => _FamilyState();
}

class _FamilyState extends State<FamilyView> {
  JsonMap get day => widget.day;
  int get now => widget.now().millisecondsSinceEpoch;
  Timer? timer;
  List<JsonMap> get links => rows(
    widget.data,
    'links',
  ).where((l) => l['expires'] > now && l['day'] == day['id']).toList();

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> share([JsonMap? old]) async {
    int service = old?['service'] ?? 0;
    JsonMap? getService() =>
        widget.services.where((s) => s['id'] == service).firstOrNull;
    int offset() =>
        old?['offset'] ?? getService()?['endOffset'] ?? day['endOffset'];
    String name() => old?['title'] ?? getService()?['name'] ?? day['title'];
    int estimate() =>
        math.max((getService()?['end'] ?? day['finish']) as int, now + 3600000);
    int expiry() =>
        math.min(estimate() + 6 * 3600000, now + 30 * 86400000 - 60000);
    final fields = <String, dynamic>{
      'eta': old?['eta'] ?? estimate(),
      'expires': old?['expires'] ?? expiry(),
    };
    bool position = false;
    if (!await _sheet(
          context,
          'Informations visibles',
          'Voir comme mon proche',
          (refresh) => [
            if (old == null)
              _select<int>(
                'Étape partagée',
                service,
                {
                  0: day['title'],
                  for (final s in widget.services) s['id']: s['name'],
                },
                (v) => refresh(() {
                  service = v;
                  fields['eta'] = estimate();
                  fields['expires'] = expiry();
                }),
              )
            else
              Text(old['title']),
            _when(fields, 'eta', 'Arrivée estimée', refresh, offset: offset()),
            if (old == null)
              _when(fields, 'expires', 'Expiration', refresh, offset: offset())
            else
              Text(
                "Expiration · ${_time(old['expires'], offset(), full: true)}",
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Partager une position'),
              subtitle: const Text(
                'Un point saisi à la main. Aucun suivi automatique.',
              ),
              value: position,
              onChanged: (v) => refresh(() => position = v),
            ),
            if (position) ...[
              _number(
                fields,
                'lat',
                'Latitude',
                min: -85,
                max: 85,
                decimal: true,
              ),
              _number(
                fields,
                'lon',
                'Longitude',
                min: -180,
                max: 180,
                decimal: true,
              ),
            ] else if (old?['lat'] != null)
              const Text('L’ancienne position sera retirée.'),
          ],
          hint: 'Toute personne ayant le lien peut consulter les informations choisies jusqu’à sa révocation ou son expiration.',
          validate: () {
            if (fields['eta'] <= now) return 'Choisissez une arrivée future.';
            if (fields['expires'] <= fields['eta'] ||
                fields['expires'] > now + 30 * 86400000) {
              return 'Le lien doit expirer après l’arrivée et dans les 30 prochains jours.';
            }
            return null;
          },
        ) ||
        !mounted) {
      return;
    }
    if (!await _sheet(
          context,
          'Voir comme mon proche',
          old == null ? 'Créer le lien privé' : 'Actualiser le lien',
          (_) => [
            _figure(context, name()),
            Text(
              "Arrivée estimée · ${_time(fields['eta'], offset(), full: true)}",
            ),
            Text(
              position
                  ? "Position · ${fields['lat']}, ${fields['lon']}"
                  : 'Aucune position partagée',
            ),
            Text(
              "Lien valable jusqu’au ${_time(fields['expires'], offset(), full: true)}",
            ),
            const Text(
              'Arrivée non confirmée. Une absence de nouvelles ne confirme pas l’arrivée.',
            ),
          ],
        ) ||
        !mounted) {
      return;
    }
    final ok = await widget.submit({
      'action': old == null ? 'create' : 'update',
      if (old == null) ...{
        'day': day['id'],
        if (service != 0) 'service': service,
        'expires': fields['expires'],
      } else
        'id': old['id'],
      'eta': fields['eta'],
      if (position) ...{'lat': fields['lat'], 'lon': fields['lon']},
    });
    if (!ok || old != null || !mounted) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final url = familyLink(widget.host, widget.data['token'] ?? '');
    if (url == null) {
      _notice(context, 'Lien non récupéré. Révoquez-le avant de réessayer.');
      return;
    }
    await showRideSheet<void>(
      context: context,
      builder: (ctx) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            const RideSheetHeader(
              title: 'Lien privé créé',
              subtitle: 'Copiez ou partagez ce lien maintenant. Il ne sera plus affiché après fermeture.',
            ),
            SelectableText(url.toString()),
            FilledButton.icon(
              onPressed: () =>
                  SharePlus.instance.share(ShareParams(text: url.toString())),
              icon: const Icon(Icons.share_outlined),
              label: const Text('Partager le lien'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fermer'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> confirm(JsonMap link, bool revoke) async {
    final title = revoke ? 'Révoquer le lien' : 'Confirmer mon arrivée';
    if (await confirmClub(
          context,
          title,
          revoke
              ? 'Les personnes ayant ce lien ne pourront plus consulter cette étape.'
              : 'Votre proche verra l’heure de confirmation. La position sera retirée.',
          title,
          destructive: revoke,
        ) &&
        mounted) {
      await widget.submit({
        'action': revoke ? 'revoke' : 'arrive',
        'id': link['id'],
      });
    }
  }

  @override
  Widget build(BuildContext context) => ClubList(
    children: [
      ClubCard(
        day['title'],
        icon: Icons.favorite_outline,
        highlighted: true,
        children: [
          const Text(
            'Seul le détenteur du lien voit les informations choisies. Aucun envoi en continu. Si le réseau se coupe, l’arrivée reste à confirmer.',
          ),
          FilledButton(
            onPressed: () => share(),
            child: const Text('Préparer un lien'),
          ),
        ],
      ),
      for (final link in links)
        ClubCard(
          link['title'],
          children: [
            _figure(
              context,
              link['arrived'] == null
                  ? 'Arrivée non confirmée'
                  : 'Arrivée confirmée',
            ),
            Text(
              _time(link['arrived'] ?? link['eta'], link['offset'], full: true),
            ),
            Text(
              link['lat'] == null
                  ? 'Aucune position partagée'
                  : "Position · ${link['lat']}, ${link['lon']}",
            ),
            Text("Mis à jour le ${clubDate(link['updated'])}"),
            Text("Expiration · ${clubDate(link['expires'])}"),
            if (link['arrived'] == null) ...[
              FilledButton.tonal(
                onPressed: () => confirm(link, false),
                child: const Text('Confirmer mon arrivée'),
              ),
              TextButton(
                onPressed: () => share(link),
                child: const Text('Modifier l’estimation'),
              ),
            ],
            TextButton(
              onPressed: () => confirm(link, true),
              child: const Text('Révoquer le lien'),
            ),
          ],
        ),
    ],
  );
}
