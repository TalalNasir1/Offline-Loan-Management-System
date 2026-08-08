import 'package:flutter/material.dart';

import '../database/database_helper.dart';
import '../services/session_manager.dart';

import 'village_settings_screen.dart';
import 'borrowers_screen.dart';
import 'loans_screen.dart';
import 'payments_screen.dart';
import 'employees_screen.dart';
import 'head_fund_screen.dart';
import 'reports_screen.dart';
import 'audit_history_screen.dart';
import 'users_screen.dart';
import 'import_excel_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int selectedIndex = 0;

  void changePage(int index) {
    setState(() {
      selectedIndex = index;
    });
  }

  Widget getCurrentScreen() {
    switch (selectedIndex) {
      case 0:
        return DashboardHome(onNavigate: changePage);
      case 1:
        if (SessionManager.canAccessVillageSettings) {
          return VillageSettingsScreen(onBack: () => changePage(0));
        }
        return DashboardHome(onNavigate: changePage);
      case 2:
        return BorrowersScreen(onBack: () => changePage(0));
      case 3:
        return LoansScreen(onBack: () => changePage(0));
      case 4:
        return PaymentsScreen(onBack: () => changePage(0));
      case 5:
        if (SessionManager.canAccessEmployees) {
          return EmployeesScreen(onBack: () => changePage(0));
        }
        return DashboardHome(onNavigate: changePage);
      case 6:
        if (SessionManager.canAccessAdministrationFund) {
          return HeadFundScreen(onBack: () => changePage(0));
        }
        return DashboardHome(onNavigate: changePage);
      case 7:
        return ReportsScreen(onBack: () => changePage(0));
      case 8:
        if (SessionManager.canViewAuditHistory) {
          return AuditHistoryScreen(onBack: () => changePage(0));
        }
        return DashboardHome(onNavigate: changePage);
      case 9:
        if (SessionManager.canManageUsers) {
          return UsersScreen(onBack: () => changePage(0));
        }
        return DashboardHome(onNavigate: changePage);
      case 10:
        if (SessionManager.canManageUsers) {
          return const ImportExcelScreen();
        }
        return DashboardHome(onNavigate: changePage);
      default:
        return DashboardHome(onNavigate: changePage);
    }
  }

  Future<void> logout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Logout'),
          content: const Text('Are you sure you want to logout?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('LOGOUT'),
            ),
          ],
        );
      },
    );

    if (shouldLogout != true) {
      return;
    }

    try {
      final currentUser = SessionManager.currentUser;

      if (currentUser != null) {
        await DatabaseHelper.addAuditLog(
          userId: currentUser['id'] as int?,
          username: currentUser['username']?.toString() ?? 'Unknown',
          action: 'LOGOUT',
          module: 'Authentication',
          description: 'User logged out of the software.',
        );
      }

      await SessionManager.endSession();

      if (!mounted) {
        return;
      }

      Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
    } catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to logout: $error'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          Container(
            width: 250,
            color: Colors.indigo,
            child: Column(
              children: [
                const SizedBox(height: 35),
                const Icon(
                  Icons.account_balance,
                  size: 55,
                  color: Colors.white,
                ),
                const SizedBox(height: 15),
                const Text(
                  'PFCO',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 40),
                Expanded(
                  child: ListView(
                    children: [
                      buildNavigationItem(
                        icon: Icons.dashboard,
                        title: 'Dashboard',
                        index: 0,
                      ),
                      if (SessionManager.canAccessVillageSettings)
                        buildNavigationItem(
                          icon: Icons.settings,
                          title: 'Village Settings',
                          index: 1,
                        ),
                      buildNavigationItem(
                        icon: Icons.people,
                        title: 'Borrowers',
                        index: 2,
                      ),
                      buildNavigationItem(
                        icon: Icons.account_balance_wallet,
                        title: 'Loans',
                        index: 3,
                      ),
                      buildNavigationItem(
                        icon: Icons.payments,
                        title: 'Payments',
                        index: 4,
                      ),
                      if (SessionManager.canAccessEmployees)
                        buildNavigationItem(
                          icon: Icons.badge,
                          title: 'Employees',
                          index: 5,
                        ),
                      if (SessionManager.canAccessAdministrationFund)
                        buildNavigationItem(
                          icon: Icons.account_balance_wallet,
                          title: 'Administration Fund',
                          index: 6,
                        ),
                      buildNavigationItem(
                        icon: Icons.bar_chart,
                        title: 'Reports',
                        index: 7,
                      ),
                      if (SessionManager.canViewAuditHistory)
                        buildNavigationItem(
                          icon: Icons.history,
                          title: 'Audit History',
                          index: 8,
                        ),
                      if (SessionManager.canManageUsers)
                        buildNavigationItem(
                          icon: Icons.manage_accounts,
                          title: 'User Management',
                          index: 9,
                        ),
                      if (SessionManager.canManageUsers)
                        buildNavigationItem(
                          icon: Icons.upload_file,
                          title: 'Import Excel',
                          index: 10,
                        ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white24, height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: Colors.white,
                        child: Icon(Icons.person, color: Colors.indigo),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              SessionManager.accountDisplayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              SessionManager.accountRoleLabel,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 18),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: logout,
                      icon: const Icon(Icons.logout),
                      label: const Text('LOGOUT'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: getCurrentScreen()),
        ],
      ),
    );
  }

  Widget buildNavigationItem({
    required IconData icon,
    required String title,
    required int index,
  }) {
    final isSelected = selectedIndex == index;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isSelected ? Colors.white.withOpacity(0.2) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: ListTile(
        leading: Icon(icon, color: Colors.white),
        title: Text(
          title,
          style: const TextStyle(color: Colors.white, fontSize: 15),
        ),
        onTap: () {
          changePage(index);
        },
      ),
    );
  }
}

class DashboardHome extends StatefulWidget {
  final Function(int) onNavigate;

  const DashboardHome({super.key, required this.onNavigate});

  @override
  State<DashboardHome> createState() => _DashboardHomeState();
}

class _DashboardHomeState extends State<DashboardHome> {
  bool isLoading = true;

  String villageName = 'PFCO';

  double initialFarmerFund = 0;
  double currentFarmerFund = 0;
  double initialHeadFund = 0;
  double currentHeadFund = 0;

  double totalLoanPrincipal = 0;
  double totalExpectedProfit = 0;
  double totalRecoverable = 0;

  double principalRecovered = 0;
  double profitRecovered = 0;
  double totalReturned = 0;

  double outstandingPrincipal = 0;
  double outstandingProfit = 0;
  double totalOutstanding = 0;

  double totalExpenses = 0;
  double totalSalaryPaid = 0;

  int totalBorrowers = 0;
  int activeLoans = 0;
  int completedLoans = 0;
  int overdueInstallments = 0;

  List<Map<String, dynamic>> recentTransactions = [];

  @override
  void initState() {
    super.initState();
    loadDashboardData();
  }

  double numberValue(Object? value) {
    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  int integerValue(Object? value) {
    if (value is num) {
      return value.toInt();
    }

    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String formatAmount(double amount) {
    return 'Rs. ${amount.toStringAsFixed(0)}';
  }

  String formatDate(Object? value) {
    if (value == null || value.toString().trim().isEmpty) {
      return 'Not available';
    }

    try {
      final date = DateTime.parse(value.toString());
      final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
      final minute = date.minute.toString().padLeft(2, '0');
      final period = date.hour >= 12 ? 'PM' : 'AM';

      return '${date.day}/${date.month}/${date.year} '
          '$hour:$minute $period';
    } catch (_) {
      return value.toString();
    }
  }

  Future<void> loadDashboardData() async {
    if (mounted) {
      setState(() {
        isLoading = true;
      });
    }

    try {
      final db = await DatabaseHelper.database;

      final settings = await db.query('village_settings', limit: 1);

      final borrowerResult = await db.rawQuery('''
        SELECT COUNT(*) AS total
        FROM borrowers
      ''');

      final loanResult = await db.rawQuery('''
        SELECT
          COALESCE(SUM(loan_amount), 0) AS total_principal,
          COALESCE(SUM(expected_profit), 0) AS expected_profit,
          COALESCE(SUM(principal_paid), 0) AS principal_recovered,
          COALESCE(SUM(profit_paid), 0) AS profit_recovered,
          COALESCE(SUM(total_paid), 0) AS total_returned,

          COALESCE(
            SUM(
              CASE
                WHEN loan_amount - principal_paid > 0
                THEN loan_amount - principal_paid
                ELSE 0
              END
            ),
            0
          ) AS outstanding_principal,

          COALESCE(
            SUM(
              CASE
                WHEN expected_profit - profit_paid > 0
                THEN expected_profit - profit_paid
                ELSE 0
              END
            ),
            0
          ) AS outstanding_profit,

          SUM(
            CASE
              WHEN status = 'Active'
              THEN 1
              ELSE 0
            END
          ) AS active_loans,

          SUM(
            CASE
              WHEN status IN ('Paid', 'Completed')
              THEN 1
              ELSE 0
            END
          ) AS completed_loans

        FROM loans
      ''');

      final overdueResult = await db.rawQuery('''
        SELECT COUNT(*) AS total
        FROM installments
        JOIN loans
        ON installments.loan_id = loans.id
        WHERE loans.status = 'Active'
        AND installments.status != 'Paid'
        AND date(installments.due_date) < date('now', 'localtime')
        AND installments.amount - installments.paid_amount > 0
      ''');

      final salaryResult = await db.rawQuery('''
        SELECT COALESCE(SUM(amount), 0) AS total
        FROM salary_payments
      ''');

      final expenseResult = await db.rawQuery('''
        SELECT COALESCE(SUM(amount), 0) AS total
        FROM expenses
      ''');

      final headTransactionResult = await db.rawQuery('''
        SELECT
          COALESCE(
            SUM(
              CASE
                WHEN transaction_type = 'PROFIT_RECEIVED'
                THEN amount
                WHEN transaction_type IN ('SALARY_PAID', 'EXPENSE_PAID')
                THEN -amount
                ELSE 0
              END
            ),
            0
          ) AS head_change
        FROM fund_transactions
        WHERE fund_type = 'HEAD'
      ''');

      final transactionResult = await db.rawQuery('''
        SELECT
          id,
          fund_type,
          transaction_type,
          amount,
          description,
          transaction_date,
          reference_id
        FROM fund_transactions
        ORDER BY datetime(transaction_date) DESC, id DESC
        LIMIT 10
      ''');

      double farmerFund = 0;
      double headFund = 0;
      String loadedVillageName = 'PFCO';

      if (settings.isNotEmpty) {
        farmerFund = numberValue(settings.first['initial_fund']);
        headFund = numberValue(settings.first['head_fund']);

        final storedVillageName = settings.first['village_name']
            ?.toString()
            .trim();

        if (storedVillageName != null && storedVillageName.isNotEmpty) {
          loadedVillageName = storedVillageName;
        }
      }

      final loanData = loanResult.first;

      final loadedTotalPrincipal = numberValue(loanData['total_principal']);

      final loadedExpectedProfit = numberValue(loanData['expected_profit']);

      final loadedPrincipalRecovered = numberValue(
        loanData['principal_recovered'],
      );

      final loadedProfitRecovered = numberValue(loanData['profit_recovered']);

      final loadedTotalReturned = numberValue(loanData['total_returned']);

      final loadedOutstandingPrincipal = numberValue(
        loanData['outstanding_principal'],
      );

      final loadedOutstandingProfit = numberValue(
        loanData['outstanding_profit'],
      );

      final headChange = numberValue(
        headTransactionResult.first['head_change'],
      );

      if (!mounted) {
        return;
      }

      setState(() {
        villageName = loadedVillageName;

        initialFarmerFund = farmerFund;
        currentFarmerFund = farmerFund - loadedOutstandingPrincipal;

        if (currentFarmerFund < 0) {
          currentFarmerFund = 0;
        }

        initialHeadFund = headFund;
        currentHeadFund = headFund + headChange;

        if (currentHeadFund < 0) {
          currentHeadFund = 0;
        }

        totalLoanPrincipal = loadedTotalPrincipal;
        totalExpectedProfit = loadedExpectedProfit;
        totalRecoverable = loadedTotalPrincipal + loadedExpectedProfit;

        principalRecovered = loadedPrincipalRecovered;
        profitRecovered = loadedProfitRecovered;
        totalReturned = loadedTotalReturned;

        outstandingPrincipal = loadedOutstandingPrincipal;
        outstandingProfit = loadedOutstandingProfit;
        totalOutstanding = loadedOutstandingPrincipal + loadedOutstandingProfit;

        totalBorrowers = integerValue(borrowerResult.first['total']);

        activeLoans = integerValue(loanData['active_loans']);
        completedLoans = integerValue(loanData['completed_loans']);

        overdueInstallments = integerValue(overdueResult.first['total']);

        totalSalaryPaid = numberValue(salaryResult.first['total']);

        totalExpenses = numberValue(expenseResult.first['total']);

        recentTransactions = List<Map<String, dynamic>>.from(transactionResult);

        isLoading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        isLoading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to load dashboard data: $error'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  double percentage(double current, double total) {
    if (total <= 0) {
      return 0;
    }

    final value = current / total;

    if (value < 0) {
      return 0;
    }

    if (value > 1) {
      return 1;
    }

    return value;
  }

  String percentageText(double current, double total) {
    return '${(percentage(current, total) * 100).toStringAsFixed(0)}%';
  }

  IconData transactionIcon(String transactionType) {
    switch (transactionType) {
      case 'LOAN_ISSUED':
        return Icons.account_balance_wallet;
      case 'PRINCIPAL_RETURNED':
        return Icons.keyboard_return;
      case 'PROFIT_RECEIVED':
        return Icons.trending_up;
      case 'SALARY_PAID':
        return Icons.badge;
      case 'EXPENSE_PAID':
        return Icons.receipt_long;
      default:
        return Icons.swap_horiz;
    }
  }

  Color transactionColor(String transactionType) {
    switch (transactionType) {
      case 'LOAN_ISSUED':
        return Colors.orange;
      case 'PRINCIPAL_RETURNED':
        return Colors.blue;
      case 'PROFIT_RECEIVED':
        return Colors.green;
      case 'SALARY_PAID':
        return Colors.purple;
      case 'EXPENSE_PAID':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String transactionTitle(String transactionType) {
    switch (transactionType) {
      case 'LOAN_ISSUED':
        return 'Loan Issued';
      case 'PRINCIPAL_RETURNED':
        return 'Principal Returned';
      case 'PROFIT_RECEIVED':
        return 'Profit Received';
      case 'SALARY_PAID':
        return 'Salary Paid';
      case 'EXPENSE_PAID':
        return 'Expense Paid';
      default:
        return transactionType.replaceAll('_', ' ');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(25),
      child: isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: loadDashboardData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Dashboard',
                              style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '$villageName Fund Management System',
                              style: const TextStyle(
                                color: Colors.grey,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                        ElevatedButton.icon(
                          onPressed: loadDashboardData,
                          icon: const Icon(Icons.refresh),
                          label: const Text('REFRESH'),
                        ),
                      ],
                    ),

                    const SizedBox(height: 30),

                    const Text(
                      'Fund Overview',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 15),

                    Row(
                      children: [
                        Expanded(
                          child: fundOverviewCard(
                            title: 'Farmer Fund',
                            initialAmount: initialFarmerFund,
                            currentAmount: currentFarmerFund,
                            progress: percentage(
                              currentFarmerFund,
                              initialFarmerFund,
                            ),
                            icon: Icons.account_balance,
                            color: Colors.indigo,
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: fundOverviewCard(
                            title: 'Administration Fund',
                            initialAmount: initialHeadFund,
                            currentAmount: currentHeadFund,
                            progress: percentage(
                              currentHeadFund,
                              initialHeadFund,
                            ),
                            icon: Icons.account_balance_wallet,
                            color: Colors.green,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 35),

                    const Text(
                      'Financial Summary',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 15),

                    Wrap(
                      spacing: 20,
                      runSpacing: 20,
                      children: [
                        dashboardFinancialCard(
                          title: 'Initial Farmer Fund',
                          value: formatAmount(initialFarmerFund),
                          icon: Icons.account_balance,
                          color: Colors.indigo,
                        ),
                        dashboardFinancialCard(
                          title: 'Current Farmer Fund',
                          value: formatAmount(currentFarmerFund),
                          icon: Icons.savings,
                          color: Colors.blue,
                        ),
                        dashboardFinancialCard(
                          title: 'Initial Administration Fund',
                          value: formatAmount(initialHeadFund),
                          icon: Icons.account_balance_wallet,
                          color: Colors.green,
                        ),
                        dashboardFinancialCard(
                          title: 'Current Administration Fund',
                          value: formatAmount(currentHeadFund),
                          icon: Icons.monetization_on,
                          color: Colors.green,
                        ),
                        dashboardFinancialCard(
                          title: 'Total Principal Issued',
                          value: formatAmount(totalLoanPrincipal),
                          icon: Icons.account_balance_wallet,
                          color: Colors.orange,
                        ),
                        dashboardFinancialCard(
                          title: 'Expected Profit',
                          value: formatAmount(totalExpectedProfit),
                          icon: Icons.trending_up,
                          color: Colors.teal,
                        ),
                        dashboardFinancialCard(
                          title: 'Total Recoverable',
                          value: formatAmount(totalRecoverable),
                          icon: Icons.calculate,
                          color: Colors.deepPurple,
                        ),
                        dashboardFinancialCard(
                          title: 'Principal Recovered',
                          value: formatAmount(principalRecovered),
                          icon: Icons.keyboard_return,
                          color: Colors.blue,
                        ),
                        dashboardFinancialCard(
                          title: 'Profit Recovered',
                          value: formatAmount(profitRecovered),
                          icon: Icons.show_chart,
                          color: Colors.green,
                        ),
                        dashboardFinancialCard(
                          title: 'Total Money Returned',
                          value: formatAmount(totalReturned),
                          icon: Icons.payments,
                          color: Colors.cyan,
                        ),
                        dashboardFinancialCard(
                          title: 'Outstanding Principal',
                          value: formatAmount(outstandingPrincipal),
                          icon: Icons.money_off,
                          color: Colors.red,
                        ),
                        dashboardFinancialCard(
                          title: 'Outstanding Profit',
                          value: formatAmount(outstandingProfit),
                          icon: Icons.pending_actions,
                          color: Colors.deepOrange,
                        ),
                        dashboardFinancialCard(
                          title: 'Total Outstanding',
                          value: formatAmount(totalOutstanding),
                          icon: Icons.warning_amber,
                          color: Colors.red,
                        ),
                        dashboardFinancialCard(
                          title: 'Total Salary Paid',
                          value: formatAmount(totalSalaryPaid),
                          icon: Icons.badge,
                          color: Colors.purple,
                        ),
                        dashboardFinancialCard(
                          title: 'Total Expenses',
                          value: formatAmount(totalExpenses),
                          icon: Icons.receipt_long,
                          color: Colors.brown,
                        ),
                      ],
                    ),

                    const SizedBox(height: 35),

                    const Text(
                      'Loan Statistics',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 15),

                    Wrap(
                      spacing: 20,
                      runSpacing: 20,
                      children: [
                        dashboardFinancialCard(
                          title: 'Total Borrowers',
                          value: totalBorrowers.toString(),
                          icon: Icons.people,
                          color: Colors.indigo,
                        ),
                        dashboardFinancialCard(
                          title: 'Active Loans',
                          value: activeLoans.toString(),
                          icon: Icons.pending_actions,
                          color: Colors.orange,
                        ),
                        dashboardFinancialCard(
                          title: 'Completed Loans',
                          value: completedLoans.toString(),
                          icon: Icons.check_circle,
                          color: Colors.green,
                        ),
                        dashboardFinancialCard(
                          title: 'Overdue Installments',
                          value: overdueInstallments.toString(),
                          icon: Icons.warning,
                          color: Colors.red,
                        ),
                      ],
                    ),

                    const SizedBox(height: 40),

                    const Text(
                      'Quick Access',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 20),

                    Wrap(
                      spacing: 20,
                      runSpacing: 20,
                      children: [
                        SizedBox(
                          width: 220,
                          child: dashboardCard(
                            title: 'Borrowers',
                            icon: Icons.people,
                            onTap: () {
                              widget.onNavigate(2);
                            },
                          ),
                        ),
                        SizedBox(
                          width: 220,
                          child: dashboardCard(
                            title: 'Loans',
                            icon: Icons.account_balance_wallet,
                            onTap: () {
                              widget.onNavigate(3);
                            },
                          ),
                        ),
                        SizedBox(
                          width: 220,
                          child: dashboardCard(
                            title: 'Payments',
                            icon: Icons.payments,
                            onTap: () {
                              widget.onNavigate(4);
                            },
                          ),
                        ),
                        SizedBox(
                          width: 220,
                          child: dashboardCard(
                            title: 'Employees',
                            icon: Icons.badge,
                            onTap: () {
                              widget.onNavigate(5);
                            },
                          ),
                        ),
                        SizedBox(
                          width: 220,
                          child: dashboardCard(
                            title: 'Administration Fund',
                            icon: Icons.account_balance_wallet,
                            onTap: () {
                              widget.onNavigate(6);
                            },
                          ),
                        ),
                        SizedBox(
                          width: 220,
                          child: dashboardCard(
                            title: 'Reports',
                            icon: Icons.bar_chart,
                            onTap: () {
                              widget.onNavigate(7);
                            },
                          ),
                        ),
                        if (SessionManager.canViewAuditHistory)
                          SizedBox(
                            width: 220,
                            child: dashboardCard(
                              title: 'Audit History',
                              icon: Icons.history,
                              onTap: () {
                                widget.onNavigate(8);
                              },
                            ),
                          ),
                        if (SessionManager.canManageUsers)
                          SizedBox(
                            width: 220,
                            child: dashboardCard(
                              title: 'User Management',
                              icon: Icons.manage_accounts,
                              onTap: () {
                                widget.onNavigate(9);
                              },
                            ),
                          ),
                        if (SessionManager.canManageUsers)
                          SizedBox(
                            width: 220,
                            child: dashboardCard(
                              title: 'Import Excel',
                              icon: Icons.upload_file,
                              onTap: () {
                                widget.onNavigate(10);
                              },
                            ),
                          ),
                      ],
                    ),

                    const SizedBox(height: 40),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Recent Fund Transactions',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: loadDashboardData,
                          icon: const Icon(Icons.refresh),
                          label: const Text('REFRESH'),
                        ),
                      ],
                    ),

                    const SizedBox(height: 15),

                    recentTransactions.isEmpty
                        ? const Card(
                            child: Padding(
                              padding: EdgeInsets.all(30),
                              child: Center(
                                child: Text(
                                  'No fund transactions found',
                                  style: TextStyle(
                                    color: Colors.grey,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            ),
                          )
                        : Card(
                            child: ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: recentTransactions.length,
                              separatorBuilder: (context, index) {
                                return const Divider(height: 1);
                              },
                              itemBuilder: (context, index) {
                                final transaction = recentTransactions[index];

                                final type =
                                    transaction['transaction_type']
                                        ?.toString() ??
                                    'TRANSACTION';

                                final amount = numberValue(
                                  transaction['amount'],
                                );

                                final description = transaction['description']
                                    ?.toString()
                                    .trim();

                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: transactionColor(
                                      type,
                                    ).withOpacity(0.15),
                                    child: Icon(
                                      transactionIcon(type),
                                      color: transactionColor(type),
                                    ),
                                  ),
                                  title: Text(
                                    transactionTitle(type),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${description == null || description.isEmpty ? 'No description' : description}\n'
                                    '${formatDate(transaction['transaction_date'])}',
                                  ),
                                  isThreeLine: true,
                                  trailing: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        formatAmount(amount),
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: transactionColor(type),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        transaction['fund_type']?.toString() ??
                                            '',
                                        style: const TextStyle(
                                          color: Colors.grey,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),

                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ),
    );
  }

  Widget fundOverviewCard({
    required String title,
    required double initialAmount,
    required double currentAmount,
    required double progress,
    required IconData icon,
    required Color color,
  }) {
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: color.withOpacity(0.15),
                  child: Icon(icon, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  percentageText(currentAmount, initialAmount),
                  style: TextStyle(color: color, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              formatAmount(currentAmount),
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 5),
            Text(
              'Initial: ${formatAmount(initialAmount)}',
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 18),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 10,
                backgroundColor: color.withOpacity(0.12),
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget dashboardFinancialCard({
    required String title,
    required String value,
    required IconData icon,
    Color color = Colors.indigo,
  }) {
    return SizedBox(
      width: 220,
      child: Card(
        elevation: 4,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              CircleAvatar(
                radius: 25,
                backgroundColor: color.withOpacity(0.15),
                child: Icon(icon, size: 30, color: color),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey, fontSize: 14),
              ),
              const SizedBox(height: 8),
              Text(
                value,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget dashboardCard({
    required String title,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 4,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(25),
          child: Column(
            children: [
              const SizedBox(height: 5),
              Icon(icon, size: 45, color: Colors.indigo),
              const SizedBox(height: 15),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 5),
            ],
          ),
        ),
      ),
    );
  }
}
