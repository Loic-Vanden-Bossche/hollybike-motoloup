import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/widgets/account_link.dart';

void main() {
  test('Hosted accounts open the web app without API parameters', () {
    const server = 'https://api.hollybike.chbrx.com/api?invite=abc';
    expect(
      accountPage(server, delete: false),
      Uri.parse('https://hollybike.chbrx.com/privacy-policy'),
    );
    expect(
      accountPage(server, delete: true),
      Uri.parse('https://hollybike.chbrx.com/account/delete'),
    );
  });

  test('Self-hosted accounts stay on their server and port', () {
    expect(
      accountPage('https://club.example:8443/api/v1#token', delete: true),
      Uri.parse('https://club.example:8443/account/delete'),
    );
    expect(
      accountPage('http://localhost:8080', delete: false),
      Uri.parse('http://localhost:8080/privacy-policy'),
    );
  });

  test('Unusable server addresses do not launch external applications', () {
    for (final host in [
      '',
      '/api',
      'file:///path',
      'intent://other',
      'https://user:pass@club.example',
      'https://[',
    ]) {
      expect(accountPage(host, delete: true), isNull);
    }
  });
}
