import 'package:flutter/material.dart';

import '../../../core/config/local_firebase.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/constants/storage_keys.dart';
import '../../../core/services/shared_preferences_service.dart';
import '../../../shared/widgets/aucte_logo.dart';
import '../repositories/firebase_auth_repository.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.admin = false});
  final bool admin;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;
  bool _visible = false;
  bool _remember = false;
  final _storage = SharedPreferencesService.instance;

  String get _emailKey =>
      widget.admin ? 'aucte_admin_email' : StorageKeys.rememberedIdentifier;

  @override
  void initState() {
    super.initState();
    _email.text = _storage.getString(_emailKey) ?? '';
    _remember = _email.text.isNotEmpty;
  }

  String? _validateEmail(String? value) {
    return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value?.trim() ?? '')
        ? null
        : 'Enter a valid email address.';
  }

  Future<void> _resetPassword() async {
    if (_validateEmail(_email.text) != null) {
      setState(
        () => _error = 'Enter your registered email to reset your password.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FirebaseAuthRepository.instance.resetPassword(_email.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'If the account exists, a password reset link has been requested.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = FirebaseAuthRepository.errorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FirebaseAuthRepository.instance.login(
        _email.text,
        _password.text,
        admin: widget.admin,
      );
      if (_remember) await _storage.setString(_emailKey, _email.text.trim());
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          widget.admin ? AppRoutes.adminDashboard : AppRoutes.dashboard,
          (_) => false,
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = FirebaseAuthRepository.errorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final form = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: AucteLogo(size: 56),
                ),
                const SizedBox(height: 12),
                const Text(
                  'AUCTE',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  widget.admin
                      ? 'Super Admin Login'
                      : 'Hospital / Clinic Login',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.left,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _email,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(
                    labelText: 'Registered email',
                    prefixIcon: Icon(Icons.mail_outline),
                  ),
                  validator: _validateEmail,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  enabled: !_busy,
                  obscureText: !_visible,
                  autofillHints: const [AutofillHints.password],
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: _visible ? 'Hide password' : 'Show password',
                      onPressed: () => setState(() => _visible = !_visible),
                      icon: Icon(
                        _visible
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
                  validator: (value) =>
                      value!.isEmpty ? 'Enter your password.' : null,
                  onFieldSubmitted: (_) => _login(),
                ),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: _remember,
                          onChanged: _busy
                              ? null
                              : (value) async {
                                  setState(() => _remember = value ?? false);
                                  if (!_remember) {
                                    await _storage.remove(_emailKey);
                                  }
                                },
                        ),
                        const Text('Remember my email'),
                      ],
                    ),
                    TextButton(
                      onPressed: _busy ? null : _resetPassword,
                      child: const Text('Forgot password?'),
                    ),
                  ],
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _busy ? null : _login,
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Sign in'),
                ),
                if (LocalFirebase.enabled)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () {
                            _email.text = widget.admin
                                ? LocalFirebase.testAdminEmail
                                : LocalFirebase.testHospitalEmail;
                            _password.text = LocalFirebase.testPassword;
                            _login();
                          },
                    child: Text(
                      widget.admin
                          ? 'Use test Super Admin account'
                          : 'Use approved test clinic account',
                    ),
                  ),
                if (widget.admin)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => Navigator.pushReplacementNamed(
                            context,
                            AppRoutes.login,
                          ),
                    child: const Text('Hospital / Clinic Login'),
                  )
                else ...[
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () =>
                              Navigator.pushNamed(context, AppRoutes.register),
                    child: const Text('Register a Hospital / Clinic'),
                  ),
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => Navigator.pushNamed(
                            context,
                            AppRoutes.adminLogin,
                          ),
                    child: const Text('Super Admin Login'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final reduce = MediaQuery.disableAnimationsOf(context);
            final content = constraints.maxWidth < 820
                ? form
                : Row(
                    children: [
                      const Expanded(
                        child: SizedBox.expand(child: _ClinicalBrand()),
                      ),
                      Expanded(child: form),
                    ],
                  );
            return TweenAnimationBuilder<double>(
              tween: Tween(begin: reduce ? 1 : 0, end: 1),
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 330),
              builder: (context, value, child) =>
                  Opacity(opacity: value, child: child),
              child: content,
            );
          },
        ),
      ),
    );
  }
}

class _ClinicalBrand extends StatelessWidget {
  const _ClinicalBrand();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff08282c), Color(0xff09625c)],
        ),
      ),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(44),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'AYUSH CLINICAL TERMINOLOGY',
                  style: TextStyle(
                    color: Color(0xffa9e5d9),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Connect traditional diagnoses to interoperable records',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Search NAMASTE terminology, review ICD-11 mappings, and build a FHIR R4 problem list.',
                  style: TextStyle(color: Color(0xffdaf3ee), height: 1.6),
                ),
                const SizedBox(height: 28),
                const _ClinicalVisual(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ClinicalVisual extends StatelessWidget {
  const _ClinicalVisual();

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: Image.asset(
      'assets/images/clinical-sign-in.webp',
      width: double.infinity,
      height: 270,
      fit: BoxFit.cover,
      alignment: const Alignment(0, -0.35),
      excludeFromSemantics: true,
    ),
  );
}
