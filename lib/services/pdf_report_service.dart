import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../database/database_helper.dart';

class PdfReportService {
  static Future<void> generateAndPrintReport() async {
    final db = await DatabaseHelper.database;

    final settingsResult = await db.query('village_settings', limit: 1);

    final borrowers = await db.query('borrowers', orderBy: 'name ASC');

    final loans = await db.rawQuery('''
      SELECT
        loans.*,
        borrowers.name AS borrower_name,
        borrowers.cnic,
        borrowers.phone,
        borrowers.address
      FROM loans
      INNER JOIN borrowers
      ON loans.borrower_id = borrowers.id
      ORDER BY borrowers.name ASC
    ''');

    final installments = await db.query(
      'installments',
      orderBy: 'loan_id ASC, installment_number ASC',
    );

    final payments = await db.rawQuery('''
      SELECT
        payments.*,
        borrowers.name AS borrower_name
      FROM payments
      INNER JOIN loans
      ON payments.loan_id = loans.id
      INNER JOIN borrowers
      ON loans.borrower_id = borrowers.id
      ORDER BY payments.payment_date ASC
    ''');

    String villageName = 'Village Loan System';

    double initialFund = 0;

    double maximumLoanAmount = 0;

    if (settingsResult.isNotEmpty) {
      villageName =
          settingsResult.first['village_name']?.toString() ??
          'Village Loan System';

      initialFund =
          (settingsResult.first['initial_fund'] as num?)?.toDouble() ?? 0;

      maximumLoanAmount =
          (settingsResult.first['maximum_loan_amount'] as num?)?.toDouble() ??
          0;
    }

    double totalLoaned = 0;

    double totalPaid = 0;

    double totalRemaining = 0;

    int activeLoans = 0;

    int completedLoans = 0;

    for (final loan in loans) {
      final loanAmount = (loan['loan_amount'] as num?)?.toDouble() ?? 0;

      final paid = (loan['total_paid'] as num?)?.toDouble() ?? 0;

      final remaining = (loan['remaining_amount'] as num?)?.toDouble() ?? 0;

      totalLoaned += loanAmount;

      totalPaid += paid;

      totalRemaining += remaining;

      if (loan['status'] == 'Active') {
        activeLoans++;
      } else if (loan['status'] == 'Completed') {
        completedLoans++;
      }
    }

    final availableFund = initialFund - totalRemaining;

    final pdf = pw.Document();

    final regularFont = pw.Font.helvetica();

    final boldFont = pw.Font.helveticaBold();

    String formatAmount(double amount) {
      return 'Rs. ${amount.toStringAsFixed(0)}';
    }

    String formatDate(String? date) {
      if (date == null || date.isEmpty) {
        return 'N/A';
      }

      try {
        final parsedDate = DateTime.parse(date);

        return '${parsedDate.day.toString().padLeft(2, '0')}/'
            '${parsedDate.month.toString().padLeft(2, '0')}/'
            '${parsedDate.year}';
      } catch (_) {
        return date;
      }
    }

    final installmentMap = <int, List<Map<String, dynamic>>>{};

    for (final installment in installments) {
      final loanId = installment['loan_id'] as int;

      installmentMap.putIfAbsent(loanId, () => []);

      installmentMap[loanId]!.add(installment);
    }

    final paymentMap = <int, List<Map<String, dynamic>>>{};

    for (final payment in payments) {
      final loanId = payment['loan_id'] as int;

      paymentMap.putIfAbsent(loanId, () => []);

      paymentMap[loanId]!.add(payment);
    }

    final overdueInstallments = installments.where((installment) {
      final status = installment['status']?.toString();

      final dueDateString = installment['due_date']?.toString();

      if (status == 'Paid' || dueDateString == null) {
        return false;
      }

      try {
        final dueDate = DateTime.parse(dueDateString);

        return dueDate.isBefore(DateTime.now());
      } catch (_) {
        return false;
      }
    }).toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,

        margin: const pw.EdgeInsets.all(30),

        header: (context) {
          return pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 15),

            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,

              children: [
                pw.Text(
                  villageName,

                  style: pw.TextStyle(font: boldFont, fontSize: 18),
                ),

                pw.Text(
                  'Village Loan Report',

                  style: pw.TextStyle(font: boldFont, fontSize: 14),
                ),
              ],
            ),
          );
        },

        footer: (context) {
          return pw.Container(
            margin: const pw.EdgeInsets.only(top: 15),

            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,

              children: [
                pw.Text(
                  'Generated: ${formatDate(DateTime.now().toIso8601String())}',
                  style: pw.TextStyle(font: regularFont, fontSize: 9),
                ),

                pw.Text(
                  'Page ${context.pageNumber} of ${context.pagesCount}',
                  style: pw.TextStyle(font: regularFont, fontSize: 9),
                ),
              ],
            ),
          );
        },

        build: (context) {
          return [
            pw.Center(
              child: pw.Text(
                'DETAILED VILLAGE LOAN REPORT',

                style: pw.TextStyle(font: boldFont, fontSize: 22),
              ),
            ),

            pw.SizedBox(height: 8),

            pw.Center(
              child: pw.Text(
                'Complete financial and borrower report',

                style: pw.TextStyle(font: regularFont, fontSize: 11),
              ),
            ),

            pw.SizedBox(height: 25),

            pw.Text(
              '1. VILLAGE FUND SUMMARY',

              style: pw.TextStyle(font: boldFont, fontSize: 16),
            ),

            pw.SizedBox(height: 10),

            pw.Table(
              border: pw.TableBorder.all(),

              children: [
                _summaryRow('Village Name', villageName, regularFont, boldFont),

                _summaryRow(
                  'Initial Village Fund',
                  formatAmount(initialFund),
                  regularFont,
                  boldFont,
                ),

                _summaryRow(
                  'Maximum Loan Per Borrower',
                  formatAmount(maximumLoanAmount),
                  regularFont,
                  boldFont,
                ),

                _summaryRow(
                  'Total Amount Loaned',
                  formatAmount(totalLoaned),
                  regularFont,
                  boldFont,
                ),

                _summaryRow(
                  'Total Amount Repaid',
                  formatAmount(totalPaid),
                  regularFont,
                  boldFont,
                ),

                _summaryRow(
                  'Total Remaining With Borrowers',
                  formatAmount(totalRemaining),
                  regularFont,
                  boldFont,
                ),

                _summaryRow(
                  'Available Village Fund',
                  formatAmount(availableFund < 0 ? 0 : availableFund),
                  regularFont,
                  boldFont,
                ),
              ],
            ),

            pw.SizedBox(height: 25),

            pw.Text(
              '2. SYSTEM STATISTICS',

              style: pw.TextStyle(font: boldFont, fontSize: 16),
            ),

            pw.SizedBox(height: 10),

            pw.Table(
              border: pw.TableBorder.all(),

              children: [
                _summaryRow(
                  'Total Borrowers',
                  borrowers.length.toString(),
                  regularFont,
                  boldFont,
                ),

                _summaryRow(
                  'Total Loans',
                  loans.length.toString(),
                  regularFont,
                  boldFont,
                ),

                _summaryRow(
                  'Active Loans',
                  activeLoans.toString(),
                  regularFont,
                  boldFont,
                ),

                _summaryRow(
                  'Completed Loans',
                  completedLoans.toString(),
                  regularFont,
                  boldFont,
                ),

                _summaryRow(
                  'Total Installments',
                  installments.length.toString(),
                  regularFont,
                  boldFont,
                ),

                _summaryRow(
                  'Total Payments',
                  payments.length.toString(),
                  regularFont,
                  boldFont,
                ),

                _summaryRow(
                  'Overdue Installments',
                  overdueInstallments.length.toString(),
                  regularFont,
                  boldFont,
                ),
              ],
            ),

            pw.SizedBox(height: 25),

            pw.Text(
              '3. BORROWER DETAILS',

              style: pw.TextStyle(font: boldFont, fontSize: 16),
            ),

            pw.SizedBox(height: 10),

            ...borrowers.map((borrower) {
              final borrowerId = borrower['id'] as int;

              final borrowerLoans = loans.where(
                (loan) => loan['borrower_id'] == borrowerId,
              );

              return pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 15),

                padding: const pw.EdgeInsets.all(10),

                decoration: pw.BoxDecoration(border: pw.Border.all()),

                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,

                  children: [
                    pw.Text(
                      borrower['name']?.toString() ?? 'Unknown Borrower',

                      style: pw.TextStyle(font: boldFont, fontSize: 14),
                    ),

                    pw.SizedBox(height: 6),

                    pw.Text(
                      'CNIC: ${borrower['cnic'] ?? 'N/A'}',

                      style: pw.TextStyle(font: regularFont),
                    ),

                    pw.Text(
                      'Phone: ${borrower['phone'] ?? 'N/A'}',

                      style: pw.TextStyle(font: regularFont),
                    ),

                    pw.Text(
                      'Address: ${borrower['address'] ?? 'N/A'}',

                      style: pw.TextStyle(font: regularFont),
                    ),

                    pw.SizedBox(height: 8),

                    pw.Text(
                      'Loans: ${borrowerLoans.length}',

                      style: pw.TextStyle(font: boldFont),
                    ),
                  ],
                ),
              );
            }),

            pw.SizedBox(height: 10),

            pw.Text(
              '4. COMPLETE LOAN DETAILS',

              style: pw.TextStyle(font: boldFont, fontSize: 16),
            ),

            pw.SizedBox(height: 10),

            ...loans.map((loan) {
              final loanId = loan['id'] as int;

              final loanAmount = (loan['loan_amount'] as num?)?.toDouble() ?? 0;

              final loanPaid = (loan['total_paid'] as num?)?.toDouble() ?? 0;

              final loanRemaining =
                  (loan['remaining_amount'] as num?)?.toDouble() ?? 0;

              final loanInstallments = installmentMap[loanId] ?? [];

              final loanPayments = paymentMap[loanId] ?? [];

              return pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 20),

                padding: const pw.EdgeInsets.all(10),

                decoration: pw.BoxDecoration(border: pw.Border.all()),

                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,

                  children: [
                    pw.Text(
                      'Borrower: '
                      '${loan['borrower_name']}',

                      style: pw.TextStyle(font: boldFont, fontSize: 14),
                    ),

                    pw.Text(
                      'CNIC: ${loan['cnic'] ?? 'N/A'}',

                      style: pw.TextStyle(font: regularFont),
                    ),

                    pw.Text(
                      'Phone: ${loan['phone'] ?? 'N/A'}',

                      style: pw.TextStyle(font: regularFont),
                    ),

                    pw.SizedBox(height: 8),

                    pw.Text(
                      'Loan ID: ${loan['id']}',

                      style: pw.TextStyle(font: boldFont),
                    ),

                    pw.Text(
                      'Loan Date: '
                      '${formatDate(loan['loan_date']?.toString())}',

                      style: pw.TextStyle(font: regularFont),
                    ),

                    pw.Text(
                      'Loan Amount: '
                      '${formatAmount(loanAmount)}',

                      style: pw.TextStyle(font: regularFont),
                    ),

                    pw.Text(
                      'Total Paid: '
                      '${formatAmount(loanPaid)}',

                      style: pw.TextStyle(font: regularFont),
                    ),

                    pw.Text(
                      'Remaining: '
                      '${formatAmount(loanRemaining)}',

                      style: pw.TextStyle(font: regularFont),
                    ),

                    pw.Text(
                      'Status: ${loan['status']}',

                      style: pw.TextStyle(font: boldFont),
                    ),

                    pw.SizedBox(height: 12),

                    pw.Text(
                      'INSTALLMENT SCHEDULE',

                      style: pw.TextStyle(font: boldFont, fontSize: 11),
                    ),

                    pw.SizedBox(height: 5),

                    if (loanInstallments.isEmpty)
                      pw.Text(
                        'No installments found',
                        style: pw.TextStyle(font: regularFont),
                      )
                    else
                      pw.Table.fromTextArray(
                        border: pw.TableBorder.all(),

                        headers: [
                          'No.',
                          'Amount',
                          'Paid',
                          'Remaining',
                          'Due Date',
                          'Status',
                        ],

                        data: loanInstallments.map((installment) {
                          final amount =
                              (installment['amount'] as num?)?.toDouble() ?? 0;

                          final paid =
                              (installment['paid_amount'] as num?)
                                  ?.toDouble() ??
                              0;

                          return [
                            installment['installment_number'].toString(),

                            formatAmount(amount),

                            formatAmount(paid),

                            formatAmount(amount - paid),

                            formatDate(installment['due_date']?.toString()),

                            installment['status'].toString(),
                          ];
                        }).toList(),
                      ),

                    pw.SizedBox(height: 12),

                    pw.Text(
                      'PAYMENT HISTORY',

                      style: pw.TextStyle(font: boldFont, fontSize: 11),
                    ),

                    pw.SizedBox(height: 5),

                    if (loanPayments.isEmpty)
                      pw.Text(
                        'No payments recorded',
                        style: pw.TextStyle(font: regularFont),
                      )
                    else
                      pw.Table.fromTextArray(
                        border: pw.TableBorder.all(),

                        headers: ['Amount', 'Date', 'Notes'],

                        data: loanPayments.map((payment) {
                          return [
                            formatAmount(
                              (payment['amount'] as num?)?.toDouble() ?? 0,
                            ),

                            formatDate(payment['payment_date']?.toString()),

                            payment['notes']?.toString() ?? '',
                          ];
                        }).toList(),
                      ),
                  ],
                ),
              );
            }),

            pw.SizedBox(height: 10),

            pw.Text(
              '5. OVERDUE INSTALLMENTS',

              style: pw.TextStyle(font: boldFont, fontSize: 16),
            ),

            pw.SizedBox(height: 10),

            if (overdueInstallments.isEmpty)
              pw.Text(
                'There are currently no overdue installments.',
                style: pw.TextStyle(font: regularFont),
              )
            else
              pw.Table.fromTextArray(
                border: pw.TableBorder.all(),

                headers: [
                  'Loan ID',
                  'Installment',
                  'Amount',
                  'Paid',
                  'Remaining',
                  'Due Date',
                  'Status',
                ],

                data: overdueInstallments.map((installment) {
                  final amount =
                      (installment['amount'] as num?)?.toDouble() ?? 0;

                  final paid =
                      (installment['paid_amount'] as num?)?.toDouble() ?? 0;

                  return [
                    installment['loan_id'].toString(),

                    installment['installment_number'].toString(),

                    formatAmount(amount),

                    formatAmount(paid),

                    formatAmount(amount - paid),

                    formatDate(installment['due_date']?.toString()),

                    installment['status'].toString(),
                  ];
                }).toList(),
              ),

            pw.SizedBox(height: 25),

            pw.Center(
              child: pw.Text(
                'END OF REPORT',

                style: pw.TextStyle(font: boldFont, fontSize: 12),
              ),
            ),
          ];
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async {
        return pdf.save();
      },
    );
  }

  static pw.TableRow _summaryRow(
    String title,
    String value,
    pw.Font regularFont,
    pw.Font boldFont,
  ) {
    return pw.TableRow(
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.all(7),

          child: pw.Text(title, style: pw.TextStyle(font: boldFont)),
        ),

        pw.Padding(
          padding: const pw.EdgeInsets.all(7),

          child: pw.Text(value, style: pw.TextStyle(font: regularFont)),
        ),
      ],
    );
  }
}
