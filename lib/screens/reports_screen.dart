import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../database/database_helper.dart';
import '../services/session_manager.dart';
import '../widgets/navigation_header.dart';

enum ReportPeriod { monthly, yearly }

class ReportsScreen extends StatefulWidget {
  final VoidCallback onBack;

  const ReportsScreen({super.key, required this.onBack});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  bool isLoading = true;

  bool isCreatingPeriodPdf = false;

  bool isCreatingFullPdf = false;

  ReportPeriod reportPeriod = ReportPeriod.monthly;

  int selectedMonth = DateTime.now().month;

  int selectedYear = DateTime.now().year;

  Map<int, List<int>> monthsByYear = {
    DateTime.now().year: [DateTime.now().month],
  };

  String? logoPath;

  List<Map<String, dynamic>> periodLoans = [];

  List<Map<String, dynamic>> periodPayments = [];

  List<Map<String, dynamic>> periodSalaries = [];

  List<Map<String, dynamic>> periodExpenses = [];

  double periodLoansIssued = 0;

  double periodExpectedProfit = 0;

  double periodPaymentsReceived = 0;

  double periodPrincipalReceived = 0;

  double periodProfitReceived = 0;

  double periodSalariesPaid = 0;

  double periodBillsPaid = 0;

  double periodOtherExpenses = 0;

  double openingFarmerFund = 0;

  double closingFarmerFund = 0;

  double openingHeadFund = 0;

  double closingHeadFund = 0;

  static const List<String> monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  String villageName = 'Village Loan System';

  double initialFund = 0;

  double maximumLoanAmount = 0;

  double totalLoaned = 0;

  double totalPaid = 0;

  double totalRemaining = 0;

  double availableFund = 0;

  int totalBorrowers = 0;

  int totalLoans = 0;

  int activeLoans = 0;

  int completedLoans = 0;

  int totalInstallments = 0;

  int paidInstallments = 0;

  int pendingInstallments = 0;

  int overdueInstallments = 0;

  int totalPayments = 0;

  @override
  void initState() {
    super.initState();

    loadReportData();
  }

  Future<void> loadReportData() async {
    final db = await DatabaseHelper.database;

    await loadAvailableReportPeriods(db);

    final settings = await db.query('village_settings', limit: 1);

    final borrowers = await db.query('borrowers');

    final loans = await db.query('loans');

    final installments = await db.query('installments');

    final payments = await db.query('payments');

    double fund = 0;

    double maximumLoan = 0;

    String name = 'Village Loan System';

    String? savedLogoPath;

    if (settings.isNotEmpty) {
      name =
          settings.first['village_name']?.toString() ?? 'Village Loan System';

      fund = (settings.first['initial_fund'] as num?)?.toDouble() ?? 0;

      maximumLoan =
          (settings.first['maximum_loan_amount'] as num?)?.toDouble() ?? 0;

      savedLogoPath =
          (settings.first['logo_path'] ?? settings.first['logoPath'])
              ?.toString();
    }

    double loaned = 0;

    double paid = 0;

    double remaining = 0;

    int active = 0;

    int completed = 0;

    for (final loan in loans) {
      loaned += (loan['loan_amount'] as num?)?.toDouble() ?? 0;

      paid += (loan['total_paid'] as num?)?.toDouble() ?? 0;

      remaining += (loan['remaining_amount'] as num?)?.toDouble() ?? 0;

      if (loan['status'] == 'Active') {
        active++;
      }

      if (loan['status'] == 'Completed') {
        completed++;
      }
    }

    int paidCount = 0;

    int pendingCount = 0;

    int overdueCount = 0;

    for (final installment in installments) {
      final status = installment['status']?.toString();

      if (status == 'Paid') {
        paidCount++;
      } else {
        pendingCount++;
      }

      final dueDateString = installment['due_date']?.toString();

      if (status != 'Paid' &&
          dueDateString != null &&
          dueDateString.isNotEmpty) {
        try {
          final dueDate = DateTime.parse(dueDateString);

          if (dueDate.isBefore(DateTime.now())) {
            overdueCount++;
          }
        } catch (_) {}
      }
    }

    if (!mounted) return;

    setState(() {
      villageName = name;

      logoPath = savedLogoPath;

      initialFund = fund;

      maximumLoanAmount = maximumLoan;

      totalLoaned = loaned;

      totalPaid = paid;

      totalRemaining = remaining;

      availableFund = fund - remaining < 0 ? 0 : fund - remaining;

      totalBorrowers = borrowers.length;

      totalLoans = loans.length;

      activeLoans = active;

      completedLoans = completed;

      totalInstallments = installments.length;

      paidInstallments = paidCount;

      pendingInstallments = pendingCount;

      overdueInstallments = overdueCount;

      totalPayments = payments.length;

      isLoading = false;
    });

    await loadPeriodReportData();
  }

  String formatAmount(double amount) {
    final negative = amount < 0;
    final digits = amount.abs().toStringAsFixed(0);
    final formatted = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => ',',
    );

    return '${negative ? '-' : ''}Rs. $formatted';
  }

  double numberValue(Object? value) {
    if (value is num) return value.toDouble();

    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  DateTime get periodStart => reportPeriod == ReportPeriod.monthly
      ? DateTime(selectedYear, selectedMonth)
      : DateTime(selectedYear);

  DateTime get periodEnd => reportPeriod == ReportPeriod.monthly
      ? DateTime(selectedYear, selectedMonth + 1)
      : DateTime(selectedYear + 1);

  String get periodLabel => reportPeriod == ReportPeriod.monthly
      ? '${monthNames[selectedMonth - 1]} $selectedYear'
      : 'Year $selectedYear';

  String get periodFileName => reportPeriod == ReportPeriod.monthly
      ? '$selectedYear-${selectedMonth.toString().padLeft(2, '0')}'
      : '$selectedYear';

  List<int> get availableYears {
    final years = monthsByYear.keys.toList()
      ..sort((first, second) => second.compareTo(first));

    return years;
  }

  List<int> get availableMonths {
    final months = List<int>.from(monthsByYear[selectedYear] ?? const <int>[])
      ..sort((first, second) => second.compareTo(first));

    return months;
  }

  Future<void> loadAvailableReportPeriods(dynamic db) async {
    final rows = await db.rawQuery('''
      SELECT DISTINCT
        CAST(strftime('%Y', report_date) AS INTEGER) AS report_year,
        CAST(strftime('%m', report_date) AS INTEGER) AS report_month
      FROM (
        SELECT loan_date AS report_date FROM loans
        UNION ALL
        SELECT payment_date AS report_date FROM payments
        UNION ALL
        SELECT payment_date AS report_date FROM salary_payments
        UNION ALL
        SELECT expense_date AS report_date FROM expenses
      )
      WHERE report_date IS NOT NULL
        AND trim(report_date) != ''
        AND date(report_date) <= date('now', 'localtime')
      ORDER BY report_year DESC, report_month DESC
    ''');

    final loadedPeriods = <int, List<int>>{};

    for (final row in rows) {
      final year = (row['report_year'] as num?)?.toInt();
      final month = (row['report_month'] as num?)?.toInt();

      if (year == null || month == null || month < 1 || month > 12) {
        continue;
      }

      loadedPeriods.putIfAbsent(year, () => <int>[]);

      if (!loadedPeriods[year]!.contains(month)) {
        loadedPeriods[year]!.add(month);
      }
    }

    if (loadedPeriods.isEmpty) {
      final now = DateTime.now();
      loadedPeriods[now.year] = [now.month];
    }

    final years = loadedPeriods.keys.toList()
      ..sort((first, second) => second.compareTo(first));

    if (!loadedPeriods.containsKey(selectedYear)) {
      selectedYear = years.first;
    }

    final months = loadedPeriods[selectedYear]!
      ..sort((first, second) => second.compareTo(first));

    if (!months.contains(selectedMonth)) {
      selectedMonth = months.first;
    }

    monthsByYear = loadedPeriods;
  }

  String sqlDate(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  String formatDate(Object? value) {
    if (value == null || value.toString().trim().isEmpty) return '-';

    try {
      final date = DateTime.parse(value.toString());

      return '${date.day.toString().padLeft(2, '0')}/'
          '${date.month.toString().padLeft(2, '0')}/${date.year}';
    } catch (_) {
      return value.toString();
    }
  }

  String formatDateTime(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final periodName = date.hour >= 12 ? 'PM' : 'AM';

    return '${formatDate(date.toIso8601String())} '
        '$hour:$minute $periodName';
  }

  String formatMonth(Object? value) {
    if (value == null || value.toString().trim().isEmpty) return '-';

    try {
      final date = DateTime.parse(value.toString());

      return '${monthNames[date.month - 1]} ${date.year}';
    } catch (_) {
      return '-';
    }
  }

  bool isBill(Map<String, dynamic> expense) {
    final category = (expense['category'] ?? '').toString().toLowerCase();

    return category.startsWith('bill') ||
        category.contains('electricity') ||
        category.contains('gas') ||
        category.contains('water') ||
        category.contains('internet') ||
        category.contains('telephone') ||
        category.contains('rent') ||
        category.contains('security');
  }

  Future<void> loadPeriodReportData() async {
    try {
      final db = await DatabaseHelper.database;
      final start = sqlDate(periodStart);
      final end = sqlDate(periodEnd);
      final dateArguments = <Object?>[start, end];

      final loans = await db.rawQuery('''
        SELECT
          loans.id,
          loans.loan_date,
          loans.loan_date AS report_date,
          loans.loan_amount,
          loans.expected_profit,
          loans.status,
          borrowers.name AS borrower_name
        FROM loans
        JOIN borrowers ON borrowers.id = loans.borrower_id
        WHERE date(loans.loan_date) >= date(?)
          AND date(loans.loan_date) < date(?)
          AND date(loans.loan_date) <= date('now', 'localtime')
        ORDER BY datetime(loans.loan_date), loans.id
      ''', dateArguments);

      final payments = await db.rawQuery('''
        SELECT
          payments.id,
          payments.loan_id,
          payments.payment_date,
          payments.amount,
          payments.principal_amount,
          payments.profit_amount,
          payments.notes,
          borrowers.name AS borrower_name
        FROM payments
        JOIN loans ON loans.id = payments.loan_id
        JOIN borrowers ON borrowers.id = loans.borrower_id
        WHERE date(payments.payment_date) >= date(?)
          AND date(payments.payment_date) < date(?)
          AND date(payments.payment_date) <= date('now', 'localtime')
        ORDER BY datetime(payments.payment_date), payments.id
      ''', dateArguments);

      final salaries = await db.rawQuery('''
        SELECT
          salary_payments.id,
          salary_payments.employee_id,
          salary_payments.amount,
          salary_payments.payment_month,
          salary_payments.payment_date,
          salary_payments.notes,
          employees.name AS employee_name,
          employees.position
        FROM salary_payments
        JOIN employees ON employees.id = salary_payments.employee_id
        WHERE date(salary_payments.payment_date) >= date(?)
          AND date(salary_payments.payment_date) < date(?)
          AND date(salary_payments.payment_date) <= date('now', 'localtime')
        ORDER BY datetime(salary_payments.payment_date), salary_payments.id
      ''', dateArguments);

      final expenses = await db.rawQuery('''
        SELECT id, title, category, amount, expense_date, notes
        FROM expenses
        WHERE date(expense_date) >= date(?)
          AND date(expense_date) < date(?)
          AND date(expense_date) <= date('now', 'localtime')
        ORDER BY datetime(expense_date), id
      ''', dateArguments);

      final openingBalances = await fundBalancesBefore(db, start);
      final closingBalances = await fundBalancesBefore(db, end);

      double loansIssued = 0;
      double expectedProfit = 0;

      for (final loan in loans) {
        loansIssued += numberValue(loan['loan_amount']);
        expectedProfit += numberValue(loan['expected_profit']);
      }

      double received = 0;
      double principalReceived = 0;
      double profitReceived = 0;

      for (final payment in payments) {
        received += numberValue(payment['amount']);
        principalReceived += numberValue(payment['principal_amount']);
        profitReceived += numberValue(payment['profit_amount']);
      }

      double salariesPaid = 0;

      for (final salary in salaries) {
        salariesPaid += numberValue(salary['amount']);
      }

      double billsPaid = 0;
      double otherExpenses = 0;

      for (final expense in expenses) {
        if (isBill(expense)) {
          billsPaid += numberValue(expense['amount']);
        } else {
          otherExpenses += numberValue(expense['amount']);
        }
      }

      if (!mounted) return;

      setState(() {
        periodLoans = loans.map(Map<String, dynamic>.from).toList();
        periodPayments = payments.map(Map<String, dynamic>.from).toList();
        periodSalaries = salaries.map(Map<String, dynamic>.from).toList();
        periodExpenses = expenses.map(Map<String, dynamic>.from).toList();
        periodLoansIssued = loansIssued;
        periodExpectedProfit = expectedProfit;
        periodPaymentsReceived = received;
        periodPrincipalReceived = principalReceived;
        periodProfitReceived = profitReceived;
        periodSalariesPaid = salariesPaid;
        periodBillsPaid = billsPaid;
        periodOtherExpenses = otherExpenses;
        openingFarmerFund = openingBalances.farmer;
        closingFarmerFund = closingBalances.farmer;
        openingHeadFund = openingBalances.head;
        closingHeadFund = closingBalances.head;
      });
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load period report: $error')),
      );
    }
  }

  Future<_FundBalances> fundBalancesBefore(
    dynamic db,
    String beforeDate,
  ) async {
    final transactions = await db.rawQuery(
      '''
      SELECT fund_type, transaction_type, amount
      FROM fund_transactions
      WHERE date(transaction_date) < date(?)
    ''',
      <Object?>[beforeDate],
    );

    double farmer = 0;
    double head = 0;

    for (final transaction in transactions) {
      final amount = numberValue(transaction['amount']);
      final fundType = transaction['fund_type']?.toString() ?? '';
      final transactionType = transaction['transaction_type']?.toString() ?? '';

      if (fundType == 'FARMER') {
        if (transactionType == 'INITIAL_FUND' ||
            transactionType == 'PRINCIPAL_RETURNED') {
          farmer += amount;
        } else if (transactionType == 'LOAN_ISSUED') {
          farmer -= amount;
        }
      } else if (fundType == 'HEAD') {
        if (transactionType == 'INITIAL_HEAD_FUND' ||
            transactionType == 'PROFIT_RECEIVED') {
          head += amount;
        } else if (transactionType == 'SALARY_PAID' ||
            transactionType == 'EXPENSE_PAID') {
          head -= amount;
        }
      }
    }

    return _FundBalances(farmer: farmer, head: head);
  }

  Widget summaryCard({
    required String title,

    required String value,

    required IconData icon,

    required Color color,
  }) {
    return Card(
      elevation: 3,

      child: Padding(
        padding: const EdgeInsets.all(14),

        child: Row(
          children: [
            CircleAvatar(
              radius: 22,

              backgroundColor: color.withOpacity(0.15),

              child: Icon(icon, color: color, size: 28),
            ),

            const SizedBox(width: 15),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),

                  const SizedBox(height: 5),

                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget responsiveSummaryGrid(List<Widget> children) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 850
            ? 3
            : constraints.maxWidth >= 560
            ? 2
            : 1;

        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 15,
          mainAxisSpacing: 15,
          mainAxisExtent: 96,
          children: children,
        );
      },
    );
  }

  Future<void> printDetailedReport() async {
    if (!SessionManager.canGenerateReports) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Permission denied: operators can view reports but cannot print them.',
          ),
        ),
      );
      return;
    }

    if (isCreatingFullPdf) return;

    setState(() => isCreatingFullPdf = true);

    try {
      final bytes = await buildFullReportPdf();

      await Printing.layoutPdf(
        name: 'PFCO_Full_Report_${sqlDate(DateTime.now())}.pdf',
        onLayout: (_) async => bytes,
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not generate report: $error')),
      );
    } finally {
      if (mounted) setState(() => isCreatingFullPdf = false);
    }
  }

  Future<void> saveFullReport() async {
    if (!SessionManager.canGenerateReports || isCreatingFullPdf) return;

    setState(() => isCreatingFullPdf = true);

    try {
      final bytes = await buildFullReportPdf();
      final suggestedName = 'PFCO_Full_Report_${sqlDate(DateTime.now())}.pdf';
      String? path = await FilePicker.saveFile(
        dialogTitle: 'Save complete PFCO report',
        fileName: suggestedName,
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );

      if (path == null) return;

      if (!path.toLowerCase().endsWith('.pdf')) path = '$path.pdf';

      await File(path).writeAsBytes(bytes, flush: true);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Full report saved successfully:\n$path')),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save full report: $error')),
      );
    } finally {
      if (mounted) setState(() => isCreatingFullPdf = false);
    }
  }

  Future<pw.MemoryImage?> loadPdfLogo() async {
    final path = logoPath?.trim();

    if (path == null || path.isEmpty) return null;

    try {
      final file = File(path);

      if (!await file.exists()) return null;

      return pw.MemoryImage(await file.readAsBytes());
    } catch (_) {
      return null;
    }
  }

  pw.Widget pdfMoneyRow(String label, double value, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 9,
              fontWeight: bold ? pw.FontWeight.bold : null,
            ),
          ),
          pw.Text(
            formatAmount(value),
            style: pw.TextStyle(
              fontSize: 9,
              fontWeight: bold ? pw.FontWeight.bold : null,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget pdfValueRow(String label, String value, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 9,
              fontWeight: bold ? pw.FontWeight.bold : null,
            ),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 9,
              fontWeight: bold ? pw.FontWeight.bold : null,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget pdfSummaryBox(String title, List<pw.Widget> rows) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(9),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey500),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          ...rows,
        ],
      ),
    );
  }

  List<pw.Widget> pdfDetailsTable({
    required String title,
    required List<String> headers,
    required List<List<String>> rows,
    required List<double> columnWidths,
  }) {
    return [
      pw.Text(
        title,
        style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
      ),
      pw.SizedBox(height: 6),
      if (rows.isEmpty)
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            color: PdfColors.grey100,
            border: pw.Border.all(color: PdfColors.grey400),
          ),
          child: pw.Text(
            'No records for this period.',
            style: const pw.TextStyle(fontSize: 9),
          ),
        )
      else
        pw.Table.fromTextArray(
          headers: headers,
          data: rows,
          columnWidths: {
            for (int index = 0; index < columnWidths.length; index++)
              index: pw.FlexColumnWidth(columnWidths[index]),
          },
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
          headerStyle: pw.TextStyle(
            fontSize: 8,
            fontWeight: pw.FontWeight.bold,
          ),
          cellStyle: const pw.TextStyle(fontSize: 8),
          cellPadding: const pw.EdgeInsets.symmetric(
            horizontal: 4,
            vertical: 5,
          ),
          border: pw.TableBorder.all(color: PdfColors.grey600, width: 0.6),
        ),
      pw.SizedBox(height: 15),
    ];
  }

  Future<Uint8List> buildPeriodPdf() async {
    final document = pw.Document();
    final printedOn = DateTime.now();
    final printedBy =
        SessionManager.username.toString().trim().isNotEmpty == true
        ? SessionManager.username.toString()
        : 'Unknown';
    final logo = await loadPdfLogo();
    final endDate = periodEnd.subtract(const Duration(days: 1));
    final reportType = reportPeriod == ReportPeriod.monthly
        ? 'MONTHLY'
        : 'YEARLY';
    final qrData =
        'PFCO|$reportType REPORT|$periodFileName|'
        'PRINTED BY:$printedBy|${printedOn.toIso8601String()}';

    document.addPage(
      pw.MultiPage(
        maxPages: 500,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 30, 32, 35),
        header: (context) {
          return pw.Column(
            children: [
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (logo != null)
                    pw.Container(
                      width: 58,
                      height: 58,
                      margin: const pw.EdgeInsets.only(right: 12),
                      child: pw.Image(logo, fit: pw.BoxFit.contain),
                    )
                  else
                    pw.Container(
                      width: 58,
                      height: 58,
                      margin: const pw.EdgeInsets.only(right: 12),
                      alignment: pw.Alignment.center,
                      decoration: pw.BoxDecoration(border: pw.Border.all()),
                      child: pw.Text(
                        'PFCO',
                        style: pw.TextStyle(
                          fontSize: 13,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'PFCO $reportType REPORT',
                          style: pw.TextStyle(
                            fontSize: 20,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          villageName,
                          style: const pw.TextStyle(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: qrData,
                    width: 66,
                    height: 66,
                  ),
                ],
              ),
              pw.SizedBox(height: 10),
              pw.Divider(thickness: 1.2),
              pw.SizedBox(height: 10),
            ],
          );
        },
        footer: (context) {
          return pw.Column(
            children: [
              pw.Divider(color: PdfColors.grey600),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Printed By: $printedBy',
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                  pw.Text(
                    'Printed On: ${formatDateTime(printedOn)}',
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                  pw.Text(
                    'Page ${context.pageNumber} of ${context.pagesCount}',
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                ],
              ),
            ],
          );
        },
        build: (context) {
          return [
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(11),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey500),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Report Period',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                  pw.Text(
                    periodLabel,
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                  pw.Text(
                    '${formatDate(periodStart.toIso8601String())} - '
                    '${formatDate(endDate.toIso8601String())}',
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 15),
            pw.Text(
              'Financial Summary',
              style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pdfSummaryBox('Loan Activity', [
                    pdfMoneyRow('Loans Issued', periodLoansIssued),
                    pdfMoneyRow('Expected Profit', periodExpectedProfit),
                    pdfMoneyRow(
                      'Total Recoverable',
                      periodLoansIssued + periodExpectedProfit,
                      bold: true,
                    ),
                  ]),
                ),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pdfSummaryBox('Payment Activity', [
                    pdfMoneyRow('Principal Received', periodPrincipalReceived),
                    pdfMoneyRow('Profit Received', periodProfitReceived),
                    pdfMoneyRow(
                      'Total Received',
                      periodPaymentsReceived,
                      bold: true,
                    ),
                  ]),
                ),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pdfSummaryBox('Administration Expenses', [
                    pdfMoneyRow('Salaries Paid', periodSalariesPaid),
                    pdfMoneyRow('Bills Paid', periodBillsPaid),
                    pdfMoneyRow('Other Expenses', periodOtherExpenses),
                    pdfMoneyRow(
                      'Total Expenses',
                      periodSalariesPaid +
                          periodBillsPaid +
                          periodOtherExpenses,
                      bold: true,
                    ),
                  ]),
                ),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pdfSummaryBox('Fund Balances', [
                    pdfMoneyRow('Opening Farmer Fund', openingFarmerFund),
                    pdfMoneyRow(
                      'Closing Farmer Fund',
                      closingFarmerFund,
                      bold: true,
                    ),
                    pdfMoneyRow('Opening Admin Fund', openingHeadFund),
                    pdfMoneyRow(
                      'Closing Admin Fund',
                      closingHeadFund,
                      bold: true,
                    ),
                  ]),
                ),
              ],
            ),
            pw.SizedBox(height: 18),
            ...pdfDetailsTable(
              title: 'Loans Issued (${periodLoans.length})',
              headers: [
                'Loan ID',
                'Loan Date / Month',
                'Borrower',
                'Principal',
                'Profit',
                'Status',
              ],
              columnWidths: [1.1, 1.2, 2.2, 1.5, 1.4, 1.1],
              rows: periodLoans.map((loan) {
                return [
                  'PFCO-${loan['id'].toString().padLeft(6, '0')}',
                  '${formatDate(loan['report_date'])}\n'
                      '${formatMonth(loan['report_date'])}',
                  loan['borrower_name']?.toString() ?? '-',
                  formatAmount(numberValue(loan['loan_amount'])),
                  formatAmount(numberValue(loan['expected_profit'])),
                  loan['status']?.toString() ?? '-',
                ];
              }).toList(),
            ),
            ...pdfDetailsTable(
              title: 'Installment Payments (${periodPayments.length})',
              headers: [
                'Receipt',
                'Date',
                'Borrower',
                'Principal',
                'Profit',
                'Total',
              ],
              columnWidths: [1.2, 1.2, 2.2, 1.4, 1.3, 1.4],
              rows: periodPayments.map((payment) {
                return [
                  'PAY-${payment['id'].toString().padLeft(6, '0')}',
                  formatDate(payment['payment_date']),
                  payment['borrower_name']?.toString() ?? '-',
                  formatAmount(numberValue(payment['principal_amount'])),
                  formatAmount(numberValue(payment['profit_amount'])),
                  formatAmount(numberValue(payment['amount'])),
                ];
              }).toList(),
            ),
            ...pdfDetailsTable(
              title: 'Salary Payments (${periodSalaries.length})',
              headers: [
                'Voucher',
                'Date',
                'Employee',
                'Position',
                'Month',
                'Amount',
              ],
              columnWidths: [1.2, 1.2, 2, 1.5, 1.2, 1.5],
              rows: periodSalaries.map((salary) {
                return [
                  'SAL-${salary['id'].toString().padLeft(6, '0')}',
                  formatDate(salary['payment_date']),
                  salary['employee_name']?.toString() ?? '-',
                  salary['position']?.toString() ?? '-',
                  salary['payment_month']?.toString() ?? '-',
                  formatAmount(numberValue(salary['amount'])),
                ];
              }).toList(),
            ),
            ...pdfDetailsTable(
              title: 'Bills and Other Expenses (${periodExpenses.length})',
              headers: [
                'Voucher',
                'Date',
                'Type',
                'Title / Description',
                'Amount',
              ],
              columnWidths: [1.2, 1.2, 1.4, 3, 1.5],
              rows: periodExpenses.map((expense) {
                return [
                  '${isBill(expense) ? 'BILL' : 'EXP'}-'
                      '${expense['id'].toString().padLeft(6, '0')}',
                  formatDate(expense['expense_date']),
                  isBill(expense) ? 'Bill' : 'Expense',
                  (expense['title'] ?? expense['category'] ?? '-').toString(),
                  formatAmount(numberValue(expense['amount'])),
                ];
              }).toList(),
            ),
            pw.SizedBox(height: 20),
            pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text('Prepared By: __________________________'),
                ),
                pw.SizedBox(width: 20),
                pw.Expanded(
                  child: pw.Text(
                    'Authorized Signature: __________________________',
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 8),
            pw.Center(
              child: pw.Text(
                'This is a computer-generated PFCO financial report.',
                style: const pw.TextStyle(
                  fontSize: 8,
                  color: PdfColors.grey700,
                ),
              ),
            ),
          ];
        },
      ),
    );

    return document.save();
  }

  Future<Uint8List> buildFullReportPdf() async {
    final db = await DatabaseHelper.database;

    final borrowers = await db.query('borrowers', orderBy: 'name ASC');

    final loans = await db.rawQuery('''
      SELECT
        loans.*,
        borrowers.name AS borrower_name,
        borrowers.cnic AS borrower_cnic,
        borrowers.phone AS borrower_phone
      FROM loans
      JOIN borrowers ON borrowers.id = loans.borrower_id
      ORDER BY datetime(loans.loan_date), loans.id
    ''');

    final installments = await db.rawQuery('''
      SELECT
        installments.*,
        borrowers.name AS borrower_name
      FROM installments
      JOIN loans ON loans.id = installments.loan_id
      JOIN borrowers ON borrowers.id = loans.borrower_id
      ORDER BY installments.loan_id, installments.installment_number
    ''');

    final payments = await db.rawQuery('''
      SELECT
        payments.*,
        borrowers.name AS borrower_name
      FROM payments
      JOIN loans ON loans.id = payments.loan_id
      JOIN borrowers ON borrowers.id = loans.borrower_id
      ORDER BY datetime(payments.payment_date), payments.id
    ''');

    final employees = await db.query('employees', orderBy: 'name ASC');

    final salaries = await db.rawQuery('''
      SELECT
        salary_payments.*,
        employees.name AS employee_name,
        employees.position
      FROM salary_payments
      JOIN employees ON employees.id = salary_payments.employee_id
      ORDER BY datetime(salary_payments.payment_date), salary_payments.id
    ''');

    final expenses = await db.query('expenses', orderBy: 'expense_date ASC');

    final fundTransactions = await db.query(
      'fund_transactions',
      orderBy: 'transaction_date ASC, id ASC',
    );

    final overdue = <Map<String, dynamic>>[];
    final now = DateTime.now();

    for (final source in installments) {
      final installment = Map<String, dynamic>.from(source);
      final status = installment['status']?.toString() ?? '';
      final dueText = installment['due_date']?.toString() ?? '';
      final amount = numberValue(installment['amount']);
      final paid = numberValue(installment['paid_amount']);

      if (status == 'Paid' || dueText.isEmpty || amount - paid <= 0.01) {
        continue;
      }

      try {
        final dueDate = DateTime.parse(dueText);
        final dueOnly = DateTime(dueDate.year, dueDate.month, dueDate.day);
        final todayOnly = DateTime(now.year, now.month, now.day);

        if (dueOnly.isBefore(todayOnly)) {
          installment['days_overdue'] = todayOnly.difference(dueOnly).inDays;
          installment['balance'] = amount - paid;
          overdue.add(installment);
        }
      } catch (_) {}
    }

    double allLoansIssued = 0;
    double allExpectedProfit = 0;
    double allPaid = 0;
    double allRemaining = 0;

    for (final loan in loans) {
      allLoansIssued += numberValue(loan['loan_amount']);
      allExpectedProfit += numberValue(loan['expected_profit']);
      allPaid += numberValue(loan['total_paid']);
      allRemaining += numberValue(loan['remaining_amount']);
    }

    double allPrincipalReceived = 0;
    double allProfitReceived = 0;
    double allPaymentsReceived = 0;

    for (final payment in payments) {
      allPrincipalReceived += numberValue(payment['principal_amount']);
      allProfitReceived += numberValue(payment['profit_amount']);
      allPaymentsReceived += numberValue(payment['amount']);
    }

    double allSalariesPaid = 0;

    for (final salary in salaries) {
      allSalariesPaid += numberValue(salary['amount']);
    }

    double allBillsPaid = 0;
    double allOtherExpenses = 0;

    for (final source in expenses) {
      final expense = Map<String, dynamic>.from(source);

      if (isBill(expense)) {
        allBillsPaid += numberValue(expense['amount']);
      } else {
        allOtherExpenses += numberValue(expense['amount']);
      }
    }

    final balances = await fundBalancesBefore(db, '9999-12-31');
    final document = pw.Document();
    final printedOn = DateTime.now();
    final printedBy = SessionManager.username.toString().trim().isNotEmpty
        ? SessionManager.username.toString()
        : 'Unknown';
    final logo = await loadPdfLogo();
    final qrData =
        'PFCO|FULL REPORT|${printedOn.toIso8601String()}|'
        'BORROWERS:${borrowers.length}|LOANS:${loans.length}|'
        'PRINTED BY:$printedBy';

    document.addPage(
      pw.MultiPage(
        maxPages: 500,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 35),
        header: (context) {
          return pw.Column(
            children: [
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (logo != null)
                    pw.Container(
                      width: 58,
                      height: 58,
                      margin: const pw.EdgeInsets.only(right: 12),
                      child: pw.Image(logo, fit: pw.BoxFit.contain),
                    )
                  else
                    pw.Container(
                      width: 58,
                      height: 58,
                      margin: const pw.EdgeInsets.only(right: 12),
                      alignment: pw.Alignment.center,
                      decoration: pw.BoxDecoration(border: pw.Border.all()),
                      child: pw.Text(
                        'PFCO',
                        style: pw.TextStyle(
                          fontSize: 13,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'PFCO COMPLETE FINANCIAL REPORT',
                          style: pw.TextStyle(
                            fontSize: 19,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          villageName,
                          style: const pw.TextStyle(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  pw.Column(
                    children: [
                      pw.BarcodeWidget(
                        barcode: pw.Barcode.qrCode(),
                        data: qrData,
                        width: 62,
                        height: 62,
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Scan to verify',
                        style: const pw.TextStyle(fontSize: 7),
                      ),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 8),
              pw.Divider(thickness: 1.2),
              pw.SizedBox(height: 8),
            ],
          );
        },
        footer: (context) {
          return pw.Column(
            children: [
              pw.Divider(color: PdfColors.grey600),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Printed By: $printedBy',
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                  pw.Text(
                    'Printed On: ${formatDateTime(printedOn)}',
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                  pw.Text(
                    'Page ${context.pageNumber} of ${context.pagesCount}',
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                ],
              ),
            ],
          );
        },
        build: (context) {
          return [
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(11),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey500),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Report Type',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                  pw.Text(
                    'Complete System Report',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                  pw.Text('Generated: ${formatDateTime(printedOn)}'),
                ],
              ),
            ),
            pw.SizedBox(height: 14),
            pw.Text(
              'Complete Financial Summary',
              style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pdfSummaryBox('Loan Portfolio', [
                    pdfMoneyRow('Principal Issued', allLoansIssued),
                    pdfMoneyRow('Expected Profit', allExpectedProfit),
                    pdfMoneyRow(
                      'Total Recoverable',
                      allLoansIssued + allExpectedProfit,
                      bold: true,
                    ),
                    pdfMoneyRow('Total Recovered', allPaid),
                    pdfMoneyRow('Total Remaining', allRemaining, bold: true),
                  ]),
                ),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pdfSummaryBox('Receipts and Expenses', [
                    pdfMoneyRow('Principal Received', allPrincipalReceived),
                    pdfMoneyRow('Profit Received', allProfitReceived),
                    pdfMoneyRow(
                      'Total Payments',
                      allPaymentsReceived,
                      bold: true,
                    ),
                    pdfMoneyRow('Salaries Paid', allSalariesPaid),
                    pdfMoneyRow('Bills Paid', allBillsPaid),
                    pdfMoneyRow('Other Expenses', allOtherExpenses),
                  ]),
                ),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pdfSummaryBox('Record Counts', [
                    pdfValueRow('Borrowers', borrowers.length.toString()),
                    pdfValueRow('Loans', loans.length.toString()),
                    pdfValueRow('Installments', installments.length.toString()),
                    pdfValueRow('Payments', payments.length.toString()),
                    pdfValueRow('Employees', employees.length.toString()),
                    pdfValueRow(
                      'Overdue',
                      overdue.length.toString(),
                      bold: true,
                    ),
                  ]),
                ),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pdfSummaryBox('Current Fund Balances', [
                    pdfMoneyRow('Farmer Fund', balances.farmer, bold: true),
                    pdfMoneyRow(
                      'Administration Fund',
                      balances.head,
                      bold: true,
                    ),
                    pdfMoneyRow(
                      'Combined Balance',
                      balances.farmer + balances.head,
                      bold: true,
                    ),
                  ]),
                ),
              ],
            ),
            pw.SizedBox(height: 18),
            ...pdfDetailsTable(
              title: 'Borrowers (${borrowers.length})',
              headers: [
                'ID',
                'Name',
                'Father / Husband',
                'CNIC',
                'Phone',
                'Address',
              ],
              columnWidths: [0.7, 1.7, 1.7, 1.5, 1.3, 2.2],
              rows: borrowers.map((borrower) {
                return [
                  borrower['id']?.toString() ?? '-',
                  borrower['name']?.toString() ?? '-',
                  borrower['father_husband_name']?.toString() ?? '-',
                  borrower['cnic']?.toString() ?? '-',
                  borrower['phone']?.toString() ?? '-',
                  borrower['address']?.toString() ?? '-',
                ];
              }).toList(),
            ),
            ...pdfDetailsTable(
              title: 'Loans (${loans.length})',
              headers: [
                'Loan ID',
                'Borrower',
                'Loan Date / Month',
                'Principal',
                'Profit',
                'Paid',
                'Remaining',
                'Status',
              ],
              columnWidths: [1.1, 1.8, 1.1, 1.3, 1.2, 1.2, 1.3, 1],
              rows: loans.map((loan) {
                return [
                  'PFCO-${loan['id'].toString().padLeft(6, '0')}',
                  loan['borrower_name']?.toString() ?? '-',
                  '${formatDate(loan['loan_date'])}\n'
                      '${formatMonth(loan['loan_date'])}',
                  formatAmount(numberValue(loan['loan_amount'])),
                  formatAmount(numberValue(loan['expected_profit'])),
                  formatAmount(numberValue(loan['total_paid'])),
                  formatAmount(numberValue(loan['remaining_amount'])),
                  loan['status']?.toString() ?? '-',
                ];
              }).toList(),
            ),
            ...pdfDetailsTable(
              title: 'Guarantor Details (${loans.length})',
              headers: [
                'Loan ID',
                'Borrower',
                'Guarantor',
                'CNIC',
                'Phone',
                'Address',
              ],
              columnWidths: [1.1, 1.7, 1.7, 1.5, 1.3, 2.2],
              rows: loans.map((loan) {
                return [
                  'PFCO-${loan['id'].toString().padLeft(6, '0')}',
                  loan['borrower_name']?.toString() ?? '-',
                  loan['guarantor_name']?.toString() ?? '-',
                  loan['guarantor_cnic']?.toString() ?? '-',
                  loan['guarantor_phone']?.toString() ?? '-',
                  loan['guarantor_address']?.toString() ?? '-',
                ];
              }).toList(),
            ),
            ...pdfDetailsTable(
              title: 'Installment Schedule (${installments.length})',
              headers: [
                'Loan',
                'Borrower',
                '#',
                'Due Date',
                'Amount',
                'Paid',
                'Balance',
                'Status',
              ],
              columnWidths: [1, 1.8, 0.5, 1.2, 1.2, 1.2, 1.2, 1.1],
              rows: installments.map((installment) {
                final amount = numberValue(installment['amount']);
                final paid = numberValue(installment['paid_amount']);

                return [
                  installment['loan_id']?.toString() ?? '-',
                  installment['borrower_name']?.toString() ?? '-',
                  installment['installment_number']?.toString() ?? '-',
                  formatDate(installment['due_date']),
                  formatAmount(amount),
                  formatAmount(paid),
                  formatAmount(
                    (amount - paid).clamp(0, double.infinity).toDouble(),
                  ),
                  installment['status']?.toString() ?? '-',
                ];
              }).toList(),
            ),
            ...pdfDetailsTable(
              title: 'Overdue Installments (${overdue.length})',
              headers: [
                'Loan',
                'Borrower',
                '#',
                'Due Date',
                'Amount',
                'Paid',
                'Balance',
                'Days',
              ],
              columnWidths: [1, 1.8, 0.5, 1.2, 1.2, 1.2, 1.2, 0.7],
              rows: overdue.map((installment) {
                return [
                  installment['loan_id']?.toString() ?? '-',
                  installment['borrower_name']?.toString() ?? '-',
                  installment['installment_number']?.toString() ?? '-',
                  formatDate(installment['due_date']),
                  formatAmount(numberValue(installment['amount'])),
                  formatAmount(numberValue(installment['paid_amount'])),
                  formatAmount(numberValue(installment['balance'])),
                  installment['days_overdue']?.toString() ?? '-',
                ];
              }).toList(),
            ),
            ...pdfDetailsTable(
              title: 'Payment History (${payments.length})',
              headers: [
                'Receipt',
                'Loan',
                'Borrower',
                'Date',
                'Principal',
                'Profit',
                'Total',
                'Notes',
              ],
              columnWidths: [1.1, 0.7, 1.6, 1.1, 1.2, 1.1, 1.2, 2],
              rows: payments.map((payment) {
                return [
                  'PAY-${payment['id'].toString().padLeft(6, '0')}',
                  payment['loan_id']?.toString() ?? '-',
                  payment['borrower_name']?.toString() ?? '-',
                  formatDate(payment['payment_date']),
                  formatAmount(numberValue(payment['principal_amount'])),
                  formatAmount(numberValue(payment['profit_amount'])),
                  formatAmount(numberValue(payment['amount'])),
                  payment['notes']?.toString() ?? '-',
                ];
              }).toList(),
            ),
            ...pdfDetailsTable(
              title: 'Employees (${employees.length})',
              headers: [
                'ID',
                'Name',
                'Position',
                'Monthly Salary',
                'Phone',
                'Address',
              ],
              columnWidths: [0.7, 1.8, 1.5, 1.4, 1.3, 2.3],
              rows: employees.map((employee) {
                return [
                  employee['id']?.toString() ?? '-',
                  employee['name']?.toString() ?? '-',
                  employee['position']?.toString() ?? '-',
                  formatAmount(numberValue(employee['monthly_salary'])),
                  employee['phone']?.toString() ?? '-',
                  employee['address']?.toString() ?? '-',
                ];
              }).toList(),
            ),
            ...pdfDetailsTable(
              title: 'Salary Payments (${salaries.length})',
              headers: [
                'Voucher',
                'Employee',
                'Position',
                'Month',
                'Date',
                'Amount',
                'Notes',
              ],
              columnWidths: [1.1, 1.8, 1.4, 1.1, 1.1, 1.3, 2.2],
              rows: salaries.map((salary) {
                return [
                  'SAL-${salary['id'].toString().padLeft(6, '0')}',
                  salary['employee_name']?.toString() ?? '-',
                  salary['position']?.toString() ?? '-',
                  salary['payment_month']?.toString() ?? '-',
                  formatDate(salary['payment_date']),
                  formatAmount(numberValue(salary['amount'])),
                  salary['notes']?.toString() ?? '-',
                ];
              }).toList(),
            ),
            ...pdfDetailsTable(
              title: 'Bills and Expenses (${expenses.length})',
              headers: [
                'Voucher',
                'Date',
                'Type',
                'Category',
                'Title',
                'Amount',
                'Notes',
              ],
              columnWidths: [1.2, 1.1, 0.9, 1.3, 1.8, 1.3, 2.3],
              rows: expenses.map((source) {
                final expense = Map<String, dynamic>.from(source);

                return [
                  '${isBill(expense) ? 'BILL' : 'EXP'}-'
                      '${expense['id'].toString().padLeft(6, '0')}',
                  formatDate(expense['expense_date']),
                  isBill(expense) ? 'Bill' : 'Expense',
                  expense['category']?.toString() ?? '-',
                  expense['title']?.toString() ?? '-',
                  formatAmount(numberValue(expense['amount'])),
                  expense['notes']?.toString() ?? '-',
                ];
              }).toList(),
            ),
            ...pdfDetailsTable(
              title: 'Complete Fund Ledger (${fundTransactions.length})',
              headers: [
                'ID',
                'Date',
                'Fund',
                'Transaction',
                'Amount',
                'Description',
                'Ref.',
              ],
              columnWidths: [0.6, 1.1, 0.9, 1.7, 1.2, 3, 0.7],
              rows: fundTransactions.map((transaction) {
                return [
                  transaction['id']?.toString() ?? '-',
                  formatDate(transaction['transaction_date']),
                  transaction['fund_type']?.toString() ?? '-',
                  transaction['transaction_type']?.toString() ?? '-',
                  formatAmount(numberValue(transaction['amount'])),
                  transaction['description']?.toString() ?? '-',
                  transaction['reference_id']?.toString() ?? '-',
                ];
              }).toList(),
            ),
            pw.SizedBox(height: 20),
            pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text('Prepared By: __________________________'),
                ),
                pw.SizedBox(width: 20),
                pw.Expanded(
                  child: pw.Text(
                    'Authorized Signature: __________________________',
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 8),
            pw.Center(
              child: pw.Text(
                'This is a computer-generated PFCO complete financial report.',
                style: const pw.TextStyle(
                  fontSize: 8,
                  color: PdfColors.grey700,
                ),
              ),
            ),
          ];
        },
      ),
    );

    return document.save();
  }

  bool canCreatePeriodReport() {
    if (SessionManager.canGenerateReports) return true;

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Permission denied: operators can view reports but cannot print or save them.',
          ),
        ),
      );
    }

    return false;
  }

  Future<void> printPeriodReport() async {
    if (!canCreatePeriodReport() || isCreatingPeriodPdf) return;

    setState(() => isCreatingPeriodPdf = true);

    try {
      final bytes = await buildPeriodPdf();

      await Printing.layoutPdf(
        name: 'PFCO_${reportPeriod.name}_Report_$periodFileName.pdf',
        onLayout: (_) async => bytes,
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not print period report: $error')),
      );
    } finally {
      if (mounted) setState(() => isCreatingPeriodPdf = false);
    }
  }

  Future<void> savePeriodReport() async {
    if (!canCreatePeriodReport() || isCreatingPeriodPdf) return;

    setState(() => isCreatingPeriodPdf = true);

    try {
      final bytes = await buildPeriodPdf();
      final suggestedName =
          'PFCO_${reportPeriod.name}_Report_$periodFileName.pdf';
      String? path = await FilePicker.saveFile(
        dialogTitle: 'Save PFCO report',
        fileName: suggestedName,
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );

      if (path == null) return;

      if (!path.toLowerCase().endsWith('.pdf')) {
        path = '$path.pdf';
      }

      await File(path).writeAsBytes(bytes, flush: true);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Report saved successfully:\n$path')),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save period report: $error')),
      );
    } finally {
      if (mounted) setState(() => isCreatingPeriodPdf = false);
    }
  }

  Widget periodFilterCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          spacing: 14,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 190,
              child: DropdownButtonFormField<ReportPeriod>(
                value: reportPeriod,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Report Type',
                  prefixIcon: Icon(Icons.date_range),
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: ReportPeriod.monthly,
                    child: Text('Monthly Report'),
                  ),
                  DropdownMenuItem(
                    value: ReportPeriod.yearly,
                    child: Text('Yearly Report'),
                  ),
                ],
                onChanged: (value) async {
                  if (value == null) return;

                  setState(() {
                    reportPeriod = value;

                    if (!availableMonths.contains(selectedMonth) &&
                        availableMonths.isNotEmpty) {
                      selectedMonth = availableMonths.first;
                    }
                  });

                  await loadPeriodReportData();
                },
              ),
            ),
            if (reportPeriod == ReportPeriod.monthly)
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<int>(
                  value: selectedMonth,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Month',
                    border: OutlineInputBorder(),
                  ),
                  items: availableMonths.map((month) {
                    return DropdownMenuItem(
                      value: month,
                      child: Text(monthNames[month - 1]),
                    );
                  }).toList(),
                  onChanged: (value) async {
                    if (value == null) return;

                    setState(() => selectedMonth = value);

                    await loadPeriodReportData();
                  },
                ),
              ),
            SizedBox(
              width: 135,
              child: DropdownButtonFormField<int>(
                value: selectedYear,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Year',
                  border: OutlineInputBorder(),
                ),
                items: availableYears.map((year) {
                  return DropdownMenuItem(value: year, child: Text('$year'));
                }).toList(),
                onChanged: (value) async {
                  if (value == null) return;

                  setState(() {
                    selectedYear = value;

                    if (availableMonths.isNotEmpty) {
                      selectedMonth = availableMonths.first;
                    }
                  });

                  await loadPeriodReportData();
                },
              ),
            ),
            OutlinedButton.icon(
              onPressed: loadReportData,
              icon: const Icon(Icons.refresh),
              label: const Text('REFRESH PERIOD'),
            ),
            ElevatedButton.icon(
              onPressed:
                  SessionManager.canGenerateReports && !isCreatingPeriodPdf
                  ? printPeriodReport
                  : null,
              icon: const Icon(Icons.print),
              label: const Text('PRINT PERIOD REPORT'),
            ),
            ElevatedButton.icon(
              onPressed:
                  SessionManager.canGenerateReports && !isCreatingPeriodPdf
                  ? savePeriodReport
                  : null,
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('SAVE PERIOD PDF'),
            ),
            Chip(
              avatar: const Icon(Icons.event, size: 18),
              label: Text(periodLabel),
            ),
          ],
        ),
      ),
    );
  }

  Widget periodSummarySection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$periodLabel Financial Activity',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              '${formatDate(periodStart.toIso8601String())} - '
              '${formatDate(periodEnd.subtract(const Duration(days: 1)).toIso8601String())}',
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 4),
            const Text(
              'Each loan is counted in its saved loan month. Future-dated loans are excluded until that month arrives.',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 18),
            responsiveSummaryGrid([
              summaryCard(
                title: 'Loans Issued',
                value: formatAmount(periodLoansIssued),
                icon: Icons.account_balance_wallet,
                color: Colors.blue,
              ),
              summaryCard(
                title: 'Payments Received',
                value: formatAmount(periodPaymentsReceived),
                icon: Icons.payments,
                color: Colors.green,
              ),
              summaryCard(
                title: 'Profit Received',
                value: formatAmount(periodProfitReceived),
                icon: Icons.trending_up,
                color: Colors.teal,
              ),
              summaryCard(
                title: 'Salaries Paid',
                value: formatAmount(periodSalariesPaid),
                icon: Icons.badge,
                color: Colors.purple,
              ),
              summaryCard(
                title: 'Bills Paid',
                value: formatAmount(periodBillsPaid),
                icon: Icons.receipt_long,
                color: Colors.orange,
              ),
              summaryCard(
                title: 'Other Expenses',
                value: formatAmount(periodOtherExpenses),
                icon: Icons.shopping_bag,
                color: Colors.red,
              ),
              summaryCard(
                title: 'Closing Farmer Fund',
                value: formatAmount(closingFarmerFund),
                icon: Icons.savings,
                color: Colors.indigo,
              ),
              summaryCard(
                title: 'Closing Administration Fund',
                value: formatAmount(closingHeadFund),
                icon: Icons.account_balance,
                color: Colors.brown,
              ),
              summaryCard(
                title: 'Period Transactions',
                value:
                    '${periodLoans.length + periodPayments.length + periodSalaries.length + periodExpenses.length}',
                icon: Icons.list_alt,
                color: Colors.blueGrey,
              ),
            ]),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!SessionManager.canAccessReports) {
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

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            NavigationHeader(
              title: 'Reports',

              subtitle: 'View detailed village loan statistics',

              onBack: widget.onBack,
            ),

            const SizedBox(height: 20),

            Wrap(
              alignment: WrapAlignment.end,
              spacing: 10,
              runSpacing: 10,
              children: [
                ElevatedButton.icon(
                  onPressed:
                      SessionManager.canGenerateReports && !isCreatingFullPdf
                      ? printDetailedReport
                      : null,

                  icon: const Icon(Icons.print),

                  label: const Text('PRINT DETAILED REPORT'),
                ),
                ElevatedButton.icon(
                  onPressed:
                      SessionManager.canGenerateReports && !isCreatingFullPdf
                      ? saveFullReport
                      : null,
                  icon: const Icon(Icons.save_alt),
                  label: const Text('SAVE FULL REPORT PDF'),
                ),
              ],
            ),

            if (isCreatingFullPdf) const LinearProgressIndicator(),

            const SizedBox(height: 20),

            periodFilterCard(),

            if (isCreatingPeriodPdf) const LinearProgressIndicator(),

            const SizedBox(height: 20),

            Expanded(
              child: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: loadReportData,

                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),

                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,

                          children: [
                            periodSummarySection(),

                            const SizedBox(height: 20),

                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(20),

                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,

                                  children: [
                                    Text(
                                      villageName,

                                      style: const TextStyle(
                                        fontSize: 24,

                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),

                                    const SizedBox(height: 8),

                                    const Text(
                                      'Village Fund Summary',

                                      style: TextStyle(
                                        color: Colors.grey,

                                        fontSize: 16,
                                      ),
                                    ),

                                    const SizedBox(height: 20),

                                    Row(
                                      children: [
                                        Expanded(
                                          child: summaryCard(
                                            title: 'Initial Fund',

                                            value: formatAmount(initialFund),

                                            icon: Icons.account_balance,

                                            color: Colors.indigo,
                                          ),
                                        ),

                                        const SizedBox(width: 15),

                                        Expanded(
                                          child: summaryCard(
                                            title: 'Available Fund',

                                            value: formatAmount(availableFund),

                                            icon: Icons.savings,

                                            color: Colors.green,
                                          ),
                                        ),
                                      ],
                                    ),

                                    const SizedBox(height: 15),

                                    Row(
                                      children: [
                                        Expanded(
                                          child: summaryCard(
                                            title: 'Total Loaned',

                                            value: formatAmount(totalLoaned),

                                            icon: Icons.account_balance_wallet,

                                            color: Colors.orange,
                                          ),
                                        ),

                                        const SizedBox(width: 15),

                                        Expanded(
                                          child: summaryCard(
                                            title: 'Total Remaining',

                                            value: formatAmount(totalRemaining),

                                            icon: Icons.pending_actions,

                                            color: Colors.red,
                                          ),
                                        ),
                                      ],
                                    ),

                                    const SizedBox(height: 15),

                                    Row(
                                      children: [
                                        Expanded(
                                          child: summaryCard(
                                            title: 'Total Repaid',

                                            value: formatAmount(totalPaid),

                                            icon: Icons.payments,

                                            color: Colors.blue,
                                          ),
                                        ),

                                        const SizedBox(width: 15),

                                        Expanded(
                                          child: summaryCard(
                                            title: 'Maximum Loan',

                                            value: formatAmount(
                                              maximumLoanAmount,
                                            ),

                                            icon: Icons.credit_score,

                                            color: Colors.purple,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            const SizedBox(height: 20),

                            const Text(
                              'System Statistics',

                              style: TextStyle(
                                fontSize: 22,

                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            const SizedBox(height: 15),

                            responsiveSummaryGrid([
                              summaryCard(
                                title: 'Total Borrowers',

                                value: totalBorrowers.toString(),

                                icon: Icons.people,

                                color: Colors.indigo,
                              ),

                              summaryCard(
                                title: 'Total Loans',

                                value: totalLoans.toString(),

                                icon: Icons.account_balance_wallet,

                                color: Colors.orange,
                              ),

                              summaryCard(
                                title: 'Active Loans',

                                value: activeLoans.toString(),

                                icon: Icons.pending_actions,

                                color: Colors.blue,
                              ),

                              summaryCard(
                                title: 'Completed Loans',

                                value: completedLoans.toString(),

                                icon: Icons.check_circle,

                                color: Colors.green,
                              ),

                              summaryCard(
                                title: 'Total Installments',

                                value: totalInstallments.toString(),

                                icon: Icons.calendar_month,

                                color: Colors.purple,
                              ),

                              summaryCard(
                                title: 'Paid Installments',

                                value: paidInstallments.toString(),

                                icon: Icons.check_circle_outline,

                                color: Colors.green,
                              ),

                              summaryCard(
                                title: 'Pending Installments',

                                value: pendingInstallments.toString(),

                                icon: Icons.hourglass_empty,

                                color: Colors.orange,
                              ),

                              summaryCard(
                                title: 'Overdue Installments',

                                value: overdueInstallments.toString(),

                                icon: Icons.warning,

                                color: Colors.red,
                              ),

                              summaryCard(
                                title: 'Total Payments',

                                value: totalPayments.toString(),

                                icon: Icons.payments,

                                color: Colors.teal,
                              ),
                            ]),

                            const SizedBox(height: 30),

                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(20),

                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,

                                  children: [
                                    const Text(
                                      'Report Information',

                                      style: TextStyle(
                                        fontSize: 20,

                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),

                                    const SizedBox(height: 15),

                                    const Text(
                                      'The full PFCO PDF report uses the voucher design and includes borrowers, loans, guarantors, installments, overdue records, payments, employees, salaries, bills, expenses, and the complete fund ledger.',

                                      style: TextStyle(
                                        color: Colors.grey,

                                        fontSize: 15,
                                      ),
                                    ),

                                    const SizedBox(height: 20),

                                    Wrap(
                                      spacing: 10,
                                      runSpacing: 10,
                                      children: [
                                        ElevatedButton.icon(
                                          onPressed:
                                              SessionManager
                                                      .canGenerateReports &&
                                                  !isCreatingFullPdf
                                              ? printDetailedReport
                                              : null,
                                          icon: const Icon(
                                            Icons.picture_as_pdf,
                                          ),
                                          label: const Text(
                                            'GENERATE FULL PDF REPORT',
                                          ),
                                        ),
                                        ElevatedButton.icon(
                                          onPressed:
                                              SessionManager
                                                      .canGenerateReports &&
                                                  !isCreatingFullPdf
                                              ? saveFullReport
                                              : null,
                                          icon: const Icon(Icons.save_alt),
                                          label: const Text(
                                            'SAVE FULL REPORT PDF',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            const SizedBox(height: 30),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FundBalances {
  final double farmer;

  final double head;

  const _FundBalances({required this.farmer, required this.head});
}
