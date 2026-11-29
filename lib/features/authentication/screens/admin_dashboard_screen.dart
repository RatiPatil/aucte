import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/routes/app_routes.dart';
import '../repositories/firebase_auth_repository.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final _repo = FirebaseAuthRepository.instance;
  final _requests = <Map<String, dynamic>>[];
  String _filter = 'ALL';
  String? _next;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await operation();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(FirebaseAuthRepository.errorMessage(error))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load({bool more = false}) => _run(() async {
    final result = await _repo.call('listRegistrations', {
      'status': _filter, if (more) 'after': _next,
    });
    if (!mounted) return;
    setState(() {
      if (!more) _requests.clear();
      _requests.addAll((result['requests'] as List).cast<Map<String, dynamic>>());
      _next = result['next'] as String?;
    });
  });

  @override
  Widget build(BuildContext context) {
    const columns = {
      'id': 'Request ID', 'organization': 'Hospital / Clinic name',
      'organizationType': 'Type', 'registrationNumber': 'Registration number',
      'personName': 'Authorized person', 'personEmail': 'Email', 'contact': 'Contact number',
      'submittedAt': 'Submission date', 'status': 'Status',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Super Admin'), actions: [
        IconButton(tooltip: 'Refresh', onPressed: _busy ? null : () => _load(), icon: const Icon(Icons.refresh)),
        IconButton(tooltip: 'Sign out', onPressed: _busy ? null : () => _run(() async {
          try {
            await _repo.logout();
          } finally {
            if (mounted) Navigator.pushNamedAndRemoveUntil(context, AppRoutes.login, (_) => false);
          }
        }), icon: const Icon(Icons.logout)),
      ]),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text('Hospital / Clinic Registration Requests', style: Theme.of(context).textTheme.headlineSmall),
        DropdownButton<String>(
          value: _filter,
          items: const {
            'ALL': 'All Requests', 'PENDING': 'Pending', 'APPROVED': 'Approved',
            'REJECTED': 'Rejected', 'SUSPENDED': 'Suspended',
          }.entries.map((item) => DropdownMenuItem(value: item.key, child: Text(item.value))).toList(),
          onChanged: _busy ? null : (value) {
            setState(() {
              _filter = value!;
              _requests.clear();
              _next = null;
            });
            _load();
          },
        ),
        if (_busy) const LinearProgressIndicator(),
        if (!_busy && _requests.isEmpty) const Text('No requests to display.'),
        if (_requests.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: [
                for (final label in columns.values) DataColumn(label: Text(label)),
                const DataColumn(label: Text('Actions')),
              ],
              rows: [
                for (final request in _requests)
                  DataRow(cells: [
                    for (final key in columns.keys) DataCell(Text(request[key]?.toString() ?? '')),
                    DataCell(TextButton(onPressed: _busy ? null : () async {
                      await Navigator.push<void>(context,
                        MaterialPageRoute(builder: (_) => _Details(request: request)));
                      if (mounted) await _load();
                    }, child: const Text('View details'))),
                  ]),
              ],
            ),
          ),
        if (_next != null)
          OutlinedButton(onPressed: _busy ? null : () => _load(more: true), child: const Text('Load more')),
      ]),
    );
  }
}

class _Details extends StatefulWidget {
  const _Details({required this.request});
  final Map<String, dynamic> request;

  @override
  State<_Details> createState() => _DetailsState();
}

class _DetailsState extends State<_Details> {
  final _repo = FirebaseAuthRepository.instance;
  late var _request = widget.request;
  bool _busy = false;

  Future<void> _run(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await operation();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(FirebaseAuthRepository.errorMessage(error))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pdf(Map<String, dynamic> document, bool preview) => _run(() async {
    final data = await _repo.call('readCertificate', {
      'id': _request['id'], 'documentId': document['id'],
    });
    final bytes = base64Decode(data['bytes'] as String);
    final name = data['name'] as String;
    if (!mounted) return;
    if (!preview) {
      await FilePicker.platform.saveFile(
        fileName: name, type: FileType.custom, allowedExtensions: ['pdf'], bytes: bytes,
      );
      return;
    }
    final directory = await (await getTemporaryDirectory()).createTemp('aucte-pdf-');
    try {
      final file = await File(directory.path + '/certificate.pdf').writeAsBytes(bytes);
      if (!mounted) return;
      await Navigator.push<void>(context, MaterialPageRoute(builder: (context) => Scaffold(
        appBar: AppBar(title: Text(name)),
        body: PDFView(filePath: file.path, onError: (_) {
          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('This PDF could not be opened.')),
          );
        }),
      )));
    } finally {
      await directory.delete(recursive: true);
    }
  });

  Future<void> _review(String action, String label, {String? id, String? verification}) async {
    final form = GlobalKey<FormState>();
    final required = action == 'REJECT' || action == 'SUSPEND' || verification == 'REQUIRES_CORRECTION';
    var remark = '';
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text(label),
      content: Form(key: form, child: TextFormField(
        maxLines: 3, maxLength: 1000, onChanged: (text) => remark = text,
        decoration: InputDecoration(labelText: required ? 'Reason (required)' : 'Remark (optional)'),
        validator: (value) => required && value!.trim().isEmpty ? 'Enter a reason.' : null,
      )),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () {
          if (form.currentState!.validate()) Navigator.pop(context, true);
        }, child: const Text('Confirm')),
      ],
    ));
    if (confirmed != true || !mounted) return;
    await _run(() async {
      final response = await _repo.call('reviewRegistration', {
        'id': _request['id'], 'action': action, 'remark': remark,
        if (id != null) 'documentId': id,
        if (verification != null) 'verification': verification,
      });
      if (mounted) setState(() => _request = response);
    });
  }

  @override
  Widget build(BuildContext context) {
    final documents = (_request['documents'] as List).cast<Map<String, dynamic>>();
    final status = _request['status'];
    const fields = {
      'id': 'Request ID', 'status': 'Status', 'submittedAt': 'Submitted',
      'organization': 'Hospital / Clinic name', 'organizationType': 'Type',
      'registrationNumber': 'Registration number', 'organizationEmail': 'Organization email',
      'contact': 'Official contact', 'alternate': 'Alternate contact', 'website': 'Website',
      'address': 'Address', 'city': 'City', 'state': 'State', 'pin': 'PIN', 'country': 'Country',
      'personName': 'Authorized person', 'designation': 'Designation', 'personEmail': 'Official email',
      'mobile': 'Mobile', 'decisionRemark': 'Decision remark',
    };
    return Scaffold(
      appBar: AppBar(title: Text(_request['organization'] as String)),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (_busy) const LinearProgressIndicator(),
        for (final field in fields.entries)
          ListTile(title: Text(field.value), subtitle: SelectableText(_request[field.key]?.toString() ?? '—')),
        Text('Certificates', style: Theme.of(context).textTheme.titleLarge),
        for (final document in documents)
          Card(child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(document['name'] as String, style: Theme.of(context).textTheme.titleMedium),
              Text(document['type'] as String),
              Text('Upload date: ' + (document['uploadedAt'] as String)),
              Text((document['status'] as String).replaceAll('_', ' ')),
              if ((document['remark'] as String).isNotEmpty) Text(document['remark'] as String),
              Wrap(spacing: 8, children: [
                TextButton(onPressed: _busy ? null : () => _pdf(document, true), child: const Text('Preview PDF')),
                TextButton(onPressed: _busy ? null : () => _pdf(document, false), child: const Text('Download PDF')),
                if (status == 'PENDING')
                  PopupMenuButton<String>(
                    enabled: !_busy,
                    tooltip: 'Verify certificate',
                    onSelected: (value) => _review('CERTIFICATE', 'Update certificate verification',
                      id: document['id'] as String, verification: value),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'VERIFIED', child: Text('Verified')),
                      PopupMenuItem(value: 'NOT_VERIFIED', child: Text('Not Verified')),
                      PopupMenuItem(value: 'REQUIRES_CORRECTION', child: Text('Requires Correction')),
                    ],
                    child: const Padding(padding: EdgeInsets.all(12), child: Text('Verify certificate')),
                  ),
              ]),
            ]),
          )),
        Wrap(spacing: 8, children: [
          if (status == 'PENDING') ...[
            FilledButton(
              onPressed: _busy || documents.any((doc) => doc['status'] != 'VERIFIED')
                ? null : () => _review('APPROVE', 'Approve registration'),
              child: const Text('Approve request'),
            ),
            OutlinedButton(onPressed: _busy ? null : () => _review('REJECT', 'Reject registration'),
              child: const Text('Reject request')),
          ],
          if (status == 'APPROVED')
            OutlinedButton(onPressed: _busy ? null : () => _review('SUSPEND', 'Suspend hospital access'),
              child: const Text('Suspend account')),
          if (status == 'SUSPENDED')
            FilledButton(onPressed: _busy ? null : () => _review('RESTORE', 'Restore hospital access'),
              child: const Text('Restore account')),
        ]),
      ]),
    );
  }
}
