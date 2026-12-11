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
      expect(
        ApiConfig.resolveModeLabel(isRelease: false),
        'Emulator Default (10.0.2.2)',
      );
    });

    test('defaults to HTTPS production URL in release mode', () {
      final url = ApiConfig.resolveBaseUrl(
        explicitUrl: '',
        environment: '',
        isRelease: true,
      );
      expect(url.startsWith('https://'), isTrue);
      expect(url, 'https://borderpass-backend.onrender.com/api');
      expect(
        ApiConfig.resolveModeLabel(isRelease: true),
        'Production HTTPS',
      );
    });

    test(
        'API_ENV=local stays on localhost even if API_BASE_URL is also defined',
        () {
      final url = ApiConfig.resolveBaseUrl(
        explicitUrl: 'http://192.0.2.10:5000/api',
        environment: 'local',
        isRelease: false,
      );
      expect(url, 'http://localhost:5000/api');
      expect(
        ApiConfig.resolveModeLabel(
          explicitUrl: 'http://192.0.2.10:5000/api',
          environment: 'local',
        ),
        'USB Reverse (localhost)',
      );
    });

    test(
        'explicit API_BASE_URL overrides non-local environment and strips trailing slash',
        () {
      final url = ApiConfig.resolveBaseUrl(
        explicitUrl: 'https://staging.example.com/api///',
        environment: 'emulator',
        isRelease: false,
      );
      expect(url, 'https://staging.example.com/api');
      expect(
        ApiConfig.resolveModeLabel(
          explicitUrl: 'https://staging.example.com/api',
          environment: 'emulator',
        ),
        'Custom API_BASE_URL',
      );
    });

    test('supports emulator, local (USB reverse), and prod environment presets',
        () {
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
