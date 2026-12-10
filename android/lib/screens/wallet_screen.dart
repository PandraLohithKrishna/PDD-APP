import 'package:flutter/material.dart';
import 'documents_screen.dart';

// Alias for backwards compatibility
class WalletScreen extends StatelessWidget {
  final String activeVehicle;

  const WalletScreen({Key? key, required this.activeVehicle}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return DocumentsScreen(activeVehicle: activeVehicle);
  }
}
