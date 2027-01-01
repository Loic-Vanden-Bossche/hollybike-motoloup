part of 'travel_documents.dart';

class _AttachmentForm extends StatefulWidget {
  final bool manager;
  final JsonMap? item;
  const _AttachmentForm({required this.manager, this.item});
  @override
  State<_AttachmentForm> createState() => _AttachmentFormState();
}

class _AttachmentFormState extends State<_AttachmentForm> {
  final form = GlobalKey<FormState>();
  late final title = TextEditingController(text: widget.item?['title']);
  final note = TextEditingController();
  late String kind = widget.item?['kind'] ?? 'ticket';
  late bool shared = widget.item?['shared'] == true;
  String? error;
  String format = 'text';
  Uint8List? bytes;
  bool busy = false;
  static const limit = 3145728;

  @override
  void dispose() {
    title.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final file = await FilePicker.pickFile(type: FileType.any);
      if (file == null || !mounted) return;
      var ext = file.extension?.toLowerCase();
      if (ext == 'jpeg') ext = 'jpg';
      if (ext == null || !const {'pdf', 'jpg', 'png'}.contains(ext)) {
        throw const FormatException();
      }
      final data = BytesBuilder(copy: false);
      await for (final part in file.readAsByteStream()) {
        if (data.length + part.length > limit) throw const FormatException();
        data.add(part);
      }
      if (data.isEmpty) throw const FormatException();
      if (!mounted) return;
      bytes = data.takeBytes();
      format = ext;
    } catch (_) {
      error = 'Sélectionnez un PDF, un JPEG ou un PNG de 3 Mo maximum.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _submit() async {
    final invalid = form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      await Scrollable.ensureVisible(
        invalid.first.context,
        alignment: .25,
        duration: const Duration(milliseconds: 220),
      );
      return;
    }
    final content = bytes ?? utf8.encode(note.text.trim());
    if (shared) {
      final agree = await showGlassConfirmationDialog(
        context: context,
        title: 'Partager avec les inscrits ?',
        message: 'Les inscrits pourront enregistrer ce document, y compris ses métadonnées. Vérifiez qu’il ne contient aucun billet nominatif, code privé ou renseignement personnel.',
        confirmLabel: 'Partager le document',
      );
      if (!mounted || agree != true) return;
    }
    if (mounted) {
      Navigator.pop(context, {
        'title': title.text.trim(),
        'kind': kind,
        'shared': shared,
        'format': format,
        'content': base64Encode(content),
      });
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: form,
    autovalidateMode: AutovalidateMode.onUserInteractionIfError,
    child: RideSheetForm(
      title: widget.item == null
          ? 'Ajouter un document'
          : 'Remplacer le document',
      icon: Icons.folder_open_rounded,
      footer: FilledButton(
        onPressed: busy ? null : _submit,
        child: const Text('Enregistrer'),
      ),
      children: [
        TextFormField(
          controller: title,
          minLines: 1,
          maxLines: 2,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
          maxLength: 100,
          textCapitalization: TextCapitalization.sentences,
          validator: (text) =>
              text == null || text.trim().isEmpty ? 'Indiquez un titre.' : null,
          decoration: buildGlassInputDecoration(context, labelText: 'Titre'),
        ),
        RideChoiceField<String>(
          value: kind,
          label: 'Type de document',
          options: _kinds,
          icon: Icons.description_outlined,
          onChanged: (v) => setState(() => kind = v),
        ),
        if (bytes == null) ...[
          TextFormField(
            controller: note,
            textCapitalization: TextCapitalization.sentences,
            validator: (text) {
              final content = (text ?? '').trim();
              if (content.isEmpty) return 'Ajoutez une note ou un fichier.';
              return utf8.encode(content).length > 12000
                  ? 'Raccourcissez la note.'
                  : null;
            },
            minLines: 2,
            maxLines: 6,
            maxLength: 2500,
            decoration: buildGlassInputDecoration(
              context,
              labelText: 'Adresse ou note',
            ),
          ),
          OutlinedButton.icon(
            onPressed: busy ? null : _pick,
            icon: const Icon(Icons.attach_file_rounded),
            label: const Text('Choisir un fichier à la place'),
          ),
          Text(
            'PDF, JPEG ou PNG · 3 Mo maximum',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onPrimaryContainer,
            ),
          ),
        ] else
          ListTile(
            title: Text('${format.toUpperCase()} · ${_size(bytes!.length)}'),
            trailing: IconButton(
              tooltip: 'Retirer le fichier',
              onPressed: () => setState(() {
                bytes = null;
                format = 'text';
              }),
              icon: const Icon(Icons.close),
            ),
          ),
        if (widget.manager && widget.item == null)
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Pour le groupe'),
            value: shared,
            subtitle: Text(
              shared ? 'Tous les inscrits à ce voyage' : 'Pour moi uniquement',
            ),
            onChanged: (v) => setState(() => shared = v),
          )
        else
          Text(shared ? 'Pour le groupe' : 'Pour moi uniquement'),
        if (error != null)
          Semantics(
            liveRegion: true,
            child: Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    ),
  );
}

class _Attachment extends StatefulWidget {
  final String format;
  final Uint8List bytes;
  const _Attachment(this.format, this.bytes);
  @override
  State<_Attachment> createState() => _AttachmentState();
}

class _AttachmentState extends State<_Attachment> {
  static const pdf = MethodChannel('com.hollybike/travel_pdf');
  int page = 0, count = 1;
  bool busy = false;
  Uint8List? image;
  String? error;
  @override
  void initState() {
    super.initState();
    if (widget.format == 'pdf') {
      unawaited(_render(0));
    } else {
      image = widget.bytes;
    }
  }

  Future<void> _render(int index) async {
    setState(() => busy = true);
    try {
      final result = await pdf.invokeMapMethod<String, dynamic>('page', {
        'bytes': widget.bytes,
        'index': index,
      });
      if (!mounted) return;
      image = result!['image'];
      count = result['count'];
      page = index;
    } catch (_) {
      error = 'Lecture impossible. Vérifiez que le PDF n’est pas protégé par un mot de passe.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.format == 'text') {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [SelectableText(utf8.decode(widget.bytes))],
      );
    }
    if (error != null) return Center(child: Text(error!));
    return Column(
      children: [
        if (busy) const LinearProgressIndicator(),
        if (image != null)
          Expanded(
            child: InteractiveViewer(
              maxScale: 8,
              child: Image.memory(
                image!,
                fit: BoxFit.contain,
                cacheWidth: 1800,
                errorBuilder: (_, _, _) =>
                    const Text('Impossible de lire cette image.'),
              ),
            ),
          ),
        if (count > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Page précédente',
                onPressed: busy || page == 0 ? null : () => _render(page - 1),
                icon: const Icon(Icons.chevron_left),
              ),
              Text('${page + 1} sur $count'),
              IconButton(
                tooltip: 'Page suivante',
                onPressed: busy || page + 1 >= count
                    ? null
                    : () => _render(page + 1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
      ],
    );
  }
}
