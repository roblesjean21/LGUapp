import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'registry_data.dart';
import 'registry_document.dart';

const teal = Color(0xff11747e);
const slate = Color(0xff2c3e50);
const paleTeal = Color(0xffe7f4f4);

Future<void> startRegistry() async {
  WidgetsFlutterBinding.ensureInitialized();
  final configured = backendUrl.isNotEmpty && backendKey.isNotEmpty;
  if (configured) {
    await Supabase.initialize(url: backendUrl, publishableKey: backendKey);
  }
  runApp(
    RegistryApp(
      RegistryStore(
        SharedPreferencesAsync(),
        configured ? Supabase.instance.client : null,
      ),
    ),
  );
}

class RegistryApp extends StatefulWidget {
  const RegistryApp(this.store, {super.key});
  final RegistryStore store;

  @override
  State<RegistryApp> createState() => _RegistryAppState();
}

class _RegistryAppState extends State<RegistryApp> {
  String? _role;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LGU Civil Registry',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: teal).copyWith(
        primary: teal,
        onPrimary: Colors.white,
        secondary: slate,
        surface: Colors.white,
      ),
      scaffoldBackgroundColor: Colors.white,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: slate,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: paleTeal,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
      ),
    ),
    home: _role == null
        ? SignInScreen(
            store: widget.store,
            onSignIn: (value) => setState(() => _role = value),
          )
        : RegistryHome(
            store: widget.store,
            admin: _role == 'admin',
            onSignOut: () => setState(() => _role = null),
          ),
  );
}

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.store, required this.onSignIn});
  final RegistryStore store;
  final ValueChanged<String> onSignIn;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _visible = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final role = await widget.store.signIn(
        _email.text.trim().toLowerCase(),
        _password.text,
      );
      if (mounted) widget.onSignIn(role);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Sign-in failed. Check your credentials and connection, then try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _fillDemo(String role) {
    _email.text = '$role@demo.test';
    _password.text = 'RegistryDemo26!';
    _signIn();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: AutofillGroup(
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.center,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: paleTeal,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Image.asset(
                          'assets/logo.png',
                          width: 58,
                          height: 58,
                          semanticLabel: 'LGU seal',
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    const Text(
                      'LGU Civil Registry',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.3,
                        color: slate,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.store.isDemo
                          ? 'Offline demo · Use fictional information only.'
                          : 'Sign in to your registry workspace.',
                      style: const TextStyle(color: slate, fontSize: 16),
                    ),
                    const SizedBox(height: 30),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.username],
                      decoration: const InputDecoration(
                        labelText: 'Email address',
                        prefixIcon: Icon(Icons.mail_outline),
                      ),
                      validator: (value) => (value ?? '').contains('@')
                          ? null
                          : 'Enter an email address.',
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _password,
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
                          (value ?? '').isEmpty ? 'Enter your password.' : null,
                      onFieldSubmitted: (_) => _signIn(),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _busy ? null : _signIn,
                      child: Text(_busy ? 'Signing in…' : 'Sign in'),
                    ),
                    if (widget.store.isDemo) ...[
                      const SizedBox(height: 22),
                      const Text(
                        'Demo accounts',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: slate,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        children: [
                          OutlinedButton(
                            onPressed: _busy ? null : () => _fillDemo('staff'),
                            child: const Text('Open as Staff'),
                          ),
                          OutlinedButton(
                            onPressed: _busy ? null : () => _fillDemo('admin'),
                            child: const Text('Open as Admin'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class RegistryHome extends StatefulWidget {
  const RegistryHome({
    super.key,
    required this.store,
    required this.admin,
    required this.onSignOut,
  });
  final RegistryStore store;
  final bool admin;
  final VoidCallback onSignOut;

  @override
  State<RegistryHome> createState() => _RegistryHomeState();
}

class _RegistryHomeState extends State<RegistryHome> {
  int _tab = 0;
  String _search = '';
  String _filter = 'all';
  late Future<List<RegistryRecord>> _records = widget.store.records();

  Future<void> _refresh() async {
    final refresh = widget.store.records();
    setState(() {
      _records = refresh;
    });
    try {
      await refresh;
    } catch (_) {
      /* Rendered by FutureBuilder. */
    }
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _add() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => RecordForm(store: widget.store)),
    );
    if (!mounted || saved != true) return;
    _message('Record submitted for review.');
    await _refresh();
  }

  Future<void> _open(RegistryRecord row) async {
    final reviewed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            RecordDetails(row: row, store: widget.store, admin: widget.admin),
      ),
    );
    if (!mounted || reviewed != true) return;
    _message('Review saved.');
    await _refresh();
  }

  Future<void> _export(List<RegistryRecord> rows) async {
    String cell(String value) {
      final safe = RegExp(r'^\s*[=+@-]|^[\t\r\n]').hasMatch(value)
          ? "'$value"
          : value;
      return '"${safe.replaceAll('"', '""')}"';
    }

    final lines = [
      'Registration,Type,Event date,Status',
      for (final row in rows)
        [
          row.number,
          row.type.label,
          row.dateText,
          row.status,
        ].map(cell).join(','),
    ];
    try {
      final file = await FilePicker.platform.saveFile(
        dialogTitle: 'Save registry report',
        fileName: 'registry-report.csv',
        type: FileType.custom,
        allowedExtensions: ['csv'],
        bytes: Uint8List.fromList(utf8.encode(lines.join('\r\n'))),
      );
      if (mounted && file != null) _message('Report saved.');
    } catch (_) {
      if (mounted) _message('Could not save the report. Try another folder.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final section = _tab == 0
        ? 'Overview'
        : _tab == 1
        ? 'Records'
        : 'Reports';
    final destinations = [
      const NavigationDestination(
        icon: Icon(Icons.space_dashboard_outlined),
        selectedIcon: Icon(Icons.space_dashboard),
        label: 'Overview',
      ),
      const NavigationDestination(
        icon: Icon(Icons.folder_open_outlined),
        selectedIcon: Icon(Icons.folder),
        label: 'Records',
      ),
      if (widget.admin)
        const NavigationDestination(
          icon: Icon(Icons.bar_chart_outlined),
          label: 'Reports',
        ),
    ];
    final body = FutureBuilder<List<RegistryRecord>>(
      future: _records,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Records could not be loaded.'),
                TextButton(onPressed: _refresh, child: const Text('Try again')),
              ],
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snapshot.data!;
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              if (_tab == 0) ..._overview(rows),
              if (_tab == 1) ..._recordList(rows),
              if (_tab == 2) ..._reports(rows),
            ],
          ),
        );
      },
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          section,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () async {
              try {
                await widget.store.signOut();
                if (mounted) widget.onSignOut();
              } catch (_) {
                if (mounted) {
                  _message('Sign-out could not be completed. Try again.');
                }
              }
            },
            icon: const Icon(Icons.logout),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 770),
          child: body,
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (value) => setState(() => _tab = value),
        destinations: destinations,
      ),
    );
  }

  List<Widget> _overview(List<RegistryRecord> rows) {
    final pending = rows.where((row) => row.status == 'pending').toList();
    final recent = widget.admin ? pending : rows;
    final heading = widget.admin ? 'Review queue' : 'Recent submissions';
    return [
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: teal,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.admin ? 'Admin workspace' : 'Staff workspace',
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
            const SizedBox(height: 6),
            const Text(
              'Civil Registry',
              style: TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: -.8,
              ),
            ),
            if (widget.store.isDemo)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Offline demo',
                  style: TextStyle(color: Colors.white),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(child: _metric('Total records', rows.length)),
          const SizedBox(width: 10),
          Expanded(child: _metric('Pending', pending.length)),
        ],
      ),
      if (!widget.admin) ...[
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _add,
          icon: const Icon(Icons.add),
          label: const Text('New record'),
        ),
      ],
      const SizedBox(height: 24),
      Text(
        heading,
        style: const TextStyle(
          color: slate,
          fontSize: 21,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 8),
      if (recent.isEmpty)
        Text(
          widget.admin
              ? 'No records awaiting review.'
              : 'No records submitted yet.',
        ),
      for (final row in recent.take(5)) _tile(row),
    ];
  }

  Widget _metric(String label, int count) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: paleTeal,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          count.toString(),
          style: const TextStyle(
            color: teal,
            fontWeight: FontWeight.w800,
            fontSize: 28,
          ),
        ),
        Text(label, style: const TextStyle(color: slate)),
      ],
    ),
  );

  List<Widget> _recordList(List<RegistryRecord> rows) {
    final term = _search.trim().toLowerCase();
    final filtered = rows.where(
      (row) =>
          (_filter == 'all' || row.status == _filter) &&
          [
            row.number,
            row.type.label,
            ...row.names,
          ].any((value) => value.toLowerCase().contains(term)),
    );
    return [
      TextFormField(
        initialValue: _search,
        onChanged: (value) => setState(() => _search = value),
        decoration: const InputDecoration(
          labelText: 'Search by name, number or type',
          prefixIcon: Icon(Icons.search),
        ),
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        children: [
          for (final value in ['all', 'pending', 'approved', 'rejected'])
            ChoiceChip(
              label: Text(capitalize(value)),
              selected: value == _filter,
              onSelected: (_) => setState(() => _filter = value),
            ),
        ],
      ),
      if (!widget.admin)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: _add,
            icon: const Icon(Icons.add),
            label: const Text('New record'),
          ),
        ),
      if (filtered.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Text('No matching records.'),
        ),
      for (final row in filtered) _tile(row),
    ];
  }

  List<Widget> _reports(List<RegistryRecord> rows) => [
    const Text(
      'Registry summary',
      style: TextStyle(color: slate, fontSize: 22, fontWeight: FontWeight.w800),
    ),
    const SizedBox(height: 14),
    for (final type in RecordType.values)
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('${type.label} records'),
        trailing: Text('${rows.where((row) => row.type == type).length}'),
      ),
    const SizedBox(height: 14),
    FilledButton.icon(
      onPressed: rows.isEmpty ? null : () => _export(rows),
      icon: const Icon(Icons.download_outlined),
      label: const Text('Export CSV'),
    ),
  ];

  Widget _tile(RegistryRecord row) => Card(
    color: Colors.white,
    surfaceTintColor: Colors.white,
    elevation: 0,
    margin: const EdgeInsets.symmetric(vertical: 5),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: const BorderSide(color: Color(0xffdce6e8)),
    ),
    child: ListTile(
      title: Text(
        row.names.first,
        style: const TextStyle(fontWeight: FontWeight.w700, color: slate),
      ),
      subtitle: Text('${row.type.label} · ${row.number}'),
      trailing: StatusPill(row.status),
      onTap: () => _open(row),
    ),
  );
}

String capitalize(String value) => value[0].toUpperCase() + value.substring(1);

class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (status) {
      'approved' => (const Color(0xffe5f5ec), const Color(0xff155e39)),
      'rejected' => (const Color(0xfffdebed), const Color(0xff892533)),
      _ => (const Color(0xfffff4d7), const Color(0xff704a00)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        capitalize(status),
        style: TextStyle(
          color: foreground,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}

class RecordForm extends StatefulWidget {
  const RecordForm({super.key, required this.store});
  final RegistryStore store;

  @override
  State<RecordForm> createState() => _RecordFormState();
}

class _RecordFormState extends State<RecordForm> {
  final _form = GlobalKey<FormState>();
  final _place = TextEditingController();
  final _details = {
    for (final type in RecordType.values)
      type: List.generate(
        type.inputLabels.length,
        (i) => TextEditingController(
          text: type == RecordType.birth && (i == 5 || i == 7)
              ? 'Filipino'
              : null,
        ),
      ),
  };
  RecordType _type = RecordType.birth;
  final _documents = <RecordType, RegistryUpload>{};
  final _recordIds = <RecordType, String>{};
  DateTime? _date;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _place.dispose();
    for (final controllers in _details.values) {
      for (final controller in controllers) {
        controller.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _chooseDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (mounted && picked != null) setState(() => _date = picked);
  }

  Future<void> _submit() async {
    if (_busy) return;
    final valid = _form.currentState!.validate();
    if (!valid || _date == null) {
      setState(() => _error = _date == null ? 'Choose the event date.' : null);
      return;
    }
    if (_documents[_type] == null) {
      setState(() => _error = 'Attach the completed registration form.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final fields = _details[_type]!.map((item) => item.text.trim()).toList();
      final recordId = _recordIds.putIfAbsent(_type, newRegistryId);
      await _documents[_type]!.save(widget.store, recordId);
      if (_type == RecordType.birth) {
        fields.insert(
          0,
          [
            fields[0],
            fields[2],
            fields[1],
          ].where((name) => name.isNotEmpty).join(' '),
        );
      }
      await widget.store.submit(
        _type,
        _date!,
        _place.text.trim(),
        fields,
        recordId: recordId,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not submit the record. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New record')),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'Event details',
                style: TextStyle(
                  color: slate,
                  fontWeight: FontWeight.w800,
                  fontSize: 23,
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<RecordType>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Record type'),
                items: [
                  for (final type in RecordType.values)
                    DropdownMenuItem(value: type, child: Text(type.label)),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _type = value ?? _type),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _busy ? null : _chooseDate,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  _date == null
                      ? _type.dateLabel
                      : '${_type.dateLabel} · ${MaterialLocalizations.of(context).formatMediumDate(_date!)}',
                ),
              ),
              const SizedBox(height: 12),
              _field(_place, _type.placeLabel, required: true),
              const SizedBox(height: 22),
              const Text(
                'People and details',
                style: TextStyle(
                  color: slate,
                  fontWeight: FontWeight.w800,
                  fontSize: 21,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () async {
                        try {
                          final name = '${_type.name}_registration_form.docx';
                          final data = await rootBundle.load(
                            'assets/forms/$name',
                          );
                          await FilePicker.platform.saveFile(
                            fileName: name,
                            bytes: data.buffer.asUint8List(
                              data.offsetInBytes,
                              data.lengthInBytes,
                            ),
                          );
                        } catch (_) {
                          if (mounted) {
                            setState(
                              () => _error =
                                  'Could not save the blank registration form.',
                            );
                          }
                        }
                      },
                icon: const Icon(Icons.download_outlined),
                label: const Text('Download blank registration form'),
              ),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () async {
                        try {
                          final file = await RegistryUpload.pick();
                          if (file != null && mounted) {
                            setState(() {
                              _documents[_type] = file;
                              _recordIds.remove(_type);
                              _error = null;
                            });
                          }
                        } on FormatException catch (error) {
                          if (mounted) setState(() => _error = error.message);
                        } catch (_) {
                          if (mounted) {
                            setState(
                              () => _error =
                                  'Could not open the document picker.',
                            );
                          }
                        }
                      },
                icon: const Icon(Icons.attach_file),
                label: Text(
                  _documents[_type]?.name ??
                      'Attach completed registration form (required)',
                ),
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < _type.inputLabels.length; i++) ...[
                if (_type == RecordType.birth && i == 3)
                  DropdownButtonFormField<String>(
                    key: const ValueKey('birth-sex'),
                    initialValue: _details[_type]![i].text.isEmpty
                        ? null
                        : _details[_type]![i].text,
                    decoration: const InputDecoration(labelText: 'Sex'),
                    items: const [
                      DropdownMenuItem(value: 'Male', child: Text('Male')),
                      DropdownMenuItem(value: 'Female', child: Text('Female')),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) => _details[_type]![i].text = value ?? '',
                    validator: (value) =>
                        value == null ? 'Select a value.' : null,
                  )
                else
                  _field(
                    _details[_type]![i],
                    _type.inputLabels[i],
                    required: _type == RecordType.birth
                        ? i != 2
                        : i == 0 || (_type == RecordType.marriage && i == 1),
                  ),
                const SizedBox(height: 10),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(_busy ? 'Submitting…' : 'Submit for review'),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _field(
    TextEditingController controller,
    String label, {
    required bool required,
  }) => TextFormField(
    key: ObjectKey(controller),
    controller: controller,
    enabled: !_busy,
    maxLength: 160,
    textCapitalization: TextCapitalization.words,
    decoration: InputDecoration(
      labelText: required ? label : '$label (optional)',
      counterText: '',
    ),
    validator: (value) => required && (value ?? '').trim().isEmpty
        ? 'This field is required.'
        : null,
  );
}

class RecordDetails extends StatefulWidget {
  const RecordDetails({
    super.key,
    required this.row,
    required this.store,
    required this.admin,
  });
  final RegistryRecord row;
  final RegistryStore store;
  final bool admin;

  @override
  State<RecordDetails> createState() => _RecordDetailsState();
}

class _RecordDetailsState extends State<RecordDetails> {
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _review(String status) async {
    final note = _note.text.trim();
    if (status == 'rejected' && note.isEmpty) {
      setState(() => _error = 'Enter a reason before rejecting this record.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          status == 'approved' ? 'Approve this record?' : 'Reject this record?',
        ),
        content: const Text(
          'The decision will be visible to the staff member who submitted the record.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.store.review(widget.row, status, note);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not save the review. Refresh the record and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    return Scaffold(
      appBar: AppBar(title: Text('${row.type.label} record')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                row.names.first,
                style: const TextStyle(
                  color: slate,
                  fontSize: 29,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  StatusPill(row.status),
                  const SizedBox(width: 10),
                  Flexible(child: Text(row.number)),
                ],
              ),
              const SizedBox(height: 14),
              _detail(
                row.type.dateLabel,
                MaterialLocalizations.of(context).formatMediumDate(row.date),
              ),
              _detail(row.type.placeLabel, row.place),
              for (var i = 1; i < row.names.length; i++)
                if (row.names[i].isNotEmpty)
                  _detail(row.detailLabels[i], row.names[i]),
              if (row.note.isNotEmpty) _detail('Review note', row.note),
              RegistryDocument(
                store: widget.store,
                record: row,
                canAttach: !widget.admin && row.status == 'pending',
              ),
              if (widget.admin && row.status == 'pending') ...[
                const SizedBox(height: 18),
                TextField(
                  controller: _note,
                  enabled: !_busy,
                  maxLength: 500,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Review note'),
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: _busy ? null : () => _review('approved'),
                      child: const Text('Approve'),
                    ),
                    OutlinedButton(
                      onPressed: _busy ? null : () => _review('rejected'),
                      child: const Text('Reject'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _detail(String label, String value) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(
      label,
      style: const TextStyle(
        color: slate,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    ),
    subtitle: Text(value, style: const TextStyle(fontSize: 16)),
  );
}
