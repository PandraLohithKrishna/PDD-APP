import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  // Use your PC's local Wi-Fi IP address for a physical device
  static const String baseUrl = 'http://172.23.16.212:5000/api';

  static Future<Map<String, dynamic>> getCompliance(String vehicleNo) async {
    final prefs = await SharedPreferences.getInstance();
    final cacheKey = 'dashboard_$vehicleNo';

    try {
      final response = await http.get(Uri.parse('$baseUrl/compliance/${Uri.encodeComponent(vehicleNo)}'))
          .timeout(const Duration(seconds: 45));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        await prefs.setString(cacheKey, json.encode(data));
        return data;
      }
      throw Exception('Offline');
    } catch (e) {
      final cached = prefs.getString(cacheKey);
      return cached != null ? json.decode(cached) : {"status": "error"};
    }
  }

  static Future<Map<String, dynamic>> getDocuments(String vehicleNo) async {
    final prefs = await SharedPreferences.getInstance();
    final cacheKey = 'documents_$vehicleNo';

    try {
      final response = await http.get(Uri.parse('$baseUrl/documents/${Uri.encodeComponent(vehicleNo)}'))
          .timeout(const Duration(seconds: 45));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        await prefs.setString(cacheKey, json.encode(data['documents']));
        return data;
      }
      throw Exception('Offline');
    } catch (e) {
      final cached = prefs.getString(cacheKey) ?? prefs.getString('wallet_$vehicleNo');
      return {"status": "success", "documents": cached != null ? json.decode(cached) : []};
    }
  }

  static Future<Map<String, dynamic>> getWallet(String vehicleNo) => getDocuments(vehicleNo);

  static Future<Map<String, dynamic>> analyzeRoute(String start, String destination, [String? vehicleNo]) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/route/analyze'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'start': start, 'destination': destination, 'vehicleNo': vehicleNo}),
      ).timeout(const Duration(seconds: 45));
      return json.decode(response.body);
    } catch (e) {
      return {"status": "error"};
    }
  }

  static Future<Map<String, dynamic>> startTrip(String vehicleNo, String start, String destination) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/trips/start'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'vehicleNo': vehicleNo, 'start': start, 'destination': destination}),
      ).timeout(const Duration(seconds: 45));
      return json.decode(response.body);
    } catch (e) {
      return {"status": "error"};
    }
  }

  static Future<Map<String, dynamic>> apiLogin(String phone, String? password, String? vehicleNo) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'phone': phone, 'password': password, 'vehicleNo': vehicleNo}),
      ).timeout(const Duration(seconds: 45));
      final data = json.decode(response.body);
      if (response.statusCode != 200) {
        throw Exception(data['error'] ?? 'Login failed');
      }
      return data;
    } catch (e) {
      if (e.toString().contains('Connection failed') || e.toString().contains('Timeout')) {
        final savedUser = prefs.getString('user');
        if (savedUser != null) {
          final userMap = json.decode(savedUser);
          if (userMap['phone'] == phone) {
            return {"status": "success", "user": userMap};
          }
        }
        throw Exception('Connection failed. Please ensure you are online for your first login.');
      }
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> apiSignup(Map<String, dynamic> userData) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/signup'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(userData),
      ).timeout(const Duration(seconds: 45));
      final data = json.decode(response.body);
      if (response.statusCode != 200) {
        throw Exception(data['error'] ?? 'Signup failed');
      }
      return data;
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  static Future<Map<String, dynamic>> getVehicles() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/vehicles'))
          .timeout(const Duration(seconds: 45));
      return json.decode(response.body);
    } catch (e) {
      return {"status": "success", "vehicles": []};
    }
  }

  static Future<Map<String, dynamic>> verifyDriverFace(String scannedVehicle, String scannedPerson) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/driver/verify-face'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'scannedVehicle': scannedVehicle, 'scannedPerson': scannedPerson}),
      ).timeout(const Duration(seconds: 15));
      return json.decode(response.body);
    } catch (e) {
      return {'status': 'error', 'message': 'Verification server offline'};
    }
  }
}
