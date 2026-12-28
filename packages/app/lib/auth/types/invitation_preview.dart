import 'package:dio/dio.dart';

/// Optional on servers predating the preview endpoint. Never derive the club
/// identity from a URL parameter or include credentials in a preview request.
class InvitationPreview {
  const InvitationPreview(this.name, this.role, this.logo);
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
      final logo = Uri.tryParse(data['logo'] as String? ?? '');
      final safe =
          logo != null &&
          logo.scheme == 'https' &&
          logo.host.isNotEmpty &&
          logo.userInfo.isEmpty;
      return InvitationPreview(name, role, safe ? logo.toString() : null);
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
