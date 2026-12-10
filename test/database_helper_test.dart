import 'dart:io';

import 'package:carbon_foot_diary/data/database_helper.dart';
import 'package:carbon_foot_diary/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('Model toMap / fromMap round-trip', () {
    test('DiaryEntry serializes and deserializes accurately', () {
      final now = DateTime(2026, 12, 5, 14, 30);
      final entry = DiaryEntry(
        id: 'e_test_1',
        userId: 'u1',
        activityId: 'car_petrol',
        category: CategoryType.transport,
        description: 'Morning commute',
        quantity: 15.5,
        unit: 'km',
        factorId: 'ef_car_petrol',
        factorValue: 0.18,
        factorVersion: 1,
        emission: 2.79,
        avoided: 0,
        date: now,
        notes: 'Light traffic',
        isUserFactor: false,
        createdAt: now,
        updatedAt: now,
      );

      final map = entry.toMap();
      final restored = DiaryEntry.fromMap(map);

      expect(restored.id, entry.id);
      expect(restored.userId, entry.userId);
      expect(restored.category, CategoryType.transport);
      expect(restored.description, 'Morning commute');
      expect(restored.quantity, 15.5);
      expect(restored.emission, 2.79);
      expect(restored.notes, 'Light traffic');
      expect(restored.date, now);
    });

    test('Goal serializes and deserializes accurately', () {
      final start = DateTime(2026, 12, 1);
      final end = DateTime(2026, 12, 7);
      final goal = Goal(
        id: 'g_test_1',
        userId: 'u1',
        name: 'Keep transport low',
        period: GoalPeriod.weekly,
        category: CategoryType.transport,
        baseline: 50,
        target: 35,
        start: start,
        end: end,
      );

      final restored = Goal.fromMap(goal.toMap());
      expect(restored.id, goal.id);
      expect(restored.userId, 'u1');
      expect(restored.name, 'Keep transport low');
      expect(restored.period, GoalPeriod.weekly);
      expect(restored.category, CategoryType.transport);
      expect(restored.target, 35);
    });
  });

  group('DatabaseHelper CRUD & persistence across restarts', () {
    late Directory tempDir;
    late String dbFilePath;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('cfootnote_db_test_');
      dbFilePath = p.join(tempDir.path, 'test_diary.db');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Create, Read after restart, Update after restart, Delete after restart', () async {
      // Session 1: Create
      var helper = DatabaseHelper.forTesting(
        dbPath: dbFilePath,
        factory: databaseFactoryFfi,
      );
      final entry = DiaryEntry(
        id: 'e_persist_1',
        userId: 'u1',
        activityId: 'bus',
        category: CategoryType.transport,
        description: 'Campus Shuttle Bus',
        quantity: 10,
        unit: 'km',
        factorId: 'ef_bus',
        factorValue: 0.10,
        factorVersion: 1,
        emission: 1.0,
        date: DateTime(2026, 12, 5, 9, 0),
        notes: 'Initial note',
      );
      await helper.insertDiaryEntry(entry);
      await helper.close();

      // Session 2: Simulate app reopen -> Read & Update
      helper = DatabaseHelper.forTesting(
        dbPath: dbFilePath,
        factory: databaseFactoryFfi,
      );
      final fetched = await helper.getDiaryEntryById('e_persist_1');
      expect(fetched, isNotNull);
      expect(fetched!.description, 'Campus Shuttle Bus');
      expect(fetched.notes, 'Initial note');

      fetched
        ..description = 'Campus Electric Bus'
        ..quantity = 20
        ..emission = 2.0
        ..notes = 'Updated note';
      await helper.updateDiaryEntry(fetched);
      await helper.close();

      // Session 3: Simulate app reopen -> Verify Update & Delete
      helper = DatabaseHelper.forTesting(
        dbPath: dbFilePath,
        factory: databaseFactoryFfi,
      );
      final afterUpdate = await helper.getDiaryEntryById('e_persist_1');
      expect(afterUpdate, isNotNull);
      expect(afterUpdate!.description, 'Campus Electric Bus');
      expect(afterUpdate.quantity, 20);
      expect(afterUpdate.notes, 'Updated note');

      await helper.deleteDiaryEntry('e_persist_1');
      await helper.close();

      // Session 4: Simulate app reopen -> Verify Delete persisted
      helper = DatabaseHelper.forTesting(
        dbPath: dbFilePath,
        factory: databaseFactoryFfi,
      );
      final afterDelete = await helper.getDiaryEntryById('e_persist_1');
      expect(afterDelete, isNull);
      await helper.close();
    });

    test('Foreign key constraint prevents orphan diary entries and cascades on user delete',
        () async {
      final helper = DatabaseHelper.forTesting(
        dbPath: dbFilePath,
        factory: databaseFactoryFfi,
      );

      final orphan = DiaryEntry(
        id: 'e_orphan',
        userId: 'non_existent_user',
        activityId: 'bus',
        category: CategoryType.transport,
        description: 'Orphan trip',
        quantity: 5,
        unit: 'km',
        factorId: 'ef_bus',
        factorValue: 0.1,
        factorVersion: 1,
        emission: 0.5,
        date: DateTime.now(),
      );

      await expectLater(
        helper.insertDiaryEntry(orphan),
        throwsA(isA<DatabaseException>()),
      );

      // Deleting a user cascades and removes their diary entries and goals
      await helper.deleteUser('u1');
      final entriesForU1 = await helper.getDiaryEntriesForUser('u1');
      final goalsForU1 = await helper.getGoalsForUser('u1');
      expect(entriesForU1, isEmpty);
      expect(goalsForU1, isEmpty);

      await helper.close();
    });

    test('Parameterised queries safely resist SQL injection input', () async {
      final helper = DatabaseHelper.forTesting(
        dbPath: dbFilePath,
        factory: databaseFactoryFfi,
      );

      final injectedUser = await helper.getUserByEmail("' OR '1'='1");
      expect(injectedUser, isNull);

      final injectedEntry = await helper.getDiaryEntryById("1' OR '1'='1");
      expect(injectedEntry, isNull);

      await helper.close();
    });
  });
}
