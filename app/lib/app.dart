import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';
import 'features/auth/phone_login_screen.dart';
import 'features/home/home_screen.dart';
import 'features/profile/profile_setup_screen.dart';
import 'theme/app_theme.dart';

class BloodDonateApp extends StatelessWidget {
  const BloodDonateApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HemoLink — Blood Donation',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const AuthGate(),
    );
  }
}

/// Routes based on auth + profile state:
///   not signed in            -> PhoneLoginScreen
///   signed in, no profile    -> ProfileSetupScreen
///   signed in, has profile   -> HomeScreen
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authStateProvider);

    return auth.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('Error: $e'))),
      data: (user) {
        if (user == null) return const PhoneLoginScreen();

        // Signed in: check whether a profile document exists yet.
        final profile = ref.watch(currentUserProvider);
        return profile.when(
          loading: () => const Scaffold(
              body: Center(child: CircularProgressIndicator())),
          error: (e, _) => Scaffold(body: Center(child: Text('Error: $e'))),
          data: (appUser) => appUser == null
              ? const ProfileSetupScreen()
              : const HomeScreen(),
        );
      },
    );
  }
}
