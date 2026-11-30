import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../repositories/firebase_auth_repository.dart';

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  static const _labels = {
    'organization': 'Hospital / Clinic name',
    'registrationNumber': 'Registration number',
    'organizationEmail': 'Hospital / Clinic email',
    'contact': 'Official contact number',
    'alternate': 'Alternate contact number (optional)',
    'address': 'Complete address',
    'city': 'City',
    'state': 'State',
    'pin': 'PIN code',
    'country': 'Country',
    'website': 'Website (optional)',
    'personName': 'Authorized person full name',
    'designation': 'Designation',
    'personEmail': 'Authorized person official email',
    'mobile': 'Mobile number',
    'password': 'Password',
    'confirm': 'Confirm password',
  };
  final _form = GlobalKey<FormState>();
  final _fields = {
    for (final key in _labels.keys)
      key: TextEditingController(text: key == 'country' ? 'India' : ''),
  };
  String _organizationType = 'Hospital';
  String? _error;
  bool _busy = false;
  bool _picking = false;
  final _attachments = <PlatformFile>[];

  Future<void> _pickPdf() async {
    if (_picking || _busy || _attachments.length >= 3) return;
    setState(() => _picking = true);
    try {
      final selected = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        withData: true,
      );
      if (!mounted || selected == null) return;
      final file = selected.files.single;
      final bytes = file.bytes;
      if (!file.name.toLowerCase().endsWith('.pdf') ||
          file.name.length > 120 ||
          bytes == null ||
          bytes.length < 16 ||
          bytes.length > 600 * 1024 ||
          ascii.decode(bytes.take(5).toList(), allowInvalid: true) != '%PDF-') {
        throw StateError('Choose a PDF of up to 600 KB.');
      }
      setState(() {
        _attachments.add(file);
        _error = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = FirebaseAuthRepository.errorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _validate(String key, String? input) {
    final raw = input ?? '';
    final value = raw.trim();
    if (key == 'alternate' || key == 'website') {
      if (value.isEmpty) return null;
    }
    if (value.isEmpty) return 'This field is required.';
    if (key.endsWith('Email') &&
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value)) {
      return 'Enter a valid email address.';
    }
    if (['contact', 'alternate', 'mobile'].contains(key) &&
        !RegExp(
          r'^\+?[0-9]{8,15}$',
        ).hasMatch(value.replaceAll(RegExp(r'[\s()-]'), ''))) {
      return 'Enter a valid phone number.';
    }
    if (key == 'password' && raw.length < 8) {
      return 'Use at least 8 characters.';
    }
    if (key == 'confirm' && raw != _fields['password']!.text) {
      return 'Passwords must match.';
    }
    if (key == 'pin' &&
        _fields['country']!.text.trim().toLowerCase() == 'india' &&
        !RegExp(r'^[1-9][0-9]{5}$').hasMatch(value)) {
      return 'Enter a six-digit Indian PIN.';
    }
    return null;
  }

  Widget _field(String key) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        enabled: !_busy,
        controller: _fields[key],
        obscureText: key == 'password' || key == 'confirm',
        maxLines: key == 'address' ? 3 : 1,
        keyboardType: key.endsWith('Email')
            ? TextInputType.emailAddress
            : ['contact', 'alternate', 'mobile'].contains(key)
            ? TextInputType.phone
            : null,
        decoration: InputDecoration(labelText: _labels[key]),
        validator: (input) => _validate(key, input),
      ),
    );
  }

  Future<void> _submit() async {
    if (_picking || _busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FirebaseAuthRepository.instance.register(
        _fields['personEmail']!.text,
        _fields['password']!.text,
        {
          for (final entry in _fields.entries)
            if (!['password', 'confirm'].contains(entry.key))
              entry.key: entry.value.text.trim(),
          'organizationType': _organizationType,
          'attachments': [
            for (final file in _attachments)
              {'name': file.name, 'bytes': base64Encode(file.bytes!)},
          ],
        },
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('Registration submitted'),
          content: const Text(
            'Your hospital/clinic registration request has been submitted successfully. Our Super Admin will review your registration details. You will be able to log in after approval.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context);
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
    return Scaffold(
      appBar: AppBar(title: const Text('Hospital / Clinic Registration')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Form(
            key: _form,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Organization information',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _organizationType,
                    decoration: const InputDecoration(
                      labelText: 'Organization type',
                    ),
                    items: ['Hospital', 'Clinic']
                        .map(
                          (type) =>
                              DropdownMenuItem(value: type, child: Text(type)),
                        )
                        .toList(),
                    onChanged: _busy
                        ? null
                        : (type) => setState(() => _organizationType = type!),
                  ),
                  const SizedBox(height: 12),
                  for (final key in _labels.keys.take(11)) _field(key),
                  Text(
                    'Authorized person',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  for (final key in _labels.keys.skip(11)) _field(key),
                  Text(
                    'Supporting documents',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const Text('Optional. Attach up to three PDFs, 600 KB each.'),
                  for (final file in _attachments)
                    ListTile(
                      leading: const Icon(Icons.picture_as_pdf_outlined),
                      title: Text(file.name),
                      trailing: IconButton(
                        tooltip: 'Remove PDF',
                        onPressed: _busy || _picking
                            ? null
                            : () => setState(() => _attachments.remove(file)),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: _busy || _picking || _attachments.length >= 3
                        ? null
                        : _pickPdf,
                    icon: const Icon(Icons.attach_file),
                    label: const Text('Add PDF'),
                  ),
                  if (_error != null)
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy || _picking ? null : _submit,
                    child: Text(_busy ? 'Submitting…' : 'Submit for approval'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
