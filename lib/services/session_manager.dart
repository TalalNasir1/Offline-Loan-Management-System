import '../database/database_helper.dart';

class SessionManager {
  static Map<String, dynamic>? _currentUser;
  static int? _loginHistoryId;

  static Map<String, dynamic>? get currentUser => _currentUser;

  static int? get userId {
    final value = _currentUser?['id'];

    if (value is int) {
      return value;
    }

    return int.tryParse(value?.toString() ?? '');
  }

  static String get username {
    return _currentUser?['username']?.toString() ?? 'Unknown';
  }

  static String get fullName {
    return _currentUser?['full_name']?.toString() ?? 'Unknown User';
  }

  static String get role {
    return _currentUser?['role']?.toString() ?? 'Unknown';
  }

  static String get accountDisplayName {
    if (isSuperAdmin) {
      return 'Welcome Talal';
    }

    return fullName;
  }

  static String get accountRoleLabel {
    if (isSuperAdmin) {
      return 'Administrator';
    }

    return role;
  }

  static bool get isLoggedIn => _currentUser != null;

  static bool get isSuperAdmin {
    return DatabaseHelper.isProtectedUserMap(_currentUser);
  }

  static bool get isAdmin {
    return isSuperAdmin || role.toLowerCase() == 'admin';
  }

  static bool get isManager => role.toLowerCase() == 'manager';

  static bool get isOperator => role.toLowerCase() == 'operator';

  static bool get canManageUsers => isAdmin;

  static bool get canViewAuditHistory => isAdmin;

  static bool get canAccessVillageSettings => isAdmin;

  static bool get canAccessEmployees => isAdmin || isManager;

  static bool get canAccessAdministrationFund => isAdmin || isManager;

  static bool get canAccessReports => isAdmin || isManager || isOperator;

  // Borrower permissions
  static bool get canViewBorrowers => isAdmin || isManager || isOperator;
  static bool get canCreateBorrowers => isAdmin || isManager || isOperator;
  static bool get canEditBorrowers => isAdmin || isManager || isOperator;
  static bool get canDeleteBorrowers => isAdmin;

  // Loan and installment permissions
  static bool get canViewLoans => isAdmin || isManager || isOperator;
  static bool get canCreateLoans => isAdmin || isManager || isOperator;
  static bool get canEditLoans => isAdmin || isManager || isOperator;
  static bool get canDeleteLoans => isAdmin;
  static bool get canEditInstallments => isAdmin || isManager || isOperator;

  // Payment permissions
  static bool get canViewPayments => isAdmin || isManager || isOperator;
  static bool get canRecordPayments => isAdmin || isManager || isOperator;
  static bool get canModifyPayments => isAdmin;

  // Employee and administration-fund permissions
  static bool get canManageEmployees => isAdmin || isManager;
  static bool get canManageAdministrationFund => isAdmin || isManager;

  // Reports are visible to every operational role, but operators are view-only.
  static bool get canGenerateReports => isAdmin || isManager;

  // Only administrators may change village-wide configuration.
  static bool get canEditVillageSettings => isAdmin;

  static void startSession({
    required Map<String, dynamic> user,
    required int loginHistoryId,
  }) {
    _currentUser = Map<String, dynamic>.from(user);
    _loginHistoryId = loginHistoryId;
  }

  static Future<void> endSession() async {
    final historyId = _loginHistoryId;

    if (historyId != null) {
      await DatabaseHelper.recordLogout(historyId);
    }

    _currentUser = null;
    _loginHistoryId = null;
  }

  static void clearSession() {
    _currentUser = null;
    _loginHistoryId = null;
  }
}
