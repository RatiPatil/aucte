import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/authentication/screens/login_screen.dart';
import '../../features/authentication/screens/registration_screen.dart';
import '../../features/authentication/screens/admin_dashboard_screen.dart';
import '../../features/authentication/repositories/firebase_auth_repository.dart';
import '../../features/consent/screens/consent_screen.dart';
import '../../features/encounters/screens/encounter_screen.dart';
import '../../features/fhir_records/screens/fhir_preview_screen.dart';
import '../../features/mapping/screens/mapping_screen.dart';
import '../../features/onboarding/screens/onboarding_screen.dart';
import '../../features/patients/screens/add_patient_screen.dart';
import '../../features/patients/screens/patient_detail_screen.dart';
import '../../features/settings/screens/settings_screen.dart';
import '../../features/shell/screens/main_shell_screen.dart';
import '../../features/splash/screens/splash_screen.dart';
import '../../features/terminology/screens/terminology_search_screen.dart';
import '../../features/authentication/screens/clinic_signup_screen.dart';
import '../config/local_firebase.dart';
import 'app_routes.dart';

abstract final class AppRouter {
  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final session = FirebaseAuthRepository.instance;
    if (settings.name == AppRoutes.adminDashboard) {
      return _fadeRoute(
        session.isSuperAdmin
            ? (LocalFirebase.authOnly ? const _AdminAccountScreen() : const AdminDashboardScreen())
            : const LoginScreen(admin: true),
        settings,
      );
    }
    if (!const {
          AppRoutes.splash,
          AppRoutes.onboarding,
          AppRoutes.login,
          AppRoutes.adminLogin,
          AppRoutes.register,
        }.contains(settings.name) &&
        session.getCurrentPractitioner() == null) {
      return _fadeRoute(const LoginScreen(), settings);
    }
    switch (settings.name) {
      case AppRoutes.splash:
        return _fadeRoute(const SplashScreen(), settings);

      case AppRoutes.onboarding:
        return _slideRoute(const OnboardingScreen(), settings);

      case AppRoutes.login:
        return _fadeRoute(const LoginScreen(), settings);

      case AppRoutes.adminLogin:
        return _fadeRoute(const LoginScreen(admin: true), settings);

      case AppRoutes.register:
        return _slideRoute(
          LocalFirebase.authOnly ? const ClinicSignupScreen() : const RegistrationScreen(),
          settings,
        );

      case AppRoutes.dashboard:
        return _fadeRoute(const MainShellScreen(initialIndex: 0), settings);

      case AppRoutes.patients:
        return _slideRoute(const MainShellScreen(initialIndex: 1), settings);

      case AppRoutes.addPatient:
        return _slideRoute(const AddPatientScreen(), settings);

      case AppRoutes.patientDetail:
        return _slideRoute(const PatientDetailScreen(), settings);

      case AppRoutes.terminology:
        return _slideRoute(const MainShellScreen(initialIndex: 2), settings);

      case AppRoutes.terminologySearch:
        return _slideRoute(const TerminologySearchScreen(), settings);

      case AppRoutes.mapping:
        return _slideRoute(const MappingScreen(), settings);

      case AppRoutes.encounter:
        return _slideRoute(const EncounterScreen(), settings);

      case AppRoutes.consent:
        return _slideRoute(const ConsentScreen(), settings);

      case AppRoutes.fhirRecords:
        return _slideRoute(const MainShellScreen(initialIndex: 3), settings);

      case AppRoutes.fhirPreview:
        return _slideRoute(const FhirPreviewScreen(), settings);

      case AppRoutes.profile:
        return _slideRoute(const MainShellScreen(initialIndex: 4), settings);

      case AppRoutes.settings:
        return _slideRoute(const SettingsScreen(), settings);

      default:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const SplashScreen(),
        );
    }
  }

  static PageRouteBuilder<dynamic> _fadeRoute(
    Widget page,
    RouteSettings settings,
  ) {
    return PageRouteBuilder<dynamic>(
      settings: settings,
      transitionDuration: const Duration(milliseconds: 400),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (_, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (MediaQuery.disableAnimationsOf(context)) return child;
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        );
      },
    );
  }

  static PageRouteBuilder<dynamic> _slideRoute(
    Widget page,
    RouteSettings settings,
  ) {
    return PageRouteBuilder<dynamic>(
      settings: settings,
      transitionDuration: const Duration(milliseconds: 450),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (_, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final offsetAnimation =
            Tween<Offset>(
              begin: const Offset(0.08, 0),
              end: Offset.zero,
            ).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            );

        if (MediaQuery.disableAnimationsOf(context)) return child;
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: offsetAnimation, child: child),
        );
      },
    );
  }
}

class _AdminAccountScreen extends StatelessWidget {
  const _AdminAccountScreen();

  @override
  Widget build(BuildContext context) {
    final session = FirebaseAuthRepository.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Super Admin')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(session.auth.currentUser?.email ?? ''),
          const SizedBox(height: 24),
          Text('Clinic registration', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text(
            'Find newly registered accounts under Users in Firebase Authentication. '
            'An administrator assigns the hospital role using the role provisioning script.',
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final project = LocalFirebase.app.options.projectId;
              await Clipboard.setData(ClipboardData(
                text: 'https://console.firebase.google.com/project/$project/authentication/users',
              ));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Firebase Users link copied.')),
              );
            },
            icon: const Icon(Icons.copy_outlined),
            label: const Text('Copy Firebase Users link'),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () async {
              await session.logout();
              if (!context.mounted) return;
              Navigator.pushNamedAndRemoveUntil(
                context, AppRoutes.adminLogin, (_) => false,
              );
            },
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }
}
