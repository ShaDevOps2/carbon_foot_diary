import 'package:material_ui/material_ui.dart';

import '../core/theme/app_colors.dart';

/// Maps string icon keys stored in SQLite to constant [IconData] instances
/// so Flutter icon tree-shaking stays intact.
abstract final class IconCatalog {
  static const Map<String, IconData> _icons = {
    'edit_calendar': Icons.edit_calendar_rounded,
    'flag': Icons.flag_rounded,
    'no_crash': Icons.no_crash_rounded,
    'insights': Icons.insights_rounded,
    'emoji_events': Icons.emoji_events_rounded,
    'eco': Icons.eco_rounded,
    'power': Icons.power_settings_new_rounded,
    'no_food': Icons.no_food_rounded,
    'shopping_basket': Icons.shopping_basket_rounded,
    'public': Icons.public_rounded,
    'directions_bus': Icons.directions_bus_rounded,
    'ac_unit': Icons.ac_unit_rounded,
    'recycling': Icons.recycling_rounded,
    'shower': Icons.shower_rounded,
    'shopping_bag': Icons.shopping_bag_rounded,
    'notifications': Icons.notifications_rounded,
  };

  static IconData fromKey(String key) => _icons[key] ?? Icons.eco_rounded;

  static String keyOf(IconData icon) {
    for (final entry in _icons.entries) {
      if (entry.value == icon) return entry.key;
    }
    return 'notifications';
  }
}

/// Maps string gradient keys stored in SQLite to app gradients.
abstract final class GradientCatalog {
  static const Map<String, Gradient> _gradients = {
    'hero': AppColors.heroGradient,
    'mint': AppColors.mintGradient,
    'sunset': AppColors.sunsetGradient,
    'ocean': AppColors.oceanGradient,
    'violet': AppColors.violetGradient,
  };

  static Gradient fromKey(String key) => _gradients[key] ?? AppColors.heroGradient;

  static String keyOf(Gradient gradient) {
    for (final entry in _gradients.entries) {
      if (entry.value == gradient) return entry.key;
    }
    return 'hero';
  }
}

/// Emission categories supported by CFootNote.
enum CategoryType {
  transport('Transport', Icons.directions_car_filled_rounded, AppColors.transport,
      'Car, bus, train, flights and more', 'assets/images/categories/transport.png'),
  electricity('Electricity', Icons.bolt_rounded, AppColors.electricity,
      'Household electricity in kWh', 'assets/images/categories/electricity.png'),
  food('Food & Diet', Icons.restaurant_rounded, AppColors.food,
      'Meals, servings and food waste', 'assets/images/categories/food.png'),
  waste('Waste', Icons.delete_outline_rounded, AppColors.waste,
      'General, plastic, recycled and more', 'assets/images/categories/waste.png'),
  water('Water', Icons.water_drop_rounded, AppColors.water,
      'Showers, laundry and dishwashing', 'assets/images/categories/water.png'),
  shopping('Shopping', Icons.shopping_bag_rounded, AppColors.shopping,
      'Clothing, electronics, deliveries', 'assets/images/categories/shopping.png'),
  fuel('Cooking Fuel', Icons.local_fire_department_rounded, AppColors.fuel,
      'LPG, natural gas, firewood', 'assets/images/categories/fuel.png'),
  custom('Custom', Icons.tune_rounded, AppColors.custom,
      'Your own activity and factor', 'assets/images/categories/custom.png');

  const CategoryType(this.label, this.icon, this.color, this.description, this.imagePath);
  final String label;
  final IconData icon;
  final Color color;
  final String description;
  final String imagePath;

  static CategoryType fromName(String name) =>
      CategoryType.values.firstWhere((c) => c.name == name, orElse: () => CategoryType.custom);
}

enum UserRole {
  user,
  admin;

  static UserRole fromName(String name) =>
      UserRole.values.firstWhere((r) => r.name == name, orElse: () => UserRole.user);
}

enum AccountStatus {
  active,
  suspended,
  pendingDeletion;

  static AccountStatus fromName(String name) =>
      AccountStatus.values.firstWhere((s) => s.name == name, orElse: () => AccountStatus.active);
}

enum GoalPeriod {
  daily,
  weekly,
  monthly;

  static GoalPeriod fromName(String name) =>
      GoalPeriod.values.firstWhere((p) => p.name == name, orElse: () => GoalPeriod.weekly);
}

enum GoalStatus {
  onTrack('On track', AppColors.success, Icons.check_circle_rounded),
  atRisk('At risk', AppColors.amber, Icons.warning_amber_rounded),
  aboveTarget('Above target', AppColors.coral, Icons.trending_up_rounded),
  completed('Completed', AppColors.forest, Icons.emoji_events_rounded);

  const GoalStatus(this.label, this.color, this.icon);
  final String label;
  final Color color;
  final IconData icon;
}

class AppUser {
  AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.password,
    this.country = 'Malaysia',
    this.metric = true,
    this.role = UserRole.user,
    this.status = AccountStatus.active,
    DateTime? createdAt,
    this.householdSize = 3,
    this.residence = 'Apartment / Condominium',
    this.vehicle = 'Petrol car',
    this.diet = 'Mixed diet',
    this.workMode = 'Hybrid (part remote)',
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  String name;
  String email;
  String password; // Local demo only — a production backend stores a bcrypt/Argon2id hash.
  String country;
  bool metric;
  UserRole role;
  AccountStatus status;
  final DateTime createdAt;
  int householdSize;
  String residence;
  String vehicle;
  String diet;
  String workMode;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'email': email,
        'password': password,
        'country': country,
        'metric': metric ? 1 : 0,
        'role': role.name,
        'status': status.name,
        'created_at': createdAt.toIso8601String(),
        'household_size': householdSize,
        'residence': residence,
        'vehicle': vehicle,
        'diet': diet,
        'work_mode': workMode,
      };

  factory AppUser.fromMap(Map<String, dynamic> map) => AppUser(
        id: map['id'] as String,
        name: map['name'] as String,
        email: map['email'] as String,
        password: map['password'] as String,
        country: map['country'] as String? ?? 'Malaysia',
        metric: (map['metric'] as int? ?? 1) == 1,
        role: UserRole.fromName(map['role'] as String? ?? 'user'),
        status: AccountStatus.fromName(map['status'] as String? ?? 'active'),
        createdAt: DateTime.parse(map['created_at'] as String),
        householdSize: map['household_size'] as int? ?? 3,
        residence: map['residence'] as String? ?? 'Apartment / Condominium',
        vehicle: map['vehicle'] as String? ?? 'Petrol car',
        diet: map['diet'] as String? ?? 'Mixed diet',
        workMode: map['work_mode'] as String? ?? 'Hybrid (part remote)',
      );
}

class Activity {
  const Activity({
    required this.id,
    required this.category,
    required this.name,
    required this.unit,
    required this.icon,
    this.hint = '',
  });

  final String id;
  final CategoryType category;
  final String name;
  final String unit;
  final IconData icon;
  final String hint;
}

class EmissionFactor {
  EmissionFactor({
    required this.id,
    required this.activityId,
    required this.value,
    required this.unit,
    this.region = 'Global',
    this.source = 'DESNZ/DEFRA GHG Conversion Factors 2025',
    this.year = 2025,
    this.version = 1,
    DateTime? effectiveDate,
    this.active = true,
    DateTime? updatedAt,
  })  : effectiveDate = effectiveDate ?? DateTime(2025, 1, 1),
        updatedAt = updatedAt ?? DateTime(2025, 6, 1);

  final String id;
  final String activityId;
  double value;
  final String unit;
  String region;
  String source;
  int year;
  int version;
  DateTime effectiveDate;
  bool active;
  DateTime updatedAt;

  Map<String, dynamic> toMap() => {
        'id': id,
        'activity_id': activityId,
        'value': value,
        'unit': unit,
        'region': region,
        'source': source,
        'year': year,
        'version': version,
        'effective_date': effectiveDate.toIso8601String(),
        'active': active ? 1 : 0,
        'updated_at': updatedAt.toIso8601String(),
      };

  factory EmissionFactor.fromMap(Map<String, dynamic> map) => EmissionFactor(
        id: map['id'] as String,
        activityId: map['activity_id'] as String,
        value: (map['value'] as num).toDouble(),
        unit: map['unit'] as String,
        region: map['region'] as String? ?? 'Global',
        source: map['source'] as String? ?? '',
        year: map['year'] as int? ?? 2025,
        version: map['version'] as int? ?? 1,
        effectiveDate: DateTime.parse(map['effective_date'] as String),
        active: (map['active'] as int? ?? 1) == 1,
        updatedAt: DateTime.parse(map['updated_at'] as String),
      );
}

class DiaryEntry {
  DiaryEntry({
    required this.id,
    required this.userId,
    required this.activityId,
    required this.category,
    required this.description,
    required this.quantity,
    required this.unit,
    required this.factorId,
    required this.factorValue,
    required this.factorVersion,
    required this.emission,
    required this.date,
    this.notes = '',
    this.isUserFactor = false,
    this.avoided = 0,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  final String id;
  final String userId;
  String activityId;
  CategoryType category;
  String description;
  double quantity;
  String unit;
  String factorId;
  double factorValue;
  int factorVersion;
  double emission;
  double avoided;
  DateTime date;
  String notes;
  bool isUserFactor;
  final DateTime createdAt;
  DateTime updatedAt;

  Map<String, dynamic> toMap() => {
        'id': id,
        'user_id': userId,
        'activity_id': activityId,
        'category': category.name,
        'description': description,
        'quantity': quantity,
        'unit': unit,
        'factor_id': factorId,
        'factor_value': factorValue,
        'factor_version': factorVersion,
        'emission': emission,
        'avoided': avoided,
        'date': date.toIso8601String(),
        'notes': notes,
        'is_user_factor': isUserFactor ? 1 : 0,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  factory DiaryEntry.fromMap(Map<String, dynamic> map) => DiaryEntry(
        id: map['id'] as String,
        userId: map['user_id'] as String,
        activityId: map['activity_id'] as String,
        category: CategoryType.fromName(map['category'] as String),
        description: map['description'] as String,
        quantity: (map['quantity'] as num).toDouble(),
        unit: map['unit'] as String,
        factorId: map['factor_id'] as String,
        factorValue: (map['factor_value'] as num).toDouble(),
        factorVersion: map['factor_version'] as int,
        emission: (map['emission'] as num).toDouble(),
        avoided: (map['avoided'] as num? ?? 0).toDouble(),
        date: DateTime.parse(map['date'] as String),
        notes: map['notes'] as String? ?? '',
        isUserFactor: (map['is_user_factor'] as int? ?? 0) == 1,
        createdAt: DateTime.parse(map['created_at'] as String),
        updatedAt: DateTime.parse(map['updated_at'] as String),
      );
}

class Goal {
  Goal({
    required this.id,
    this.userId = 'u1',
    required this.name,
    required this.period,
    required this.baseline,
    required this.target,
    required this.start,
    required this.end,
    this.category,
  });

  final String id;
  final String userId;
  String name;
  GoalPeriod period;
  CategoryType? category;
  double baseline;
  double target;
  DateTime start;
  DateTime end;

  Map<String, dynamic> toMap() => {
        'id': id,
        'user_id': userId,
        'name': name,
        'period': period.name,
        'category': category?.name,
        'baseline': baseline,
        'target': target,
        'start_date': start.toIso8601String(),
        'end_date': end.toIso8601String(),
      };

  factory Goal.fromMap(Map<String, dynamic> map) => Goal(
        id: map['id'] as String,
        userId: map['user_id'] as String,
        name: map['name'] as String,
        period: GoalPeriod.fromName(map['period'] as String),
        category: map['category'] == null ? null : CategoryType.fromName(map['category'] as String),
        baseline: (map['baseline'] as num).toDouble(),
        target: (map['target'] as num).toDouble(),
        start: DateTime.parse(map['start_date'] as String),
        end: DateTime.parse(map['end_date'] as String),
      );
}

class Achievement {
  const Achievement({
    required this.id,
    required this.name,
    required this.description,
    required this.points,
    required this.icon,
    required this.gradient,
  });

  final String id;
  final String name;
  final String description;
  final int points;
  final IconData icon;
  final Gradient gradient;
}

class Challenge {
  Challenge({
    required this.id,
    required this.title,
    required this.description,
    required this.requirement,
    required this.days,
    required this.reward,
    required this.icon,
    required this.gradient,
    this.joined = false,
    this.progress = 0,
  });

  final String id;
  final String title;
  final String description;
  final String requirement;
  final int days;
  final String reward;
  final IconData icon;
  final Gradient gradient;
  bool joined;
  double progress;

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'description': description,
        'requirement': requirement,
        'days': days,
        'reward': reward,
        'icon_key': IconCatalog.keyOf(icon),
        'gradient_key': GradientCatalog.keyOf(gradient),
        'joined': joined ? 1 : 0,
        'progress': progress,
      };

  factory Challenge.fromMap(Map<String, dynamic> map) => Challenge(
        id: map['id'] as String,
        title: map['title'] as String,
        description: map['description'] as String,
        requirement: map['requirement'] as String,
        days: map['days'] as int,
        reward: map['reward'] as String,
        icon: IconCatalog.fromKey(map['icon_key'] as String? ?? 'eco'),
        gradient: GradientCatalog.fromKey(map['gradient_key'] as String? ?? 'hero'),
        joined: (map['joined'] as int? ?? 0) == 1,
        progress: (map['progress'] as num? ?? 0).toDouble(),
      );
}

class AppNotification {
  AppNotification({
    String? id,
    this.userId = 'u1',
    required this.title,
    required this.message,
    required this.icon,
    required this.color,
    required this.time,
    this.read = false,
  }) : id = id ?? 'n${time.microsecondsSinceEpoch}';

  final String id;
  final String userId;
  final String title;
  final String message;
  final IconData icon;
  final Color color;
  final DateTime time;
  bool read;

  Map<String, dynamic> toMap() => {
        'id': id,
        'user_id': userId,
        'title': title,
        'message': message,
        'icon_key': IconCatalog.keyOf(icon),
        'color_value': color.toARGB32(),
        'time': time.toIso8601String(),
        'is_read': read ? 1 : 0,
      };

  factory AppNotification.fromMap(Map<String, dynamic> map) => AppNotification(
        id: map['id'] as String,
        userId: map['user_id'] as String,
        title: map['title'] as String,
        message: map['message'] as String,
        icon: IconCatalog.fromKey(map['icon_key'] as String? ?? 'notifications'),
        color: Color(map['color_value'] as int),
        time: DateTime.parse(map['time'] as String),
        read: (map['is_read'] as int? ?? 0) == 1,
      );
}

class FeedbackItem {
  FeedbackItem({
    required this.id,
    required this.userId,
    required this.type,
    required this.subject,
    required this.description,
    DateTime? createdAt,
    this.status = 'Open',
    this.response = '',
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  final String? userId;
  final String type;
  final String subject;
  final String description;
  final DateTime createdAt;
  String status;
  String response;

  Map<String, dynamic> toMap() => {
        'id': id,
        'user_id': userId,
        'type': type,
        'subject': subject,
        'description': description,
        'created_at': createdAt.toIso8601String(),
        'status': status,
        'response': response,
      };

  factory FeedbackItem.fromMap(Map<String, dynamic> map) => FeedbackItem(
        id: map['id'] as String,
        userId: map['user_id'] as String?,
        type: map['type'] as String,
        subject: map['subject'] as String,
        description: map['description'] as String,
        createdAt: DateTime.parse(map['created_at'] as String),
        status: map['status'] as String? ?? 'Open',
        response: map['response'] as String? ?? '',
      );
}

class AuditLog {
  AuditLog({
    this.id,
    required this.adminId,
    required this.action,
    required this.record,
    required this.previous,
    required this.next,
    DateTime? time,
  }) : time = time ?? DateTime.now();

  final int? id;
  final String adminId;
  final String action;
  final String record;
  final String previous;
  final String next;
  final DateTime time;

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'admin_id': adminId,
        'action': action,
        'record': record,
        'previous_value': previous,
        'next_value': next,
        'time': time.toIso8601String(),
      };

  factory AuditLog.fromMap(Map<String, dynamic> map) => AuditLog(
        id: map['id'] as int?,
        adminId: map['admin_id'] as String? ?? 'system',
        action: map['action'] as String,
        record: map['record'] as String,
        previous: map['previous_value'] as String,
        next: map['next_value'] as String,
        time: DateTime.parse(map['time'] as String),
      );
}

class Tip {
  const Tip({
    this.id = '',
    required this.title,
    required this.body,
    required this.category,
    required this.minutes,
    required this.icon,
  });

  final String id;
  final String title;
  final String body;
  final CategoryType category;
  final int minutes;
  final IconData icon;

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'body': body,
        'category': category.name,
        'minutes': minutes,
        'icon_key': IconCatalog.keyOf(icon),
      };

  factory Tip.fromMap(Map<String, dynamic> map) => Tip(
        id: map['id'] as String,
        title: map['title'] as String,
        body: map['body'] as String,
        category: CategoryType.fromName(map['category'] as String),
        minutes: map['minutes'] as int,
        icon: IconCatalog.fromKey(map['icon_key'] as String? ?? 'eco'),
      );
}

class Recommendation {
  const Recommendation({
    required this.title,
    required this.body,
    required this.category,
    required this.impact,
  });

  final String title;
  final String body;
  final CategoryType category;
  final String impact;
}

class QuizQuestion {
  const QuizQuestion(this.question, this.options, this.answer, this.explain);
  final String question;
  final List<String> options;
  final int answer;
  final String explain;
}
