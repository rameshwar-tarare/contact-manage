import 'dart:async';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Manages the local SQLite database lifecycle and change notifications.
///
/// Using broadcast streams keeps the UI purely reactive to local database
/// mutations without coupling widgets to database calls.
class AppDatabase {
  AppDatabase({
    DatabaseFactory? databaseFactoryOverride,
    String? databasePathOverride,
  }) : _databaseFactory = databaseFactoryOverride ?? databaseFactory,
       _databasePathOverride = databasePathOverride;

  static const String databaseName = 'contacts_manager.db';
  static const int databaseVersion = 1;

  static const String contactsTable = 'contacts';
  static const String syncQueueTable = 'sync_queue';

  final DatabaseFactory _databaseFactory;
  final String? _databasePathOverride;

  Database? _database;
  Completer<Database>? _openCompleter;

  final StreamController<void> _contactsChanges =
      StreamController<void>.broadcast();
  final StreamController<void> _syncQueueChanges =
      StreamController<void>.broadcast();

  Stream<void> get onContactsChanged => _contactsChanges.stream;
  Stream<void> get onSyncQueueChanged => _syncQueueChanges.stream;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return existing;
    }
    final inFlight = _openCompleter;
    if (inFlight != null) {
      return inFlight.future;
    }
    final completer = Completer<Database>();
    _openCompleter = completer;
    try {
      final path =
          _databasePathOverride ??
          p.join(await _databaseFactory.getDatabasesPath(), databaseName);
      final db = await _databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: databaseVersion,
          onCreate: _onCreate,
        ),
      );
      _database = db;
      completer.complete(db);
      return db;
    } catch (e, st) {
      completer.completeError(e, st);
      rethrow;
    } finally {
      _openCompleter = null;
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $contactsTable (
        id INTEGER PRIMARY KEY,
        remote_id INTEGER,
        first_name TEXT NOT NULL DEFAULT '',
        last_name TEXT NOT NULL DEFAULT '',
        full_name_lower TEXT NOT NULL DEFAULT '',
        email TEXT NOT NULL DEFAULT '',
        email_lower TEXT NOT NULL DEFAULT '',
        phone TEXT NOT NULL DEFAULT '',
        image_url TEXT NOT NULL DEFAULT '',
        username TEXT NOT NULL DEFAULT '',
        age INTEGER,
        gender TEXT NOT NULL DEFAULT '',
        birth_date TEXT NOT NULL DEFAULT '',
        company_name TEXT NOT NULL DEFAULT '',
        company_title TEXT NOT NULL DEFAULT '',
        department TEXT NOT NULL DEFAULT '',
        street TEXT NOT NULL DEFAULT '',
        city TEXT NOT NULL DEFAULT '',
        state TEXT NOT NULL DEFAULT '',
        postal_code TEXT NOT NULL DEFAULT '',
        country TEXT NOT NULL DEFAULT '',
        university TEXT NOT NULL DEFAULT '',
        sync_status TEXT NOT NULL DEFAULT 'synced',
        is_deleted INTEGER NOT NULL DEFAULT 0,
        is_local_only INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_contacts_visible_name
      ON $contactsTable (is_deleted, full_name_lower)
    ''');

    await db.execute('''
      CREATE INDEX idx_contacts_visible_email
      ON $contactsTable (is_deleted, email_lower)
    ''');

    await db.execute('''
      CREATE TABLE $syncQueueTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        contact_id INTEGER NOT NULL,
        operation_type TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        attempt_count INTEGER NOT NULL DEFAULT 0,
        last_error TEXT,
        next_retry_at INTEGER,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_sync_queue_contact
      ON $syncQueueTable (contact_id)
    ''');
  }

  void notifyContactsChanged() {
    if (!_contactsChanges.isClosed) {
      _contactsChanges.add(null);
    }
  }

  void notifySyncQueueChanged() {
    if (!_syncQueueChanges.isClosed) {
      _syncQueueChanges.add(null);
    }
  }

  Future<void> close() async {
    await _contactsChanges.close();
    await _syncQueueChanges.close();
    final db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
