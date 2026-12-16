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

    test('explicit API_BASE_URL takes precedence over environment presets', () {
      final url = ApiConfig.resolveBaseUrl(
        explicitUrl: 'http://192.168.1.11:5000/api',
        environment: 'local',
        isRelease: false,
      );
      expect(url, 'http://192.168.1.11:5000/api');
      expect(
        ApiConfig.resolveModeLabel(
          explicitUrl: 'http://192.168.1.11:5000/api',
          environment: 'local',
        ),
        'Custom API_BASE_URL',
      );
    });

    test('explicit API_BASE_URL strips trailing slashes', () {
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

    test('buildQrVerifyUrl encodes LAN verify link matching website QR format',
        () {
      expect(
        ApiConfig.buildQrVerifyUrl(
          vehicleNo: 'mh 01 ab 1234',
          passToken: 'tok+1',
          lanIp: '192.168.1.50',
          apiBaseUrl: 'http://localhost:5000/api',
        ),
        'http://192.168.1.50:5173/verify/MH%2001%20AB%201234?token=tok%2B1',
      );
      expect(
        ApiConfig.buildQrVerifyUrl(
          vehicleNo: 'MH 01 AB 1234',
          passToken: 'abc',
          explicitWebUrl: 'https://bpass.example.com/',
        ),
        'https://bpass.example.com/verify/MH%2001%20AB%201234?token=abc',
      );
      expect(
        ApiConfig.buildQrVerifyUrl(
          vehicleNo: 'GJ 08 AS 5432',
          passToken: 'tok123',
          lanIp: '127.0.0.1',
          apiBaseUrl: 'http://10.0.2.2:5000/api',
        ),
        'http://localhost:5173/verify/GJ%2008%20AS%205432?token=tok123',
      );
    });
  });
}
