import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';

class AccountRepository {
  final AppDatabase _database = AppDatabase.instance;

  AccountRepository();

  Future<List<Map<String, dynamic>>> getAllAccounts() async {
    final db = await _database.database;
    final rows = await db.query(
      'trading_accounts',
      orderBy: 'is_default DESC, created_at ASC',
    );
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<String> createAccount({
    required String name,
    double initialBalance = 0,
  }) async {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) {
      throw ArgumentError('نام حساب نمی‌تواند خالی باشد.');
    }
    if (!initialBalance.isFinite || initialBalance < 0) {
      throw ArgumentError('سرمایه اولیه باید عددی معتبر و غیرمنفی باشد.');
    }
    final db = await _database.database;
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    await db.insert('trading_accounts', {
      'account_id': id,
      'account_name': normalizedName,
      'initial_balance': initialBalance,
      'daily_target_amount': 0,
      'weekly_target_amount': 0,
      'monthly_target_amount': 0,
      'created_at': DateTime.now().toIso8601String(),
      'is_default': 0,
    });
    return id;
  }

  Future<Map<String, dynamic>> getAccountSummary({
    String accountId = 'default',
  }) async {
    final db = await _database.database;
    final result = await db.query(
      'trading_accounts',
      where: 'account_id = ?',
      whereArgs: [accountId],
      limit: 1,
    );
    if (result.isEmpty) {
      return {
        'account_id': accountId,
        'account_name': 'حساب',
        'initial_balance': 0.0,
        'daily_target_amount': 0.0,
        'weekly_target_amount': 0.0,
        'monthly_target_amount': 0.0,
      };
    }
    final row = result.first;
    return {
      'account_id': row['account_id'],
      'account_name': row['account_name'],
      'initial_balance': _toDouble(row['initial_balance']),
      'daily_target_amount': _toDouble(row['daily_target_amount']),
      'weekly_target_amount': _toDouble(row['weekly_target_amount']),
      'monthly_target_amount': _toDouble(row['monthly_target_amount']),
    };
  }

  Future<Map<String, dynamic>> getAllAccountsSummary() async {
    final db = await _database.database;
    final rows = await db.query('trading_accounts');
    return {
      'initial_balance': rows.fold<double>(
        0,
        (sum, row) => sum + _toDouble(row['initial_balance']),
      ),
      'daily_target_amount': 0.0,
      'weekly_target_amount': 0.0,
      'monthly_target_amount': 0.0,
    };
  }

  Future<void> saveAccountSettings({
    String accountId = 'default',
    required double initialBalance,
    required double dailyTargetAmount,
    required double weeklyTargetAmount,
    required double monthlyTargetAmount,
  }) async {
    final db = await _database.database;
    await db.update(
      'trading_accounts',
      {
        'initial_balance': initialBalance,
        'daily_target_amount': dailyTargetAmount,
        'weekly_target_amount': weeklyTargetAmount,
        'monthly_target_amount': monthlyTargetAmount,
      },
      where: 'account_id = ?',
      whereArgs: [accountId],
    );
    if (accountId == 'default') {
      await db.insert(
        'settings',
        {
          'setting_key': 'initial_balance',
          'setting_value': initialBalance.toString(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  Future<double> getInitialCapital({String accountId = 'default'}) async {
    final summary = await getAccountSummary(accountId: accountId);
    return _toDouble(summary['initial_balance']);
  }

  Future<void> saveInitialCapital(
    double value, {
    String accountId = 'default',
  }) async {
    final summary = await getAccountSummary(accountId: accountId);
    await saveAccountSettings(
      accountId: accountId,
      initialBalance: value,
      dailyTargetAmount: _toDouble(summary['daily_target_amount']),
      weeklyTargetAmount: _toDouble(summary['weekly_target_amount']),
      monthlyTargetAmount: _toDouble(summary['monthly_target_amount']),
    );
  }

  Future<Map<String, dynamic>?> getAccountInfo({
    String accountId = 'default',
  }) async {
    final summary = await getAccountSummary(accountId: accountId);
    return summary;
  }

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }
}
