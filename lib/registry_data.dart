import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const backendUrl = String.fromEnvironment('SUPABASE_URL');
const backendKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

enum RecordType {
  birth('Birth', 'Date of birth', 'Place of birth', [
    'Child’s full name',
    'Mother’s full name',
    'Father’s full name',
  ]),
  marriage('Marriage', 'Date of marriage', 'Place of marriage', [
    'First spouse’s full name',
    'Second spouse’s full name',
  ]),
  death('Death', 'Date of death', 'Place of death', [
    'Deceased person’s full name',
    'Cause of death',
  ]);

  const RecordType(
    this.label,
    this.dateLabel,
    this.placeLabel,
    this.fieldLabels,
  );
  final String label;
  final String dateLabel;
  final String placeLabel;
  final List<String> fieldLabels;

  List<String> get inputLabels => this == birth
      ? const [
          'First name',
          'Last name',
          'Middle name',
          'Sex',
          'Father’s full name',
          'Father’s nationality',
          'Mother’s full name',
          'Mother’s nationality',
        ]
      : this == marriage
      ? [
          ...fieldLabels,
          'First spouse father',
          'First spouse mother',
          'Second spouse father',
          'Second spouse mother',
        ]
      : fieldLabels;
}

class RegistryRecord {
  RegistryRecord({
    required this.id,
    required this.number,
    required this.type,
    required this.date,
    required this.place,
    required this.names,
    required this.author,
    this.status = 'pending',
    this.note = '',
  });

  factory RegistryRecord.fromJson(Map<String, dynamic> row) => RegistryRecord(
    id: row['id'] as String,
    number: row['registration_number'] as String,
    type: RecordType.values.byName(row['record_type'] as String),
    date: DateTime.parse(row['event_date'] as String),
    place: row['place'] as String,
    names: List<String>.from(row['details'] as List),
    author: row['submitted_by'] as String,
    status: row['status'] as String,
    note: row['review_note'] as String? ?? '',
  );

  final String id, number, place, author, status, note;
  final RecordType type;
  final DateTime date;
  final List<String> names;

  List<String> get detailLabels => type == RecordType.birth && names.length == 9
      ? ['', ...type.inputLabels]
      : type == RecordType.marriage && names.length == 6
      ? type.inputLabels
      : type.fieldLabels;

  String get dateText => date.toIso8601String().substring(0, 10);

  Map<String, dynamic> toJson() => {
    'id': id,
    'registration_number': number,
    'record_type': type.name,
    'event_date': dateText,
    'place': place,
    'details': names,
    'submitted_by': author,
    'status': status,
    'review_note': note,
  };
}

class RegistryStore {
  RegistryStore(this.preferences, this.client);

  final SharedPreferencesAsync preferences;
  final SupabaseClient? client;
  static const _demoKey = 'registry_demo_records_v1';
  bool get isDemo => client == null;
  String? _demoIdentity;
  String? get userId => client?.auth.currentUser?.id ?? _demoIdentity;

  Future<String?> role() async {
    if (isDemo) {
      return _demoIdentity == null
          ? null
          : _demoIdentity == 'demo-admin'
          ? 'admin'
          : 'staff';
    }
    final id = userId;
    if (id == null) return null;
    final profile = await client!
        .from('profiles')
        .select('role')
        .eq('id', id)
        .maybeSingle();
    return profile?['role'] as String?;
  }

  Future<String> signIn(String email, String password) async {
    if (isDemo) {
      if (password != 'RegistryDemo26!' ||
          !['staff@demo.test', 'admin@demo.test'].contains(email)) {
        throw const FormatException(
          'Use one of the demo accounts shown below.',
        );
      }
      _demoIdentity = email == 'admin@demo.test' ? 'demo-admin' : 'demo-staff';
    } else {
      await client!.auth.signInWithPassword(email: email, password: password);
    }
    final assignedRole = await role();
    if (assignedRole != null) return assignedRole;
    await signOut();
    throw const FormatException('This account has no registry role assigned.');
  }

  Future<void> signOut() async {
    _demoIdentity = null;
    await client?.auth.signOut();
  }

  Future<List<RegistryRecord>> _demoRecords() async {
    final raw = await preferences.getString(_demoKey);
    if (raw != null) {
      return (jsonDecode(raw) as List)
          .map(
            (row) =>
                RegistryRecord.fromJson(Map<String, dynamic>.from(row as Map)),
          )
          .toList();
    }
    final year = DateTime.now().year;
    return [
      RegistryRecord(
        id: 'sample-birth',
        number: 'B-$year-0001',
        type: RecordType.birth,
        date: DateTime(year, 1, 10),
        place: 'Sample Municipality',
        names: ['Avery Sample', 'Mira Sample', 'Robin Sample'],
        author: 'demo-staff',
      ),
      RegistryRecord(
        id: 'sample-marriage',
        number: 'M-$year-0002',
        type: RecordType.marriage,
        date: DateTime(year, 1, 12),
        place: 'Sample Municipal Hall',
        names: ['Charlie Sample', 'Alex Sample'],
        author: 'demo-staff',
        status: 'approved',
      ),
    ];
  }

  Future<List<RegistryRecord>> records() async {
    if (isDemo) {
      final id = userId;
      if (id == null) return [];
      return (await _demoRecords())
          .where((row) => id == 'demo-admin' || row.author == id)
          .toList();
    }
    final data = await client!
        .from('registry_records')
        .select()
        .order('created_at', ascending: false);
    return data.map(RegistryRecord.fromJson).toList();
  }

  Future<void> submit(
    RecordType type,
    DateTime date,
    String place,
    List<String> names, {
    String? recordId,
  }) async {
    final id = userId;
    if (id == null || await role() != 'staff') {
      throw StateError('Only staff can submit records.');
    }
    if (isDemo) {
      final rows = await _demoRecords();
      final record = RegistryRecord(
        id: recordId ?? newRegistryId(),
        number:
            '${type.name[0].toUpperCase()}-${DateTime.now().year}-${(rows.length + 1).toString().padLeft(4, '0')}',
        type: type,
        date: date,
        place: place,
        names: names,
        author: id,
      );
      await preferences.setString(
        _demoKey,
        jsonEncode([record, ...rows].map((row) => row.toJson()).toList()),
      );
      return;
    }
    if (recordId != null) {
      final saved = await client!
          .from('registry_records')
          .select('id')
          .eq('id', recordId)
          .maybeSingle();
      if (saved != null) return;
    }
    await client!.from('registry_records').insert({
      'id': ?recordId,
      'record_type': type.name,
      'event_date': date.toIso8601String().substring(0, 10),
      'place': place,
      'details': names,
    });
  }

  Future<void> review(RegistryRecord record, String status, String note) async {
    if (await role() != 'admin') {
      throw StateError('Only administrators can review records.');
    }
    if (isDemo) {
      final rows = await _demoRecords();
      final index = rows.indexWhere(
        (row) => row.id == record.id && row.status == 'pending',
      );
      if (index < 0) throw StateError('This record has already been reviewed.');
      rows[index] = RegistryRecord.fromJson({
        ...rows[index].toJson(),
        'status': status,
        'review_note': note,
      });
      await preferences.setString(
        _demoKey,
        jsonEncode(rows.map((row) => row.toJson()).toList()),
      );
      return;
    }
    await client!.rpc(
      'review_registry_record',
      params: {'record_id': record.id, 'decision': status, 'note': note},
    );
  }
}

String newRegistryId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes
      .map((value) => value.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
