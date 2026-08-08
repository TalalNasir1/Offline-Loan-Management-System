import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../database/database_helper.dart';
import '../services/session_manager.dart';
import '../widgets/navigation_header.dart';

class LoansScreen extends StatefulWidget {
  final VoidCallback onBack;

  const LoansScreen({super.key, required this.onBack});

  @override
  State<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends State<LoansScreen> {
  List<Map<String, dynamic>> allBorrowers = [];
  List<Map<String, dynamic>> filteredBorrowers = [];

  List<Map<String, dynamic>> loans = [];
  List<Map<String, dynamic>> filteredLoans = [];

  final searchController = TextEditingController();

  double availableFund = 0;
  double maximumLoanAmount = 0;

  @override
  void initState() {
    super.initState();

    loadData();

    searchController.addListener(() {
      filterBorrowers();
      filterLoans();
    });
  }

  // ============================================================
  // LOAD DATA
  // ============================================================

  Future<void> loadData() async {
    final db = await DatabaseHelper.database;

    final borrowerData = await db.query('borrowers', orderBy: 'name ASC');

    final loanData = await db.rawQuery('''
      SELECT
        loans.id,
        loans.borrower_id,

        borrowers.name,
        borrowers.father_husband_name,
        borrowers.cnic,
        borrowers.phone,
        borrowers.address,

        loans.loan_amount,
        loans.expected_profit,
        loans.principal_paid,
        loans.profit_paid,
        loans.total_paid,
        loans.remaining_amount,
        loans.loan_date,
        loans.status,

        loans.guarantor_name,
        loans.guarantor_cnic,
        loans.guarantor_phone,
        loans.guarantor_address

      FROM loans

      JOIN borrowers
      ON loans.borrower_id = borrowers.id

      ORDER BY loans.id DESC
    ''');

    final settingsData = await db.query('village_settings', limit: 1);

    double fund = 0;
    double maxLoan = 0;

    if (settingsData.isNotEmpty) {
      fund = (settingsData.first['initial_fund'] as num).toDouble();

      maxLoan = (settingsData.first['maximum_loan_amount'] as num).toDouble();
    }

    final loanSummary = await db.rawQuery('''
      SELECT
        COALESCE(
          SUM(
            CASE
              WHEN loan_amount - principal_paid > 0
              THEN loan_amount - principal_paid
              ELSE 0
            END
          ),
          0
        ) AS outstanding_principal
      FROM loans
    ''');

    final outstandingPrincipal =
        (loanSummary.first['outstanding_principal'] as num).toDouble();

    final calculatedAvailableFund = fund - outstandingPrincipal;

    if (!mounted) return;

    setState(() {
      allBorrowers = borrowerData;

      filteredBorrowers = borrowerData;

      loans = loanData;

      filteredLoans = loanData;

      availableFund = calculatedAvailableFund < 0 ? 0 : calculatedAvailableFund;

      maximumLoanAmount = maxLoan;
    });
  }

  // ============================================================
  // SEARCH
  // ============================================================

  void filterBorrowers() {
    final searchText = searchController.text.trim().toLowerCase();

    setState(() {
      if (searchText.isEmpty) {
        filteredBorrowers = allBorrowers;
      } else {
        filteredBorrowers = allBorrowers.where((borrower) {
          final name = (borrower['name'] ?? '').toString().toLowerCase();

          final cnic = (borrower['cnic'] ?? '').toString().toLowerCase();

          final phone = (borrower['phone'] ?? '').toString().toLowerCase();

          return name.contains(searchText) ||
              cnic.contains(searchText) ||
              phone.contains(searchText);
        }).toList();
      }
    });
  }

  void filterLoans() {
    final searchText = searchController.text.trim().toLowerCase();

    setState(() {
      if (searchText.isEmpty) {
        filteredLoans = loans;
      } else {
        filteredLoans = loans.where((loan) {
          final name = (loan['name'] ?? '').toString().toLowerCase();

          final cnic = (loan['cnic'] ?? '').toString().toLowerCase();

          final phone = (loan['phone'] ?? '').toString().toLowerCase();

          return name.contains(searchText) ||
              cnic.contains(searchText) ||
              phone.contains(searchText);
        }).toList();
      }
    });
  }

  // ============================================================
  // HELPERS
  // ============================================================

  String formatAmount(double amount) {
    return 'Rs. ${amount.toStringAsFixed(0)}';
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> writeAuditLog({
    required String action,
    required String module,
    int? recordId,
    required String description,
    Map<String, dynamic>? oldData,
    Map<String, dynamic>? newData,
  }) async {
    try {
      await DatabaseHelper.addAuditLog(
        userId: SessionManager.userId,
        username: SessionManager.username,
        action: action,
        module: module,
        recordId: recordId,
        description: description,
        oldData: oldData,
        newData: newData,
      );
    } catch (_) {
      // Audit logging must never interrupt the existing loan workflow.
    }
  }

  String formatDate(String dateString) {
    final date = DateTime.parse(dateString);

    return '${date.day}/${date.month}/${date.year}';
  }

  // ============================================================
  // CHECK ACTIVE LOAN
  // ============================================================

  Future<bool> borrowerHasActiveLoan(
    int borrowerId, {
    int? exceptLoanId,
  }) async {
    final db = await DatabaseHelper.database;

    String where = '''
      borrower_id = ?
      AND status = ?
    ''';

    List<dynamic> whereArgs = [borrowerId, 'Active'];

    if (exceptLoanId != null) {
      where += ' AND id != ?';

      whereArgs.add(exceptLoanId);
    }

    final result = await db.query(
      'loans',
      where: where,
      whereArgs: whereArgs,
      limit: 1,
    );

    return result.isNotEmpty;
  }

  // ============================================================
  // CREATE LOAN
  // ============================================================

  Future<void> showCreateLoanDialog() async {
    if (!SessionManager.canCreateLoans) {
      showMessage('Permission denied: you cannot create loans.');
      return;
    }

    if (allBorrowers.isEmpty) {
      showMessage('Please add a borrower before creating a loan');

      return;
    }

    if (maximumLoanAmount <= 0) {
      showMessage('Please configure the maximum loan amount first');

      return;
    }

    if (availableFund <= 0) {
      showMessage('No available village fund for a new loan');

      return;
    }

    int? selectedBorrowerId;

    final amountController = TextEditingController();

    final profitController = TextEditingController(text: '0');

    final guarantorNameController = TextEditingController();

    final guarantorCnicController = TextEditingController();

    final guarantorPhoneController = TextEditingController();

    final guarantorAddressController = TextEditingController();

    String borrowerSearch = '';

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final dialogBorrowers = allBorrowers.where((borrower) {
              final search = borrowerSearch.trim().toLowerCase();

              if (search.isEmpty) {
                return true;
              }

              final name = (borrower['name'] ?? '').toString().toLowerCase();

              final cnic = (borrower['cnic'] ?? '').toString().toLowerCase();

              final phone = (borrower['phone'] ?? '').toString().toLowerCase();

              return name.contains(search) ||
                  cnic.contains(search) ||
                  phone.contains(search);
            }).toList();

            return AlertDialog(
              title: const Text('Create New Loan'),

              content: SizedBox(
                width: 600,

                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,

                    children: [
                      Text(
                        'Available Fund: '
                        '${formatAmount(availableFund)}',

                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),

                      const SizedBox(height: 8),

                      Text(
                        'Maximum Loan: '
                        '${formatAmount(maximumLoanAmount)}',

                        style: const TextStyle(color: Colors.grey),
                      ),

                      const SizedBox(height: 20),

                      TextField(
                        decoration: const InputDecoration(
                          labelText: 'Search Borrower',

                          hintText: 'Name, CNIC, or phone',

                          prefixIcon: Icon(Icons.search),

                          border: OutlineInputBorder(),
                        ),

                        onChanged: (value) {
                          setDialogState(() {
                            borrowerSearch = value;
                          });
                        },
                      ),

                      const SizedBox(height: 15),

                      DropdownButtonFormField<int>(
                        isExpanded: true,

                        decoration: const InputDecoration(
                          labelText: 'Select Borrower',

                          border: OutlineInputBorder(),
                        ),

                        items: dialogBorrowers.map((borrower) {
                          return DropdownMenuItem<int>(
                            value: borrower['id'] as int,

                            child: Text(
                              '${borrower['name']}'
                              ' - '
                              '${borrower['cnic']}',

                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),

                        onChanged: (value) {
                          setDialogState(() {
                            selectedBorrowerId = value;
                          });
                        },
                      ),

                      const SizedBox(height: 20),

                      TextField(
                        controller: amountController,

                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),

                        decoration: const InputDecoration(
                          labelText: 'Loan Principal Amount',

                          prefixText: 'Rs. ',

                          border: OutlineInputBorder(),
                        ),
                      ),

                      const SizedBox(height: 15),

                      TextField(
                        controller: profitController,

                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),

                        decoration: const InputDecoration(
                          labelText: 'Expected Profit',

                          hintText: 'Example: 20000',

                          prefixText: 'Rs. ',

                          border: OutlineInputBorder(),

                          helperText:
                              'Installments will total principal plus expected profit.',
                        ),
                      ),

                      const SizedBox(height: 25),

                      const Align(
                        alignment: Alignment.centerLeft,

                        child: Text(
                          'Guarantor Details',

                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),

                      const SizedBox(height: 12),

                      TextField(
                        controller: guarantorNameController,

                        decoration: const InputDecoration(
                          labelText: 'Guarantor Name',

                          prefixIcon: Icon(Icons.person),

                          border: OutlineInputBorder(),
                        ),
                      ),

                      const SizedBox(height: 12),

                      TextField(
                        controller: guarantorCnicController,

                        keyboardType: TextInputType.number,

                        decoration: const InputDecoration(
                          labelText: 'Guarantor CNIC',

                          prefixIcon: Icon(Icons.badge),

                          border: OutlineInputBorder(),
                        ),
                      ),

                      const SizedBox(height: 12),

                      TextField(
                        controller: guarantorPhoneController,

                        keyboardType: TextInputType.phone,

                        decoration: const InputDecoration(
                          labelText: 'Guarantor Phone',

                          prefixIcon: Icon(Icons.phone),

                          border: OutlineInputBorder(),
                        ),
                      ),

                      const SizedBox(height: 12),

                      TextField(
                        controller: guarantorAddressController,

                        maxLines: 2,

                        decoration: const InputDecoration(
                          labelText: 'Guarantor Address',

                          prefixIcon: Icon(Icons.home),

                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },

                  child: const Text('CANCEL'),
                ),

                ElevatedButton(
                  onPressed: () async {
                    if (selectedBorrowerId == null) {
                      showMessage('Please select a borrower');

                      return;
                    }

                    final hasActiveLoan = await borrowerHasActiveLoan(
                      selectedBorrowerId!,
                    );

                    if (hasActiveLoan) {
                      showMessage('This borrower already has an active loan');

                      return;
                    }

                    final amount = double.tryParse(
                      amountController.text.trim().replaceAll(',', ''),
                    );

                    final expectedProfit = double.tryParse(
                      profitController.text.trim().replaceAll(',', ''),
                    );

                    if (amount == null || amount <= 0) {
                      showMessage('Enter a valid loan amount');

                      return;
                    }

                    if (expectedProfit == null || expectedProfit < 0) {
                      showMessage('Enter a valid expected profit');

                      return;
                    }

                    if (amount > maximumLoanAmount) {
                      showMessage(
                        'Loan cannot exceed '
                        '${formatAmount(maximumLoanAmount)}',
                      );

                      return;
                    }

                    if (amount > availableFund) {
                      showMessage(
                        'Loan cannot exceed available fund of '
                        '${formatAmount(availableFund)}',
                      );

                      return;
                    }

                    if (guarantorNameController.text.trim().isEmpty) {
                      showMessage('Guarantor name is required');

                      return;
                    }

                    if (guarantorCnicController.text.trim().isEmpty) {
                      showMessage('Guarantor CNIC is required');

                      return;
                    }

                    Navigator.pop(dialogContext);

                    await showInstallmentScheduleDialog(
                      borrowerId: selectedBorrowerId!,

                      loanAmount: amount,

                      expectedProfit: expectedProfit,

                      guarantorName: guarantorNameController.text.trim(),

                      guarantorCnic: guarantorCnicController.text.trim(),

                      guarantorPhone: guarantorPhoneController.text.trim(),

                      guarantorAddress: guarantorAddressController.text.trim(),
                    );
                  },

                  child: const Text('NEXT: INSTALLMENTS'),
                ),
              ],
            );
          },
        );
      },
    );

    amountController.dispose();

    profitController.dispose();

    guarantorNameController.dispose();

    guarantorCnicController.dispose();

    guarantorPhoneController.dispose();

    guarantorAddressController.dispose();
  }

  // ============================================================
  // CREATE INSTALLMENT SCHEDULE
  // ============================================================

  Future<void> showInstallmentScheduleDialog({
    required int borrowerId,
    required double loanAmount,
    required double expectedProfit,
    required String guarantorName,
    required String guarantorCnic,
    required String guarantorPhone,
    required String guarantorAddress,
  }) async {
    if (!SessionManager.canCreateLoans) {
      showMessage(
        'Permission denied: you cannot create installment schedules.',
      );
      return;
    }

    final totalRecoverable = loanAmount + expectedProfit;

    List<Map<String, dynamic>> installments = [];

    final amountController = TextEditingController();

    DateTime selectedDate = DateTime.now();

    await showDialog(
      context: context,

      barrierDismissible: false,

      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final totalInstallments = installments.fold<double>(0, (
              total,
              installment,
            ) {
              return total + (installment['amount'] as double);
            });

            final remaining = totalRecoverable - totalInstallments;

            return AlertDialog(
              title: const Text('Create Installment Schedule'),

              content: SizedBox(
                width: 650,
                height: 550,

                child: Column(
                  children: [
                    Text(
                      'Principal: ${formatAmount(loanAmount)}  •  '
                      'Profit: ${formatAmount(expectedProfit)}  •  '
                      'Total Recoverable: ${formatAmount(totalRecoverable)}',

                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Text(
                      'Remaining to Schedule: '
                      '${formatAmount(remaining < 0 ? 0 : remaining)}',

                      style: const TextStyle(
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 20),

                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: amountController,

                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),

                            decoration: const InputDecoration(
                              labelText: 'Installment Amount',

                              prefixText: 'Rs. ',

                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),

                        const SizedBox(width: 10),

                        ElevatedButton(
                          onPressed: () async {
                            final amount = double.tryParse(
                              amountController.text.trim(),
                            );

                            if (amount == null || amount <= 0) {
                              showMessage('Enter a valid installment amount');

                              return;
                            }

                            if (totalInstallments + amount > totalRecoverable) {
                              showMessage(
                                'Installments cannot exceed the total recoverable amount',
                              );

                              return;
                            }

                            final pickedDate = await showDatePicker(
                              context: context,

                              initialDate: selectedDate,

                              firstDate: DateTime(2000),

                              lastDate: DateTime(2100),
                            );

                            if (pickedDate == null) {
                              return;
                            }

                            setDialogState(() {
                              installments.add({
                                'amount': amount,

                                'due_date': pickedDate.toIso8601String(),
                              });

                              selectedDate = pickedDate;

                              amountController.clear();
                            });
                          },

                          child: const Text('ADD'),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    Expanded(
                      child: installments.isEmpty
                          ? const Center(
                              child: Text('No installments added yet'),
                            )
                          : ListView.builder(
                              itemCount: installments.length,

                              itemBuilder: (context, index) {
                                final installment = installments[index];

                                final date = DateTime.parse(
                                  installment['due_date'] as String,
                                );

                                return Card(
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      child: Text('${index + 1}'),
                                    ),

                                    title: Text(
                                      formatAmount(
                                        (installment['amount'] as num)
                                            .toDouble(),
                                      ),
                                    ),

                                    subtitle: Text(
                                      'Due Date: '
                                      '${date.day}/'
                                      '${date.month}/'
                                      '${date.year}',
                                    ),

                                    trailing: IconButton(
                                      icon: const Icon(Icons.delete),

                                      onPressed: () {
                                        setDialogState(() {
                                          installments.removeAt(index);
                                        });
                                      },
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),

              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },

                  child: const Text('CANCEL'),
                ),

                ElevatedButton(
                  onPressed: () async {
                    final total = installments.fold<double>(0, (
                      total,
                      installment,
                    ) {
                      return total + (installment['amount'] as double);
                    });

                    if ((total - totalRecoverable).abs() > 0.01) {
                      showMessage(
                        'Installments total '
                        '${formatAmount(total)}, '
                        'but total recoverable is '
                        '${formatAmount(totalRecoverable)}',
                      );

                      return;
                    }

                    final db = await DatabaseHelper.database;

                    final today = DateTime.now().toIso8601String();

                    final loanId = await db.insert('loans', {
                      'borrower_id': borrowerId,

                      'loan_amount': loanAmount,

                      'expected_profit': expectedProfit,

                      'principal_paid': 0.0,

                      'profit_paid': 0.0,

                      'total_paid': 0.0,

                      'remaining_amount': totalRecoverable,

                      'loan_date': today,

                      'status': 'Active',

                      'guarantor_name': guarantorName,

                      'guarantor_cnic': guarantorCnic,

                      'guarantor_phone': guarantorPhone,

                      'guarantor_address': guarantorAddress,
                    });

                    for (int i = 0; i < installments.length; i++) {
                      await db.insert('installments', {
                        'loan_id': loanId,

                        'installment_number': i + 1,

                        'amount': installments[i]['amount'],

                        'due_date': installments[i]['due_date'],

                        'paid_amount': 0.0,

                        'status': 'Pending',
                      });
                    }

                    await db.insert('fund_transactions', {
                      'fund_type': 'FARMER',
                      'transaction_type': 'LOAN_ISSUED',
                      'amount': loanAmount,
                      'description': 'Loan issued to borrower ID $borrowerId',
                      'transaction_date': today,
                      'reference_id': loanId,
                    });

                    final borrower = allBorrowers.firstWhere(
                      (item) => item['id'] == borrowerId,
                      orElse: () => <String, dynamic>{},
                    );

                    final borrowerName =
                        borrower['name']?.toString() ??
                        'Borrower ID $borrowerId';

                    await writeAuditLog(
                      action: 'CREATE',
                      module: 'Loans',
                      recordId: loanId,
                      description:
                          'Created loan of ${formatAmount(loanAmount)} for $borrowerName',
                      newData: {
                        'loan_id': loanId,
                        'borrower_id': borrowerId,
                        'borrower_name': borrowerName,
                        'loan_amount': loanAmount,
                        'expected_profit': expectedProfit,
                        'total_recoverable': totalRecoverable,
                        'installment_count': installments.length,
                        'loan_date': today,
                        'status': 'Active',
                        'guarantor_name': guarantorName,
                        'guarantor_cnic': guarantorCnic,
                        'guarantor_phone': guarantorPhone,
                        'guarantor_address': guarantorAddress,
                      },
                    );

                    if (!dialogContext.mounted) {
                      return;
                    }

                    Navigator.pop(dialogContext);

                    await loadData();

                    showMessage(
                      'Loan and installment schedule created successfully',
                    );
                  },

                  child: const Text('CREATE LOAN'),
                ),
              ],
            );
          },
        );
      },
    );

    amountController.dispose();
  }

  // ============================================================
  // SHOW INSTALLMENTS
  // ============================================================

  Future<void> showInstallments(int loanId) async {
    final db = await DatabaseHelper.database;

    final installments = await db.query(
      'installments',

      where: 'loan_id = ?',

      whereArgs: [loanId],

      orderBy: 'installment_number ASC',
    );

    if (!mounted) return;

    showDialog(
      context: context,

      builder: (context) {
        return AlertDialog(
          title: const Text('Installment Schedule'),

          content: SizedBox(
            width: 650,
            height: 500,

            child: installments.isEmpty
                ? const Center(child: Text('No installments found'))
                : ListView.builder(
                    itemCount: installments.length,

                    itemBuilder: (context, index) {
                      final installment = installments[index];

                      final amount = (installment['amount'] as num).toDouble();

                      final paid = (installment['paid_amount'] as num)
                          .toDouble();

                      final remaining = amount - paid;

                      final date = DateTime.parse(
                        installment['due_date'] as String,
                      );

                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            child: Text('${installment['installment_number']}'),
                          ),

                          title: Text(formatAmount(amount)),

                          subtitle: Text(
                            'Paid: '
                            '${formatAmount(paid)}\n'
                            'Remaining: '
                            '${formatAmount(remaining)}\n'
                            'Due: '
                            '${date.day}/'
                            '${date.month}/'
                            '${date.year}',
                          ),

                          isThreeLine: true,

                          trailing: Wrap(
                            children: [
                              IconButton(
                                tooltip: 'Edit Installment',

                                icon: const Icon(
                                  Icons.edit,
                                  color: Colors.blue,
                                ),

                                onPressed: SessionManager.canEditInstallments
                                    ? () {
                                        Navigator.pop(context);
                                        showEditInstallmentDialog(installment);
                                      }
                                    : null,
                              ),

                              IconButton(
                                tooltip: 'Split Installment',

                                icon: const Icon(
                                  Icons.call_split,
                                  color: Colors.orange,
                                ),

                                onPressed: SessionManager.canEditInstallments
                                    ? () {
                                        Navigator.pop(context);
                                        showSplitInstallmentDialog(installment);
                                      }
                                    : null,
                              ),

                              IconButton(
                                tooltip: 'Add Installment',

                                icon: const Icon(
                                  Icons.add_circle,
                                  color: Colors.green,
                                ),

                                onPressed: SessionManager.canEditInstallments
                                    ? () {
                                        Navigator.pop(context);
                                        showAddAnotherInstallmentDialog(loanId);
                                      }
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),

          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },

              child: const Text('CLOSE'),
            ),
          ],
        );
      },
    );
  }

  // ============================================================
  // EDIT INSTALLMENT
  // ============================================================

  Future<void> showEditInstallmentDialog(
    Map<String, dynamic> installment,
  ) async {
    if (!SessionManager.canEditInstallments) {
      showMessage('Permission denied: you cannot edit installments.');
      return;
    }

    final amountController = TextEditingController(
      text: (installment['amount'] as num).toString(),
    );

    final paidController = TextEditingController(
      text: (installment['paid_amount'] as num).toString(),
    );

    DateTime selectedDate = DateTime.parse(installment['due_date'] as String);

    String status = installment['status'] as String;

    await showDialog(
      context: context,

      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Edit Installment'),

              content: SizedBox(
                width: 450,

                child: Column(
                  mainAxisSize: MainAxisSize.min,

                  children: [
                    TextField(
                      controller: amountController,

                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),

                      decoration: const InputDecoration(
                        labelText: 'Installment Amount',

                        prefixText: 'Rs. ',

                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 15),

                    TextField(
                      controller: paidController,

                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),

                      decoration: const InputDecoration(
                        labelText: 'Paid Amount',

                        prefixText: 'Rs. ',

                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 15),

                    ListTile(
                      contentPadding: EdgeInsets.zero,

                      title: const Text('Due Date'),

                      subtitle: Text(
                        '${selectedDate.day}/'
                        '${selectedDate.month}/'
                        '${selectedDate.year}',
                      ),

                      trailing: ElevatedButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,

                            initialDate: selectedDate,

                            firstDate: DateTime(2000),

                            lastDate: DateTime(2100),
                          );

                          if (picked != null) {
                            setDialogState(() {
                              selectedDate = picked;
                            });
                          }
                        },

                        child: const Text('SELECT DATE'),
                      ),
                    ),

                    const SizedBox(height: 15),

                    DropdownButtonFormField<String>(
                      value: status,

                      decoration: const InputDecoration(
                        labelText: 'Status',

                        border: OutlineInputBorder(),
                      ),

                      items: const [
                        DropdownMenuItem(
                          value: 'Pending',

                          child: Text('Pending'),
                        ),

                        DropdownMenuItem(
                          value: 'Partially Paid',

                          child: Text('Partially Paid'),
                        ),

                        DropdownMenuItem(value: 'Paid', child: Text('Paid')),
                      ],

                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() {
                            status = value;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),

              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },

                  child: const Text('CANCEL'),
                ),

                ElevatedButton(
                  onPressed: () async {
                    final amount = double.tryParse(
                      amountController.text.trim(),
                    );

                    final paid = double.tryParse(paidController.text.trim());

                    if (amount == null || amount <= 0) {
                      showMessage('Enter a valid amount');

                      return;
                    }

                    if (paid == null || paid < 0 || paid > amount) {
                      showMessage('Paid amount is invalid');

                      return;
                    }

                    final db = await DatabaseHelper.database;

                    final oldInstallment = Map<String, dynamic>.from(
                      installment,
                    );

                    await db.update(
                      'installments',
                      {
                        'amount': amount,

                        'paid_amount': paid,

                        'due_date': selectedDate.toIso8601String(),

                        'status': status,
                      },

                      where: 'id = ?',

                      whereArgs: [installment['id']],
                    );

                    await updateLoanTotals(installment['loan_id'] as int);

                    await writeAuditLog(
                      action: 'UPDATE',
                      module: 'Installments',
                      recordId: installment['id'] as int,
                      description:
                          'Updated installment ${installment['installment_number']} for loan ID ${installment['loan_id']}',
                      oldData: oldInstallment,
                      newData: {
                        ...oldInstallment,
                        'amount': amount,
                        'paid_amount': paid,
                        'due_date': selectedDate.toIso8601String(),
                        'status': status,
                      },
                    );

                    if (!dialogContext.mounted) {
                      return;
                    }

                    Navigator.pop(dialogContext);

                    await loadData();

                    showMessage('Installment updated successfully');
                  },

                  child: const Text('UPDATE'),
                ),
              ],
            );
          },
        );
      },
    );

    amountController.dispose();

    paidController.dispose();
  }

  // ============================================================
  // SPLIT INSTALLMENT
  // ============================================================

  Future<void> showSplitInstallmentDialog(
    Map<String, dynamic> installment,
  ) async {
    if (!SessionManager.canEditInstallments) {
      showMessage('Permission denied: you cannot split installments.');
      return;
    }

    final originalAmount = (installment['amount'] as num).toDouble();

    final paidAmount = (installment['paid_amount'] as num).toDouble();

    final remainingAmount = originalAmount - paidAmount;

    final splitAmountController = TextEditingController();

    DateTime selectedDate = DateTime.now();

    await showDialog(
      context: context,

      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Split Installment'),

              content: SizedBox(
                width: 450,

                child: Column(
                  mainAxisSize: MainAxisSize.min,

                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Text(
                      'Current Remaining Amount: '
                      '${formatAmount(remainingAmount)}',

                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),

                    const SizedBox(height: 15),

                    const Text('Enter the amount for the new installment.'),

                    const SizedBox(height: 10),

                    TextField(
                      controller: splitAmountController,

                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),

                      decoration: const InputDecoration(
                        labelText: 'New Installment Amount',

                        prefixText: 'Rs. ',

                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 20),

                    ListTile(
                      contentPadding: EdgeInsets.zero,

                      title: const Text('New Installment Due Date'),

                      subtitle: Text(
                        '${selectedDate.day}/'
                        '${selectedDate.month}/'
                        '${selectedDate.year}',
                      ),

                      trailing: ElevatedButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,

                            initialDate: selectedDate,

                            firstDate: DateTime(2000),

                            lastDate: DateTime(2100),
                          );

                          if (picked != null) {
                            setDialogState(() {
                              selectedDate = picked;
                            });
                          }
                        },

                        child: const Text('SELECT DATE'),
                      ),
                    ),

                    const SizedBox(height: 10),

                    const Text(
                      'Example: If the remaining amount is Rs. 50,000 and you enter Rs. 25,000, the original installment becomes Rs. 25,000 and a new Rs. 25,000 installment is created.',
                    ),
                  ],
                ),
              ),

              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },

                  child: const Text('CANCEL'),
                ),

                ElevatedButton(
                  onPressed: () async {
                    final splitAmount = double.tryParse(
                      splitAmountController.text.trim(),
                    );

                    if (splitAmount == null || splitAmount <= 0) {
                      showMessage('Enter a valid amount');

                      return;
                    }

                    if (splitAmount >= remainingAmount) {
                      showMessage(
                        'New amount must be less than the remaining amount',
                      );

                      return;
                    }

                    final remainingAfterSplit = remainingAmount - splitAmount;

                    final db = await DatabaseHelper.database;

                    final loanId = installment['loan_id'] as int;

                    final originalPaid = paidAmount;

                    final originalTotalAmount =
                        originalPaid + remainingAfterSplit;

                    await db.update(
                      'installments',
                      {
                        'amount': originalTotalAmount,

                        'paid_amount': originalPaid,

                        'status': originalPaid <= 0
                            ? 'Pending'
                            : originalPaid >= originalTotalAmount
                            ? 'Paid'
                            : 'Partially Paid',
                      },

                      where: 'id = ?',

                      whereArgs: [installment['id']],
                    );

                    final allInstallments = await db.query(
                      'installments',

                      where: 'loan_id = ?',

                      whereArgs: [loanId],

                      orderBy: 'installment_number ASC',
                    );

                    int nextNumber = allInstallments.length + 1;

                    final newInstallmentId = await db.insert('installments', {
                      'loan_id': loanId,

                      'installment_number': nextNumber,

                      'amount': splitAmount,

                      'due_date': selectedDate.toIso8601String(),

                      'paid_amount': 0.0,

                      'status': 'Pending',
                    });

                    await updateLoanTotals(loanId);

                    await writeAuditLog(
                      action: 'SPLIT',
                      module: 'Installments',
                      recordId: installment['id'] as int,
                      description:
                          'Split installment ${installment['installment_number']} for loan ID $loanId',
                      oldData: Map<String, dynamic>.from(installment),
                      newData: {
                        'original_installment_id': installment['id'],
                        'original_installment_new_amount': originalTotalAmount,
                        'original_paid_amount': originalPaid,
                        'new_installment_id': newInstallmentId,
                        'new_installment_number': nextNumber,
                        'new_installment_amount': splitAmount,
                        'new_due_date': selectedDate.toIso8601String(),
                      },
                    );

                    if (!dialogContext.mounted) {
                      return;
                    }

                    Navigator.pop(dialogContext);

                    showMessage('Installment split successfully');
                  },

                  child: const Text('SPLIT INSTALLMENT'),
                ),
              ],
            );
          },
        );
      },
    );

    splitAmountController.dispose();
  }

  // ============================================================
  // ADD ANOTHER INSTALLMENT
  // ============================================================

  Future<void> showAddAnotherInstallmentDialog(int loanId) async {
    if (!SessionManager.canEditInstallments) {
      showMessage('Permission denied: you cannot add installments.');
      return;
    }

    final amountController = TextEditingController();

    DateTime selectedDate = DateTime.now();

    await showDialog(
      context: context,

      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add Another Installment'),

              content: SizedBox(
                width: 450,

                child: Column(
                  mainAxisSize: MainAxisSize.min,

                  children: [
                    TextField(
                      controller: amountController,

                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),

                      decoration: const InputDecoration(
                        labelText: 'Installment Amount',

                        prefixText: 'Rs. ',

                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 20),

                    ListTile(
                      contentPadding: EdgeInsets.zero,

                      title: const Text('Due Date'),

                      subtitle: Text(
                        '${selectedDate.day}/'
                        '${selectedDate.month}/'
                        '${selectedDate.year}',
                      ),

                      trailing: ElevatedButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,

                            initialDate: selectedDate,

                            firstDate: DateTime(2000),

                            lastDate: DateTime(2100),
                          );

                          if (picked != null) {
                            setDialogState(() {
                              selectedDate = picked;
                            });
                          }
                        },

                        child: const Text('SELECT DATE'),
                      ),
                    ),
                  ],
                ),
              ),

              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },

                  child: const Text('CANCEL'),
                ),

                ElevatedButton(
                  onPressed: () async {
                    final amount = double.tryParse(
                      amountController.text.trim(),
                    );

                    if (amount == null || amount <= 0) {
                      showMessage('Enter a valid amount');

                      return;
                    }

                    final db = await DatabaseHelper.database;

                    final installments = await db.query(
                      'installments',

                      where: 'loan_id = ?',

                      whereArgs: [loanId],
                    );

                    final nextNumber = installments.length + 1;

                    final newInstallmentId = await db.insert('installments', {
                      'loan_id': loanId,

                      'installment_number': nextNumber,

                      'amount': amount,

                      'due_date': selectedDate.toIso8601String(),

                      'paid_amount': 0.0,

                      'status': 'Pending',
                    });

                    await updateLoanTotals(loanId);

                    await writeAuditLog(
                      action: 'ADD',
                      module: 'Installments',
                      recordId: newInstallmentId,
                      description:
                          'Added installment $nextNumber to loan ID $loanId',
                      newData: {
                        'id': newInstallmentId,
                        'loan_id': loanId,
                        'installment_number': nextNumber,
                        'amount': amount,
                        'due_date': selectedDate.toIso8601String(),
                        'paid_amount': 0.0,
                        'status': 'Pending',
                      },
                    );

                    if (!dialogContext.mounted) {
                      return;
                    }

                    Navigator.pop(dialogContext);

                    showMessage('New installment added successfully');
                  },

                  child: const Text('ADD INSTALLMENT'),
                ),
              ],
            );
          },
        );
      },
    );

    amountController.dispose();
  }

  // ============================================================
  // UPDATE LOAN TOTALS
  // ============================================================

  Future<void> updateLoanTotals(int loanId) async {
    final db = await DatabaseHelper.database;

    final loanResult = await db.query(
      'loans',
      columns: ['loan_amount', 'expected_profit'],
      where: 'id = ?',
      whereArgs: [loanId],
      limit: 1,
    );

    if (loanResult.isEmpty) {
      return;
    }

    final principal = (loanResult.first['loan_amount'] as num).toDouble();

    final expectedProfit = (loanResult.first['expected_profit'] as num)
        .toDouble();

    final installments = await db.query(
      'installments',
      where: 'loan_id = ?',
      whereArgs: [loanId],
    );

    double totalPaid = 0;
    double scheduledTotal = 0;

    for (final installment in installments) {
      scheduledTotal += (installment['amount'] as num).toDouble();
      totalPaid += (installment['paid_amount'] as num).toDouble();
    }

    final adjustedProfit = scheduledTotal > principal
        ? scheduledTotal - principal
        : expectedProfit;

    final totalRecoverable = principal + adjustedProfit;

    if (totalPaid > totalRecoverable) {
      totalPaid = totalRecoverable;
    }

    final principalPaid = totalPaid > principal ? principal : totalPaid;

    final profitPaid = totalPaid > principal
        ? (totalPaid - principal).clamp(0.0, adjustedProfit).toDouble()
        : 0.0;

    final remaining = totalRecoverable - totalPaid;

    final status = remaining <= 0.01 ? 'Paid' : 'Active';

    await db.update(
      'loans',
      {
        'expected_profit': adjustedProfit,
        'principal_paid': principalPaid,
        'profit_paid': profitPaid,
        'total_paid': totalPaid,
        'remaining_amount': remaining < 0 ? 0.0 : remaining,
        'status': status,
      },
      where: 'id = ?',
      whereArgs: [loanId],
    );
  }

  // ============================================================
  // EDIT LOAN
  // ============================================================

  Future<void> showEditLoanDialog(Map<String, dynamic> loan) async {
    if (!SessionManager.canEditLoans) {
      showMessage('Permission denied: you cannot edit loans.');
      return;
    }

    final amountController = TextEditingController(
      text: (loan['loan_amount'] as num).toString(),
    );

    final profitController = TextEditingController(
      text: (loan['expected_profit'] as num?)?.toString() ?? '0',
    );

    final guarantorNameController = TextEditingController(
      text: loan['guarantor_name']?.toString() ?? '',
    );

    final guarantorCnicController = TextEditingController(
      text: loan['guarantor_cnic']?.toString() ?? '',
    );

    final guarantorPhoneController = TextEditingController(
      text: loan['guarantor_phone']?.toString() ?? '',
    );

    final guarantorAddressController = TextEditingController(
      text: loan['guarantor_address']?.toString() ?? '',
    );

    await showDialog(
      context: context,

      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Edit Loan'),

          content: SizedBox(
            width: 500,

            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,

                children: [
                  TextField(
                    controller: amountController,

                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),

                    decoration: const InputDecoration(
                      labelText: 'Loan Principal Amount',

                      prefixText: 'Rs. ',

                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 15),

                  TextField(
                    controller: profitController,

                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),

                    decoration: const InputDecoration(
                      labelText: 'Expected Profit',

                      prefixText: 'Rs. ',

                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 15),

                  TextField(
                    controller: guarantorNameController,

                    decoration: const InputDecoration(
                      labelText: 'Guarantor Name',

                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 15),

                  TextField(
                    controller: guarantorCnicController,

                    decoration: const InputDecoration(
                      labelText: 'Guarantor CNIC',

                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 15),

                  TextField(
                    controller: guarantorPhoneController,

                    decoration: const InputDecoration(
                      labelText: 'Guarantor Phone',

                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 15),

                  TextField(
                    controller: guarantorAddressController,

                    maxLines: 2,

                    decoration: const InputDecoration(
                      labelText: 'Guarantor Address',

                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),

          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },

              child: const Text('CANCEL'),
            ),

            ElevatedButton(
              onPressed: () async {
                final amount = double.tryParse(
                  amountController.text.trim().replaceAll(',', ''),
                );

                final expectedProfit = double.tryParse(
                  profitController.text.trim().replaceAll(',', ''),
                );

                if (amount == null || amount <= 0) {
                  showMessage('Enter a valid loan amount');

                  return;
                }

                if (expectedProfit == null || expectedProfit < 0) {
                  showMessage('Enter a valid expected profit');

                  return;
                }

                if (amount > maximumLoanAmount) {
                  showMessage(
                    'Loan cannot exceed ${formatAmount(maximumLoanAmount)}',
                  );

                  return;
                }

                final db = await DatabaseHelper.database;

                final oldLoanData = Map<String, dynamic>.from(loan);

                final installments = await db.query(
                  'installments',

                  where: 'loan_id = ?',

                  whereArgs: [loan['id']],
                );

                double totalInstallmentAmount = 0;

                for (final installment in installments) {
                  totalInstallmentAmount += (installment['amount'] as num)
                      .toDouble();
                }

                final totalRecoverable = amount + expectedProfit;

                if ((totalRecoverable - totalInstallmentAmount).abs() > 0.01) {
                  showMessage(
                    'Principal plus profit must equal the total installment '
                    'schedule of ${formatAmount(totalInstallmentAmount)}',
                  );

                  return;
                }

                await db.update(
                  'loans',
                  {
                    'loan_amount': amount,

                    'expected_profit': expectedProfit,

                    'guarantor_name': guarantorNameController.text.trim(),

                    'guarantor_cnic': guarantorCnicController.text.trim(),

                    'guarantor_phone': guarantorPhoneController.text.trim(),

                    'guarantor_address': guarantorAddressController.text.trim(),
                  },

                  where: 'id = ?',

                  whereArgs: [loan['id']],
                );

                await db.update(
                  'fund_transactions',
                  {
                    'amount': amount,
                    'description':
                        'Updated loan issued to borrower ID ${loan['borrower_id']}',
                  },
                  where:
                      'reference_id = ? AND fund_type = ? AND transaction_type = ?',
                  whereArgs: [loan['id'], 'FARMER', 'LOAN_ISSUED'],
                );

                await updateLoanTotals(loan['id'] as int);

                await writeAuditLog(
                  action: 'UPDATE',
                  module: 'Loans',
                  recordId: loan['id'] as int,
                  description: 'Updated loan for ${loan['name']}',
                  oldData: oldLoanData,
                  newData: {
                    ...oldLoanData,
                    'loan_amount': amount,
                    'expected_profit': expectedProfit,
                    'guarantor_name': guarantorNameController.text.trim(),
                    'guarantor_cnic': guarantorCnicController.text.trim(),
                    'guarantor_phone': guarantorPhoneController.text.trim(),
                    'guarantor_address': guarantorAddressController.text.trim(),
                  },
                );

                if (!dialogContext.mounted) {
                  return;
                }

                Navigator.pop(dialogContext);

                await loadData();

                showMessage('Loan updated successfully');
              },

              child: const Text('UPDATE'),
            ),
          ],
        );
      },
    );

    amountController.dispose();

    profitController.dispose();

    guarantorNameController.dispose();

    guarantorCnicController.dispose();

    guarantorPhoneController.dispose();

    guarantorAddressController.dispose();
  }

  // ============================================================
  // DELETE LOAN
  // ============================================================

  Future<void> deleteLoan(Map<String, dynamic> loan) async {
    if (!SessionManager.canDeleteLoans) {
      showMessage('Permission denied: only administrators can delete loans.');
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,

      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Loan?'),

          content: Text(
            'Are you sure you want to delete the loan of '
            '${loan['name']}?\n\n'
            'This will also delete its installments and payment records.',
          ),

          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },

              child: const Text('CANCEL'),
            ),

            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),

              onPressed: () {
                Navigator.pop(dialogContext, true);
              },

              child: const Text('DELETE'),
            ),
          ],
        );
      },
    );

    if (confirm != true) {
      return;
    }

    final db = await DatabaseHelper.database;

    final loanId = loan['id'] as int;
    final deletedLoanData = Map<String, dynamic>.from(loan);

    await db.delete(
      'fund_transactions',
      where: 'reference_id = ?',
      whereArgs: [loanId],
    );

    await db.delete('payments', where: 'loan_id = ?', whereArgs: [loanId]);

    await db.delete('installments', where: 'loan_id = ?', whereArgs: [loanId]);

    await db.delete('loans', where: 'id = ?', whereArgs: [loanId]);

    await writeAuditLog(
      action: 'DELETE',
      module: 'Loans',
      recordId: loanId,
      description:
          'Deleted loan of ${loan['name']} with principal ${formatAmount((loan['loan_amount'] as num).toDouble())}',
      oldData: deletedLoanData,
    );

    await loadData();

    showMessage('Loan deleted successfully');
  }

  Future<void> printLoanVoucher(Map<String, dynamic> loan) async {
    try {
      final db = await DatabaseHelper.database;
      final installments = await db.query(
        'installments',
        where: 'loan_id = ?',
        whereArgs: [loan['id']],
        orderBy: 'installment_number ASC',
      );
      final settingsRows = await db.query('village_settings', limit: 1);
      final settings = settingsRows.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(settingsRows.first);

      final loanId = loan['id'] as int;
      final loanAmount = (loan['loan_amount'] as num).toDouble();
      final expectedProfit = (loan['expected_profit'] as num).toDouble();
      final totalRecoverable = loanAmount + expectedProfit;
      final printedOn = DateTime.now();
      final printedBy = SessionManager.username.trim().isEmpty
          ? 'Unknown User'
          : SessionManager.username;
      final villageName = settings['village_name']?.toString().trim();
      final logoPath = settings['logo_path']?.toString();

      Uint8List? logoBytes;
      if (logoPath != null && logoPath.isNotEmpty) {
        final file = File(logoPath);
        if (await file.exists()) logoBytes = await file.readAsBytes();
      }

      final document = pw.Document();
      final qrData =
          'PFCO|LoanID:$loanId|CNIC:${loan['cnic'] ?? ''}|'
          'Total:${totalRecoverable.toStringAsFixed(2)}|'
          'Date:${loan['loan_date'] ?? ''}';

      pw.Widget valueRow(String label, String value, {bool bold = false}) {
        return pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(
                width: 125,
                child: pw.Text(
                  label,
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
              ),
              pw.Expanded(
                child: pw.Text(
                  value,
                  style: pw.TextStyle(
                    fontWeight: bold
                        ? pw.FontWeight.bold
                        : pw.FontWeight.normal,
                  ),
                ),
              ),
            ],
          ),
        );
      }

      document.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          build: (context) => [
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                if (logoBytes != null)
                  pw.Container(
                    width: 74,
                    height: 64,
                    margin: const pw.EdgeInsets.only(right: 14),
                    child: pw.Image(
                      pw.MemoryImage(logoBytes),
                      fit: pw.BoxFit.contain,
                    ),
                  ),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'PFCO LOAN VOUCHER',
                        style: pw.TextStyle(
                          fontSize: 22,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      if (villageName != null && villageName.isNotEmpty)
                        pw.Text(
                          villageName,
                          style: const pw.TextStyle(fontSize: 13),
                        ),
                    ],
                  ),
                ),
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: qrData,
                  width: 74,
                  height: 74,
                ),
              ],
            ),
            pw.Divider(thickness: 1.2),
            pw.SizedBox(height: 8),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey500),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Column(
                children: [
                  valueRow(
                    'Loan ID',
                    'PFCO-${loanId.toString().padLeft(6, '0')}',
                    bold: true,
                  ),
                  valueRow(
                    'Loan Date',
                    formatDate(loan['loan_date'].toString()),
                  ),
                  valueRow('Status', loan['status']?.toString() ?? ''),
                ],
              ),
            ),
            pw.SizedBox(height: 14),
            pw.Text(
              'Borrower Details',
              style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 5),
            valueRow('Name', loan['name']?.toString() ?? ''),
            valueRow(
              'Father/Husband',
              loan['father_husband_name']?.toString() ?? 'Not provided',
            ),
            valueRow('CNIC', loan['cnic']?.toString() ?? 'Not provided'),
            valueRow('Phone', loan['phone']?.toString() ?? 'Not provided'),
            valueRow('Address', loan['address']?.toString() ?? 'Not provided'),
            pw.SizedBox(height: 12),
            pw.Text(
              'Loan Amounts',
              style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 5),
            valueRow('Principal Amount', formatAmount(loanAmount)),
            valueRow('Expected Profit', formatAmount(expectedProfit)),
            valueRow(
              'Total Recoverable',
              formatAmount(totalRecoverable),
              bold: true,
            ),
            valueRow(
              'Total Paid',
              formatAmount((loan['total_paid'] as num).toDouble()),
            ),
            valueRow(
              'Remaining Amount',
              formatAmount((loan['remaining_amount'] as num).toDouble()),
            ),
            pw.SizedBox(height: 14),
            pw.Text(
              'Installment Schedule',
              style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            if (installments.isEmpty)
              pw.Text('No installments found.')
            else
              pw.TableHelper.fromTextArray(
                headers: const ['#', 'Due Date', 'Amount', 'Paid', 'Status'],
                data: installments
                    .map(
                      (item) => [
                        item['installment_number'].toString(),
                        formatDate(item['due_date'].toString()),
                        formatAmount((item['amount'] as num).toDouble()),
                        formatAmount((item['paid_amount'] as num).toDouble()),
                        item['status']?.toString() ?? '',
                      ],
                    )
                    .toList(),
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                headerDecoration: const pw.BoxDecoration(
                  color: PdfColors.grey300,
                ),
                cellAlignment: pw.Alignment.centerLeft,
                cellPadding: const pw.EdgeInsets.all(5),
              ),
            pw.SizedBox(height: 20),
            pw.Divider(),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Printed By: $printedBy'),
                pw.Text(
                  'Printed On: ${printedOn.day.toString().padLeft(2, '0')}/'
                  '${printedOn.month.toString().padLeft(2, '0')}/${printedOn.year} '
                  '${printedOn.hour.toString().padLeft(2, '0')}:'
                  '${printedOn.minute.toString().padLeft(2, '0')}',
                ),
              ],
            ),
            pw.SizedBox(height: 28),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Borrower Signature: ____________________'),
                pw.Text('Authorized Signature: ____________________'),
              ],
            ),
          ],
        ),
      );

      await Printing.layoutPdf(
        name: 'PFCO_Loan_Voucher_$loanId.pdf',
        onLayout: (_) async => document.save(),
      );

      await writeAuditLog(
        action: 'PRINT',
        module: 'Loans',
        recordId: loanId,
        description: 'Printed PFCO loan voucher for ${loan['name']}',
        newData: {
          'loan_id': loanId,
          'total_recoverable': totalRecoverable,
          'printed_by': printedBy,
          'printed_on': printedOn.toIso8601String(),
        },
      );
    } catch (error) {
      showMessage('Unable to print loan voucher: $error');
    }
  }

  // ============================================================
  // LOAN DETAILS
  // ============================================================

  void showLoanDetails(Map<String, dynamic> loan) {
    showDialog(
      context: context,

      builder: (context) {
        return AlertDialog(
          title: Text('${loan['name']} - Loan Details'),

          content: SizedBox(
            width: 550,

            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  const Text(
                    'BORROWER DETAILS',

                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),

                  const SizedBox(height: 10),

                  Text(
                    'Name: '
                    '${loan['name']}',
                  ),

                  Text(
                    'Father/Husband Name: '
                    '${loan['father_husband_name'] ?? 'Not provided'}',
                  ),

                  Text(
                    'CNIC: '
                    '${loan['cnic'] ?? 'Not provided'}',
                  ),

                  Text(
                    'Phone: '
                    '${loan['phone'] ?? 'Not provided'}',
                  ),

                  Text(
                    'Address: '
                    '${loan['address'] ?? 'Not provided'}',
                  ),

                  const Divider(height: 30),

                  const Text(
                    'LOAN DETAILS',

                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),

                  const SizedBox(height: 10),

                  Text(
                    'Principal Amount: '
                    '${formatAmount((loan['loan_amount'] as num).toDouble())}',
                  ),

                  Text(
                    'Expected Profit: '
                    '${formatAmount((loan['expected_profit'] as num).toDouble())}',
                  ),

                  Text(
                    'Total Recoverable: '
                    '${formatAmount((loan['loan_amount'] as num).toDouble() + (loan['expected_profit'] as num).toDouble())}',
                  ),

                  Text(
                    'Principal Paid: '
                    '${formatAmount((loan['principal_paid'] as num).toDouble())}',
                  ),

                  Text(
                    'Profit Paid: '
                    '${formatAmount((loan['profit_paid'] as num).toDouble())}',
                  ),

                  Text(
                    'Total Paid: '
                    '${formatAmount((loan['total_paid'] as num).toDouble())}',
                  ),

                  Text(
                    'Remaining: '
                    '${formatAmount((loan['remaining_amount'] as num).toDouble())}',
                  ),

                  Text(
                    'Status: '
                    '${loan['status']}',
                  ),

                  const Divider(height: 30),

                  const Text(
                    'GUARANTOR DETAILS',

                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),

                  const SizedBox(height: 10),

                  Text(
                    'Name: '
                    '${loan['guarantor_name'] ?? 'Not provided'}',
                  ),

                  Text(
                    'CNIC: '
                    '${loan['guarantor_cnic'] ?? 'Not provided'}',
                  ),

                  Text(
                    'Phone: '
                    '${loan['guarantor_phone'] ?? 'Not provided'}',
                  ),

                  Text(
                    'Address: '
                    '${loan['guarantor_address'] ?? 'Not provided'}',
                  ),
                ],
              ),
            ),
          ),

          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },

              child: const Text('CLOSE'),
            ),
          ],
        );
      },
    );
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  @override
  void dispose() {
    searchController.dispose();

    super.dispose();
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(25),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            NavigationHeader(
              title: 'Loans',

              subtitle: 'Manage farmer loans, profit, and installments',

              onBack: widget.onBack,
            ),

            const SizedBox(height: 25),

            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),

                child: Row(
                  children: [
                    const Icon(Icons.savings, color: Colors.green, size: 32),

                    const SizedBox(width: 15),

                    Text(
                      'Available Fund: '
                      '${formatAmount(availableFund)}',

                      style: const TextStyle(
                        fontSize: 18,

                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const Spacer(),

                    ElevatedButton.icon(
                      onPressed: SessionManager.canCreateLoans
                          ? showCreateLoanDialog
                          : null,

                      icon: const Icon(Icons.add),

                      label: const Text('CREATE LOAN'),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            TextField(
              controller: searchController,

              decoration: InputDecoration(
                hintText: 'Search loans by borrower name, CNIC, or phone',

                prefixIcon: const Icon(Icons.search),

                suffixIcon: searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),

                        onPressed: () {
                          searchController.clear();
                        },
                      )
                    : null,

                border: const OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 15),

            Expanded(
              child: filteredLoans.isEmpty
                  ? const Center(
                      child: Text(
                        'No loans found',

                        style: TextStyle(fontSize: 18, color: Colors.grey),
                      ),
                    )
                  : Card(
                      child: ListView.builder(
                        itemCount: filteredLoans.length,

                        itemBuilder: (context, index) {
                          final loan = filteredLoans[index];

                          final loanAmount = (loan['loan_amount'] as num)
                              .toDouble();

                          final expectedProfit =
                              (loan['expected_profit'] as num).toDouble();

                          final totalRecoverable = loanAmount + expectedProfit;

                          final totalPaid = (loan['total_paid'] as num)
                              .toDouble();

                          final remaining = (loan['remaining_amount'] as num)
                              .toDouble();

                          return ListTile(
                            leading: const CircleAvatar(
                              child: Icon(Icons.account_balance_wallet),
                            ),

                            title: Text(
                              loan['name'] as String,

                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            subtitle: Text(
                              'CNIC: '
                              '${loan['cnic'] ?? 'Not provided'}\n'
                              'Principal: '
                              '${formatAmount(loanAmount)}\n'
                              'Profit: '
                              '${formatAmount(expectedProfit)}\n'
                              'Total: '
                              '${formatAmount(totalRecoverable)}\n'
                              'Paid: '
                              '${formatAmount(totalPaid)}\n'
                              'Remaining: '
                              '${formatAmount(remaining)}',
                            ),

                            trailing: Wrap(
                              spacing: 5,

                              children: [
                                IconButton(
                                  tooltip: 'View Details',

                                  icon: const Icon(
                                    Icons.visibility,

                                    color: Colors.indigo,
                                  ),

                                  onPressed: () {
                                    showLoanDetails(loan);
                                  },
                                ),

                                IconButton(
                                  tooltip: 'Print Loan Voucher',
                                  icon: const Icon(
                                    Icons.print,
                                    color: Colors.deepPurple,
                                  ),
                                  onPressed: () => printLoanVoucher(loan),
                                ),

                                IconButton(
                                  tooltip: 'Edit Loan',

                                  icon: const Icon(
                                    Icons.edit,

                                    color: Colors.blue,
                                  ),

                                  onPressed: SessionManager.canEditLoans
                                      ? () {
                                          showEditLoanDialog(loan);
                                        }
                                      : null,
                                ),

                                IconButton(
                                  tooltip: 'View Installments',

                                  icon: const Icon(
                                    Icons.calendar_month,

                                    color: Colors.green,
                                  ),

                                  onPressed: () {
                                    showInstallments(loan['id'] as int);
                                  },
                                ),

                                IconButton(
                                  tooltip: 'Delete Loan',

                                  icon: const Icon(
                                    Icons.delete,

                                    color: Colors.red,
                                  ),

                                  onPressed: SessionManager.canDeleteLoans
                                      ? () {
                                          deleteLoan(loan);
                                        }
                                      : null,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
