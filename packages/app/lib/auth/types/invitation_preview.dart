import 'package:dio/dio.dart';
import 'package:hollybike/association/types/association.dart';

/// Optional on servers predating the preview endpoint. Never derive the club
/// identity from a URL parameter or include credentials in a preview request.
class InvitationPreview {
  const InvitationPreview(this.name, this.role, this.logo, {this.club});
  final Association? club;
  final String name;
  final String role;
  final String? logo;

  static Future<InvitationPreview?> load(
    Map<dynamic, dynamic> link, {
    Dio? client,
  }) async {
    final host = link['host'] as String;
    final dio =
        client ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 6)));
    try {
      final result = await dio.post<Map<String, dynamic>>(
        Uri.parse(host).resolve('/api/auth/invitation-preview').toString(),
        data: {
          'association': int.parse(link['association']),
          'invitation': int.parse(link['invitation']),
          'verify': link['verify'],
          'role': link['role'],
        },
        options: Options(
          followRedirects: false,
          sendTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 8),
        ),
      );
      final data = result.data!;
      final name = (data['name'] as String).trim();
      if (name.isEmpty || data['role'] != link['role']) {
        throw const FormatException('Invitation incohérente');
      }
      final role = switch (data['role']) {
        'User' => 'Membre',
        'Admin' => 'Administrateur du club',
        'Root' => 'Administrateur de la plateforme',
        _ => throw const FormatException('Rôle inconnu'),
      };
      String? safeLogo(Object? raw) {
        final uri = raw is String ? Uri.tryParse(raw) : null;
        return uri != null &&
                uri.scheme == 'https' &&
                uri.host.isNotEmpty &&
                uri.userInfo.isEmpty
            ? uri.toString()
            : null;
      }

      final logo = safeLogo(data['logo']);
      final brand = data['brand'];
      Association? club;
      if (brand is Map) {
        final images = brand['images'];
        club = Association.fromJsonObject({
          'id': int.parse(link['association']),
          'name': name,
          'status': 'Enabled',
          'picture': logo,
          'brand': {
            'style': brand['style'],
            'accent': brand['accent'],
            'action': brand['action'],
            'effect': brand['effect'],
            'effectIntensity': brand['effectIntensity'],
            'day': brand['day'],
            'night': brand['night'],
            'tagline': brand['tagline'],
            'images': {
              if (images is Map) 'darkLogo': safeLogo(images['darkLogo']),
            },
          },
        });
      }
      return InvitationPreview(name, role, logo, club: club);
    } on DioException catch (error) {
      switch (error.response?.statusCode) {
        case 404:
        case 405:
          return null; // Legacy server. Signup still checks the invitation.
        case 410:
        case 401:
        case 403:
          throw const InvalidInvitation();
        default:
          rethrow;
      }
    } finally {
      if (client == null) dio.close();
    }
  }
}

class InvalidInvitation implements Exception {
  const InvalidInvitation();
}
