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
    'city': 'City', 'state': 'State', 'pin': 'PIN code', 'country': 'Country',
    'website': 'Website (optional)',
    'personName': 'Authorized person full name', 'designation': 'Designation',
    'personEmail': 'Authorized person official email', 'mobile': 'Mobile number',
    'password': 'Password', 'confirm': 'Confirm password',
  };
  static const _types = [
    'Registration Certificate', 'Clinical Establishment Certificate',
    'Medical License / Authorization', 'NABH Accreditation', 'Other Government Certificate',
  ];
  final _form = GlobalKey<FormState>();
  final _fields = {
    for (final key in _labels.keys)
      key: TextEditingController(text: key == 'country' ? 'India' : ''),
  };
  final _documents = <({String type, PlatformFile file})>[];
  String _organizationType = 'Hospital';
  String _certificate = _types.first;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pick({int? replace}) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['pdf'], withData: true,
        allowMultiple: replace == null,
      );
      if (!mounted || result == null) return;
      if (result.files.any((file) {
        final bytes = file.bytes;
        return !file.name.toLowerCase().endsWith('.pdf') || bytes == null ||
          bytes.length < 16 || bytes.length > 5 * 1024 * 1024 ||
          ascii.decode(bytes.take(5).toList(), allowInvalid: true) != '%PDF-';
      })) throw StateError('Choose nonempty PDF files up to 5 MB each.');
      final totalCount = _documents.length + result.files.length - (replace == null ? 0 : 1);
      final totalBytes = _documents.indexed
        .where((entry) => entry.$1 != replace)
        .fold<int>(0, (total, entry) => total + entry.$2.file.size) +
        result.files.fold<int>(0, (total, file) => total + file.size);
      if (totalCount > 8 || totalBytes > 15 * 1024 * 1024) {
        throw StateError('Select up to eight PDFs totaling 15 MB or less.');
      }
      setState(() {
        _error = null;
        if (replace == null) {
          _documents.addAll(result.files.map((file) => (type: _certificate, file: file)));
        } else {
          _documents[replace] = (type: _documents[replace].type, file: result.files.single);
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = FirebaseAuthRepository.errorMessage(error));
    }
  }

  String? _validate(String key, String? input) {
    final raw = input ?? '';
    final value = raw.trim();
    if (key == 'alternate' || key == 'website') {
      if (value.isEmpty) return null;
    }
    if (value.isEmpty) return 'This field is required.';
    if (key.endsWith('Email') && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value)) {
      return 'Enter a valid email address.';
    }
    if (['contact', 'alternate', 'mobile'].contains(key) &&
        !RegExp(r'^\+?[0-9]{8,15}$').hasMatch(value.replaceAll(RegExp(r'[\s()-]'), ''))) {
      return 'Enter a valid phone number.';
    }
    if (key == 'password' && raw.length < 8) return 'Use at least 8 characters.';
    if (key == 'confirm' && raw != _fields['password']!.text) return 'Passwords must match.';
    if (key == 'pin' && _fields['country']!.text.trim().toLowerCase() == 'india' &&
        !RegExp(r'^[1-9][0-9]{5}$').hasMatch(value)) return 'Enter a six-digit Indian PIN.';
    return null;
  }

  Widget _field(String key) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        enabled: !_busy, controller: _fields[key],
        obscureText: key == 'password' || key == 'confirm',
        maxLines: key == 'address' ? 3 : 1,
        keyboardType: key.endsWith('Email') ? TextInputType.emailAddress :
          ['contact', 'alternate', 'mobile'].contains(key) ? TextInputType.phone : null,
        decoration: InputDecoration(labelText: _labels[key]),
        validator: (input) => _validate(key, input),
      ),
    );
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    if (!_documents.any((document) => document.type == _types.first)) {
      setState(() => _error = 'Upload the mandatory Hospital / Clinic Registration Certificate.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FirebaseAuthRepository.instance.register(
        _fields['personEmail']!.text, _fields['password']!.text, {
          for (final entry in _fields.entries)
            if (!['password', 'confirm'].contains(entry.key)) entry.key: entry.value.text.trim(),
          'organizationType': _organizationType,
          'documents': [
            for (final document in _documents)
              {'type': document.type, 'name': document.file.name, 'bytes': base64Encode(document.file.bytes!)},
          ],
        },
      );
      if (!mounted) return;
      await showDialog<void>(context: context, barrierDismissible: false, builder: (context) => AlertDialog(
        title: const Text('Registration submitted'),
        content: const Text('Your hospital/clinic registration request has been submitted successfully. Our Super Admin will review your details and uploaded certificates. You will be able to log in after approval.'),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
      ));
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() => _error = FirebaseAuthRepository.errorMessage(error));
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
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Organization information', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _organizationType,
                  decoration: const InputDecoration(labelText: 'Organization type'),
                  items: ['Hospital', 'Clinic'].map((type) =>
                    DropdownMenuItem(value: type, child: Text(type))).toList(),
                  onChanged: _busy ? null : (type) => setState(() => _organizationType = type!),
                ),
                const SizedBox(height: 12),
                for (final key in _labels.keys.take(11)) _field(key),
                Text('Authorized person', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                for (final key in _labels.keys.skip(11)) _field(key),
                Text('Certificates', style: Theme.of(context).textTheme.titleLarge),
                const Text('Registration Certificate is required for both Hospitals and Clinics. Add Clinical Establishment and Medical License certificates where applicable. NABH and other government certificates are optional unless your authority requires them. PDF only. Up to 5 MB per file.'),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _certificate, isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Certificate type'),
                  items: _types.map((type) => DropdownMenuItem(value: type, child: Text(type))).toList(),
                  onChanged: _busy ? null : (type) => setState(() => _certificate = type!),
                ),
                OutlinedButton.icon(onPressed: _busy ? null : () => _pick(),
                  icon: const Icon(Icons.upload_file), label: const Text('Add PDF certificates')),
                for (final (index, document) in _documents.indexed)
                  ListTile(
                    title: Text(document.file.name), subtitle: Text(document.type),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(tooltip: 'Replace PDF', onPressed: _busy ? null : () => _pick(replace: index),
                        icon: const Icon(Icons.swap_horiz)),
                      IconButton(tooltip: 'Remove PDF', onPressed: _busy ? null : () => setState(() => _documents.removeAt(index)),
                        icon: const Icon(Icons.delete_outline)),
                    ]),
                  ),
                if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                const SizedBox(height: 16),
                FilledButton(onPressed: _busy ? null : _submit,
                  child: Text(_busy ? 'Submitting…' : 'Submit for approval')),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
