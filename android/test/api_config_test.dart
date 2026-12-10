import 'package:flutter_test/flutter_test.dart';
import 'package:bpass/config/api_config.dart';

void main() {
  group('ApiConfig', () {
    test('defaults to emulator URL in non-release mode', () {
      final url = ApiConfig.resolveBaseUrl(
        explicitUrl: '',
        environment: '',
        isRelease: false,
      );
      expect(url, 'http://10.0.2.2:5000/api');
    });

    test('defaults to HTTPS production URL in release mode', () {
      final url = ApiConfig.resolveBaseUrl(
        explicitUrl: '',
        environment: '',
        isRelease: true,
      );
      expect(url.startsWith('https://'), isTrue);
      expect(url, 'https://borderpass-backend.onrender.com/api');
    });

    test('explicit API_BASE_URL overrides environment and strips trailing slash', () {
      final url = ApiConfig.resolveBaseUrl(
        explicitUrl: 'https://staging.example.com/api///',
        environment: 'emulator',
        isRelease: false,
      );
      expect(url, 'https://staging.example.com/api');
    });

    test('supports emulator, local, and prod environment presets', () {
      expect(
        ApiConfig.resolveBaseUrl(environment: 'emulator', isRelease: false),
        'http://10.0.2.2:5000/api',
      );
      expect(
        ApiConfig.resolveBaseUrl(environment: 'local', isRelease: false),
        'http://localhost:5000/api',
      );
      expect(
        ApiConfig.resolveBaseUrl(environment: 'prod', isRelease: false),
        'https://borderpass-backend.onrender.com/api',
      );
    });
  });
}
