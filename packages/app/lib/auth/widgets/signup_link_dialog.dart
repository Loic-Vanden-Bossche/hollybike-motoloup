/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:hollybike/ui/widgets/modal/glass_dialog.dart';

import '../../shared/utils/is_valid_signup_link.dart';

class SignupLinkDialog extends StatefulWidget {
  final bool canPop;

  const SignupLinkDialog({super.key, required this.canPop});

  @override
  State<SignupLinkDialog> createState() => _SignupLinkDialogState();
}

class _SignupLinkDialogState extends State<SignupLinkDialog> {
  final _formKey = GlobalKey<FormState>();
  final _linkController = TextEditingController();

  bool get isValid => _formKey.currentState?.validate() == true;

  @override
  void dispose() {
    _linkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GlassDialog(
      title: 'Rejoindre un club',
      onClose: () => Navigator.pop(context),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            onPressed: _onScanQrCode,
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text(
              'Scanner un QR code',
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 16),
          const Text('Ou collez le lien envoyé par votre club.'),
          const SizedBox(height: 12),
          Form(
            key: _formKey,
            child: TextFormField(
              controller: _linkController,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              onEditingComplete: _handleSubmit,
              validator: _validateInvitationLink,
              decoration: buildGlassInputDecoration(
                context,
                labelText: 'Lien d’invitation',
                suffixIcon: const Icon(Icons.link_rounded, size: 18),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(onPressed: _handleSubmit, child: const Text('Continuer')),
      ],
    );
  }

  void _onScanQrCode() async {
    try {
      final result = await const MethodChannel('com.hollybike/qr')
          .invokeMethod<String>('scan');
      if (mounted && result != null) _handleUrlFound(result);
    } on PlatformException {
      _scanUnavailable();
    } on MissingPluginException {
      _scanUnavailable();
    }
  }

  void _scanUnavailable() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Scan indisponible. Collez le lien reçu.')),
    );
  }

  void _handleUrlFound(String url) {
    _linkController.text = url;
    HapticFeedback.lightImpact();
    _handleSubmit();
  }

  void _handleSubmit() {
    _linkController.text = _linkController.text.trim();
    if (isValid) {
      widget.canPop
          ? context.router.replacePath(
              "${_linkController.text}&popContext=connected",
            )
          : context.router.pushPath("${_linkController.text}&popContext=guard");
    }
  }

  static String? _validateInvitationLink(String? link) {
    if (link == null || link.isEmpty) {
      return "Collez votre invitation.";
    }
    if (!isValidSignupLink(link)) {
      return "Lien non valide.";
    }
    return null;
  }
}
