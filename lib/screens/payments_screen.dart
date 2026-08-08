import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../database/database_helper.dart';
import '../services/session_manager.dart';

class PaymentsScreen extends StatefulWidget {
  final VoidCallback onBack;

  const PaymentsScreen({super.key, required this.onBack});

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  List<Map<String, dynamic>> loans = [];

  List<Map<String, dynamic>> allLoans = [];

  List<Map<String, dynamic>> filteredLoans = [];

  List<Map<String, dynamic>> overdueInstallments = [];

  final searchController = TextEditingController();

  double availableFund = 0;

  @override
  void initState() {
    super.initState();

    searchController.addListener(filterLoans);

    loadLoans();
  }

  // ============================================================
  // LOAD ACTIVE LOANS AND OVERDUE PAYMENTS
  // ============================================================

  Future<void> loadLoans() async {
    final db = await DatabaseHelper.database;

    final result = await db.rawQuery('''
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
      WHERE loans.status = 'Active'
      ORDER BY loans.id DESC
    ''');

    final settings = await db.query('village_settings', limit: 1);

    double initialFund = 0;

    if (settings.isNotEmpty) {
      initialFund = (settings.first['initial_fund'] as num).toDouble();
    }

    final outstandingPrincipalResult = await db.rawQuery('''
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
        (outstandingPrincipalResult.first['outstanding_principal'] as num)
            .toDouble();

    final fund = initialFund - outstandingPrincipal;

    final today = DateTime.now();

    final overdueResult = await db.rawQuery('''
      SELECT
        installments.id AS installment_id,
        installments.loan_id,
        installments.installment_number,
        installments.amount,
        installments.paid_amount,
        installments.due_date,
        installments.status,

        loans.loan_amount,
        loans.expected_profit,
        loans.principal_paid,
        loans.profit_paid,
        loans.total_paid,
        loans.remaining_amount,
        loans.loan_date,
        loans.status AS loan_status,

        loans.guarantor_name,
        loans.guarantor_cnic,
        loans.guarantor_phone,
        loans.guarantor_address,

        borrowers.id AS borrower_id,
        borrowers.name,
        borrowers.father_husband_name,
        borrowers.cnic,
        borrowers.phone,
        borrowers.address

      FROM installments

      JOIN loans
      ON installments.loan_id = loans.id

      JOIN borrowers
      ON loans.borrower_id = borrowers.id

      WHERE loans.status = 'Active'
      AND installments.status != 'Paid'
    ''');

    final List<Map<String, dynamic>> overdueList = [];

    for (final installment in overdueResult) {
      final dueDate = DateTime.parse(installment['due_date'] as String);

      final paidAmount = (installment['paid_amount'] as num).toDouble();

      final amount = (installment['amount'] as num).toDouble();

      final remaining = amount - paidAmount;

      final dueDateOnly = DateTime(dueDate.year, dueDate.month, dueDate.day);

      final todayOnly = DateTime(today.year, today.month, today.day);

      if (dueDateOnly.isBefore(todayOnly) && remaining > 0) {
        overdueList.add({
          ...installment,

          'remaining': remaining,

          'loan': {
            'id': installment['loan_id'],
            'name': installment['name'],
            'cnic': installment['cnic'],
            'phone': installment['phone'],
            'address': installment['address'],
            'loan_amount': installment['loan_amount'],
            'total_paid': installment['total_paid'],
            'remaining_amount': installment['remaining_amount'],
          },

          'installment': {
            'id': installment['installment_id'],
            'loan_id': installment['loan_id'],
            'installment_number': installment['installment_number'],
            'amount': installment['amount'],
            'paid_amount': installment['paid_amount'],
            'due_date': installment['due_date'],
            'status': installment['status'],
          },
        });
      }
    }

    if (!mounted) return;

    setState(() {
      loans = result;

      allLoans = result;

      filteredLoans = result;

      overdueInstallments = overdueList;

      availableFund = fund < 0 ? 0 : fund;
    });
  }

  // ============================================================
  // SEARCH
  // ============================================================

  void filterLoans() {
    final searchText = searchController.text.trim().toLowerCase();

    setState(() {
      if (searchText.isEmpty) {
        filteredLoans = allLoans;
      } else {
        filteredLoans = allLoans.where((loan) {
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

  String formatAmount(double amount) {
    return 'Rs. ${amount.toStringAsFixed(0)}';
  }

  double numberValue(Object? value) {
    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  String formatDate(Object? value) {
    if (value == null || value.toString().trim().isEmpty) {
      return 'Not provided';
    }

    try {
      final date = DateTime.parse(value.toString());
      return '${date.day}/${date.month}/${date.year}';
    } catch (_) {
      return value.toString();
    }
  }

  void showMessage(String message, {bool isError = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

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

  Future<void> copyText(String value, String label) async {
    if (value.trim().isEmpty || value == 'Not provided') {
      showMessage('$label is not available', isError: true);
      return;
    }

    await Clipboard.setData(ClipboardData(text: value));
    showMessage('$label copied successfully');
  }

  Widget detailRow(String label, Object? value, {bool copyable = false}) {
    final displayValue = value == null || value.toString().trim().isEmpty
        ? 'Not provided'
        : value.toString();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 170,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(child: SelectableText(displayValue)),
          if (copyable)
            IconButton(
              tooltip: 'Copy $label',
              onPressed: () => copyText(displayValue, label),
              icon: const Icon(Icons.copy, size: 19),
            ),
        ],
      ),
    );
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
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/${date.year} '
        '$hour:$minute $period';
  }

  Future<void> printPaymentVoucher(Map<String, dynamic> data) async {
    try {
      final logoBytes = await loadVoucherLogo();
      final printedOn = DateTime.now();
      final paymentId = (data['payment_id'] ?? 0).toString();
      final document = pw.Document();
      final qrData =
          'PFCO|PAYMENT|$paymentId|LOAN:${data['loan_id']}|AMOUNT:${data['payment_amount']}';

      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(30),
          build: (context) => pw.Column(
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
                          'PFCO PAYMENT RECEIPT',
                          style: pw.TextStyle(
                            fontSize: 24,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 5),
                        pw.Text('Installment payment voucher'),
                      ],
                    ),
                  ),
                  pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: qrData,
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
                  _paymentVoucherRow(
                    'Payment ID',
                    'PAY-${paymentId.padLeft(6, '0')}',
                  ),
                  _paymentVoucherRow(
                    'Loan ID',
                    'PFCO-${data['loan_id'].toString().padLeft(6, '0')}',
                  ),
                  _paymentVoucherRow(
                    'Borrower',
                    data['borrower_name']?.toString() ?? '',
                  ),
                  _paymentVoucherRow(
                    'Installment No.',
                    data['installment_number']?.toString() ?? '',
                  ),
                  _paymentVoucherRow(
                    'Payment Amount',
                    formatAmount(numberValue(data['payment_amount'])),
                  ),
                  _paymentVoucherRow(
                    'Principal Portion',
                    formatAmount(numberValue(data['principal_amount'])),
                  ),
                  _paymentVoucherRow(
                    'Profit Portion',
                    formatAmount(numberValue(data['profit_amount'])),
                  ),
                  _paymentVoucherRow(
                    'Remaining Loan Balance',
                    formatAmount(numberValue(data['new_loan_remaining'])),
                  ),
                  _paymentVoucherRow(
                    'Payment Date',
                    formatDate(data['payment_date']),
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
                  pw.Text('Payer Signature: __________________'),
                  pw.Text('Authorized Signature: __________________'),
                ],
              ),
            ],
          ),
        ),
      );

      await Printing.layoutPdf(
        onLayout: (_) async => document.save(),
        name: 'PFCO_Payment_$paymentId.pdf',
      );
      await writeAuditLog(
        action: 'PRINT',
        module: 'Payments',
        recordId: int.tryParse(paymentId),
        description:
            'Printed payment voucher PAY-${paymentId.padLeft(6, '0')}.',
      );
    } catch (error) {
      showMessage('Unable to print payment voucher: $error', isError: true);
    }
  }

  pw.TableRow _paymentVoucherRow(String label, String value) {
    return pw.TableRow(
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
  }

  // ============================================================
  // SHOW INSTALLMENTS
  // ============================================================

  Future<void> showInstallments(Map<String, dynamic> loan) async {
    final db = await DatabaseHelper.database;

    final installments = await db.query(
      'installments',

      where: 'loan_id = ?',

      whereArgs: [loan['id']],

      orderBy: 'installment_number ASC',
    );

    if (!mounted) return;

    showDialog(
      context: context,

      builder: (dialogContext) {
        return AlertDialog(
          title: Text('${loan['name']} - Installments'),

          content: SizedBox(
            width: 650,

            height: 450,

            child: installments.isEmpty
                ? const Center(child: Text('No installments found'))
                : ListView.builder(
                    itemCount: installments.length,

                    itemBuilder: (context, index) {
                      final installment = installments[index];

                      final amount = (installment['amount'] as num).toDouble();

                      final paidAmount = (installment['paid_amount'] as num)
                          .toDouble();

                      final remaining = amount - paidAmount;

                      final dueDate = DateTime.parse(
                        installment['due_date'] as String,
                      );

                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            child: Text('${installment['installment_number']}'),
                          ),

                          title: Text(
                            'Installment '
                            '${installment['installment_number']}',

                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),

                          subtitle: Text(
                            'Amount: '
                            '${formatAmount(amount)}\n'
                            'Paid: '
                            '${formatAmount(paidAmount)}\n'
                            'Remaining: '
                            '${formatAmount(remaining)}\n'
                            'Due: '
                            '${dueDate.day}/'
                            '${dueDate.month}/'
                            '${dueDate.year}',
                          ),

                          isThreeLine: true,

                          trailing: ElevatedButton(
                            onPressed: remaining <= 0
                                ? null
                                : () {
                                    Navigator.pop(dialogContext);

                                    showPaymentDialog(loan, installment);
                                  },

                            child: Text(remaining <= 0 ? 'PAID' : 'PAY'),
                          ),
                        ),
                      );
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

  // ============================================================
  // PAYMENT DIALOG
  // ============================================================

  Future<void> showPaymentDialog(
    Map<String, dynamic> loan,

    Map<String, dynamic> installment,
  ) async {
    if (!SessionManager.canRecordPayments) {
      showMessage(
        'Permission denied: you cannot record payments.',
        isError: true,
      );
      return;
    }

    final paymentController = TextEditingController();

    final installmentAmount = (installment['amount'] as num).toDouble();

    final alreadyPaid = (installment['paid_amount'] as num).toDouble();

    final remainingInstallment = installmentAmount - alreadyPaid;

    await showDialog(
      context: context,

      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Record Installment Payment'),

          content: SizedBox(
            width: 450,

            child: Column(
              mainAxisSize: MainAxisSize.min,

              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Text(
                  'Borrower: ${loan['name']}',

                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 10),

                Text('CNIC: ${loan['cnic'] ?? 'Not provided'}'),

                const SizedBox(height: 5),

                Text('Phone: ${loan['phone'] ?? 'Not provided'}'),

                const SizedBox(height: 10),

                Text(
                  'Installment: '
                  '${installment['installment_number']}',
                ),

                const SizedBox(height: 10),

                Text(
                  'Remaining: '
                  '${formatAmount(remainingInstallment)}',
                ),

                const SizedBox(height: 20),

                TextField(
                  controller: paymentController,

                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),

                  decoration: const InputDecoration(
                    labelText: 'Payment Amount',

                    prefixText: 'Rs. ',

                    border: OutlineInputBorder(),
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
                final payment = double.tryParse(paymentController.text.trim());

                if (payment == null || payment <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Enter a valid payment amount'),
                    ),
                  );

                  return;
                }

                if (payment > remainingInstallment) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Payment cannot be greater '
                        'than the installment remaining amount',
                      ),
                    ),
                  );

                  return;
                }

                final db = await DatabaseHelper.database;

                int? createdPaymentId;
                Map<String, dynamic>? paymentAuditData;

                try {
                  await db.transaction((transaction) async {
                    final latestLoanResult = await transaction.query(
                      'loans',
                      where: 'id = ?',
                      whereArgs: [loan['id']],
                      limit: 1,
                    );

                    final latestInstallmentResult = await transaction.query(
                      'installments',
                      where: 'id = ?',
                      whereArgs: [installment['id']],
                      limit: 1,
                    );

                    if (latestLoanResult.isEmpty ||
                        latestInstallmentResult.isEmpty) {
                      throw Exception('Loan or installment was not found');
                    }

                    final latestLoan = latestLoanResult.first;
                    final latestInstallment = latestInstallmentResult.first;

                    final latestInstallmentAmount = numberValue(
                      latestInstallment['amount'],
                    );

                    final latestInstallmentPaid = numberValue(
                      latestInstallment['paid_amount'],
                    );

                    final latestInstallmentRemaining =
                        latestInstallmentAmount - latestInstallmentPaid;

                    if (payment > latestInstallmentRemaining + 0.01) {
                      throw Exception(
                        'Installment balance changed. Please try again.',
                      );
                    }

                    final principal = numberValue(latestLoan['loan_amount']);

                    final expectedProfit = numberValue(
                      latestLoan['expected_profit'],
                    );

                    final oldPrincipalPaid = numberValue(
                      latestLoan['principal_paid'],
                    );

                    final oldProfitPaid = numberValue(
                      latestLoan['profit_paid'],
                    );

                    final oldTotalPaid = numberValue(latestLoan['total_paid']);

                    // Recover outstanding principal first.
                    // Any remaining part of this payment becomes profit.
                    final outstandingPrincipal = (principal - oldPrincipalPaid)
                        .clamp(0, double.infinity)
                        .toDouble();

                    final principalPart = payment > outstandingPrincipal
                        ? outstandingPrincipal
                        : payment;

                    final profitPart = payment - principalPart;

                    final outstandingProfit = (expectedProfit - oldProfitPaid)
                        .clamp(0, double.infinity)
                        .toDouble();

                    if (profitPart > outstandingProfit + 0.01) {
                      throw Exception(
                        'Payment exceeds the remaining loan balance.',
                      );
                    }

                    final newInstallmentPaid = latestInstallmentPaid + payment;

                    final newInstallmentStatus =
                        newInstallmentPaid >= latestInstallmentAmount - 0.01
                        ? 'Paid'
                        : 'Partially Paid';

                    await transaction.update(
                      'installments',
                      {
                        'paid_amount': newInstallmentPaid,
                        'status': newInstallmentStatus,
                      },
                      where: 'id = ?',
                      whereArgs: [latestInstallment['id']],
                    );

                    final newPrincipalPaid = oldPrincipalPaid + principalPart;

                    final newProfitPaid = oldProfitPaid + profitPart;

                    final newTotalPaid = oldTotalPaid + payment;

                    final totalRecoverable = principal + expectedProfit;

                    final newRemaining = totalRecoverable - newTotalPaid;

                    await transaction.update(
                      'loans',
                      {
                        'principal_paid': newPrincipalPaid,
                        'profit_paid': newProfitPaid,
                        'total_paid': newTotalPaid,
                        'remaining_amount': newRemaining < 0
                            ? 0.0
                            : newRemaining,
                        'status': newRemaining <= 0.01 ? 'Paid' : 'Active',
                      },
                      where: 'id = ?',
                      whereArgs: [latestLoan['id']],
                    );

                    final paymentDate = DateTime.now().toIso8601String();

                    final paymentId = await transaction.insert('payments', {
                      'loan_id': latestLoan['id'],
                      'amount': payment,
                      'principal_amount': principalPart,
                      'profit_amount': profitPart,
                      'payment_date': paymentDate,
                      'notes':
                          'Payment for installment '
                          '${latestInstallment['installment_number']}',
                    });

                    createdPaymentId = paymentId;
                    paymentAuditData = {
                      'payment_id': paymentId,
                      'loan_id': latestLoan['id'],
                      'borrower_name': loan['name'],
                      'installment_id': latestInstallment['id'],
                      'installment_number':
                          latestInstallment['installment_number'],
                      'payment_amount': payment,
                      'principal_amount': principalPart,
                      'profit_amount': profitPart,
                      'old_installment_paid': latestInstallmentPaid,
                      'new_installment_paid': newInstallmentPaid,
                      'old_loan_total_paid': oldTotalPaid,
                      'new_loan_total_paid': newTotalPaid,
                      'new_loan_remaining': newRemaining < 0
                          ? 0.0
                          : newRemaining,
                      'payment_date': paymentDate,
                    };

                    if (principalPart > 0.01) {
                      await transaction.insert('fund_transactions', {
                        'fund_type': 'FARMER',
                        'transaction_type': 'PRINCIPAL_RETURNED',
                        'amount': principalPart,
                        'description':
                            'Principal received from '
                            '${loan['name']} for installment '
                            '${latestInstallment['installment_number']}',
                        'transaction_date': paymentDate,
                        'reference_id': paymentId,
                      });
                    }

                    if (profitPart > 0.01) {
                      await transaction.insert('fund_transactions', {
                        'fund_type': 'HEAD',
                        'transaction_type': 'PROFIT_RECEIVED',
                        'amount': profitPart,
                        'description':
                            'Profit received from '
                            '${loan['name']} for installment '
                            '${latestInstallment['installment_number']}',
                        'transaction_date': paymentDate,
                        'reference_id': paymentId,
                      });
                    }
                  });
                } catch (error) {
                  showMessage(
                    'Unable to record payment: $error',
                    isError: true,
                  );
                  return;
                }

                if (!dialogContext.mounted) {
                  return;
                }

                Navigator.pop(dialogContext);

                await writeAuditLog(
                  action: 'CREATE',
                  module: 'Payments',
                  recordId: createdPaymentId,
                  description:
                      'Recorded payment of ${formatAmount(payment)} from '
                      '${loan['name']} for installment '
                      '${installment['installment_number']}.',
                  newData: paymentAuditData,
                );

                await loadLoans();

                if (!mounted) return;

                await showDialog<void>(
                  context: context,
                  barrierDismissible: false,
                  builder: (successDialogContext) {
                    return AlertDialog(
                      title: const Row(
                        children: [
                          Icon(Icons.check_circle, color: Colors.green),
                          SizedBox(width: 10),
                          Text('Payment Recorded'),
                        ],
                      ),
                      content: Text(
                        'Payment of ${formatAmount(payment)} was recorded successfully.\n\n'
                        'You can now print the payment voucher.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () {
                            Navigator.pop(successDialogContext);
                          },
                          child: const Text('CLOSE'),
                        ),
                        ElevatedButton.icon(
                          onPressed: paymentAuditData == null
                              ? null
                              : () async {
                                  Navigator.pop(successDialogContext);
                                  await printPaymentVoucher(paymentAuditData!);
                                },
                          icon: const Icon(Icons.print),
                          label: const Text('PRINT VOUCHER'),
                        ),
                      ],
                    );
                  },
                );
              },

              child: const Text('RECORD PAYMENT'),
            ),
          ],
        );
      },
    );

    paymentController.dispose();
  }

  // ============================================================
  // BORROWER DETAILS
  // ============================================================

  void showBorrowerDetails(Map<String, dynamic> overdue) {
    final loanAmount = numberValue(overdue['loan_amount']);
    final expectedProfit = numberValue(overdue['expected_profit']);
    final principalPaid = numberValue(overdue['principal_paid']);
    final profitPaid = numberValue(overdue['profit_paid']);
    final totalPaid = numberValue(overdue['total_paid']);
    final loanRemaining = numberValue(overdue['remaining_amount']);

    final installmentAmount = numberValue(overdue['amount']);
    final installmentPaid = numberValue(overdue['paid_amount']);
    final installmentRemaining = numberValue(overdue['remaining']);

    final dueDate = DateTime.parse(overdue['due_date'] as String);
    final today = DateTime.now();

    final daysOverdue = DateTime(
      today.year,
      today.month,
      today.day,
    ).difference(DateTime(dueDate.year, dueDate.month, dueDate.day)).inDays;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text('${overdue['name']} - Complete Details'),
          content: SizedBox(
            width: 700,
            height: 650,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'BORROWER DETAILS',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  const SizedBox(height: 15),
                  detailRow('Name', overdue['name']),
                  detailRow(
                    'Father/Husband Name',
                    overdue['father_husband_name'],
                  ),
                  detailRow('Borrower CNIC', overdue['cnic'], copyable: true),
                  detailRow('Phone', overdue['phone']),
                  detailRow('Address', overdue['address']),

                  const Divider(height: 30),

                  const Text(
                    'GUARANTOR DETAILS',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  const SizedBox(height: 15),
                  detailRow('Guarantor Name', overdue['guarantor_name']),
                  detailRow(
                    'Guarantor CNIC',
                    overdue['guarantor_cnic'],
                    copyable: true,
                  ),
                  detailRow('Guarantor Phone', overdue['guarantor_phone']),
                  detailRow('Guarantor Address', overdue['guarantor_address']),

                  const Divider(height: 30),

                  const Text(
                    'LOAN DETAILS',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  const SizedBox(height: 15),
                  detailRow('Loan ID', overdue['loan_id']),
                  detailRow('Loan Date', formatDate(overdue['loan_date'])),
                  detailRow('Principal Amount', formatAmount(loanAmount)),
                  detailRow('Expected Profit', formatAmount(expectedProfit)),
                  detailRow(
                    'Total Recoverable',
                    formatAmount(loanAmount + expectedProfit),
                  ),
                  detailRow('Principal Paid', formatAmount(principalPaid)),
                  detailRow('Profit Paid', formatAmount(profitPaid)),
                  detailRow('Total Paid', formatAmount(totalPaid)),
                  detailRow('Loan Remaining', formatAmount(loanRemaining)),
                  detailRow('Loan Status', overdue['loan_status'] ?? 'Active'),

                  const Divider(height: 30),

                  const Text(
                    'OVERDUE INSTALLMENT DETAILS',
                    style: TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 15),
                  detailRow(
                    'Installment Number',
                    overdue['installment_number'],
                  ),
                  detailRow(
                    'Installment Amount',
                    formatAmount(installmentAmount),
                  ),
                  detailRow('Installment Paid', formatAmount(installmentPaid)),
                  detailRow(
                    'Installment Remaining',
                    formatAmount(installmentRemaining),
                  ),
                  detailRow('Due Date', formatDate(overdue['due_date'])),
                  detailRow('Days Overdue', daysOverdue),
                  detailRow('Installment Status', overdue['status']),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('CLOSE'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext);

                showPaymentDialog(
                  overdue['loan'] as Map<String, dynamic>,
                  overdue['installment'] as Map<String, dynamic>,
                );
              },
              child: const Text('PAY NOW'),
            ),
          ],
        );
      },
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(25),

        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              // HEADER
              Row(
                children: [
                  IconButton(
                    onPressed: widget.onBack,

                    icon: const Icon(Icons.arrow_back),

                    tooltip: 'Back to Dashboard',
                  ),

                  const SizedBox(width: 10),

                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [
                      Text(
                        'Payments',

                        style: TextStyle(
                          fontSize: 30,

                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      SizedBox(height: 8),

                      Text(
                        'Record payments against '
                        'individual installments',

                        style: TextStyle(color: Colors.grey, fontSize: 16),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 25),

              // FUND AVAILABLE
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),

                  child: Row(
                    children: [
                      const Icon(
                        Icons.account_balance,

                        size: 35,

                        color: Colors.indigo,
                      ),

                      const SizedBox(width: 15),

                      const Text(
                        'Fund Available: ',

                        style: TextStyle(
                          fontSize: 18,

                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      Text(
                        formatAmount(availableFund),

                        style: const TextStyle(
                          fontSize: 18,

                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 25),

              // SEARCH
              TextField(
                controller: searchController,

                decoration: InputDecoration(
                  hintText: 'Search borrower by name, CNIC, or phone',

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

              const SizedBox(height: 25),

              // OVERDUE PAYMENTS
              if (overdueInstallments.isNotEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),

                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,

                      children: [
                        Text(
                          '⚠ OVERDUE PAYMENTS '
                          '(${overdueInstallments.length})',

                          style: const TextStyle(
                            color: Colors.red,

                            fontSize: 20,

                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 15),

                        ListView.builder(
                          shrinkWrap: true,

                          physics: const NeverScrollableScrollPhysics(),

                          itemCount: overdueInstallments.length,

                          itemBuilder: (context, index) {
                            final overdue = overdueInstallments[index];

                            final remaining = (overdue['remaining'] as num)
                                .toDouble();

                            final dueDate = DateTime.parse(
                              overdue['due_date'] as String,
                            );

                            final today = DateTime.now();

                            final dueDateOnly = DateTime(
                              dueDate.year,
                              dueDate.month,
                              dueDate.day,
                            );

                            final todayOnly = DateTime(
                              today.year,
                              today.month,
                              today.day,
                            );

                            final daysOverdue = todayOnly
                                .difference(dueDateOnly)
                                .inDays;

                            return Card(
                              color: Colors.red.shade50,

                              child: ListTile(
                                leading: const CircleAvatar(
                                  child: Icon(Icons.warning),
                                ),

                                title: Text(
                                  overdue['name'] as String,

                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),

                                subtitle: Text(
                                  'Installment: '
                                  '${overdue['installment_number']}\n'
                                  'Remaining: '
                                  '${formatAmount(remaining)}\n'
                                  'Due: '
                                  '${dueDate.day}/'
                                  '${dueDate.month}/'
                                  '${dueDate.year} | '
                                  '$daysOverdue days overdue',
                                ),

                                isThreeLine: true,

                                onTap: () {
                                  showBorrowerDetails(overdue);
                                },

                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,

                                  children: [
                                    OutlinedButton(
                                      onPressed: () {
                                        showBorrowerDetails(overdue);
                                      },

                                      child: const Text('DETAILS'),
                                    ),

                                    const SizedBox(width: 8),

                                    ElevatedButton(
                                      onPressed:
                                          SessionManager.canRecordPayments
                                          ? () {
                                              showPaymentDialog(
                                                overdue['loan'],
                                                overdue['installment'],
                                              );
                                            }
                                          : null,

                                      child: const Text('PAY NOW'),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),

              const SizedBox(height: 30),

              // ACTIVE LOANS
              const Text(
                'Active Loans',

                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 15),

              filteredLoans.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(30),

                        child: Text(
                          'No active loans available',

                          style: TextStyle(fontSize: 18, color: Colors.grey),
                        ),
                      ),
                    )
                  : Card(
                      child: ListView.builder(
                        shrinkWrap: true,

                        physics: const NeverScrollableScrollPhysics(),

                        itemCount: filteredLoans.length,

                        itemBuilder: (context, index) {
                          final loan = filteredLoans[index];

                          final loanAmount = (loan['loan_amount'] as num)
                              .toDouble();

                          final expectedProfit = numberValue(
                            loan['expected_profit'],
                          );

                          final principalPaid = numberValue(
                            loan['principal_paid'],
                          );

                          final profitPaid = numberValue(loan['profit_paid']);

                          final totalPaid = (loan['total_paid'] as num)
                              .toDouble();

                          final remaining = (loan['remaining_amount'] as num)
                              .toDouble();

                          return ListTile(
                            leading: const CircleAvatar(
                              child: Icon(Icons.payments),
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
                              'Phone: '
                              '${loan['phone'] ?? 'Not provided'}\n'
                              'Principal: '
                              '${formatAmount(loanAmount)}\n'
                              'Expected Profit: '
                              '${formatAmount(expectedProfit)}\n'
                              'Principal Paid: '
                              '${formatAmount(principalPaid)} | '
                              'Profit Paid: '
                              '${formatAmount(profitPaid)}\n'
                              'Total Paid: '
                              '${formatAmount(totalPaid)}\n'
                              'Remaining: '
                              '${formatAmount(remaining)}',
                            ),

                            isThreeLine: true,

                            trailing: ElevatedButton(
                              onPressed: () {
                                showInstallments(loan);
                              },

                              child: const Text('VIEW INSTALLMENTS'),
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

  @override
  void dispose() {
    searchController.dispose();

    super.dispose();
  }
}
