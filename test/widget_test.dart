import 'package:carbon_foot_diary/data/app_state.dart';
import 'package:carbon_foot_diary/data/database_helper.dart';
import 'package:carbon_foot_diary/features/diary/diary_screen.dart';
import 'package:carbon_foot_diary/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

DatabaseHelper _inMemoryHelper() {
  sqfliteFfiInit();
  return DatabaseHelper.forTesting(
    dbPath: inMemoryDatabasePath,
    factory: databaseFactoryFfi,
  );
}

void main() {
  testWidgets('CFootNote app smoke test initializes SQLite and shows onboarding',
      (WidgetTester tester) async {
    final db = _inMemoryHelper();
    final state = AppState(db: db);
    await state.initialize();

    await tester.pumpWidget(CFootNoteApp(state: state));

    // Wait for splash screen delay
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    // Verify brand title is shown on onboarding
    expect(find.text('CFootNote'), findsWidgets);

    await db.close();
  });

  testWidgets('EditProfileScreen renders cleanly without dropdown assertion crashes',
      (WidgetTester tester) async {
    final db = _inMemoryHelper();
    final state = AppState(db: db);
    await state.initialize();
    state.currentUser = state.users.first;

    await tester.pumpWidget(CFootNoteApp(state: state));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    // Navigate to profile tab
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();

    // Tap edit pencil icon
    final editIcon = find.byTooltip('Edit profile');
    expect(editIcon, findsOneWidget);
    await tester.tap(editIcon);
    await tester.pumpAndSettle();

    // Verify Edit profile screen loaded successfully
    expect(find.text('Edit profile'), findsWidgets);
    expect(find.text('Lifestyle Details (for recommendations)'), findsOneWidget);

    await db.close();
  });

  testWidgets('DiaryScreen FutureBuilder handles loading, empty, and data states',
      (WidgetTester tester) async {
    final db = _inMemoryHelper();
    final state = AppState(db: db);
    await state.initialize();

    // Register a brand-new user with zero entries to verify Empty state
    final regErr = await state.register(
      name: 'New Tester',
      email: 'newtester@example.com',
      password: 'Password@123',
      country: 'Malaysia',
      metric: true,
    );
    expect(regErr, isNull);

    await tester.pumpWidget(
      AppScope(
        state: state,
        child: const MaterialApp(home: DiaryScreen()),
      ),
    );

    // Loading state is shown while FutureBuilder awaits SQLite
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();

    // Empty state is shown when user has 0 diary entries
    expect(find.text('Your diary is empty'), findsOneWidget);

    // Create an entry via AppState -> SQLite and verify Data state updates
    await state.addEntry(
      activity: null,
      category: state.factors.isNotEmpty ? state.activitiesFor(state.myEntries.isEmpty ? state.activity('car_petrol')!.category : state.myEntries.first.category).first.category : state.activity('car_petrol')!.category,
      description: 'Test SQLite Entry',
      quantity: 12,
      unit: 'km',
      date: DateTime.now(),
      customFactor: 0.2,
    );
    await tester.pumpAndSettle();

    expect(find.text('Test SQLite Entry'), findsOneWidget);

    await db.close();
  });
}
