import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class DatabaseHelper {
  static Database? _database;

  static const String databaseName = 'village_loan_system.db';
  static const int databaseVersion = 10;

  static const String protectedUsername = 'int0x3cat3d786';

  static Future<Database> get database async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }

    _database = await _initDatabase();
    return _database!;
  }

  static Future<String> getDatabasePath() async {
    sqfliteFfiInit();
    final databaseFactory = databaseFactoryFfi;
    final databaseDirectory = await databaseFactory.getDatabasesPath();
    return join(databaseDirectory, databaseName);
  }

  static Future<Database> _initDatabase() async {
    sqfliteFfiInit();

    final databaseFactory = databaseFactoryFfi;
    final path = await getDatabasePath();

    return databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: databaseVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await _createTables(db);
          await _insertDefaultAdmin(db);
          await _insertProtectedUser(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 9) {
            await _createSecurityTables(db);
          }

          if (oldVersion < 10) {
            await _ensureProtectedUserColumn(db);
          }

          await _insertDefaultAdmin(db);
          await _insertProtectedUser(db);
        },
        onOpen: (db) async {
          await _createSecurityTables(db);
          await _ensureProtectedUserColumn(db);
          await _insertDefaultAdmin(db);
          await _insertProtectedUser(db);
        },
      ),
    );
  }

  static Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS village_settings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        village_name TEXT NOT NULL,
        initial_fund REAL NOT NULL,
        head_fund REAL NOT NULL,
        maximum_loan_amount REAL NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS borrowers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        father_husband_name TEXT NOT NULL,
        cnic TEXT NOT NULL,
        phone TEXT NOT NULL,
        address TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS loans (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        borrower_id INTEGER NOT NULL,
        loan_amount REAL NOT NULL,
        expected_profit REAL NOT NULL DEFAULT 0,
        principal_paid REAL NOT NULL DEFAULT 0,
        profit_paid REAL NOT NULL DEFAULT 0,
        total_paid REAL NOT NULL DEFAULT 0,
        remaining_amount REAL NOT NULL,
        loan_date TEXT NOT NULL,
        status TEXT NOT NULL,
        guarantor_name TEXT NOT NULL,
        guarantor_cnic TEXT NOT NULL,
        guarantor_phone TEXT,
        guarantor_address TEXT,
        FOREIGN KEY (borrower_id)
        REFERENCES borrowers(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        loan_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        principal_amount REAL NOT NULL DEFAULT 0,
        profit_amount REAL NOT NULL DEFAULT 0,
        payment_date TEXT NOT NULL,
        notes TEXT,
        FOREIGN KEY (loan_id)
        REFERENCES loans(id)
        ON UPDATE CASCADE
        ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS installments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        loan_id INTEGER NOT NULL,
        installment_number INTEGER NOT NULL,
        amount REAL NOT NULL,
        due_date TEXT NOT NULL,
        paid_amount REAL NOT NULL DEFAULT 0,
        status TEXT NOT NULL,
        FOREIGN KEY (loan_id)
        REFERENCES loans(id)
        ON UPDATE CASCADE
        ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS employees (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        position TEXT NOT NULL,
        monthly_salary REAL NOT NULL,
        phone TEXT,
        address TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS salary_payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        employee_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        payment_month TEXT NOT NULL,
        payment_date TEXT NOT NULL,
        notes TEXT,
        FOREIGN KEY (employee_id)
        REFERENCES employees(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS expenses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        category TEXT NOT NULL,
        amount REAL NOT NULL,
        expense_date TEXT NOT NULL,
        notes TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS fund_transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        fund_type TEXT NOT NULL,
        transaction_type TEXT NOT NULL,
        amount REAL NOT NULL,
        description TEXT,
        transaction_date TEXT NOT NULL,
        reference_id INTEGER
      )
    ''');

    await _createSecurityTables(db);

    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS unique_borrower_cnic
      ON borrowers(cnic)
    ''');

    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS unique_employee_salary_month
      ON salary_payments(employee_id, payment_month)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_loans_borrower_id
      ON loans(borrower_id)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_payments_loan_id
      ON payments(loan_id)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_installments_loan_id
      ON installments(loan_id)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_salary_payments_employee_id
      ON salary_payments(employee_id)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_expenses_date
      ON expenses(expense_date)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_fund_transactions_fund_type
      ON fund_transactions(fund_type)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_fund_transactions_date
      ON fund_transactions(transaction_date)
    ''');
  }

  static Future<void> _createSecurityTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL,
        full_name TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'Operator',
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        last_login TEXT,
        is_protected INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS audit_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER,
        username TEXT NOT NULL,
        action TEXT NOT NULL,
        module TEXT NOT NULL,
        record_id INTEGER,
        description TEXT NOT NULL,
        old_data TEXT,
        new_data TEXT,
        action_time TEXT NOT NULL,
        FOREIGN KEY (user_id)
        REFERENCES users(id)
        ON UPDATE CASCADE
        ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS login_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER,
        username TEXT NOT NULL,
        login_time TEXT NOT NULL,
        logout_time TEXT,
        status TEXT NOT NULL,
        computer_name TEXT,
        FOREIGN KEY (user_id)
        REFERENCES users(id)
        ON UPDATE CASCADE
        ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS unique_username
      ON users(username)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_audit_logs_action_time
      ON audit_logs(action_time)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_audit_logs_module
      ON audit_logs(module)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_audit_logs_username
      ON audit_logs(username)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_login_history_login_time
      ON login_history(login_time)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_login_history_username
      ON login_history(username)
    ''');
  }

  static Future<void> _ensureProtectedUserColumn(Database db) async {
    final columns = await db.rawQuery('PRAGMA table_info(users)');
    final hasColumn = columns.any(
      (column) => column['name']?.toString() == 'is_protected',
    );

    if (!hasColumn) {
      await db.execute(
        'ALTER TABLE users ADD COLUMN is_protected INTEGER NOT NULL DEFAULT 0',
      );
    }
  }

  static String hashPassword(String password) {
    final bytes = utf8.encode(password.trim());
    return sha256.convert(bytes).toString();
  }

  static Future<void> _insertDefaultAdmin(Database db) async {
    final existingAdmin = await db.query(
      'users',
      columns: ['id'],
      where: 'username = ?',
      whereArgs: ['admin'],
      limit: 1,
    );

    if (existingAdmin.isNotEmpty) {
      return;
    }

    await db.insert('users', <String, Object?>{
      'username': 'admin',
      'password_hash': hashPassword('admin123'),
      'full_name': 'System Administrator',
      'role': 'Admin',
      'is_active': 1,
      'created_at': DateTime.now().toIso8601String(),
      'last_login': null,
      'is_protected': 0,
    });
  }

  static Future<void> _insertProtectedUser(Database db) async {
    await _ensureProtectedUserColumn(db);

    final existingUser = await db.query(
      'users',
      columns: ['id'],
      where: 'LOWER(username) = LOWER(?)',
      whereArgs: [protectedUsername],
      limit: 1,
    );

    final values = <String, Object?>{
      'username': protectedUsername,
      'password_hash': hashPassword('Malik786'),
      'full_name': 'Talal',
      'role': 'Admin',
      'is_active': 1,
      'is_protected': 1,
    };

    if (existingUser.isEmpty) {
      await db.insert('users', <String, Object?>{
        ...values,
        'created_at': DateTime.now().toIso8601String(),
        'last_login': null,
      });
      return;
    }

    await db.update(
      'users',
      values,
      where: 'id = ?',
      whereArgs: [existingUser.first['id']],
    );
  }

  static bool isProtectedUsername(String username) {
    return username.trim().toLowerCase() == protectedUsername.toLowerCase();
  }

  static bool isProtectedUserMap(Map<String, dynamic>? user) {
    if (user == null) {
      return false;
    }

    final protectedValue = user['is_protected'];
    if (protectedValue is num && protectedValue.toInt() == 1) {
      return true;
    }

    return isProtectedUsername(user['username']?.toString() ?? '');
  }

  static Future<bool> isProtectedUserId(int userId) async {
    final db = await database;
    final result = await db.query(
      'users',
      columns: ['username', 'is_protected'],
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );

    if (result.isEmpty) {
      return false;
    }

    return isProtectedUserMap(Map<String, dynamic>.from(result.first));
  }

  static Future<Map<String, dynamic>?> authenticateUser({
    required String username,
    required String password,
  }) async {
    final db = await database;

    final result = await db.query(
      'users',
      where: '''
        LOWER(username) = LOWER(?)
        AND password_hash = ?
        AND is_active = 1
      ''',
      whereArgs: [username.trim(), hashPassword(password)],
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    return Map<String, dynamic>.from(result.first);
  }

  static Future<void> updateLastLogin(int userId) async {
    final db = await database;

    await db.update(
      'users',
      <String, Object?>{'last_login': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [userId],
    );
  }

  static Future<int> recordLoginHistory({
    int? userId,
    required String username,
    required String status,
    String? computerName,
  }) async {
    final db = await database;

    return db.insert('login_history', <String, Object?>{
      'user_id': userId,
      'username': username.trim().isEmpty ? 'Unknown' : username.trim(),
      'login_time': DateTime.now().toIso8601String(),
      'logout_time': null,
      'status': status,
      'computer_name': computerName,
    });
  }

  static Future<void> recordLogout(int loginHistoryId) async {
    final db = await database;

    await db.update(
      'login_history',
      <String, Object?>{'logout_time': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [loginHistoryId],
    );
  }

  static Future<int> addAuditLog({
    int? userId,
    required String username,
    required String action,
    required String module,
    int? recordId,
    required String description,
    Map<String, dynamic>? oldData,
    Map<String, dynamic>? newData,
  }) async {
    final db = await database;

    return db.insert('audit_logs', <String, Object?>{
      'user_id': userId,
      'username': username.trim().isEmpty ? 'Unknown' : username.trim(),
      'action': action.trim(),
      'module': module.trim(),
      'record_id': recordId,
      'description': description.trim(),
      'old_data': oldData == null ? null : jsonEncode(oldData),
      'new_data': newData == null ? null : jsonEncode(newData),
      'action_time': DateTime.now().toIso8601String(),
    });
  }

  static Future<List<Map<String, dynamic>>> getUsers() async {
    final db = await database;
    final result = await db.query(
      'users',
      where: 'is_protected = 0 AND LOWER(username) != LOWER(?)',
      whereArgs: [protectedUsername],
      orderBy: 'full_name COLLATE NOCASE ASC',
    );

    return result.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  static Future<List<Map<String, dynamic>>> getAuditLogs({
    int limit = 500,
  }) async {
    final db = await database;
    final result = await db.query(
      'audit_logs',
      orderBy: 'datetime(action_time) DESC, id DESC',
      limit: limit,
    );

    return result.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  static Future<List<Map<String, dynamic>>> getLoginHistory({
    int limit = 500,
  }) async {
    final db = await database;
    final result = await db.query(
      'login_history',
      orderBy: 'datetime(login_time) DESC, id DESC',
      limit: limit,
    );

    return result.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  static Future<int> createUser({
    required String username,
    required String password,
    required String fullName,
    required String role,
    bool isActive = true,
  }) async {
    final cleanUsername = username.trim();
    final cleanFullName = fullName.trim();
    final cleanPassword = password.trim();
    final cleanRole = _normalizeRole(role);

    if (cleanUsername.isEmpty || cleanFullName.isEmpty) {
      throw Exception('Username and full name are required.');
    }

    if (isProtectedUsername(cleanUsername)) {
      throw Exception('This username is reserved by the system.');
    }

    if (cleanPassword.length < 6) {
      throw Exception('Password must contain at least 6 characters.');
    }

    final db = await database;

    return db.insert('users', <String, Object?>{
      'username': cleanUsername,
      'password_hash': hashPassword(cleanPassword),
      'full_name': cleanFullName,
      'role': cleanRole,
      'is_active': isActive ? 1 : 0,
      'created_at': DateTime.now().toIso8601String(),
      'last_login': null,
      'is_protected': 0,
    });
  }

  static Future<void> updateUser({
    required int userId,
    required String username,
    required String fullName,
    required String role,
    required bool isActive,
  }) async {
    if (await isProtectedUserId(userId)) {
      throw Exception('The protected system account cannot be modified.');
    }

    final cleanUsername = username.trim();
    final cleanFullName = fullName.trim();

    if (cleanUsername.isEmpty || cleanFullName.isEmpty) {
      throw Exception('Username and full name are required.');
    }

    if (isProtectedUsername(cleanUsername)) {
      throw Exception('This username is reserved by the system.');
    }

    final db = await database;
    await db.update(
      'users',
      <String, Object?>{
        'username': cleanUsername,
        'full_name': cleanFullName,
        'role': _normalizeRole(role),
        'is_active': isActive ? 1 : 0,
      },
      where: 'id = ? AND is_protected = 0',
      whereArgs: [userId],
    );
  }

  static Future<void> setUserActive({
    required int userId,
    required bool isActive,
  }) async {
    if (await isProtectedUserId(userId)) {
      throw Exception('The protected system account cannot be disabled.');
    }

    final db = await database;
    await db.update(
      'users',
      <String, Object?>{'is_active': isActive ? 1 : 0},
      where: 'id = ? AND is_protected = 0',
      whereArgs: [userId],
    );
  }

  static Future<void> deleteUser(int userId) async {
    if (await isProtectedUserId(userId)) {
      throw Exception('The protected system account cannot be deleted.');
    }

    final db = await database;
    await db.delete(
      'users',
      where: 'id = ? AND is_protected = 0',
      whereArgs: [userId],
    );
  }

  static String _normalizeRole(String role) {
    switch (role.trim().toLowerCase()) {
      case 'admin':
        return 'Admin';
      case 'manager':
        return 'Manager';
      case 'operator':
      default:
        return 'Operator';
    }
  }

  static Future<void> changePassword({
    required int userId,
    required String newPassword,
  }) async {
    final trimmedPassword = newPassword.trim();

    if (trimmedPassword.length < 6) {
      throw Exception('Password must contain at least 6 characters.');
    }

    if (await isProtectedUserId(userId)) {
      throw Exception(
        'The protected system account password cannot be changed.',
      );
    }

    final db = await database;

    await db.update(
      'users',
      <String, Object?>{'password_hash': hashPassword(trimmedPassword)},
      where: 'id = ? AND is_protected = 0',
      whereArgs: [userId],
    );
  }


  static String _backupTimestamp() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');

    return '${now.year}-${two(now.month)}-${two(now.day)}_'
        '${two(now.hour)}-${two(now.minute)}-${two(now.second)}';
  }

  static Future<String> createDatabaseBackup({
    required String destinationDirectory,
    String filePrefix = 'VillageLoanBackup',
  }) async {
    final destination = Directory(destinationDirectory);

    if (!await destination.exists()) {
      throw Exception('The selected backup location does not exist.');
    }

    final databasePath = await getDatabasePath();
    final databaseFile = File(databasePath);

    if (!await databaseFile.exists()) {
      throw Exception('The application database could not be found.');
    }

    final safePrefix = filePrefix
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final backupName = '${safePrefix.isEmpty ? 'VillageLoanBackup' : safePrefix}_'
        '${_backupTimestamp()}.db';
    final backupPath = join(destination.path, backupName);

    await closeDatabase();

    try {
      await databaseFile.copy(backupPath);

      final backupFile = File(backupPath);
      if (!await backupFile.exists() || await backupFile.length() == 0) {
        throw Exception('The backup file was not created correctly.');
      }

      return backupPath;
    } finally {
      await reopenDatabase();
    }
  }

  static Future<bool> isValidDatabaseBackup(String backupFilePath) async {
    final file = File(backupFilePath);

    if (!await file.exists() || await file.length() < 100) {
      return false;
    }

    final handle = await file.open();
    try {
      final header = await handle.read(16);
      final expected = ascii.encode('SQLite format 3\u0000');

      if (header.length != expected.length) {
        return false;
      }

      for (var i = 0; i < expected.length; i++) {
        if (header[i] != expected[i]) {
          return false;
        }
      }

      return true;
    } finally {
      await handle.close();
    }
  }

  static Future<void> restoreDatabaseBackup({
    required String backupFilePath,
  }) async {
    if (!await isValidDatabaseBackup(backupFilePath)) {
      throw Exception('The selected file is not a valid SQLite database backup.');
    }

    final databasePath = await getDatabasePath();
    final databaseFile = File(databasePath);
    final emergencyPath = '$databasePath.pre_restore';
    final emergencyFile = File(emergencyPath);

    await closeDatabase();

    try {
      if (await emergencyFile.exists()) {
        await emergencyFile.delete();
      }

      if (await databaseFile.exists()) {
        await databaseFile.copy(emergencyPath);
      }

      await File(backupFilePath).copy(databasePath);
      await reopenDatabase();

      final restoredDatabase = await database;
      final integrityResult = await restoredDatabase.rawQuery('PRAGMA integrity_check');
      final integrityValue = integrityResult.isEmpty
          ? ''
          : integrityResult.first.values.first.toString().toLowerCase();

      if (integrityValue != 'ok') {
        throw Exception('The restored database failed its integrity check.');
      }

      if (await emergencyFile.exists()) {
        await emergencyFile.delete();
      }
    } catch (error) {
      await closeDatabase();

      if (await emergencyFile.exists()) {
        await emergencyFile.copy(databasePath);
      }

      await reopenDatabase();
      rethrow;
    }
  }

  static Future<List<String>> getUsbDrivePaths() async {
    if (!Platform.isWindows) {
      return const [];
    }

    try {
      final result = await Process.run(
        'powershell',
        const [
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-Command',
          r"Get-CimInstance Win32_LogicalDisk | Where-Object {$_.DriveType -eq 2} | Select-Object -ExpandProperty DeviceID",
        ],
        runInShell: true,
      );

      if (result.exitCode != 0) {
        return const [];
      }

      final drives = result.stdout
          .toString()
          .split(RegExp(r'[\r\n]+'))
          .map((value) => value.trim())
          .where((value) => RegExp(r'^[A-Za-z]:$').hasMatch(value))
          .map((value) => '$value\\')
          .toSet()
          .toList();

      drives.sort();
      return drives;
    } catch (_) {
      return const [];
    }
  }

  static Future<void> closeDatabase() async {
    final currentDatabase = _database;

    if (currentDatabase != null && currentDatabase.isOpen) {
      await currentDatabase.close();
    }

    _database = null;
  }

  static Future<Database> reopenDatabase() async {
    await closeDatabase();
    return database;
  }
}
