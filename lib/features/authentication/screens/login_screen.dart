import 'package:flutter/material.dart';

import '../../../core/config/local_firebase.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/constants/storage_keys.dart';
import '../../../core/services/shared_preferences_service.dart';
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
    final resetEmail = await showDialog<String>(
      context: context,
      builder: (_) => _PasswordResetDialog(
        initialEmail: _email.text,
        validateEmail: _validateEmail,
      ),
    );
    if (!mounted || resetEmail == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FirebaseAuthRepository.instance.resetPassword(resetEmail);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'If this email belongs to an account, check your inbox and spam folder for a reset link.',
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
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: _LoginBrand()),
                const SizedBox(height: 4),
                if (MediaQuery.sizeOf(context).width < 820) ...[
                  const SizedBox(height: 16),
                  const _ClinicalVisual(height: 132),
                ],
                const SizedBox(height: 24),
                Text(
                  widget.admin
                      ? 'Super Admin Login'
                      : LocalFirebase.authOnly
                      ? 'Sign in to AUCTE'
                      : 'Hospital / Clinic Login',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _email,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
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
                  textInputAction: TextInputAction.done,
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
                    child: const Text('Create an account'),
                  ),
                  if (!LocalFirebase.authOnly)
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
              builder: (context, value, child) => Opacity(
                opacity: value,
                child: Transform.translate(
                  offset: Offset(0, (1 - value) * 12),
                  child: child,
                ),
              ),
              child: AutofillGroup(child: content),
            );
          },
        ),
      ),
    );
  }
}

class _LoginBrand extends StatelessWidget {
  const _LoginBrand();

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: reduceMotion ? 1.0 : 0.82, end: 1.0),
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 550),
          curve: Curves.easeOutBack,
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: const DecoratedBox(
            decoration: BoxDecoration(
              color: Color(0xff09625c),
              borderRadius: BorderRadius.all(Radius.circular(20)),
            ),
            child: Padding(
              padding: EdgeInsets.all(15),
              child: Icon(
                Icons.health_and_safety,
                color: Colors.white,
                size: 36,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'AUCTE',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 2,
          ),
        ),
      ],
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
  const _ClinicalVisual({this.height = 270});

  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: double.infinity,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xffd4f5eb), Color(0xffa6dce7)],
        ),
      ),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Stack(
            alignment: Alignment.center,
            children: [
              const SizedBox(width: 222, height: 112),
              const Positioned(
                left: 14,
                bottom: 10,
                child: Icon(
                  Icons.hub_outlined,
                  color: Color(0xff277b85),
                  size: 42,
                ),
              ),
              const Positioned(
                right: 14,
                top: 10,
                child: Icon(
                  Icons.eco_rounded,
                  color: Color(0xff217453),
                  size: 42,
                ),
              ),
              Transform.rotate(
                angle: -0.12,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x33236566),
                        blurRadius: 14,
                        offset: Offset(4, 8),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.medical_information_rounded,
                    color: Color(0xff09625c),
                    size: 48,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PasswordResetDialog extends StatefulWidget {
  const _PasswordResetDialog({
    required this.initialEmail,
    required this.validateEmail,
  });

  final String initialEmail;
  final FormFieldValidator<String> validateEmail;

  @override
  State<_PasswordResetDialog> createState() => _PasswordResetDialogState();
}

class _PasswordResetDialogState extends State<_PasswordResetDialog> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);

  void _submit() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, _email.text.trim());
    }
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Reset password'),
    content: Form(
      key: _form,
      child: TextFormField(
        controller: _email,
        autofocus: true,
        keyboardType: TextInputType.emailAddress,
        decoration: const InputDecoration(labelText: 'Account email'),
        validator: widget.validateEmail,
        onFieldSubmitted: (_) => _submit(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Send reset link')),
    ],
  );
}
