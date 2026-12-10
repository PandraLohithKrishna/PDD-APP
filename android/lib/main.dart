import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme/app_theme.dart';
import 'screens/auth_screen.dart';
import 'screens/main_scaffold.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  final prefs = await SharedPreferences.getInstance();
  final String? savedUserStr = prefs.getString('user');
  Map<String, dynamic>? initialUser;
  
  if (savedUserStr != null) {
    try {
      initialUser = json.decode(savedUserStr);
    } catch (e) {
      initialUser = null;
    }
  }

  runApp(BPassApp(initialUser: initialUser));
}

class BPassApp extends StatelessWidget {
  final Map<String, dynamic>? initialUser;

  const BPassApp({Key? key, this.initialUser}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BorderPass',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: initialUser == null 
        ? const AuthScreen() 
        : MainScaffold(user: initialUser!),
    );
  }
}
