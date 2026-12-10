import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import 'main_scaffold.dart';
import '../theme/app_theme.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({Key? key}) : super(key: key);

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool isLogin = true;
  bool isLoading = false;
  String? errorMsg;

  final TextEditingController phoneController = TextEditingController();
  final TextEditingController nameController = TextEditingController();
  final TextEditingController vehicleController = TextEditingController();
  String truckType = 'Heavy Wheeler';

  Future<void> handleSubmit() async {
    setState(() {
      isLoading = true;
      errorMsg = null;
    });

    try {
      Map<String, dynamic> res;
      if (isLogin) {
        if (phoneController.text.trim().isEmpty) {
          throw Exception("Phone is required");
        }
        res = await ApiService.apiLogin(
          phoneController.text.trim(), 
          null, 
          vehicleController.text.trim().isEmpty ? null : vehicleController.text.trim().toUpperCase()
        );
      } else {
        if (nameController.text.trim().isEmpty || phoneController.text.trim().isEmpty || vehicleController.text.trim().isEmpty) {
          throw Exception("All fields are required");
        }
        res = await ApiService.apiSignup({
          'name': nameController.text.trim(),
          'phone': phoneController.text.trim(),
          'vehicleNo': vehicleController.text.trim().toUpperCase(),
          'truckType': truckType,
        });
      }

      if (res['status'] == 'success') {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user', json.encode(res['user']));
        await prefs.setString('activeVehicle', res['user']['activeVehicle']);
        
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => MainScaffold(user: res['user']))
        );
      } else {
        throw Exception("Authentication failed");
      }
    } catch (e) {
      setState(() {
        errorMsg = e.toString().replaceAll('Exception: ', '');
      });
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgColor,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 40),
              Center(
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: AppTheme.primary,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(color: AppTheme.primary.withOpacity(0.4), blurRadius: 20, offset: const Offset(0, 10))
                    ]
                  ),
                  child: const Icon(LucideIcons.shieldCheck, color: Colors.white, size: 40),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'BorderPass',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: AppTheme.primaryDark),
              ),
              const Text(
                'Unified Transit Clearance',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: AppTheme.textSecondary, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 40),
              
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [
                    BoxShadow(color: Colors.black12, blurRadius: 20, offset: Offset(0, 10))
                  ],
                ),
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => isLogin = true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                border: Border(bottom: BorderSide(color: isLogin ? AppTheme.primary : Colors.transparent, width: 3))
                              ),
                              child: Text('Login', textAlign: TextAlign.center, style: TextStyle(
                                fontWeight: FontWeight.bold, color: isLogin ? AppTheme.primary : AppTheme.textTertiary
                              )),
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => isLogin = false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                border: Border(bottom: BorderSide(color: !isLogin ? AppTheme.primary : Colors.transparent, width: 3))
                              ),
                              child: Text('Register Fleet', textAlign: TextAlign.center, style: TextStyle(
                                fontWeight: FontWeight.bold, color: !isLogin ? AppTheme.primary : AppTheme.textTertiary
                              )),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    
                    if (errorMsg != null)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: AppTheme.statusRed.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12)
                        ),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.alertCircle, color: AppTheme.statusRed, size: 20),
                            const SizedBox(width: 8),
                            Expanded(child: Text(errorMsg!, style: const TextStyle(color: AppTheme.statusRed, fontWeight: FontWeight.bold, fontSize: 13))),
                          ],
                        ),
                      ),

                    if (!isLogin) ...[
                      TextField(
                        controller: nameController,
                        decoration: const InputDecoration(labelText: 'Driver / Fleet Name'),
                      ),
                      const SizedBox(height: 16),
                    ],

                    TextField(
                      controller: phoneController,
                      decoration: const InputDecoration(labelText: 'Phone Number (10 digits)', prefixIcon: Icon(LucideIcons.phone)),
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 16),

                    TextField(
                      controller: vehicleController,
                      decoration: InputDecoration(
                        labelText: isLogin ? 'Vehicle Number (Optional for login)' : 'Vehicle Number (e.g. MH12AB1234)',
                        prefixIcon: const Icon(LucideIcons.truck)
                      ),
                      textCapitalization: TextCapitalization.characters,
                    ),
                    const SizedBox(height: 16),

                    if (!isLogin) ...[
                      DropdownButtonFormField<String>(
                        value: truckType,
                        decoration: const InputDecoration(labelText: 'Vehicle Type'),
                        items: ['Heavy Wheeler', 'Light Commercial', 'Container', 'Tanker']
                            .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => truckType = val);
                        },
                      ),
                      const SizedBox(height: 24),
                    ],

                    ElevatedButton(
                      onPressed: isLoading ? null : handleSubmit,
                      child: isLoading 
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : Text(isLogin ? 'Enter Portal' : 'Register & Enter'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
