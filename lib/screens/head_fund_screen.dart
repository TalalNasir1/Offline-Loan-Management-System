import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../database/database_helper.dart';
import '../services/session_manager.dart';

class HeadFundScreen extends StatefulWidget {
  final VoidCallback onBack;

  const HeadFundScreen({super.key, required this.onBack});

  @override
  State<HeadFundScreen> createState() => _HeadFundScreenState();
}

class _HeadFundScreenState extends State<HeadFundScreen>
    with SingleTickerProviderStateMixin {
  late final TabController tabController;

  bool isLoading = true;

  List<Map<String, dynamic>> expenses = [];
  List<Map<String, dynamic>> headTransactions = [];

  double initialHeadFund = 0;
  double currentHeadFund = 0;
  double totalProfitReceived = 0;
  double totalSalaryPaid = 0;
  double totalBillsPaid = 0;
  double totalOtherExpenses = 0;

  String historyFilter = 'ALL';

  static const List<String> billTypes = [
    'Electricity',
    'Gas',
    'Water',
    'Internet',
    'Telephone',
    'Rent',
    'Security',
    'Other Bill',
  ];

  static const List<String> expenseCategories = [
    'Stationery',
    'Office Supplies',
    'Printing',
    'Fuel',
    'Travel',
    'Maintenance',
    'Repairs',
    'Tea & Refreshments',
    'Equipment',
    'Medical',
    'Miscellaneous',
  ];

  @override
  void initState() {
    super.initState();

    tabController = TabController(length: 3, vsync: this);
    loadData();
  }

  double numberValue(Object? value) {
    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(value?.toString() ?? '') ?? 0;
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

      return '${date.day.toString().padLeft(2, '0')}/'
          '${date.month.toString().padLeft(2, '0')}/'
          '${date.year}';
    } catch (_) {
      return value.toString();
    }
  }

  String formatDateTime(Object? value) {
    if (value == null || value.toString().trim().isEmpty) {
      return 'Not available';
    }

    try {
      final date = DateTime.parse(value.toString());
      final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
      final minute = date.minute.toString().padLeft(2, '0');
      final period = date.hour >= 12 ? 'PM' : 'AM';

      return '${formatDate(value)} $hour:$minute $period';
    } catch (_) {
      return value.toString();
    }
  }

  String expenseCategory(Map<String, dynamic> expense) {
    return (expense['category'] ??
            expense['expense_category'] ??
            expense['type'] ??
            expense['expense_type'] ??
            'Expense')
        .toString();
  }

  String expenseDescription(Map<String, dynamic> expense) {
    return (expense['description'] ??
            expense['title'] ??
            expense['name'] ??
            expense['notes'] ??
            'No description')
        .toString();
  }

  Object? expenseDate(Map<String, dynamic> expense) {
    return expense['expense_date'] ??
        expense['payment_date'] ??
        expense['date'] ??
        expense['created_at'];
  }

  bool isBill(Map<String, dynamic> expense) {
    final category = expenseCategory(expense).toLowerCase();

    return category.startsWith('bill') ||
        category.contains('electricity') ||
        category.contains('gas') ||
        category.contains('water') ||
        category.contains('internet') ||
        category.contains('telephone') ||
        category.contains('rent') ||
        category.contains('security');
  }

  Future<void> loadData() async {
    if (mounted) {
      setState(() {
        isLoading = true;
      });
    }

    try {
      final db = await DatabaseHelper.database;

      final settings = await db.query('village_settings', limit: 1);

      final expenseResult = await db.query('expenses', orderBy: 'id DESC');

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
        WHERE fund_type = 'HEAD'
        ORDER BY datetime(transaction_date) DESC, id DESC
      ''');

      double loadedInitialHeadFund = 0;

      if (settings.isNotEmpty) {
        loadedInitialHeadFund = numberValue(settings.first['head_fund']);
      }

      double profitReceived = 0;
      double salariesPaid = 0;
      double expenseTransactions = 0;

      for (final transaction in transactionResult) {
        final amount = numberValue(transaction['amount']);
        final type = transaction['transaction_type']?.toString() ?? '';

        if (type == 'PROFIT_RECEIVED') {
          profitReceived += amount;
        } else if (type == 'SALARY_PAID') {
          salariesPaid += amount;
        } else if (type == 'EXPENSE_PAID') {
          expenseTransactions += amount;
        }
      }

      double billsPaid = 0;
      double otherPaid = 0;

      for (final expense in expenseResult) {
        final amount = numberValue(expense['amount']);

        if (isBill(expense)) {
          billsPaid += amount;
        } else {
          otherPaid += amount;
        }
      }

      // Existing installations may contain expense transactions created
      // before the detailed expense categories were introduced.
      final categorizedExpenseTotal = billsPaid + otherPaid;

      if (expenseTransactions > categorizedExpenseTotal) {
        otherPaid += expenseTransactions - categorizedExpenseTotal;
      }

      final loadedCurrentHeadFund =
          loadedInitialHeadFund +
          profitReceived -
          salariesPaid -
          expenseTransactions;

      if (!mounted) return;

      setState(() {
        initialHeadFund = loadedInitialHeadFund;
        currentHeadFund = loadedCurrentHeadFund < 0 ? 0 : loadedCurrentHeadFund;

        totalProfitReceived = profitReceived;
        totalSalaryPaid = salariesPaid;
        totalBillsPaid = billsPaid;
        totalOtherExpenses = otherPaid;

        expenses = expenseResult
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        headTransactions = transactionResult
            .map((row) => Map<String, dynamic>.from(row))
            .toList();

        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      showMessage(
        'Unable to load Administration Fund information: $error',
        isError: true,
      );
    }
  }

  void showMessage(String message, {bool isError = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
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
      // Audit logging must never interrupt the existing workflow.
    }
  }

  Future<Uint8List?> loadVoucherLogo() async {
    try {
      final db = await DatabaseHelper.database;
      final settings = await db.query('village_settings', limit: 1);
      if (settings.isEmpty) return null;
      final path = settings.first['logo_path']?.toString().trim() ?? '';
      if (path.isEmpty) return null;
      final file = File(path);
      if (!await file.exists()) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  String formatPrintedOn(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} $hour:$minute $period';
  }

  pw.TableRow voucherRow(String label, String value) => pw.TableRow(
    children: [
      pw.Padding(
        padding: const pw.EdgeInsets.all(8),
        child: pw.Text(
          label,
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        ),
      ),
      pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(value)),
    ],
  );

  Future<void> printExpenseVoucher(Map<String, dynamic> expense) async {
    try {
      final logoBytes = await loadVoucherLogo();
      final printedOn = DateTime.now();
      final id = (expense['id'] ?? 0).toString();
      final bill = isBill(expense);
      final category = expenseCategory(expense);
      final description = expenseDescription(expense);
      final amount = numberValue(expense['amount']);
      final notes = expense['notes']?.toString() ?? '';
      final document = pw.Document();
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(30),
          build: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (logoBytes != null)
                    pw.Container(
                      width: 70,
                      height: 70,
                      margin: const pw.EdgeInsets.only(right: 15),
                      child: pw.Image(
                        pw.MemoryImage(logoBytes),
                        fit: pw.BoxFit.contain,
                      ),
                    )
                  else
                    pw.Container(
                      width: 70,
                      height: 70,
                      margin: const pw.EdgeInsets.only(right: 15),
                      alignment: pw.Alignment.center,
                      decoration: pw.BoxDecoration(border: pw.Border.all()),
                      child: pw.Text(
                        'PFCO',
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                      ),
                    ),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          bill
                              ? 'PFCO BILL PAYMENT VOUCHER'
                              : 'PFCO EXPENSE VOUCHER',
                          style: pw.TextStyle(
                            fontSize: 23,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 5),
                        pw.Text('Administration Fund payment receipt'),
                      ],
                    ),
                  ),
                  pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data:
                        'PFCO|${bill ? 'BILL' : 'EXPENSE'}|$id|$category|$amount',
                    width: 85,
                    height: 85,
                  ),
                ],
              ),
              pw.Divider(thickness: 1.5),
              pw.SizedBox(height: 15),
              pw.Table(
                border: pw.TableBorder.all(color: PdfColors.grey500),
                columnWidths: {
                  0: const pw.FlexColumnWidth(1.2),
                  1: const pw.FlexColumnWidth(2),
                },
                children: [
                  voucherRow(
                    'Voucher ID',
                    '${bill ? 'BILL' : 'EXP'}-${id.padLeft(6, '0')}',
                  ),
                  voucherRow('Category', category),
                  voucherRow('Description', description),
                  voucherRow('Amount Paid', formatAmount(amount)),
                  voucherRow('Payment Date', formatDate(expenseDate(expense))),
                  voucherRow(
                    'Notes / Paid By',
                    notes.trim().isEmpty ? 'Not provided' : notes,
                  ),
                ],
              ),
              pw.Spacer(),
              pw.Divider(),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Printed By: ${SessionManager.username}'),
                  pw.Text('Printed On: ${formatPrintedOn(printedOn)}'),
                ],
              ),
              pw.SizedBox(height: 35),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Receiver Signature: __________________'),
                  pw.Text('Authorized Signature: __________________'),
                ],
              ),
            ],
          ),
        ),
      );
      await Printing.layoutPdf(
        onLayout: (_) async => document.save(),
        name: 'PFCO_${bill ? 'Bill' : 'Expense'}_$id.pdf',
      );
      await writeAuditLog(
        action: 'PRINT',
        module: 'Administration Fund',
        recordId: int.tryParse(id),
        description:
            'Printed ${bill ? 'bill' : 'expense'} voucher ${bill ? 'BILL' : 'EXP'}-${id.padLeft(6, '0')}.',
      );
    } catch (error) {
      showMessage('Unable to print voucher: $error', isError: true);
    }
  }

  Future<void> saveExpense({
    required String category,
    required String description,
    required double amount,
    required DateTime paymentDate,
    required String paidBy,
    required String notes,
    required String expenseKind,
    String? billMonth,
    DateTime? dueDate,
  }) async {
    if (!SessionManager.canManageAdministrationFund) {
      showMessage(
        'Permission denied: you cannot manage the Administration Fund.',
        isError: true,
      );
      return;
    }

    if (amount <= 0) {
      showMessage('Please enter a valid amount', isError: true);
      return;
    }

    if (amount > currentHeadFund) {
      showMessage(
        'Insufficient Administration Fund. Available balance is '
        '${formatAmount(currentHeadFund)}',
        isError: true,
      );
      return;
    }

    final timestamp = DateTime(
      paymentDate.year,
      paymentDate.month,
      paymentDate.day,
      DateTime.now().hour,
      DateTime.now().minute,
      DateTime.now().second,
    ).toIso8601String();

    try {
      final db = await DatabaseHelper.database;

      final storedTitle = expenseKind == 'BILL'
          ? '$category${billMonth == null || billMonth.trim().isEmpty ? '' : ' - $billMonth'}'
          : description;

      final combinedNotes = <String>[
        if (paidBy.trim().isNotEmpty) 'Paid by: ${paidBy.trim()}',
        if (dueDate != null)
          'Due date: ${formatDate(dueDate.toIso8601String())}',
        if (notes.trim().isNotEmpty) notes.trim(),
      ].join(' | ');

      int? createdExpenseId;
      String? auditTransactionDescription;

      await db.transaction((transaction) async {
        final expenseId = await transaction
            .insert('expenses', <String, Object?>{
              'title': storedTitle,
              'category': category,
              'amount': amount,
              'expense_date': timestamp,
              'notes': combinedNotes,
            });

        final transactionDescription = expenseKind == 'BILL'
            ? '$category bill paid'
                  '${billMonth == null || billMonth.trim().isEmpty ? '' : ' for $billMonth'}'
                  ': $description'
            : '$category expense paid: $description';

        await transaction.insert('fund_transactions', {
          'fund_type': 'HEAD',
          'transaction_type': 'EXPENSE_PAID',
          'amount': amount,
          'description': transactionDescription,
          'transaction_date': timestamp,
          'reference_id': expenseId,
        });

        createdExpenseId = expenseId;
        auditTransactionDescription = transactionDescription;
      });

      await writeAuditLog(
        action: 'CREATE',
        module: 'Administration Fund',
        recordId: createdExpenseId,
        description:
            auditTransactionDescription ??
            'Recorded administration fund expense.',
        newData: {
          'expense_id': createdExpenseId,
          'expense_kind': expenseKind,
          'category': category,
          'description': description,
          'stored_title': storedTitle,
          'amount': amount,
          'payment_date': timestamp,
          'paid_by': paidBy,
          'bill_month': billMonth,
          'due_date': dueDate?.toIso8601String(),
          'notes': notes,
        },
      );

      await loadData();

      showMessage(
        expenseKind == 'BILL'
            ? 'Bill payment recorded successfully'
            : 'Expense recorded successfully',
      );
    } catch (error) {
      showMessage('Unable to record expense: $error', isError: true);

      rethrow;
    }
  }

  Future<void> showAddBillDialog() async {
    if (!SessionManager.canManageAdministrationFund) {
      showMessage(
        'Permission denied: you cannot add Administration Fund transactions.',
        isError: true,
      );
      return;
    }

    String selectedBillType = billTypes.first;
    DateTime paymentDate = DateTime.now();
    DateTime? dueDate;

    final amountController = TextEditingController();
    final monthController = TextEditingController(
      text:
          '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}',
    );
    final descriptionController = TextEditingController();
    final paidByController = TextEditingController();
    final notesController = TextEditingController();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Record Bill Payment'),
              content: SizedBox(
                width: 560,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      availableFundBox(),
                      const SizedBox(height: 18),
                      DropdownButtonFormField<String>(
                        value: selectedBillType,
                        decoration: const InputDecoration(
                          labelText: 'Bill Type',
                          prefixIcon: Icon(Icons.receipt_long),
                          border: OutlineInputBorder(),
                        ),
                        items: billTypes.map((type) {
                          return DropdownMenuItem(
                            value: type,
                            child: Text(type),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() {
                              selectedBillType = value;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 15),
                      TextField(
                        controller: amountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Bill Amount',
                          prefixText: 'Rs. ',
                          prefixIcon: Icon(Icons.payments),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 15),
                      TextField(
                        controller: monthController,
                        decoration: const InputDecoration(
                          labelText: 'Bill Month',
                          hintText: 'Example: 2026-07',
                          prefixIcon: Icon(Icons.calendar_month),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 15),
                      dateSelector(
                        label: 'Due Date (optional)',
                        value: dueDate,
                        icon: Icons.event_busy,
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: dialogContext,
                            initialDate: dueDate ?? DateTime.now(),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );

                          if (picked != null) {
                            setDialogState(() {
                              dueDate = picked;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 15),
                      dateSelector(
                        label: 'Payment Date',
                        value: paymentDate,
                        icon: Icons.event_available,
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: dialogContext,
                            initialDate: paymentDate,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );

                          if (picked != null) {
                            setDialogState(() {
                              paymentDate = picked;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 15),
                      TextField(
                        controller: descriptionController,
                        decoration: const InputDecoration(
                          labelText: 'Description / Reference',
                          hintText: 'Example: July office electricity bill',
                          prefixIcon: Icon(Icons.description),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 15),
                      TextField(
                        controller: paidByController,
                        decoration: const InputDecoration(
                          labelText: 'Paid By',
                          hintText: 'Optional',
                          prefixIcon: Icon(Icons.person),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 15),
                      TextField(
                        controller: notesController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Notes',
                          prefixIcon: Icon(Icons.notes),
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
                ElevatedButton.icon(
                  onPressed: () async {
                    final amount = double.tryParse(
                      amountController.text.trim(),
                    );

                    if (amount == null || amount <= 0) {
                      showMessage(
                        'Please enter a valid bill amount',
                        isError: true,
                      );
                      return;
                    }

                    if (monthController.text.trim().isEmpty) {
                      showMessage('Please enter the bill month', isError: true);
                      return;
                    }

                    if (amount > currentHeadFund) {
                      showMessage(
                        'Insufficient Administration Fund. Available balance is '
                        '${formatAmount(currentHeadFund)}',
                        isError: true,
                      );
                      return;
                    }

                    try {
                      await saveExpense(
                        category: 'Bill - $selectedBillType',
                        description: descriptionController.text.trim().isEmpty
                            ? '$selectedBillType bill'
                            : descriptionController.text.trim(),
                        amount: amount,
                        paymentDate: paymentDate,
                        paidBy: paidByController.text.trim(),
                        notes: notesController.text.trim(),
                        expenseKind: 'BILL',
                        billMonth: monthController.text.trim(),
                        dueDate: dueDate,
                      );
                    } catch (_) {
                      return;
                    }

                    if (!dialogContext.mounted) return;

                    Navigator.pop(dialogContext);
                  },
                  icon: const Icon(Icons.receipt_long),
                  label: const Text('RECORD BILL'),
                ),
              ],
            );
          },
        );
      },
    );

    amountController.dispose();
    monthController.dispose();
    descriptionController.dispose();
    paidByController.dispose();
    notesController.dispose();
  }

  Future<void> showAddExpenseDialog() async {
    if (!SessionManager.canManageAdministrationFund) {
      showMessage(
        'Permission denied: you cannot add Administration Fund transactions.',
        isError: true,
      );
      return;
    }

    String selectedCategory = expenseCategories.first;
    DateTime expenseDate = DateTime.now();

    final amountController = TextEditingController();
    final descriptionController = TextEditingController();
    final paidByController = TextEditingController();
    final notesController = TextEditingController();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Record Other Expense'),
              content: SizedBox(
                width: 560,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      availableFundBox(),
                      const SizedBox(height: 18),
                      DropdownButtonFormField<String>(
                        value: selectedCategory,
                        decoration: const InputDecoration(
                          labelText: 'Expense Category',
                          prefixIcon: Icon(Icons.category),
                          border: OutlineInputBorder(),
                        ),
                        items: expenseCategories.map((category) {
                          return DropdownMenuItem(
                            value: category,
                            child: Text(category),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() {
                              selectedCategory = value;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 15),
                      TextField(
                        controller: descriptionController,
                        decoration: const InputDecoration(
                          labelText: 'Description',
                          hintText: 'Explain what the money was spent on',
                          prefixIcon: Icon(Icons.description),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 15),
                      TextField(
                        controller: amountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Expense Amount',
                          prefixText: 'Rs. ',
                          prefixIcon: Icon(Icons.payments),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 15),
                      dateSelector(
                        label: 'Expense Date',
                        value: expenseDate,
                        icon: Icons.event,
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: dialogContext,
                            initialDate: expenseDate,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );

                          if (picked != null) {
                            setDialogState(() {
                              expenseDate = picked;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 15),
                      TextField(
                        controller: paidByController,
                        decoration: const InputDecoration(
                          labelText: 'Paid By',
                          hintText: 'Optional',
                          prefixIcon: Icon(Icons.person),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 15),
                      TextField(
                        controller: notesController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Notes',
                          prefixIcon: Icon(Icons.notes),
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
                ElevatedButton.icon(
                  onPressed: () async {
                    final amount = double.tryParse(
                      amountController.text.trim(),
                    );

                    if (amount == null || amount <= 0) {
                      showMessage(
                        'Please enter a valid expense amount',
                        isError: true,
                      );
                      return;
                    }

                    if (descriptionController.text.trim().isEmpty) {
                      showMessage(
                        'Please enter an expense description',
                        isError: true,
                      );
                      return;
                    }

                    if (amount > currentHeadFund) {
                      showMessage(
                        'Insufficient Administration Fund. Available balance is '
                        '${formatAmount(currentHeadFund)}',
                        isError: true,
                      );
                      return;
                    }

                    try {
                      await saveExpense(
                        category: selectedCategory,
                        description: descriptionController.text.trim(),
                        amount: amount,
                        paymentDate: expenseDate,
                        paidBy: paidByController.text.trim(),
                        notes: notesController.text.trim(),
                        expenseKind: 'OTHER',
                      );
                    } catch (_) {
                      return;
                    }

                    if (!dialogContext.mounted) return;

                    Navigator.pop(dialogContext);
                  },
                  icon: const Icon(Icons.add_card),
                  label: const Text('RECORD EXPENSE'),
                ),
              ],
            );
          },
        );
      },
    );

    amountController.dispose();
    descriptionController.dispose();
    paidByController.dispose();
    notesController.dispose();
  }

  Widget availableFundBox() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.green.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.green.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Available Administration Fund',
            style: TextStyle(
              color: Colors.green.shade700,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            formatAmount(currentHeadFund),
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget dateSelector({
    required String label,
    required DateTime? value,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          border: const OutlineInputBorder(),
        ),
        child: Text(
          value == null ? 'Select date' : formatDate(value.toIso8601String()),
        ),
      ),
    );
  }

  Widget summaryCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return SizedBox(
      width: 215,
      child: Card(
        elevation: 3,
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Column(
            children: [
              CircleAvatar(
                backgroundColor: color.withOpacity(0.15),
                child: Icon(icon, color: color),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey, fontSize: 13),
              ),
              const SizedBox(height: 5),
              Text(
                value,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> get billExpenses {
    return expenses.where((Map<String, dynamic> expense) {
      return isBill(expense);
    }).toList();
  }

  List<Map<String, dynamic>> get otherExpenses {
    return expenses.where((Map<String, dynamic> expense) {
      return !isBill(expense);
    }).toList();
  }

  Widget expenseTile(Map<String, dynamic> expense) {
    final bill = isBill(expense);
    final category = expenseCategory(expense);
    final description = expenseDescription(expense);
    final amount = numberValue(expense['amount']);
    final paidBy = expense['paid_by'] ?? expense['payer'];
    final month =
        expense['bill_month'] ?? expense['payment_month'] ?? expense['month'];

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: (bill ? Colors.orange : Colors.red).withOpacity(0.15),
        child: Icon(
          bill ? Icons.receipt_long : Icons.shopping_bag,
          color: bill ? Colors.orange : Colors.red,
        ),
      ),
      title: Text(
        category,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Text(
        '$description\n'
        'Date: ${formatDate(expenseDate(expense))}'
        '${month?.toString().trim().isNotEmpty == true ? ' • Month: $month' : ''}'
        '${paidBy?.toString().trim().isNotEmpty == true ? '\nPaid by: $paidBy' : ''}',
      ),
      isThreeLine: true,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatAmount(amount),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: bill ? Colors.orange : Colors.red,
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: bill ? 'Print bill voucher' : 'Print expense voucher',
            icon: const Icon(Icons.print, color: Colors.indigo),
            onPressed: () => printExpenseVoucher(expense),
          ),
        ],
      ),
    );
  }

  Widget buildExpenseList({
    required List<Map<String, dynamic>> items,
    required String emptyText,
    required VoidCallback onAdd,
    required String buttonText,
    required IconData buttonIcon,
  }) {
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: ElevatedButton.icon(
            onPressed: onAdd,
            icon: Icon(buttonIcon),
            label: Text(buttonText),
          ),
        ),
        const SizedBox(height: 15),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Text(
                    emptyText,
                    style: const TextStyle(color: Colors.grey, fontSize: 17),
                  ),
                )
              : Card(
                  child: ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (context, index) {
                      return const Divider(height: 1);
                    },
                    itemBuilder: (context, index) {
                      return expenseTile(items[index]);
                    },
                  ),
                ),
        ),
      ],
    );
  }

  IconData transactionIcon(String type) {
    switch (type) {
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

  Color transactionColor(String type) {
    switch (type) {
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

  String transactionTitle(String type) {
    switch (type) {
      case 'PROFIT_RECEIVED':
        return 'Profit Received';
      case 'SALARY_PAID':
        return 'Salary Paid';
      case 'EXPENSE_PAID':
        return 'Expense Paid';
      default:
        return type.replaceAll('_', ' ');
    }
  }

  List<Map<String, dynamic>> get filteredTransactions {
    if (historyFilter == 'ALL') {
      return headTransactions;
    }

    return headTransactions.where((Map<String, dynamic> transaction) {
      return transaction['transaction_type']?.toString() == historyFilter;
    }).toList();
  }

  Widget buildHistoryTab() {
    final transactions = filteredTransactions;

    return Column(
      children: [
        Row(
          children: [
            const Text('Show:', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(width: 12),
            DropdownButton<String>(
              value: historyFilter,
              items: const [
                DropdownMenuItem(
                  value: 'ALL',
                  child: Text('All Administration Fund Transactions'),
                ),
                DropdownMenuItem(
                  value: 'PROFIT_RECEIVED',
                  child: Text('Profit Received'),
                ),
                DropdownMenuItem(
                  value: 'SALARY_PAID',
                  child: Text('Salary Payments'),
                ),
                DropdownMenuItem(
                  value: 'EXPENSE_PAID',
                  child: Text('Bills & Expenses'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    historyFilter = value;
                  });
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 15),
        Expanded(
          child: transactions.isEmpty
              ? const Center(
                  child: Text(
                    'No Administration Fund transactions found',
                    style: TextStyle(color: Colors.grey, fontSize: 17),
                  ),
                )
              : Card(
                  child: ListView.separated(
                    itemCount: transactions.length,
                    separatorBuilder: (context, index) {
                      return const Divider(height: 1);
                    },
                    itemBuilder: (context, index) {
                      final transaction = transactions[index];
                      final type =
                          transaction['transaction_type']?.toString() ??
                          'TRANSACTION';
                      final amount = numberValue(transaction['amount']);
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
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${description == null || description.isEmpty ? 'No description' : description}\n'
                          '${formatDateTime(transaction['transaction_date'])}',
                        ),
                        isThreeLine: true,
                        trailing: Text(
                          '${type == 'PROFIT_RECEIVED' ? '+' : '-'}'
                          '${formatAmount(amount)}',
                          style: TextStyle(
                            color: transactionColor(type),
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!SessionManager.canAccessAdministrationFund) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              const Text(
                'Permission denied',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Only administrators and managers can access the Administration Fund.',
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back),
                label: const Text('GO BACK'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(25),
        child: isLoading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: widget.onBack,
                          icon: const Icon(Icons.arrow_back),
                          tooltip: 'Back to Dashboard',
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Administration Fund Management',
                                style: TextStyle(
                                  fontSize: 30,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SizedBox(height: 5),
                              Text(
                                'Manage bills, administrative expenses, and the Administration Fund ledger',
                                style: TextStyle(color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: loadData,
                          icon: const Icon(Icons.refresh),
                          label: const Text('REFRESH'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Wrap(
                      spacing: 15,
                      runSpacing: 15,
                      children: [
                        summaryCard(
                          title: 'Initial Administration Fund',
                          value: formatAmount(initialHeadFund),
                          icon: Icons.account_balance_wallet,
                          color: Colors.indigo,
                        ),
                        summaryCard(
                          title: 'Current Administration Fund',
                          value: formatAmount(currentHeadFund),
                          icon: Icons.savings,
                          color: Colors.green,
                        ),
                        summaryCard(
                          title: 'Profit Received',
                          value: formatAmount(totalProfitReceived),
                          icon: Icons.trending_up,
                          color: Colors.teal,
                        ),
                        summaryCard(
                          title: 'Salaries Paid',
                          value: formatAmount(totalSalaryPaid),
                          icon: Icons.badge,
                          color: Colors.purple,
                        ),
                        summaryCard(
                          title: 'Bills Paid',
                          value: formatAmount(totalBillsPaid),
                          icon: Icons.receipt_long,
                          color: Colors.orange,
                        ),
                        summaryCard(
                          title: 'Other Expenses',
                          value: formatAmount(totalOtherExpenses),
                          icon: Icons.shopping_bag,
                          color: Colors.red,
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    TabBar(
                      controller: tabController,
                      tabs: const [
                        Tab(icon: Icon(Icons.receipt_long), text: 'BILLS'),
                        Tab(
                          icon: Icon(Icons.shopping_bag),
                          text: 'OTHER EXPENSES',
                        ),
                        Tab(
                          icon: Icon(Icons.history),
                          text: 'ADMINISTRATION FUND HISTORY',
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 650,
                      child: TabBarView(
                        controller: tabController,
                        children: [
                          buildExpenseList(
                            items: billExpenses,
                            emptyText: 'No bill payments recorded',
                            onAdd: showAddBillDialog,
                            buttonText: 'RECORD BILL',
                            buttonIcon: Icons.receipt_long,
                          ),
                          buildExpenseList(
                            items: otherExpenses,
                            emptyText: 'No other expenses recorded',
                            onAdd: showAddExpenseDialog,
                            buttonText: 'ADD EXPENSE',
                            buttonIcon: Icons.add_card,
                          ),
                          buildHistoryTab(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
      ),
    );
  }
}
