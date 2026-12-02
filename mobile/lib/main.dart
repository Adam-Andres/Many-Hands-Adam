import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'auth.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: firebaseOptions);
  runApp(const ManyHandsApp());
}

ThemeData appTheme(Brightness b) {
  final base = ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D5B), brightness: b),
  );
  return base.copyWith(
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
    cardTheme: const CardThemeData(elevation: 0),
    // Six tabs: slightly smaller labels with no extra letter spacing, so "Members" and
    // "Calendar" fit on one line even on small phones.
    navigationBarTheme: NavigationBarThemeData(
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
            fontSize: 11,
            letterSpacing: 0,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          )),
    ),
  );
}

class ManyHandsApp extends StatelessWidget {
  const ManyHandsApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Many Hands',
        debugShowCheckedModeBanner: false,
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        home: const AuthGate(),
        // On big screens keep every page at a readable width, centered, like a phone/tablet layout.
        builder: (context, child) {
          final wide = MediaQuery.sizeOf(context).width > 1100;
          if (!wide) return child!;
          return ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: Material(elevation: 2, child: child),
              ),
            ),
          );
        },
      );
}
