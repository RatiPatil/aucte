import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/routes/app_routes.dart';
import '../repositories/firebase_auth_repository.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

enum _AdminPage {
  dashboard('Dashboard', Icons.dashboard_outlined),
  requests('Registration Requests', Icons.inbox_outlined),
  approved('Approved Accounts', Icons.verified_outlined),
  rejected('Rejected Applications', Icons.do_not_disturb_alt_outlined),
  users('User Management', Icons.group_outlined),
  reports('Reports & Analytics', Icons.bar_chart),
  activity('Activity Logs', Icons.history),
  settings('Settings', Icons.settings_outlined);

  const _AdminPage(this.label, this.icon);
  final String label;
  final IconData icon;
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final _repo = FirebaseAuthRepository.instance;
  final _requests = <Map<String, dynamic>>[];
  _AdminPage _page = _AdminPage.dashboard;
  Map<String, dynamic>? _overview;
  String _filter = 'ALL';
  final _searchController = TextEditingController();
  String? _error;
  bool _busy = false;
  static const _statuses = {
    'ALL': 'Total registered',
    'APPROVED': 'Approved / active',
    'PENDING': 'Pending',
    'REJECTED': 'Rejected',
    'SUSPENDED': 'Suspended',
  };

  bool get _isDirectory => [
    _AdminPage.requests,
    _AdminPage.approved,
    _AdminPage.rejected,
    _AdminPage.users,
  ].contains(_page);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_isDirectory) {
        final rows = <Map<String, dynamic>>[];
        String? after;
        do {
          final result = await _repo.call('listRegistrations', {
            'status': _filter,
            'after': ?after,
          });
          if (!mounted) return;
          rows.addAll(
            (result['requests'] as List).cast<Map<String, dynamic>>(),
          );
          after = result['next'] as String?;
        } while (after != null);
        setState(
          () => _requests
            ..clear()
            ..addAll(rows),
        );
      } else if (_page != _AdminPage.settings) {
        final result = await _repo.call('adminOverview', {});
        if (mounted) setState(() => _overview = result);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = FirebaseAuthRepository.errorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _select(_AdminPage page) {
    if (_busy || page == _page) return;
    setState(() {
      _page = page;
      _searchController.clear();
      _requests.clear();
      _filter = switch (page) {
        _AdminPage.approved => 'APPROVED',
        _AdminPage.rejected => 'REJECTED',
        _ => 'ALL',
      };
    });
    _load();
  }

  Future<void> _logout() async {
    try {
      await _repo.logout();
    } finally {
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.login,
          (_) => false,
        );
      }
    }
  }

  Future<void> _details(Map<String, dynamic> request) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => _Details(request: request)),
    );
    if (mounted) await _load();
  }

  Widget _navigation({bool drawer = false}) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Padding(
          padding: EdgeInsets.all(14),
          child: Text(
            'AUCTE Administration',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
        ),
        for (final page in _AdminPage.values)
          ListTile(
            enabled: !_busy,
            selected: _page == page,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            leading: Icon(page.icon),
            title: Text(page.label),
            onTap: () {
              if (drawer) Navigator.pop(context);
              _select(page);
            },
          ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout),
          title: const Text('Logout'),
          onTap: _busy ? null : _logout,
        ),
      ],
    );
  }

  Widget _rows(Iterable<Map<String, dynamic>> rows) {
    final records = rows.toList();
    if (records.isEmpty) {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.inbox_outlined),
          title: Text('No matching registrations'),
        ),
      );
    }
    return Card(
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columns: const [
            DataColumn(label: Text('Organization')),
            DataColumn(label: Text('Email')),
            DataColumn(label: Text('Registration no.')),
            DataColumn(label: Text('Status')),
            DataColumn(label: Text('Review')),
          ],
          rows: [
            for (final row in records)
              DataRow(
                cells: [
                  for (final field in [
                    'organization',
                    'personEmail',
                    'registrationNumber',
                    'status',
                  ])
                    DataCell(Text(row[field]?.toString() ?? '')),
                  DataCell(
                    TextButton(
                      onPressed: () => _details(row),
                      child: const Text('View details'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _metrics(Map<String, dynamic> counts, {required bool chart}) {
    final total = counts['ALL'] as int;
    return chart
        ? Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Registration outcomes',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  for (final entry in _statuses.entries.skip(1)) ...[
                    const SizedBox(height: 16),
                    Text('${entry.value}  ·  ${counts[entry.key]}'),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: total == 0
                          ? 0
                          : (counts[entry.key] as int) / total,
                    ),
                  ],
                ],
              ),
            ),
          )
        : Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final entry in _statuses.entries)
                SizedBox(
                  width: 176,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(entry.value),
                          const SizedBox(height: 8),
                          Text(
                            '${counts[entry.key]}',
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
  }

  Widget _activity(List<dynamic> items) {
    if (items.isEmpty) return const Text('No review activity yet.');
    return Card(
      child: Column(
        children: [
          for (final item in items)
            ListTile(
              leading: const Icon(Icons.history),
              title: Text('${item['action']} · ${item['status']}'),
              subtitle: Text(
                '${item['at']}\nReviewer: ${item['reviewer']}'
                '${item['applicationId'] == null ? '' : '\nRequest: ${item['applicationId']}'}'
                '${(item['remark'] ?? '').toString().isEmpty ? '' : '\n${item['remark']}'}',
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _content() {
    if (_busy) return const [LinearProgressIndicator()];
    if (_error != null) {
      return [
        Text(
          _error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        TextButton(onPressed: _load, child: const Text('Retry')),
      ];
    }
    if (_page == _AdminPage.settings) {
      return [
        ListTile(
          leading: const Icon(Icons.admin_panel_settings_outlined),
          title: const Text('Signed-in administrator'),
          subtitle: Text(_repo.auth.currentUser?.email ?? ''),
        ),
        ListTile(
          leading: const Icon(Icons.lock_reset),
          title: const Text('Send password reset'),
          onTap: () async {
            final email = _repo.auth.currentUser?.email;
            if (email == null) return;
            String message;
            try {
              await _repo.resetPassword(email);
              message = 'Password reset requested.';
            } catch (error) {
              message = FirebaseAuthRepository.errorMessage(error);
            }
            if (mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(message)));
            }
          },
        ),
      ];
    }
    if (_isDirectory) {
      return [
        TextField(
          key: ValueKey(_page),
          controller: _searchController,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: 'Search name, email or registration number',
          ),
        ),
        const SizedBox(height: 12),
        if (_page == _AdminPage.requests || _page == _AdminPage.users)
          DropdownButton<String>(
            value: _filter,
            items: _statuses.entries
                .map(
                  (entry) => DropdownMenuItem(
                    value: entry.key,
                    child: Text(
                      entry.key == 'ALL' ? 'All statuses' : entry.value,
                    ),
                  ),
                )
                .toList(),
            onChanged: (value) {
              setState(() => _filter = value!);
              _load();
            },
          ),
        if (_page == _AdminPage.users)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('Role: Hospital / Clinic'),
          ),
        _rows(
          _requests.where(
            (row) =>
                [
                  'organization',
                  'personEmail',
                  'personName',
                  'registrationNumber',
                ].any(
                  (field) => (row[field] ?? '')
                      .toString()
                      .toLowerCase()
                      .contains(_searchController.text.trim().toLowerCase()),
                ),
          ),
        ),
      ];
    }
    final overview = _overview;
    if (overview == null) return const [];
    final counts = overview['counts'] as Map<String, dynamic>;
    final activities = overview['activities'] as List;
    if (_page == _AdminPage.activity) return [_activity(activities)];
    return [
      _metrics(counts, chart: _page == _AdminPage.reports),
      if (_page == _AdminPage.dashboard) ...[
        const SizedBox(height: 20),
        Text(
          'Recent registrations',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        _rows((overview['recent'] as List).cast<Map<String, dynamic>>()),
        const SizedBox(height: 20),
        Text('Recent activity', style: Theme.of(context).textTheme.titleLarge),
        _activity(activities.take(5).toList()),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Super Admin'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      drawer: wide
          ? null
          : Drawer(child: SafeArea(child: _navigation(drawer: true))),
      body: Row(
        children: [
          if (wide)
            SizedBox(
              width: 244,
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                child: _navigation(),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  _page.label,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 18),
                ..._content(),
              ],
            ),
          ),
        ],
      ),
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(FirebaseAuthRepository.errorMessage(error))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _history() => _run(() async {
    final result = await _repo.call('registrationHistory', {
      'id': _request['id'],
    });
    if (!mounted) return;
    final items = result['activities'] as List;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Approval history'),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (items.isEmpty) const Text('No review decisions yet.'),
                for (final item in items)
                  ListTile(
                    title: Text('${item['status']} · ${item['at']}'),
                    subtitle: Text('${item['reviewer']}  ${item['remark']}'),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  });

  Future<void> _download(Map attachment) => _run(() async {
    final result = await _repo.call('readRegistrationAttachment', {
      'id': _request['id'],
      'attachmentId': attachment['id'],
    });
    if (!mounted) return;
    await FilePicker.platform.saveFile(
      fileName: result['name'] as String,
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      bytes: base64Decode(result['bytes'] as String),
    );
  });

  Future<void> _review(String action, String label) async {
    final form = GlobalKey<FormState>();
    final required = action == 'REJECT' || action == 'SUSPEND';
    var remark = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(label),
        content: Form(
          key: form,
          child: TextFormField(
            maxLines: 3,
            maxLength: 1000,
            onChanged: (text) => remark = text,
            decoration: InputDecoration(
              labelText: required ? 'Reason (required)' : 'Remark (optional)',
            ),
            validator: (value) =>
                required && value!.trim().isEmpty ? 'Enter a reason.' : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, true);
            },
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      final response = await _repo.call('reviewRegistration', {
        'id': _request['id'],
        'action': action,
        'remark': remark,
      });
      if (mounted) setState(() => _request = response);
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = _request['status'];
    const fields = {
      'id': 'Request ID',
      'status': 'Status',
      'submittedAt': 'Submitted',
      'organization': 'Hospital / Clinic name',
      'organizationType': 'Type',
      'registrationNumber': 'Registration number',
      'organizationEmail': 'Organization email',
      'contact': 'Official contact',
      'alternate': 'Alternate contact',
      'website': 'Website',
      'address': 'Address',
      'city': 'City',
      'state': 'State',
      'pin': 'PIN',
      'country': 'Country',
      'personName': 'Authorized person',
      'designation': 'Designation',
      'personEmail': 'Official email',
      'mobile': 'Mobile',
      'decisionRemark': 'Decision remark',
    };
    return Scaffold(
      appBar: AppBar(title: Text(_request['organization'] as String)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (_busy) const LinearProgressIndicator(),
          for (final field in fields.entries)
            ListTile(
              title: Text(field.value),
              subtitle: SelectableText(_request[field.key]?.toString() ?? '—'),
            ),
          OutlinedButton.icon(
            onPressed: _busy ? null : _history,
            icon: const Icon(Icons.history),
            label: const Text('Approval history'),
          ),
          for (final attachment
              in (_request['attachments'] as List? ?? const []))
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: Text(attachment['name'] as String),
              trailing: IconButton(
                tooltip: 'Download PDF',
                onPressed: _busy ? null : () => _download(attachment),
                icon: const Icon(Icons.download_outlined),
              ),
            ),
          Wrap(
            spacing: 8,
            children: [
              if (status == 'PENDING') ...[
                FilledButton(
                  onPressed: _busy
                      ? null
                      : () => _review('APPROVE', 'Approve registration'),
                  child: const Text('Approve request'),
                ),
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => _review('REJECT', 'Reject registration'),
                  child: const Text('Reject request'),
                ),
              ],
              if (status == 'APPROVED')
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => _review('SUSPEND', 'Suspend hospital access'),
                  child: const Text('Suspend account'),
                ),
              if (status == 'SUSPENDED')
                FilledButton(
                  onPressed: _busy
                      ? null
                      : () => _review('RESTORE', 'Restore hospital access'),
                  child: const Text('Restore account'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
