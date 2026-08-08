import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../database/database_helper.dart';
import '../services/session_manager.dart';

class EmployeesScreen extends StatefulWidget {
  final VoidCallback onBack;

  const EmployeesScreen({super.key, required this.onBack});

  @override
  State<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends State<EmployeesScreen>
    with SingleTickerProviderStateMixin {
  final searchController = TextEditingController();

  late final TabController tabController;

  bool isLoading = true;
  List<Map<String, dynamic>> employees = [];
  List<Map<String, dynamic>> salaryPayments = [];

  double initialHeadFund = 0;
  double currentHeadFund = 0;
  double totalSalaryPaid = 0;

  @override
  void initState() {
    super.initState();

    tabController = TabController(length: 2, vsync: this);

    searchController.addListener(() {
      if (mounted) {
        setState(() {});
      }
    });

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

  String currentSalaryMonth() {
    final now = DateTime.now();

    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  Future<void> loadData() async {
    if (mounted) {
      setState(() {
        isLoading = true;
      });
    }

    try {
      final db = await DatabaseHelper.database;

      final employeeResult = await db.query('employees', orderBy: 'id DESC');

      final settings = await db.query('village_settings', limit: 1);

      final salaryResult = await db.query(
        'salary_payments',
        orderBy: 'id DESC',
      );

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

      final employeeNames = <int, String>{};

      for (final employee in employeeResult) {
        final id = (employee['id'] as num?)?.toInt();

        if (id != null) {
          employeeNames[id] = employee['name']?.toString() ?? 'Employee';
        }
      }

      final loadedSalaryPayments = salaryResult.map((payment) {
        final item = Map<String, dynamic>.from(payment);
        final employeeId = (item['employee_id'] as num?)?.toInt();

        item['employee_name'] = employeeNames[employeeId] ?? 'Unknown employee';

        return item;
      }).toList();

      double loadedInitialHeadFund = 0;

      if (settings.isNotEmpty) {
        loadedInitialHeadFund = numberValue(settings.first['head_fund']);
      }

      final headChange = headTransactionResult.isEmpty
          ? 0
          : numberValue(headTransactionResult.first['head_change']);

      final loadedTotalSalaryPaid = loadedSalaryPayments.fold<double>(
        0,
        (total, payment) => total + numberValue(payment['amount']),
      );

      if (!mounted) return;

      setState(() {
        employees = employeeResult
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        salaryPayments = loadedSalaryPayments
            .map((row) => Map<String, dynamic>.from(row))
            .toList();

        initialHeadFund = loadedInitialHeadFund;
        currentHeadFund = loadedInitialHeadFund + headChange;

        if (currentHeadFund < 0) {
          currentHeadFund = 0;
        }

        totalSalaryPaid = loadedTotalSalaryPaid;
        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      showMessage(
        'Unable to load employees and salary information: $error',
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

  Future<void> printSalaryVoucher(Map<String, dynamic> payment) async {
    try {
      final logoBytes = await loadVoucherLogo();
      final printedOn = DateTime.now();
      final id = (payment['id'] ?? 0).toString();
      final name = payment['employee_name']?.toString() ?? 'Employee';
      final month = (payment['payment_month'] ?? payment['salary_month'] ?? '')
          .toString();
      final amount = numberValue(payment['amount']);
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
                          'PFCO SALARY VOUCHER',
                          style: pw.TextStyle(
                            fontSize: 24,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 5),
                        pw.Text('Employee salary payment receipt'),
                      ],
                    ),
                  ),
                  pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: 'PFCO|SALARY|$id|$name|$amount',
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
                  voucherRow('Voucher ID', 'SAL-${id.padLeft(6, '0')}'),
                  voucherRow('Employee', name),
                  voucherRow('Salary Month', month),
                  voucherRow('Amount Paid', formatAmount(amount)),
                  voucherRow(
                    'Payment Date',
                    formatDate(payment['payment_date']),
                  ),
                  voucherRow(
                    'Notes',
                    payment['notes']?.toString().trim().isEmpty == false
                        ? payment['notes'].toString()
                        : 'None',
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
                  pw.Text('Employee Signature: __________________'),
                  pw.Text('Authorized Signature: __________________'),
                ],
              ),
            ],
          ),
        ),
      );
      await Printing.layoutPdf(
        onLayout: (_) async => document.save(),
        name: 'PFCO_Salary_$id.pdf',
      );
      await writeAuditLog(
        action: 'PRINT',
        module: 'Salary Payments',
        recordId: int.tryParse(id),
        description: 'Printed salary voucher SAL-${id.padLeft(6, '0')}.',
      );
    } catch (error) {
      showMessage('Unable to print salary voucher: $error', isError: true);
    }
  }

  Future<void> showAddEmployeeDialog() async {
    if (!SessionManager.canManageEmployees) {
      showMessage(
        'Permission denied: you cannot add employees.',
        isError: true,
      );
      return;
    }

    final nameController = TextEditingController();
    final positionController = TextEditingController();
    final salaryController = TextEditingController();
    final phoneController = TextEditingController();
    final addressController = TextEditingController();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Add Employee'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Employee Name',
                      prefixIcon: Icon(Icons.person),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: positionController,
                    decoration: const InputDecoration(
                      labelText: 'Position / Job',
                      hintText: 'Example: Accountant',
                      prefixIcon: Icon(Icons.work),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: salaryController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Monthly Salary',
                      prefixText: 'Rs. ',
                      prefixIcon: Icon(Icons.money),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Phone',
                      prefixIcon: Icon(Icons.phone),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: addressController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Address',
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
                final name = nameController.text.trim();
                final position = positionController.text.trim();
                final salary = double.tryParse(salaryController.text.trim());

                if (name.isEmpty ||
                    position.isEmpty ||
                    salary == null ||
                    salary <= 0) {
                  showMessage(
                    'Please enter valid employee details',
                    isError: true,
                  );
                  return;
                }

                int? employeeId;

                try {
                  final db = await DatabaseHelper.database;

                  employeeId = await db.insert('employees', {
                    'name': name,
                    'position': position,
                    'monthly_salary': salary,
                    'phone': phoneController.text.trim(),
                    'address': addressController.text.trim(),
                  });
                } catch (error) {
                  showMessage('Unable to add employee: $error', isError: true);
                  return;
                }

                if (!dialogContext.mounted) return;

                Navigator.pop(dialogContext);

                await writeAuditLog(
                  action: 'CREATE',
                  module: 'Employees',
                  recordId: employeeId,
                  description: 'Added employee $name as $position.',
                  newData: {
                    'id': employeeId,
                    'name': name,
                    'position': position,
                    'monthly_salary': salary,
                    'phone': phoneController.text.trim(),
                    'address': addressController.text.trim(),
                  },
                );

                await loadData();

                showMessage('Employee added successfully');
              },
              child: const Text('SAVE'),
            ),
          ],
        );
      },
    );

    nameController.dispose();
    positionController.dispose();
    salaryController.dispose();
    phoneController.dispose();
    addressController.dispose();
  }

  Future<void> showPaySalaryDialog(Map<String, dynamic> employee) async {
    if (!SessionManager.canManageEmployees) {
      showMessage('Permission denied: you cannot pay salaries.', isError: true);
      return;
    }

    final monthlySalary = numberValue(employee['monthly_salary']);

    final amountController = TextEditingController(
      text: monthlySalary.toStringAsFixed(0),
    );

    final monthController = TextEditingController(text: currentSalaryMonth());

    final notesController = TextEditingController();

    DateTime selectedDate = DateTime.now();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('Pay Salary - ${employee['name']}'),
              content: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Colors.green.withOpacity(0.25),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Available Head Fund',
                              style: TextStyle(
                                color: Colors.green.shade700,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              formatAmount(currentHeadFund),
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: amountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Salary Amount',
                          prefixText: 'Rs. ',
                          prefixIcon: Icon(Icons.payments),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 15),
                      TextField(
                        controller: monthController,
                        decoration: const InputDecoration(
                          labelText: 'Salary Month',
                          hintText: 'Example: 2026-07',
                          prefixIcon: Icon(Icons.calendar_month),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 15),
                      InkWell(
                        onTap: () async {
                          final pickedDate = await showDatePicker(
                            context: dialogContext,
                            initialDate: selectedDate,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );

                          if (pickedDate != null) {
                            setDialogState(() {
                              selectedDate = pickedDate;
                            });
                          }
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Payment Date',
                            prefixIcon: Icon(Icons.event),
                            border: OutlineInputBorder(),
                          ),
                          child: Text(
                            formatDate(selectedDate.toIso8601String()),
                          ),
                        ),
                      ),
                      const SizedBox(height: 15),
                      TextField(
                        controller: notesController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Notes',
                          hintText: 'Optional salary payment notes',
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

                    final salaryMonth = monthController.text.trim();

                    if (amount == null || amount <= 0) {
                      showMessage(
                        'Please enter a valid salary amount',
                        isError: true,
                      );
                      return;
                    }

                    if (salaryMonth.isEmpty) {
                      showMessage(
                        'Please enter the salary month',
                        isError: true,
                      );
                      return;
                    }

                    if (amount > currentHeadFund) {
                      showMessage(
                        'Insufficient Head Fund. Available balance is '
                        '${formatAmount(currentHeadFund)}',
                        isError: true,
                      );
                      return;
                    }

                    try {
                      final db = await DatabaseHelper.database;

                      final employeeId = (employee['id'] as num).toInt();

                      final paymentDate = DateTime(
                        selectedDate.year,
                        selectedDate.month,
                        selectedDate.day,
                        DateTime.now().hour,
                        DateTime.now().minute,
                        DateTime.now().second,
                      ).toIso8601String();

                      int? createdSalaryPaymentId;

                      await db.transaction((transaction) async {
                        final salaryPaymentId = await transaction
                            .insert('salary_payments', <String, Object?>{
                              'employee_id': employeeId,
                              'amount': amount,
                              'payment_month': salaryMonth,
                              'payment_date': paymentDate,
                              'notes': notesController.text.trim(),
                            });

                        await transaction
                            .insert('fund_transactions', <String, Object?>{
                              'fund_type': 'HEAD',
                              'transaction_type': 'SALARY_PAID',
                              'amount': amount,
                              'description':
                                  'Salary paid to ${employee['name']} '
                                  'for $salaryMonth',
                              'transaction_date': paymentDate,
                              'reference_id': salaryPaymentId,
                            });

                        createdSalaryPaymentId = salaryPaymentId;
                      });

                      await writeAuditLog(
                        action: 'CREATE',
                        module: 'Salary Payments',
                        recordId: createdSalaryPaymentId,
                        description:
                            'Paid salary of ${formatAmount(amount)} to '
                            '${employee['name']} for $salaryMonth.',
                        newData: {
                          'salary_payment_id': createdSalaryPaymentId,
                          'employee_id': employeeId,
                          'employee_name': employee['name'],
                          'amount': amount,
                          'payment_month': salaryMonth,
                          'payment_date': paymentDate,
                          'notes': notesController.text.trim(),
                        },
                      );
                    } catch (error) {
                      showMessage(
                        'Unable to record salary payment: $error',
                        isError: true,
                      );
                      return;
                    }

                    if (!dialogContext.mounted) return;

                    Navigator.pop(dialogContext);

                    await loadData();

                    showMessage('Salary paid successfully');
                  },
                  icon: const Icon(Icons.payments),
                  label: const Text('PAY SALARY'),
                ),
              ],
            );
          },
        );
      },
    );

    amountController.dispose();
    monthController.dispose();
    notesController.dispose();
  }

  Future<void> showSalaryHistoryForEmployee(
    Map<String, dynamic> employee,
  ) async {
    final employeeId = (employee['id'] as num?)?.toInt();

    final history = salaryPayments.where((Map<String, dynamic> payment) {
      final paymentEmployeeId = (payment['employee_id'] as num?)?.toInt();

      return paymentEmployeeId == employeeId;
    }).toList();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text('${employee['name']} - Salary History'),
          content: SizedBox(
            width: 700,
            height: 450,
            child: history.isEmpty
                ? const Center(child: Text('No salary payments found'))
                : ListView.separated(
                    itemCount: history.length,
                    separatorBuilder: (context, index) {
                      return const Divider(height: 1);
                    },
                    itemBuilder: (context, index) {
                      return salaryPaymentTile(history[index]);
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('CLOSE'),
            ),
          ],
        );
      },
    );
  }

  Future<void> deleteEmployee(Map<String, dynamic> employee) async {
    if (!SessionManager.canManageEmployees) {
      showMessage(
        'Permission denied: you cannot delete employees.',
        isError: true,
      );
      return;
    }

    final employeeId = (employee['id'] as num?)?.toInt();

    final employeePayments = salaryPayments.where((
      Map<String, dynamic> payment,
    ) {
      final paymentEmployeeId = (payment['employee_id'] as num?)?.toInt();

      return paymentEmployeeId == employeeId;
    }).length;

    if (employeePayments > 0) {
      showMessage(
        'This employee has salary payment history and cannot be deleted.',
        isError: true,
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Employee?'),
          content: Text('Are you sure you want to delete ${employee['name']}?'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('DELETE'),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    try {
      final db = await DatabaseHelper.database;

      await db.delete(
        'employees',
        where: 'id = ?',
        whereArgs: [employee['id']],
      );

      await writeAuditLog(
        action: 'DELETE',
        module: 'Employees',
        recordId: employeeId,
        description: 'Deleted employee ${employee['name']}.',
        oldData: Map<String, dynamic>.from(employee),
      );

      await loadData();

      showMessage('Employee deleted successfully');
    } catch (error) {
      showMessage('Unable to delete employee: $error', isError: true);
    }
  }

  List<Map<String, dynamic>> get filteredEmployees {
    final search = searchController.text.trim().toLowerCase();

    if (search.isEmpty) {
      return employees;
    }

    return employees.where((employee) {
      final name = employee['name']?.toString().toLowerCase() ?? '';
      final position = employee['position']?.toString().toLowerCase() ?? '';
      final phone = employee['phone']?.toString().toLowerCase() ?? '';

      return name.contains(search) ||
          position.contains(search) ||
          phone.contains(search);
    }).toList();
  }

  Widget summaryCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Expanded(
      child: Card(
        elevation: 3,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: color.withOpacity(0.15),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(color: Colors.grey, fontSize: 13),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildEmployeesTab() {
    final visibleEmployees = filteredEmployees;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: searchController,
                decoration: const InputDecoration(
                  hintText: 'Search employee by name, position, or phone',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 15),
            ElevatedButton.icon(
              onPressed: showAddEmployeeDialog,
              icon: const Icon(Icons.person_add),
              label: const Text('ADD EMPLOYEE'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Expanded(
          child: visibleEmployees.isEmpty
              ? const Center(
                  child: Text(
                    'No employees found',
                    style: TextStyle(fontSize: 17, color: Colors.grey),
                  ),
                )
              : Card(
                  child: ListView.separated(
                    itemCount: visibleEmployees.length,
                    separatorBuilder: (context, index) {
                      return const Divider(height: 1);
                    },
                    itemBuilder: (context, index) {
                      final employee = visibleEmployees[index];
                      final salary = numberValue(employee['monthly_salary']);

                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.person),
                          ),
                          title: Text(
                            employee['name']?.toString() ?? 'Employee',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            'Position: ${employee['position'] ?? 'Not provided'}\n'
                            'Monthly Salary: ${formatAmount(salary)}\n'
                            'Phone: ${employee['phone']?.toString().trim().isNotEmpty == true ? employee['phone'] : 'Not provided'}',
                          ),
                          isThreeLine: true,
                          trailing: Wrap(
                            spacing: 4,
                            children: [
                              IconButton(
                                tooltip: 'Salary history',
                                icon: const Icon(
                                  Icons.history,
                                  color: Colors.blue,
                                ),
                                onPressed: () {
                                  showSalaryHistoryForEmployee(employee);
                                },
                              ),
                              ElevatedButton.icon(
                                onPressed: () {
                                  showPaySalaryDialog(employee);
                                },
                                icon: const Icon(Icons.payments, size: 18),
                                label: const Text('PAY SALARY'),
                              ),
                              IconButton(
                                tooltip: 'Delete employee',
                                icon: const Icon(
                                  Icons.delete,
                                  color: Colors.red,
                                ),
                                onPressed: () {
                                  deleteEmployee(employee);
                                },
                              ),
                            ],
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

  Widget salaryPaymentTile(Map<String, dynamic> payment) {
    final amount = numberValue(payment['amount']);

    final month =
        payment['salary_month'] ??
        payment['payment_month'] ??
        payment['month'] ??
        'Not specified';

    final date =
        payment['payment_date'] ?? payment['date'] ?? payment['created_at'];

    final notes = payment['notes'] ?? payment['description'];

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: Colors.purple.withOpacity(0.15),
        child: const Icon(Icons.payments, color: Colors.purple),
      ),
      title: Text(
        payment['employee_name']?.toString() ?? 'Employee',
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Text(
        'Salary month: $month\n'
        'Payment date: ${formatDate(date)}'
        '${notes?.toString().trim().isNotEmpty == true ? '\nNotes: $notes' : ''}',
      ),
      isThreeLine: true,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatAmount(amount),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.purple,
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Print salary voucher',
            icon: const Icon(Icons.print, color: Colors.indigo),
            onPressed: () => printSalaryVoucher(payment),
          ),
        ],
      ),
    );
  }

  Widget buildSalaryHistoryTab() {
    if (salaryPayments.isEmpty) {
      return const Center(
        child: Text(
          'No salary payments recorded',
          style: TextStyle(fontSize: 17, color: Colors.grey),
        ),
      );
    }

    return Card(
      child: ListView.separated(
        itemCount: salaryPayments.length,
        separatorBuilder: (context, index) {
          return const Divider(height: 1);
        },
        itemBuilder: (context, index) {
          return salaryPaymentTile(salaryPayments[index]);
        },
      ),
    );
  }

  @override
  void dispose() {
    tabController.dispose();
    searchController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!SessionManager.canAccessEmployees) {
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
                'Only administrators and managers can access Employees.',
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
            : Column(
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
                              'Employees & Salaries',
                              style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 5),
                            Text(
                              'Manage employees and salary payments from the Head Fund',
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
                  Row(
                    children: [
                      summaryCard(
                        title: 'Current Head Fund',
                        value: formatAmount(currentHeadFund),
                        icon: Icons.account_balance_wallet,
                        color: Colors.green,
                      ),
                      const SizedBox(width: 15),
                      summaryCard(
                        title: 'Total Salary Paid',
                        value: formatAmount(totalSalaryPaid),
                        icon: Icons.payments,
                        color: Colors.purple,
                      ),
                      const SizedBox(width: 15),
                      summaryCard(
                        title: 'Total Employees',
                        value: employees.length.toString(),
                        icon: Icons.people,
                        color: Colors.indigo,
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  TabBar(
                    controller: tabController,
                    tabs: const [
                      Tab(icon: Icon(Icons.people), text: 'EMPLOYEES'),
                      Tab(icon: Icon(Icons.history), text: 'SALARY HISTORY'),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Expanded(
                    child: TabBarView(
                      controller: tabController,
                      children: [buildEmployeesTab(), buildSalaryHistoryTab()],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
