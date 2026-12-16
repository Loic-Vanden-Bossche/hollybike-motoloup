import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Hosted clubs use the public website. Self-hosted servers serve the web
/// interface and the API from the same origin.
Uri? accountPage(String host, {required bool delete}) {
  final server = Uri.tryParse(host);
  if (server == null ||
      !['https', 'http'].contains(server.scheme) ||
      server.host.isEmpty ||
      server.userInfo.isNotEmpty) {
    return null;
  }
  final site = server.host == 'api.hollybike.chbrx.com'
      ? Uri.https('hollybike.chbrx.com')
      : server;
  return site.resolve(delete ? '/account/delete' : '/privacy-policy');
}

class AccountLink extends StatelessWidget {
  final String host;
  final bool delete;

  const AccountLink({super.key, required this.host, this.delete = false});

  @override
  Widget build(BuildContext context) {
    final url = accountPage(host, delete: delete);
    if (url == null) return const SizedBox.shrink();
    return TextButton.icon(
      onPressed: () async {
        try {
          if (await launchUrl(url, mode: LaunchMode.externalApplication)) {
            return;
          }
        } catch (_) {
          // Keep the address accessible if no browser is available.
        }
        if (context.mounted) {
          showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Ouvrez ce lien dans votre navigateur'),
              content: SelectableText(url.toString()),
            ),
          );
        }
      },
      icon: const Icon(Icons.open_in_new, size: 18),
      label: Text(
        delete ? 'Supprimer mon compte' : 'Politique de confidentialité',
      ),
    );
  }
}
