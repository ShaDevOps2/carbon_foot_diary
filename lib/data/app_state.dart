import 'package:material_ui/material_ui.dart';

import '../core/theme/app_colors.dart';
import '../domain/carbon_calculator.dart';
import '../domain/models.dart';
import 'database_helper.dart';
import 'seed_data.dart';

/// Application state backed by SQLite through [DatabaseHelper].
///
/// Every persistent read and write delegates to [DatabaseHelper] — no SQL
/// exists in this class or in any UI widget.
class AppState extends ChangeNotifier {
  AppState({DatabaseHelper? db}) : _db = db ?? DatabaseHelper.instance;

  final DatabaseHelper _db;

  bool _initialized = false;
  bool get initialized => _initialized;

  /// Incremented after any persistent mutation so [FutureBuilder] screens
  /// know when to re-query SQLite.
  int dataVersion = 0;

  // ---------------- Session & settings ----------------
  final List<AppUser> users = [];
  AppUser? currentUser;
  ThemeMode themeMode = ThemeMode.light;
  bool rememberMe = true;
  int _failedLogins = 0;
  DateTime? _lockedUntil;

  bool pushEnabled = true;
  bool emailEnabled = false;
  TimeOfDay reminderTime = const TimeOfDay(hour: 20, minute: 30);
  final Map<String, bool> notifyCategories = {
    'Daily reminders': true,
    'Goal progress': true,
    'Achievements': true,
    'Challenges': true,
    'Weekly summary': true,
  };

  // ---------------- Cached SQLite data ----------------
  final List<EmissionFactor> factors = [];
  final List<DiaryEntry> entries = [];
  final List<Goal> goals = [];
  final List<Challenge> challenges = [];
  final List<Tip> tips = [];
  final List<AppNotification> notifications = [];
  final List<FeedbackItem> feedback = [];
  final List<AuditLog> auditLogs = [];
  final Set<CategoryType> inactiveCategories = {};
  int quizzesCompleted = 0;

  // Reference catalogues exposed to UI without hard-coding in screens
  List<Achievement> get achievements => SeedData.achievements;
  List<QuizQuestion> get quizQuestions => SeedData.quiz;

  bool get isAdmin => currentUser?.role == UserRole.admin;
  bool get isMetric => currentUser?.metric ?? true;

  /// Loads all persisted state from SQLite on app startup.
  Future<void> initialize() async {
    final loadedUsers = await _db.getAllUsers();
    final loadedFactors = await _db.getAllEmissionFactors();
    final loadedEntries = await _db.getAllDiaryEntries();
    final loadedFeedback = await _db.getAllFeedback();
    final loadedLogs = await _db.getAllAuditLogs();
    final loadedChallenges = await _db.getAllChallenges();
    final loadedTips = await _db.getAllTips();
    final prefs = await _db.getAllPrefs();

    users
      ..clear()
      ..addAll(loadedUsers);
    factors
      ..clear()
      ..addAll(loadedFactors);
    entries
      ..clear()
      ..addAll(loadedEntries);
    feedback
      ..clear()
      ..addAll(loadedFeedback);
    auditLogs
      ..clear()
      ..addAll(loadedLogs);
    challenges
      ..clear()
      ..addAll(loadedChallenges);
    tips
      ..clear()
      ..addAll(loadedTips);

    themeMode = prefs['theme_mode'] == 'dark' ? ThemeMode.dark : ThemeMode.light;
    pushEnabled = (prefs['push_enabled'] ?? '1') == '1';
    emailEnabled = (prefs['email_enabled'] ?? '0') == '1';
    quizzesCompleted = int.tryParse(prefs['quizzes_completed'] ?? '0') ?? 0;

    final remH = int.tryParse(prefs['reminder_hour'] ?? '20') ?? 20;
    final remM = int.tryParse(prefs['reminder_minute'] ?? '30') ?? 30;
    reminderTime = TimeOfDay(hour: remH, minute: remM);

    inactiveCategories.clear();
    final inactiveRaw = prefs['inactive_categories'] ?? '';
    if (inactiveRaw.isNotEmpty) {
      for (final name in inactiveRaw.split(',')) {
        if (name.isNotEmpty) inactiveCategories.add(CategoryType.fromName(name));
      }
    }

    final savedUserId = prefs['current_user_id'];
    if (savedUserId != null && savedUserId.isNotEmpty) {
      final restored = await _db.getUserById(savedUserId);
      if (restored != null && restored.status == AccountStatus.active) {
        currentUser = restored;
        await _loadUserScopedData(restored.id);
      }
    }

    _initialized = true;
    dataVersion++;
    notifyListeners();
  }

  Future<void> _loadUserScopedData(String userId) async {
    final loadedGoals = await _db.getGoalsForUser(userId);
    final loadedNotifs = await _db.getNotificationsForUser(userId);
    goals
      ..clear()
      ..addAll(loadedGoals);
    notifications
      ..clear()
      ..addAll(loadedNotifs);
  }

  void _bump() {
    dataVersion++;
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    themeMode = themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    await _db.setPref('theme_mode', themeMode == ThemeMode.dark ? 'dark' : 'light');
    notifyListeners();
  }

  Future<void> saveSettings() async {
    await _db.setPref('push_enabled', pushEnabled ? '1' : '0');
    await _db.setPref('email_enabled', emailEnabled ? '1' : '0');
    await _db.setPref('reminder_hour', '${reminderTime.hour}');
    await _db.setPref('reminder_minute', '${reminderTime.minute}');
    final u = currentUser;
    if (u != null) {
      await _db.updateUser(u);
    }
    notifyListeners();
  }

  Future<void> incrementQuizzesCompleted() async {
    quizzesCompleted += 1;
    await _db.setPref('quizzes_completed', '$quizzesCompleted');
    notifyListeners();
  }

  void refresh() => notifyListeners();

  // ---------------- FutureBuilder Read Queries (Direct SQLite) ----------------

  Future<List<DiaryEntry>> fetchMyEntries() async {
    final uid = currentUser?.id;
    if (uid == null) return [];
    final rows = await _db.getDiaryEntriesForUser(uid);
    entries.removeWhere((e) => e.userId == uid);
    entries.addAll(rows);
    return rows;
  }

  Future<List<Goal>> fetchMyGoals() async {
    final uid = currentUser?.id;
    if (uid == null) return [];
    final rows = await _db.getGoalsForUser(uid);
    goals
      ..clear()
      ..addAll(rows);
    return rows;
  }

  Future<List<AppNotification>> fetchMyNotifications() async {
    final uid = currentUser?.id;
    if (uid == null) return [];
    final rows = await _db.getNotificationsForUser(uid);
    notifications
      ..clear()
      ..addAll(rows);
    return rows;
  }

  Future<List<FeedbackItem>> fetchMyFeedback() async {
    final uid = currentUser?.id;
    if (uid == null) return [];
    return _db.getFeedbackForUser(uid);
  }

  Future<List<FeedbackItem>> fetchAllFeedback() async {
    final rows = await _db.getAllFeedback();
    feedback
      ..clear()
      ..addAll(rows);
    return rows;
  }

  Future<List<AppUser>> fetchAllUsers() async {
    final rows = await _db.getAllUsers();
    users
      ..clear()
      ..addAll(rows);
    return rows;
  }

  Future<List<AuditLog>> fetchAuditLogs() async {
    final rows = await _db.getAllAuditLogs();
    auditLogs
      ..clear()
      ..addAll(rows);
    return rows;
  }

  Future<List<Challenge>> fetchChallenges() async {
    final rows = await _db.getAllChallenges();
    challenges
      ..clear()
      ..addAll(rows);
    return rows;
  }

  Future<List<Tip>> fetchTips() async {
    final rows = await _db.getAllTips();
    tips
      ..clear()
      ..addAll(rows);
    return rows;
  }

  /// Looks up a demo account stored in SQLite (used by Login quick-fill chips).
  AppUser? demoAccount({required bool admin}) {
    final targetRole = admin ? UserRole.admin : UserRole.user;
    return users
        .where((u) => u.role == targetRole && u.status == AccountStatus.active)
        .firstOrNull;
  }

  // ---------------- Auth (FR-01, FR-02) ----------------
  int? get lockSecondsLeft {
    if (_lockedUntil == null) return null;
    final s = _lockedUntil!.difference(DateTime.now()).inSeconds;
    return s > 0 ? s : null;
  }

  /// Authenticates against SQLite `users` table. Returns null on success,
  /// or a human-readable error message.
  Future<String?> login(String email, String password, {bool remember = true}) async {
    final lock = lockSecondsLeft;
    if (lock != null) return 'Too many attempts. Try again in ${lock}s.';
    final user = await _db.getUserByEmail(email);
    if (user == null || user.password != password) {
      _failedLogins++;
      if (_failedLogins >= 5) {
        _lockedUntil = DateTime.now().add(const Duration(seconds: 60));
        _failedLogins = 0;
        return 'Too many attempts. Login locked for 60 seconds.';
      }
      return 'Incorrect email or password (${5 - _failedLogins} attempts left).';
    }
    if (user.status == AccountStatus.suspended) return 'This account is suspended.';
    _failedLogins = 0;
    rememberMe = remember;
    currentUser = user;

    // Refresh cached lists from SQLite
    final allEntries = await _db.getAllDiaryEntries();
    entries
      ..clear()
      ..addAll(allEntries);
    await _loadUserScopedData(user.id);

    if (remember) {
      await _db.setPref('current_user_id', user.id);
    } else {
      await _db.removePref('current_user_id');
    }

    _bump();
    return null;
  }

  Future<String?> register({
    required String name,
    required String email,
    required String password,
    required String country,
    required bool metric,
  }) async {
    final existing = await _db.getUserByEmail(email);
    if (existing != null) {
      return 'An account with this email already exists.';
    }
    final user = AppUser(
      id: 'u${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
      email: email.trim(),
      password: password,
      country: country,
      metric: metric,
    );
    await _db.insertUser(user);
    users.add(user);
    currentUser = user;
    goals.clear();
    notifications.clear();
    await _db.setPref('current_user_id', user.id);
    _bump();
    return null;
  }

  Future<void> updateProfile(AppUser updated) async {
    await _db.updateUser(updated);
    final idx = users.indexWhere((u) => u.id == updated.id);
    if (idx >= 0) users[idx] = updated;
    if (currentUser?.id == updated.id) currentUser = updated;
    _bump();
  }

  Future<void> changePassword(String newPassword) async {
    final u = currentUser;
    if (u == null) return;
    u.password = newPassword;
    await _db.updateUser(u);
    notifyListeners();
  }

  Future<void> logout() async {
    currentUser = null;
    goals.clear();
    notifications.clear();
    await _db.removePref('current_user_id');
    _bump();
  }

  Future<void> deleteAccount() async {
    final u = currentUser;
    if (u == null) return;
    u.status = AccountStatus.pendingDeletion;
    await _db.updateUser(u);
    await _db.deleteDiaryEntriesForUser(u.id);
    entries.removeWhere((e) => e.userId == u.id);
    goals.clear();
    notifications.clear();
    currentUser = null;
    await _db.removePref('current_user_id');
    _bump();
  }

  // ---------------- Catalogue ----------------
  List<Activity> activitiesFor(CategoryType c) =>
      SeedData.activities.where((a) => a.category == c).toList();

  Activity? activity(String id) => SeedData.activities.where((a) => a.id == id).firstOrNull;

  EmissionFactor? factorFor(String activityId) =>
      factors.where((f) => f.activityId == activityId && f.active).firstOrNull;

  // ---------------- Diary CRUD (FR-04, FR-05) ----------------
  List<DiaryEntry> get myEntries {
    final id = currentUser?.id;
    return entries.where((e) => e.userId == id).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  /// CREATE: Persists a new [DiaryEntry] to SQLite and updates state.
  Future<DiaryEntry> addEntry({
    required Activity? activity,
    required CategoryType category,
    required String description,
    required double quantity,
    required String unit,
    required DateTime date,
    String notes = '',
    double? customFactor,
    int passengers = 1,
    bool roundTrip = false,
    double renewable = 0,
  }) async {
    final f = activity == null ? null : factorFor(activity.id);
    final factorValue = customFactor ?? f?.value ?? 0;
    final emission = CarbonCalculator.calculate(
      quantity: quantity,
      unit: unit,
      factor: factorValue,
      passengers: passengers,
      roundTrip: roundTrip,
      renewablePercent: renewable,
    );
    final isRecycle = activity?.id == 'recycled';
    final entry = DiaryEntry(
      id: 'e${DateTime.now().microsecondsSinceEpoch}',
      userId: currentUser!.id,
      activityId: activity?.id ?? 'custom',
      category: category,
      description: description,
      quantity: quantity,
      unit: unit,
      factorId: f?.id ?? 'user_provided',
      factorValue: factorValue,
      factorVersion: f?.version ?? 0,
      emission: emission,
      avoided: isRecycle ? quantity * 0.5 : 0,
      date: date,
      notes: notes,
      isUserFactor: customFactor != null,
    );
    await _db.insertDiaryEntry(entry);
    entries.add(entry);
    await _maybeNotifyFirstEntry();
    _bump();
    return entry;
  }

  /// UPDATE: Updates an existing [DiaryEntry] in SQLite.
  Future<void> updateEntry(
    DiaryEntry e, {
    String? description,
    required double quantity,
    required DateTime date,
    required String notes,
  }) async {
    if (description != null && description.trim().isNotEmpty) {
      e.description = description.trim();
    }
    e
      ..quantity = quantity
      ..date = date
      ..notes = notes
      ..emission = CarbonCalculator.calculate(
        quantity: quantity,
        unit: e.unit,
        factor: e.factorValue,
      )
      ..updatedAt = DateTime.now();
    await _db.updateDiaryEntry(e);
    _bump();
  }

  /// UPDATE: Re-applies the latest active factor (user-initiated only) and persists to SQLite.
  Future<void> recalculateWithLatest(DiaryEntry e) async {
    final f = factorFor(e.activityId);
    if (f == null) return;
    e
      ..factorId = f.id
      ..factorValue = f.value
      ..factorVersion = f.version
      ..emission = CarbonCalculator.calculate(
        quantity: e.quantity,
        unit: e.unit,
        factor: f.value,
      )
      ..updatedAt = DateTime.now();
    await _db.updateDiaryEntry(e);
    _bump();
  }

  /// DELETE: Permanently removes a [DiaryEntry] from SQLite.
  Future<void> deleteEntry(DiaryEntry e) async {
    await _db.deleteDiaryEntry(e.id);
    entries.removeWhere((item) => item.id == e.id);
    _bump();
  }

  // ---------------- Aggregations (FR-07, FR-08) ----------------
  static DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  double totalBetween(DateTime from, DateTime to, {CategoryType? category}) => myEntries
      .where((e) => !e.date.isBefore(from) && e.date.isBefore(to))
      .where((e) => category == null || e.category == category)
      .fold(0.0, (s, e) => s + e.emission);

  double get todayTotal {
    final t = dayOf(DateTime.now());
    return totalBetween(t, t.add(const Duration(days: 1)));
  }

  double get yesterdayTotal {
    final t = dayOf(DateTime.now());
    return totalBetween(t.subtract(const Duration(days: 1)), t);
  }

  DateTime get weekStart {
    final t = dayOf(DateTime.now());
    return t.subtract(Duration(days: t.weekday - 1));
  }

  double get weekTotal => totalBetween(weekStart, weekStart.add(const Duration(days: 7)));
  double get lastWeekTotal => totalBetween(weekStart.subtract(const Duration(days: 7)), weekStart);

  DateTime get monthStart => DateTime(DateTime.now().year, DateTime.now().month);
  double get monthTotal => totalBetween(monthStart, DateTime(monthStart.year, monthStart.month + 1));
  double get lastMonthTotal => totalBetween(DateTime(monthStart.year, monthStart.month - 1), monthStart);

  Map<CategoryType, double> breakdown(DateTime from, DateTime to) {
    final map = <CategoryType, double>{};
    for (final e in myEntries.where((e) => !e.date.isBefore(from) && e.date.isBefore(to))) {
      map[e.category] = (map[e.category] ?? 0) + e.emission;
    }
    final sorted = map.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Map.fromEntries(sorted);
  }

  /// Daily totals for the last [days] days (oldest first).
  List<double> dailySeries(int days, {DateTime? end}) {
    final last = dayOf(end ?? DateTime.now());
    return [
      for (var i = days - 1; i >= 0; i--)
        totalBetween(last.subtract(Duration(days: i)), last.subtract(Duration(days: i - 1))),
    ];
  }

  int get streak {
    var s = 0;
    var d = dayOf(DateTime.now());
    final days = myEntries.map((e) => dayOf(e.date)).toSet();
    if (!days.contains(d)) d = d.subtract(const Duration(days: 1));
    while (days.contains(d)) {
      s++;
      d = d.subtract(const Duration(days: 1));
    }
    return s;
  }

  // ---------------- Goals CRUD (FR-10) ----------------
  double goalActual(Goal g) =>
      totalBetween(g.start, g.end.add(const Duration(days: 1)), category: g.category);

  GoalStatus goalStatus(Goal g) => CarbonCalculator.goalStatus(
        actual: goalActual(g),
        target: g.target,
        start: g.start,
        end: g.end.add(const Duration(days: 1)),
      );

  /// CREATE / UPDATE: Persists a new or edited [Goal] to SQLite.
  Future<void> saveGoal(Goal g) async {
    final idx = goals.indexWhere((x) => x.id == g.id);
    if (idx >= 0) {
      await _db.updateGoal(g);
      goals[idx] = g;
    } else {
      await _db.insertGoal(g);
      goals.insert(0, g);
    }
    _bump();
  }

  /// DELETE: Removes a [Goal] permanently from SQLite.
  Future<void> deleteGoal(Goal g) async {
    await _db.deleteGoal(g.id);
    goals.removeWhere((x) => x.id == g.id);
    _bump();
  }

  // ---------------- Gamification (FR-13, FR-14) ----------------
  Set<String> get earnedBadges {
    final mine = myEntries;
    final set = <String>{};
    if (mine.isNotEmpty) set.add('first');
    if (streak >= 7) set.add('streak7');
    if (mine.where((e) => ['bicycle', 'walk', 'train'].contains(e.activityId)).length >= 5) {
      set.add('traveller');
    }
    if (mine.where((e) => e.activityId == 'recycled').length >= 5) set.add('waste');
    if (goals.any((g) => goalStatus(g) == GoalStatus.completed)) set.add('goal');
    return set;
  }

  int get points =>
      myEntries.length * 5 +
      quizzesCompleted * 10 +
      SeedData.achievements
          .where((a) => earnedBadges.contains(a.id))
          .fold(0, (s, a) => s + a.points);

  Future<void> joinChallenge(Challenge c) async {
    c.joined = true;
    c.progress = 0.1;
    await _db.updateChallenge(c);
    _bump();
  }

  // ---------------- Notifications (FR-15) ----------------
  Future<void> markNotificationRead(AppNotification n) async {
    n.read = true;
    await _db.markNotificationRead(n.id);
    _bump();
  }

  Future<void> markAllNotificationsRead() async {
    final uid = currentUser?.id;
    if (uid == null) return;
    for (final n in notifications) {
      n.read = true;
    }
    await _db.markAllNotificationsRead(uid);
    _bump();
  }

  // ---------------- Recommendations (FR-11) ----------------
  List<Recommendation> get recommendations {
    final from = dayOf(DateTime.now()).subtract(const Duration(days: 30));
    final b = breakdown(from, DateTime.now().add(const Duration(days: 1)));
    final recent = myEntries.where((e) => e.date.isAfter(from)).toList();
    final list = <Recommendation>[];
    int count(String id) => recent.where((e) => e.activityId == id).length;

    if ((b[CategoryType.transport] ?? 0) > 0 && count('car_petrol') >= 5) {
      list.add(const Recommendation(
          title: 'Try public transport twice a week',
          body: 'Car trips are your top transport source. Swapping two commutes for LRT or bus could noticeably lower your weekly total.',
          category: CategoryType.transport,
          impact: 'High impact'));
    }
    if (count('beef') + count('lamb') >= 3) {
      list.add(const Recommendation(
          title: 'Swap one red-meat meal',
          body: 'Replacing one beef or lamb meal with chicken or a plant-based dish is one of the easiest food swaps.',
          category: CategoryType.food,
          impact: 'High impact'));
    }
    if ((b[CategoryType.electricity] ?? 0) > 20) {
      list.add(const Recommendation(
          title: 'Set air-con to 25 °C',
          body: 'Electricity is a big slice of your footprint. A slightly warmer setting and a fan can reduce usage.',
          category: CategoryType.electricity,
          impact: 'Medium impact'));
    }
    if (count('food_waste') >= 2) {
      list.add(const Recommendation(
          title: 'Plan meals to cut food waste',
          body: 'You logged food waste several times recently. A weekly meal plan and shopping list can help.',
          category: CategoryType.food,
          impact: 'Medium impact'));
    }
    if (count('plastic') >= 2) {
      list.add(const Recommendation(
          title: 'Carry a reusable kit',
          body: 'A bottle, bag and container in your bag can reduce plastic waste entries.',
          category: CategoryType.waste,
          impact: 'Low impact'));
    }
    list.add(const Recommendation(
        title: 'Take shorter showers',
        body: 'Cutting a few minutes from each shower saves water-heating energy.',
        category: CategoryType.water,
        impact: 'Low impact'));
    return list;
  }

  // ---------------- Feedback (FR-19) ----------------
  Future<void> submitFeedback(String type, String subject, String description) async {
    final item = FeedbackItem(
      id: 'f${DateTime.now().microsecondsSinceEpoch}',
      userId: currentUser?.id,
      type: type,
      subject: subject,
      description: description,
    );
    await _db.insertFeedback(item);
    feedback.insert(0, item);
    _bump();
  }

  // ---------------- Admin (FR-06, FR-16–18) ----------------
  Future<void> _audit(String action, String record, String prev, String next) async {
    final log = AuditLog(
      adminId: currentUser?.id ?? 'admin',
      action: action,
      record: record,
      previous: prev,
      next: next,
    );
    await _db.insertAuditLog(log);
    auditLogs.insert(0, log);
  }

  Future<void> updateFactor(EmissionFactor f, double value, String source) async {
    final prev = '${f.value} (v${f.version})';
    f
      ..value = value
      ..source = source
      ..version = f.version + 1
      ..effectiveDate = DateTime.now()
      ..updatedAt = DateTime.now();
    await _db.updateEmissionFactor(f);
    await _audit('Updated emission factor', f.id, prev, '$value (v${f.version})');
    _bump();
  }

  Future<void> toggleFactor(EmissionFactor f) async {
    f.active = !f.active;
    await _db.updateEmissionFactor(f);
    await _audit(
      f.active ? 'Activated factor' : 'Deactivated factor',
      f.id,
      '${!f.active}',
      '${f.active}',
    );
    _bump();
  }

  Future<void> toggleCategory(CategoryType c) async {
    final wasActive = !inactiveCategories.contains(c);
    wasActive ? inactiveCategories.add(c) : inactiveCategories.remove(c);
    await _db.setPref(
      'inactive_categories',
      inactiveCategories.map((e) => e.name).join(','),
    );
    await _audit(
      wasActive ? 'Deactivated category' : 'Activated category',
      c.label,
      '$wasActive',
      '${!wasActive}',
    );
    _bump();
  }

  Future<void> setUserStatus(AppUser u, AccountStatus s) async {
    final prev = u.status.name;
    u.status = s;
    await _db.updateUser(u);
    await _audit('Changed account status', u.email, prev, s.name);
    _bump();
  }

  Future<void> setUserRole(AppUser u, UserRole r) async {
    final prev = u.role.name;
    u.role = r;
    await _db.updateUser(u);
    await _audit('Changed role', u.email, prev, r.name);
    _bump();
  }

  Future<void> respondFeedback(FeedbackItem f, String response, String status) async {
    f
      ..response = response
      ..status = status;
    await _db.updateFeedback(f);
    await _audit('Responded to feedback', f.id, '-', status);
    _bump();
  }

  Future<void> _maybeNotifyFirstEntry() async {
    final uid = currentUser?.id;
    if (uid != null && myEntries.length == 1) {
      final n = AppNotification(
        id: 'n_first_$uid',
        userId: uid,
        title: 'Badge unlocked: First Entry',
        message: 'You logged your first activity. Great start!',
        icon: Icons.emoji_events_rounded,
        color: AppColors.amber,
        time: DateTime.now(),
      );
      await _db.insertNotification(n);
      notifications.insert(0, n);
    }
  }
}

/// Exposes [AppState] to the widget tree.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
