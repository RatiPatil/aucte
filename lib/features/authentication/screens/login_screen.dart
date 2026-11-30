import 'package:flutter/material.dart';

import '../../../core/config/local_firebase.dart';
import '../../../core/routes/app_routes.dart';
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
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          widget.admin ? AppRoutes.adminDashboard : AppRoutes.dashboard,
          (_) => false,
        );
      }
    } catch (error) {
      if (mounted)
        setState(() => _error = FirebaseAuthRepository.errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AUCTE')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: AucteLogo(size: 68)),
                  const SizedBox(height: 24),
                  Text(
                    widget.admin
                        ? 'Super Admin Login'
                        : 'Hospital / Clinic Login',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _email,
                    enabled: !_busy,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'Registered email',
                    ),
                    validator: (value) => value!.trim().isEmpty
                        ? 'Enter your registered email.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    enabled: !_busy,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    decoration: const InputDecoration(labelText: 'Password'),
                    validator: (value) =>
                        value!.isEmpty ? 'Enter your password.' : null,
                    onFieldSubmitted: (_) => _login(),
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
                    child: Text(_busy ? 'Checking account…' : 'Sign in'),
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
                          : () => Navigator.pushNamed(
                              context,
                              AppRoutes.register,
                            ),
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
      ),
    );
  }
}
