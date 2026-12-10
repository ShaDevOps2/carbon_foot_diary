import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import '../core/theme/app_colors.dart';
import '../domain/carbon_calculator.dart';
import '../domain/models.dart';
import 'database_platform.dart';
import 'seed_data.dart';

/// Central SQLite database agent for CFootNote.
///
/// Owns all schema definitions and SQL queries across the entire application.
/// No SQL exists outside this class, and every query uses parameterised
/// placeholders (`?`) with `whereArgs`.
class DatabaseHelper {
  DatabaseHelper._internal([
    this._customPath,
    this._customFactory,
    this._seedOnCreate = true,
  ]);

  /// Production singleton backed by the app's persistent SQLite database file
  /// (native SQLite on Android/iOS/desktop, WebAssembly + IndexedDB on Chrome/Edge).
  static final DatabaseHelper instance = DatabaseHelper._internal();

  /// Creates an isolated instance (e.g. using `inMemoryDatabasePath` in tests).
  factory DatabaseHelper.forTesting({
    required String dbPath,
    required DatabaseFactory factory,
    bool seedOnCreate = true,
  }) =>
      DatabaseHelper._internal(dbPath, factory, seedOnCreate);

  static const String _dbName = 'cfootnote_carbon_diary.db';
  static const int _dbVersion = 1;

  // Table names
  static const String tableUsers = 'users';
  static const String tableEmissionFactors = 'emission_factors';
  static const String tableDiaryEntries = 'diary_entries';
  static const String tableGoals = 'goals';
  static const String tableFeedback = 'feedback_items';
  static const String tableAuditLogs = 'audit_logs';
  static const String tableNotifications = 'notifications';
  static const String tableChallenges = 'challenges';
  static const String tableTips = 'tips';
  static const String tableAppPrefs = 'app_prefs';

  final String? _customPath;
  final DatabaseFactory? _customFactory;
  final bool _seedOnCreate;

  Database? _database;

  Future<Database> get database async {
    if (_database != null && _database!.isOpen) return _database!;
    _database = await _openDatabase();
    return _database!;
  }

  Future<Database> _openDatabase() async {
    final options = OpenDatabaseOptions(
      version: _dbVersion,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
    );

    if (_customFactory != null && _customPath != null) {
      return _customFactory.openDatabase(_customPath, options: options);
    }

    final (factory, fullPath) = await resolvePlatformDatabase(
      _dbName,
      customPath: _customPath,
    );
    return factory.openDatabase(fullPath, options: options);
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $tableUsers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE,
        password TEXT NOT NULL,
        country TEXT NOT NULL,
        metric INTEGER NOT NULL DEFAULT 1,
        role TEXT NOT NULL DEFAULT 'user',
        status TEXT NOT NULL DEFAULT 'active',
        created_at TEXT NOT NULL,
        household_size INTEGER NOT NULL DEFAULT 3,
        residence TEXT NOT NULL,
        vehicle TEXT NOT NULL,
        diet TEXT NOT NULL,
        work_mode TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableEmissionFactors (
        id TEXT PRIMARY KEY,
        activity_id TEXT NOT NULL,
        value REAL NOT NULL,
        unit TEXT NOT NULL,
        region TEXT NOT NULL,
        source TEXT NOT NULL,
        year INTEGER NOT NULL,
        version INTEGER NOT NULL DEFAULT 1,
        effective_date TEXT NOT NULL,
        active INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableDiaryEntries (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        activity_id TEXT NOT NULL,
        category TEXT NOT NULL,
        description TEXT NOT NULL,
        quantity REAL NOT NULL,
        unit TEXT NOT NULL,
        factor_id TEXT NOT NULL,
        factor_value REAL NOT NULL,
        factor_version INTEGER NOT NULL,
        emission REAL NOT NULL,
        avoided REAL NOT NULL DEFAULT 0,
        date TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        is_user_factor INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES $tableUsers(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableGoals (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        name TEXT NOT NULL,
        period TEXT NOT NULL,
        category TEXT,
        baseline REAL NOT NULL,
        target REAL NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES $tableUsers(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableFeedback (
        id TEXT PRIMARY KEY,
        user_id TEXT,
        type TEXT NOT NULL,
        subject TEXT NOT NULL,
        description TEXT NOT NULL,
        created_at TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'Open',
        response TEXT NOT NULL DEFAULT '',
        FOREIGN KEY (user_id) REFERENCES $tableUsers(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableAuditLogs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        admin_id TEXT,
        action TEXT NOT NULL,
        record TEXT NOT NULL,
        previous_value TEXT NOT NULL,
        next_value TEXT NOT NULL,
        time TEXT NOT NULL,
        FOREIGN KEY (admin_id) REFERENCES $tableUsers(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableNotifications (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        title TEXT NOT NULL,
        message TEXT NOT NULL,
        icon_key TEXT NOT NULL,
        color_value INTEGER NOT NULL,
        time TEXT NOT NULL,
        is_read INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (user_id) REFERENCES $tableUsers(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableChallenges (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        description TEXT NOT NULL,
        requirement TEXT NOT NULL,
        days INTEGER NOT NULL,
        reward TEXT NOT NULL,
        icon_key TEXT NOT NULL,
        gradient_key TEXT NOT NULL,
        joined INTEGER NOT NULL DEFAULT 0,
        progress REAL NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableTips (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        category TEXT NOT NULL,
        minutes INTEGER NOT NULL,
        icon_key TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableAppPrefs (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_diary_entries_user_date ON $tableDiaryEntries(user_id, date DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_goals_user ON $tableGoals(user_id)',
    );

    if (_seedOnCreate) {
      await _seedInitialData(db);
    }
  }

  /// Populates initial reference datasets and demo accounts once when the
  /// SQLite file is first created on disk.
  Future<void> _seedInitialData(Database db) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = today.subtract(Duration(days: today.weekday - 1));
    final monthStart = DateTime(now.year, now.month);

    final batch = db.batch();

    // 1. Users
    final initialUsers = [
      AppUser(
        id: 'u1',
        name: 'Aisyah Rahman',
        email: 'user@cfootnote.app',
        password: 'Demo@1234',
        createdAt: now.subtract(const Duration(days: 120)),
      ),
      AppUser(
        id: 'admin',
        name: 'Admin Daniel',
        email: 'admin@cfootnote.app',
        password: 'Admin@1234',
        role: UserRole.admin,
        createdAt: now.subtract(const Duration(days: 300)),
      ),
      AppUser(
        id: 'u3',
        name: 'Wei Jie Tan',
        email: 'weijie@example.com',
        password: 'x',
        createdAt: now.subtract(const Duration(days: 40)),
      ),
      AppUser(
        id: 'u4',
        name: 'Priya Nair',
        email: 'priya@example.com',
        password: 'x',
        createdAt: now.subtract(const Duration(days: 12)),
      ),
      AppUser(
        id: 'u5',
        name: 'Hafiz Ismail',
        email: 'hafiz@example.com',
        password: 'x',
        status: AccountStatus.suspended,
        createdAt: now.subtract(const Duration(days: 75)),
      ),
      AppUser(
        id: 'u6',
        name: 'Emily Wong',
        email: 'emily@example.com',
        password: 'x',
        status: AccountStatus.pendingDeletion,
        createdAt: now.subtract(const Duration(days: 5)),
      ),
    ];
    for (final user in initialUsers) {
      batch.insert(tableUsers, user.toMap());
    }

    // 2. Emission factors
    final factors = SeedData.factors();
    final factorByActivity = <String, EmissionFactor>{};
    for (final factor in factors) {
      factorByActivity[factor.activityId] = factor;
      batch.insert(tableEmissionFactors, factor.toMap());
    }

    // 3. Initial sample diary entries persisted in SQLite
    final activityById = {for (final a in SeedData.activities) a.id: a};
    final rnd = Random(7);
    final pattern = <(String, double, double)>[
      ('car_petrol', 14, 10),
      ('train', 18, 6),
      ('bus', 8, 4),
      ('grid_elec', 6, 4),
      ('aircon', 4, 3),
      ('chicken', 1, 1),
      ('rice', 2, 1),
      ('beef', 1, 0),
      ('plant', 1, 1),
      ('shower', 8, 6),
      ('general_waste', 1.5, 1),
      ('recycled', 1, 1),
      ('online_order', 1, 0),
      ('lpg', 0.4, 0.2),
      ('walk', 2, 2),
      ('food_waste', 0.3, 0.2),
      ('plastic', 0.3, 0.2),
      ('laundry', 1, 0),
    ];
    for (final uid in ['u1', 'u3', 'u4']) {
      for (var d = 0; d < 21; d++) {
        final date = today
            .subtract(Duration(days: d))
            .add(Duration(hours: 8 + rnd.nextInt(10)));
        for (final (id, base, spread) in pattern) {
          if (rnd.nextDouble() > 0.32) continue;
          final a = activityById[id]!;
          final f = factorByActivity[id]!;
          final qty = double.parse((base + rnd.nextDouble() * spread).toStringAsFixed(1));
          final entry = DiaryEntry(
            id: 's_${uid}_${d}_$id',
            userId: uid,
            activityId: id,
            category: a.category,
            description: a.name,
            quantity: qty,
            unit: a.unit,
            factorId: f.id,
            factorValue: f.value,
            factorVersion: f.version,
            emission: CarbonCalculator.calculate(quantity: qty, unit: a.unit, factor: f.value),
            avoided: id == 'recycled' ? qty * 0.5 : 0,
            date: date,
            createdAt: date,
            updatedAt: date,
          );
          batch.insert(tableDiaryEntries, entry.toMap());
        }
      }
    }

    // 4. Goals
    final initialGoals = [
      Goal(
        id: 'g1',
        userId: 'u1',
        name: 'Weekly footprint under 60 kg',
        period: GoalPeriod.weekly,
        baseline: 72,
        target: 60,
        start: weekStart,
        end: weekStart.add(const Duration(days: 6)),
      ),
      Goal(
        id: 'g2',
        userId: 'u1',
        name: 'Cut transport this month',
        period: GoalPeriod.monthly,
        category: CategoryType.transport,
        baseline: 140,
        target: 110,
        start: monthStart,
        end: DateTime(monthStart.year, monthStart.month + 1, 0),
      ),
      Goal(
        id: 'g3',
        userId: 'u1',
        name: 'Daily budget 9 kg',
        period: GoalPeriod.daily,
        baseline: 11,
        target: 9,
        start: today,
        end: today,
      ),
    ];
    for (final goal in initialGoals) {
      batch.insert(tableGoals, goal.toMap());
    }

    // 5. Notifications
    final initialNotifications = [
      AppNotification(
        id: 'n1',
        userId: 'u1',
        title: 'Time to log your day',
        message: 'Take 30 seconds to record today\'s activities.',
        icon: Icons.edit_calendar_rounded,
        color: AppColors.forest,
        time: now.subtract(const Duration(hours: 1)),
      ),
      AppNotification(
        id: 'n2',
        userId: 'u1',
        title: 'Goal check-in',
        message: 'You\'re on track for "Weekly footprint under 60 kg". Keep going!',
        icon: Icons.flag_rounded,
        color: AppColors.success,
        time: now.subtract(const Duration(hours: 20)),
      ),
      AppNotification(
        id: 'n3',
        userId: 'u1',
        title: 'Car-Free Week: day 4',
        message: 'You\'re over halfway through the challenge.',
        icon: Icons.no_crash_rounded,
        color: AppColors.sky,
        time: now.subtract(const Duration(days: 1, hours: 3)),
        read: true,
      ),
      AppNotification(
        id: 'n4',
        userId: 'u1',
        title: 'Your weekly summary is ready',
        message: 'Last week you emitted 8% less than the week before.',
        icon: Icons.insights_rounded,
        color: AppColors.waste,
        time: now.subtract(const Duration(days: 3)),
        read: true,
      ),
    ];
    for (final n in initialNotifications) {
      batch.insert(tableNotifications, n.toMap());
    }

    // 6. Feedback
    final initialFeedback = [
      FeedbackItem(
        id: 'f1',
        userId: 'u3',
        type: 'Calculation concern',
        subject: 'Grid factor seems high',
        description: 'Is the electricity factor for Malaysia up to date?',
        createdAt: now.subtract(const Duration(days: 2)),
      ),
      FeedbackItem(
        id: 'f2',
        userId: 'u4',
        type: 'Feature suggestion',
        subject: 'Add carpool option',
        description: 'Would love to split car emissions with friends automatically.',
        createdAt: now.subtract(const Duration(days: 4)),
        status: 'In review',
      ),
      FeedbackItem(
        id: 'f3',
        userId: null,
        type: 'Bug report',
        subject: 'Chart label overlaps',
        description: 'On small phones the bar labels overlap.',
        createdAt: now.subtract(const Duration(days: 9)),
        status: 'Resolved',
        response: 'Fixed in v1.0.1, thanks!',
      ),
    ];
    for (final f in initialFeedback) {
      batch.insert(tableFeedback, f.toMap());
    }

    // 7. Audit logs
    final initialLogs = [
      AuditLog(
        adminId: 'admin',
        action: 'Updated emission factor',
        record: 'ef_grid_elec',
        previous: '0.61 (v1)',
        next: '0.58 (v1)',
        time: now.subtract(const Duration(days: 6)),
      ),
      AuditLog(
        adminId: 'admin',
        action: 'Changed account status',
        record: 'hafiz@example.com',
        previous: 'active',
        next: 'suspended',
        time: now.subtract(const Duration(days: 10)),
      ),
    ];
    for (final log in initialLogs) {
      batch.insert(tableAuditLogs, log.toMap());
    }

    // 8. Challenges
    for (final c in SeedData.challenges()) {
      batch.insert(tableChallenges, c.toMap());
    }

    // 9. Educational tips
    for (final (i, tip) in SeedData.tips.indexed) {
      final persistedTip = Tip(
        id: 'tip_${i + 1}',
        title: tip.title,
        body: tip.body,
        category: tip.category,
        minutes: tip.minutes,
        icon: tip.icon,
      );
      batch.insert(tableTips, persistedTip.toMap());
    }

    await batch.commit(noResult: true);
  }

  Future<void> close() async {
    final db = _database;
    if (db != null && db.isOpen) {
      await db.close();
      _database = null;
    }
  }

  // DIARY ENTRIES — CRUD (Create, Read, Update, Delete)

  /// CREATE: Inserts a new [DiaryEntry] into SQLite.
  Future<int> insertDiaryEntry(DiaryEntry entry) async {
    final db = await database;
    return db.insert(
      tableDiaryEntries,
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// READ: Returns all diary entries belonging to [userId], newest first.
  Future<List<DiaryEntry>> getDiaryEntriesForUser(String userId) async {
    final db = await database;
    final rows = await db.query(
      tableDiaryEntries,
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'date DESC',
    );
    return rows.map(DiaryEntry.fromMap).toList();
  }

  /// READ: Returns all diary entries across all users (for admin analytics).
  Future<List<DiaryEntry>> getAllDiaryEntries() async {
    final db = await database;
    final rows = await db.query(
      tableDiaryEntries,
      orderBy: 'date DESC',
    );
    return rows.map(DiaryEntry.fromMap).toList();
  }

  /// READ: Fetches a single [DiaryEntry] by its primary key [id].
  Future<DiaryEntry?> getDiaryEntryById(String id) async {
    final db = await database;
    final rows = await db.query(
      tableDiaryEntries,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DiaryEntry.fromMap(rows.first);
  }

  /// UPDATE: Persists changes to an existing [DiaryEntry] by [DiaryEntry.id].
  Future<int> updateDiaryEntry(DiaryEntry entry) async {
    final db = await database;
    return db.update(
      tableDiaryEntries,
      entry.toMap(),
      where: 'id = ?',
      whereArgs: [entry.id],
    );
  }

  /// DELETE: Removes a [DiaryEntry] permanently by its [id].
  Future<int> deleteDiaryEntry(String id) async {
    final db = await database;
    return db.delete(
      tableDiaryEntries,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// DELETE: Removes all diary entries belonging to [userId].
  Future<int> deleteDiaryEntriesForUser(String userId) async {
    final db = await database;
    return db.delete(
      tableDiaryEntries,
      where: 'user_id = ?',
      whereArgs: [userId],
    );
  }

  // GOALS — CRUD (Create, Read, Update, Delete)

  /// CREATE: Inserts a new [Goal] into SQLite.
  Future<int> insertGoal(Goal goal) async {
    final db = await database;
    return db.insert(
      tableGoals,
      goal.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// READ: Returns all goals belonging to [userId].
  Future<List<Goal>> getGoalsForUser(String userId) async {
    final db = await database;
    final rows = await db.query(
      tableGoals,
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'start_date DESC',
    );
    return rows.map(Goal.fromMap).toList();
  }

  /// UPDATE: Updates an existing [Goal] by [Goal.id].
  Future<int> updateGoal(Goal goal) async {
    final db = await database;
    return db.update(
      tableGoals,
      goal.toMap(),
      where: 'id = ?',
      whereArgs: [goal.id],
    );
  }

  /// DELETE: Removes a [Goal] permanently by its [id].
  Future<int> deleteGoal(String id) async {
    final db = await database;
    return db.delete(
      tableGoals,
      where: 'id = ?',
      whereArgs: [id],
    );
  }


  // USERS — CRUD

  Future<int> insertUser(AppUser user) async {
    final db = await database;
    return db.insert(
      tableUsers,
      user.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  Future<List<AppUser>> getAllUsers() async {
    final db = await database;
    final rows = await db.query(tableUsers, orderBy: 'created_at ASC');
    return rows.map(AppUser.fromMap).toList();
  }

  Future<AppUser?> getUserById(String id) async {
    final db = await database;
    final rows = await db.query(
      tableUsers,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return AppUser.fromMap(rows.first);
  }

  Future<AppUser?> getUserByEmail(String email) async {
    final db = await database;
    final rows = await db.query(
      tableUsers,
      where: 'LOWER(email) = ?',
      whereArgs: [email.trim().toLowerCase()],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return AppUser.fromMap(rows.first);
  }

  Future<int> updateUser(AppUser user) async {
    final db = await database;
    return db.update(
      tableUsers,
      user.toMap(),
      where: 'id = ?',
      whereArgs: [user.id],
    );
  }

  Future<int> deleteUser(String id) async {
    final db = await database;
    return db.delete(
      tableUsers,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // EMISSION FACTORS

  Future<List<EmissionFactor>> getAllEmissionFactors() async {
    final db = await database;
    final rows = await db.query(tableEmissionFactors, orderBy: 'id ASC');
    return rows.map(EmissionFactor.fromMap).toList();
  }

  Future<int> updateEmissionFactor(EmissionFactor factor) async {
    final db = await database;
    return db.update(
      tableEmissionFactors,
      factor.toMap(),
      where: 'id = ?',
      whereArgs: [factor.id],
    );
  }

  // FEEDBACK

  Future<int> insertFeedback(FeedbackItem item) async {
    final db = await database;
    return db.insert(
      tableFeedback,
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<FeedbackItem>> getAllFeedback() async {
    final db = await database;
    final rows = await db.query(tableFeedback, orderBy: 'created_at DESC');
    return rows.map(FeedbackItem.fromMap).toList();
  }

  Future<List<FeedbackItem>> getFeedbackForUser(String userId) async {
    final db = await database;
    final rows = await db.query(
      tableFeedback,
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'created_at DESC',
    );
    return rows.map(FeedbackItem.fromMap).toList();
  }

  Future<int> updateFeedback(FeedbackItem item) async {
    final db = await database;
    return db.update(
      tableFeedback,
      item.toMap(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  // AUDIT LOGS

  Future<int> insertAuditLog(AuditLog log) async {
    final db = await database;
    return db.insert(tableAuditLogs, log.toMap());
  }

  Future<List<AuditLog>> getAllAuditLogs() async {
    final db = await database;
    final rows = await db.query(tableAuditLogs, orderBy: 'time DESC');
    return rows.map(AuditLog.fromMap).toList();
  }

  // NOTIFICATIONS

  Future<int> insertNotification(AppNotification notification) async {
    final db = await database;
    return db.insert(
      tableNotifications,
      notification.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<AppNotification>> getNotificationsForUser(String userId) async {
    final db = await database;
    final rows = await db.query(
      tableNotifications,
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'time DESC',
    );
    return rows.map(AppNotification.fromMap).toList();
  }

  Future<int> markNotificationRead(String id) async {
    final db = await database;
    return db.update(
      tableNotifications,
      {'is_read': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> markAllNotificationsRead(String userId) async {
    final db = await database;
    return db.update(
      tableNotifications,
      {'is_read': 1},
      where: 'user_id = ?',
      whereArgs: [userId],
    );
  }

  // CHALLENGES & TIPS

  Future<List<Challenge>> getAllChallenges() async {
    final db = await database;
    final rows = await db.query(tableChallenges, orderBy: 'id ASC');
    return rows.map(Challenge.fromMap).toList();
  }

  Future<int> updateChallenge(Challenge challenge) async {
    final db = await database;
    return db.update(
      tableChallenges,
      challenge.toMap(),
      where: 'id = ?',
      whereArgs: [challenge.id],
    );
  }

  Future<List<Tip>> getAllTips() async {
    final db = await database;
    final rows = await db.query(tableTips, orderBy: 'id ASC');
    return rows.map(Tip.fromMap).toList();
  }


  // APP PREFERENCES (Session & Settings Persistence)

  Future<void> setPref(String key, String value) async {
    final db = await database;
    await db.insert(
      tableAppPrefs,
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> removePref(String key) async {
    final db = await database;
    await db.delete(
      tableAppPrefs,
      where: 'key = ?',
      whereArgs: [key],
    );
  }

  Future<String?> getPref(String key) async {
    final db = await database;
    final rows = await db.query(
      tableAppPrefs,
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }

  Future<Map<String, String>> getAllPrefs() async {
    final db = await database;
    final rows = await db.query(tableAppPrefs);
    return {
      for (final r in rows) r['key'] as String: r['value'] as String,
    };
  }
}
