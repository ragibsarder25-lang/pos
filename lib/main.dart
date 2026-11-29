import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/pharmacy_provider.dart';
import 'screens/home_shell.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PharmaCareBdApp());
}

class PharmaCareBdApp extends StatelessWidget {
  const PharmaCareBdApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => PharmacyProvider()..initialize(),
      child: MaterialApp(
        title: 'PharmaCare BD',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.buildTheme(),
        home: const HomeShell(),
      ),
    );
  }
}
