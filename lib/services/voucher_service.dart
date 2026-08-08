import 'dart:io';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../database/database_helper.dart';
import 'session_manager.dart';

class VoucherService {
  VoucherService._();

  // ============================================================
  // FORMAT HELPERS
  // ============================================================

  static String twoDigits(int value) {
    return value.toString().padLeft(2, '0');
  }

  static String formatDateTime(DateTime dateTime) {
    return '${twoDigits(dateTime.day)}-'
        '${twoDigits(dateTime.month)}-'
        '${dateTime.year} '
        '${twoDigits(dateTime.hour)}:'
        '${twoDigits(dateTime.minute)}';
  }

  static String formatDate(DateTime dateTime) {
    return '${twoDigits(dateTime.day)}-'
        '${twoDigits(dateTime.month)}-'
        '${dateTime.year}';
  }

  static String formatAmount(num amount) {
    final roundedAmount = amount.round();
    final amountText = roundedAmount.toString();

    final buffer = StringBuffer();

    for (int i = 0; i < amountText.length; i++) {
      final remainingCharacters = amountText.length - i;

      buffer.write(amountText[i]);

      if (remainingCharacters > 1 && remainingCharacters % 3 == 1) {
        buffer.write(',');
      }
    }

    return 'Rs. ${buffer.toString()}';
  }

  static String createVoucherNumber({
    required int loanId,
    required DateTime printedOn,
  }) {
    final datePart =
        '${printedOn.year}'
        '${twoDigits(printedOn.month)}'
        '${twoDigits(printedOn.day)}';

    final loanPart = loanId.toString().padLeft(5, '0');

    return 'LN-$datePart-$loanPart';
  }

  // ============================================================
  // LOAD VILLAGE SETTINGS
  // ============================================================

  static Future<Map<String, dynamic>> loadVillageSettings() async {
    final db = await DatabaseHelper.database;

    final result = await db.query('village_settings', limit: 1);

    if (result.isEmpty) {
      return <String, dynamic>{};
    }

    return Map<String, dynamic>.from(result.first);
  }

  // ============================================================
  // LOAD LOGO
  // ============================================================

  static Future<Uint8List?> loadLogoBytes(String? logoPath) async {
    if (logoPath == null || logoPath.trim().isEmpty) {
      return null;
    }

    try {
      final logoFile = File(logoPath);

      if (!await logoFile.exists()) {
        return null;
      }

      return await logoFile.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  // ============================================================
  // PDF WIDGET HELPERS
  // ============================================================

  static pw.Widget buildLabelValue({
    required String label,
    required String value,
    double labelWidth = 125,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: labelWidth,
            child: pw.Text(
              label,
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.Expanded(
            child: pw.Text(value, style: const pw.TextStyle(fontSize: 10)),
          ),
        ],
      ),
    );
  }

  static pw.Widget buildSectionTitle(String title) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: const pw.BoxDecoration(color: PdfColors.grey200),
      child: pw.Text(
        title,
        style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
      ),
    );
  }

  static pw.Widget buildLogo({required Uint8List? logoBytes}) {
    if (logoBytes != null) {
      return pw.Container(
        width: 80,
        height: 80,
        padding: const pw.EdgeInsets.all(5),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey500),
        ),
        child: pw.Image(pw.MemoryImage(logoBytes), fit: pw.BoxFit.contain),
      );
    }

    return pw.Container(
      width: 80,
      height: 80,
      alignment: pw.Alignment.center,
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey500),
      ),
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        children: [
          pw.Text(
            'PFCO',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            'LOGO',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // BUILD LOAN VOUCHER PDF
  // ============================================================

  static Future<Uint8List> buildLoanVoucherPdf({
    required Map<String, dynamic> loan,
  }) async {
    final printedOn = DateTime.now();

    final loanId = int.tryParse(loan['id']?.toString() ?? '') ?? 0;

    final borrowerId = int.tryParse(loan['borrower_id']?.toString() ?? '') ?? 0;

    final loanAmount = (loan['loan_amount'] as num?)?.toDouble() ?? 0.0;

    final expectedProfit = (loan['expected_profit'] as num?)?.toDouble() ?? 0.0;

    final totalRecoverable = loanAmount + expectedProfit;

    final settings = await loadVillageSettings();

    final villageName =
        settings['village_name']?.toString().trim().isNotEmpty == true
        ? settings['village_name'].toString().trim()
        : 'Village name not configured';

    final logoPath = settings['logo_path']?.toString();

    final logoBytes = await loadLogoBytes(logoPath);

    final voucherNumber = createVoucherNumber(
      loanId: loanId,
      printedOn: printedOn,
    );

    final printedBy = SessionManager.username;

    final loanDate =
        DateTime.tryParse(loan['loan_date']?.toString() ?? '') ?? printedOn;

    final borrowerName = loan['name']?.toString() ?? 'Not provided';

    final borrowerCnic = loan['cnic']?.toString() ?? 'Not provided';

    final borrowerPhone = loan['phone']?.toString() ?? 'Not provided';

    final borrowerAddress = loan['address']?.toString() ?? 'Not provided';

    final guarantorName = loan['guarantor_name']?.toString() ?? 'Not provided';

    final guarantorCnic = loan['guarantor_cnic']?.toString() ?? 'Not provided';

    final guarantorPhone =
        loan['guarantor_phone']?.toString() ?? 'Not provided';

    final guarantorAddress =
        loan['guarantor_address']?.toString() ?? 'Not provided';

    final loanStatus = loan['status']?.toString() ?? 'Unknown';

    final qrCodeData = [
      'PFCO FUND MANAGEMENT SYSTEM',
      'Voucher Number: $voucherNumber',
      'Loan ID: $loanId',
      'Borrower ID: $borrowerId',
      'Borrower Name: $borrowerName',
      'CNIC: $borrowerCnic',
      'Loan Amount: ${loanAmount.toStringAsFixed(2)}',
      'Total Recoverable: ${totalRecoverable.toStringAsFixed(2)}',
      'Loan Date: ${loanDate.toIso8601String()}',
      'Printed By: $printedBy',
      'Printed On: ${printedOn.toIso8601String()}',
    ].join('\n');

    final pdfDocument = pw.Document(
      title: 'PFCO Loan Voucher $voucherNumber',
      author: 'PFCO Fund Management System',
      subject: 'Loan Disbursement Voucher',
      creator: 'PFCO Fund Management System',
    );

    pdfDocument.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(35),
        build: (context) {
          return pw.Container(
            padding: const pw.EdgeInsets.all(20),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(width: 1.2, color: PdfColors.black),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                // ==================================================
                // HEADER
                // ==================================================
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    buildLogo(logoBytes: logoBytes),

                    pw.SizedBox(width: 15),

                    pw.Expanded(
                      child: pw.Column(
                        children: [
                          pw.Text(
                            'PFCO FUND MANAGEMENT SYSTEM',
                            textAlign: pw.TextAlign.center,
                            style: pw.TextStyle(
                              fontSize: 20,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),

                          pw.SizedBox(height: 6),

                          pw.Text(
                            'LOAN DISBURSEMENT VOUCHER',
                            textAlign: pw.TextAlign.center,
                            style: pw.TextStyle(
                              fontSize: 14,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),

                          pw.SizedBox(height: 5),

                          pw.Text(
                            villageName,
                            textAlign: pw.TextAlign.center,
                            style: const pw.TextStyle(fontSize: 10),
                          ),
                        ],
                      ),
                    ),

                    // Keeps the title visually centered.
                    pw.SizedBox(width: 95),
                  ],
                ),

                pw.SizedBox(height: 15),

                pw.Divider(thickness: 1),

                pw.SizedBox(height: 8),

                // ==================================================
                // VOUCHER INFORMATION
                // ==================================================
                pw.Row(
                  children: [
                    pw.Expanded(
                      child: buildLabelValue(
                        label: 'Voucher No.',
                        value: voucherNumber,
                      ),
                    ),

                    pw.SizedBox(width: 15),

                    pw.Expanded(
                      child: buildLabelValue(
                        label: 'Loan ID',
                        value: loanId.toString(),
                      ),
                    ),
                  ],
                ),

                pw.Row(
                  children: [
                    pw.Expanded(
                      child: buildLabelValue(
                        label: 'Loan Date',
                        value: formatDate(loanDate),
                      ),
                    ),

                    pw.SizedBox(width: 15),

                    pw.Expanded(
                      child: buildLabelValue(
                        label: 'Status',
                        value: loanStatus,
                      ),
                    ),
                  ],
                ),

                pw.SizedBox(height: 12),

                // ==================================================
                // BORROWER DETAILS
                // ==================================================
                pw.Container(
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey500),
                  ),
                  child: pw.Column(
                    children: [
                      buildSectionTitle('BORROWER DETAILS'),

                      pw.Padding(
                        padding: const pw.EdgeInsets.all(10),
                        child: pw.Column(
                          children: [
                            buildLabelValue(
                              label: 'Borrower Name',
                              value: borrowerName,
                            ),

                            buildLabelValue(
                              label: 'Borrower ID',
                              value: borrowerId.toString(),
                            ),

                            buildLabelValue(label: 'CNIC', value: borrowerCnic),

                            buildLabelValue(
                              label: 'Phone',
                              value: borrowerPhone,
                            ),

                            buildLabelValue(
                              label: 'Address',
                              value: borrowerAddress,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                pw.SizedBox(height: 12),

                // ==================================================
                // GUARANTOR DETAILS
                // ==================================================
                pw.Container(
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey500),
                  ),
                  child: pw.Column(
                    children: [
                      buildSectionTitle('GUARANTOR DETAILS'),

                      pw.Padding(
                        padding: const pw.EdgeInsets.all(10),
                        child: pw.Column(
                          children: [
                            buildLabelValue(
                              label: 'Guarantor Name',
                              value: guarantorName,
                            ),

                            buildLabelValue(
                              label: 'Guarantor CNIC',
                              value: guarantorCnic,
                            ),

                            buildLabelValue(
                              label: 'Guarantor Phone',
                              value: guarantorPhone,
                            ),

                            buildLabelValue(
                              label: 'Guarantor Address',
                              value: guarantorAddress,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                pw.SizedBox(height: 12),

                // ==================================================
                // LOAN AMOUNTS
                // ==================================================
                pw.Container(
                  padding: const pw.EdgeInsets.all(14),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey100,
                    border: pw.Border.all(color: PdfColors.black),
                  ),
                  child: pw.Column(
                    children: [
                      pw.Row(
                        children: [
                          pw.Expanded(
                            child: pw.Text(
                              'Loan Amount',
                              style: pw.TextStyle(
                                fontSize: 12,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ),

                          pw.Text(
                            formatAmount(loanAmount),
                            style: pw.TextStyle(
                              fontSize: 12,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ],
                      ),

                      pw.SizedBox(height: 10),

                      pw.Divider(),

                      pw.SizedBox(height: 10),

                      pw.Row(
                        children: [
                          pw.Expanded(
                            child: pw.Text(
                              'Total Recoverable Amount',
                              style: pw.TextStyle(
                                fontSize: 13,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ),

                          pw.Text(
                            formatAmount(totalRecoverable),
                            style: pw.TextStyle(
                              fontSize: 13,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                pw.Spacer(),

                pw.Divider(),

                pw.SizedBox(height: 10),

                // ==================================================
                // PRINT DETAILS AND QR CODE
                // ==================================================
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          buildLabelValue(
                            label: 'Printed By',
                            value: printedBy,
                            labelWidth: 85,
                          ),

                          buildLabelValue(
                            label: 'Printed On',
                            value: formatDateTime(printedOn),
                            labelWidth: 85,
                          ),

                          pw.SizedBox(height: 5),

                          pw.Text(
                            'This voucher was generated electronically by '
                            'PFCO Fund Management System.',
                            style: const pw.TextStyle(
                              fontSize: 8,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ],
                      ),
                    ),

                    pw.SizedBox(width: 20),

                    pw.Column(
                      children: [
                        pw.BarcodeWidget(
                          barcode: pw.Barcode.qrCode(),
                          data: qrCodeData,
                          width: 95,
                          height: 95,
                        ),

                        pw.SizedBox(height: 4),

                        pw.Text(
                          'Scan for loan details',
                          style: const pw.TextStyle(fontSize: 7),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );

    return pdfDocument.save();
  }

  // ============================================================
  // PRINT LOAN VOUCHER
  // ============================================================

  static Future<void> printLoanVoucher({
    required Map<String, dynamic> loan,
  }) async {
    final loanId = int.tryParse(loan['id']?.toString() ?? '') ?? 0;

    final printedOn = DateTime.now();

    final voucherNumber = createVoucherNumber(
      loanId: loanId,
      printedOn: printedOn,
    );

    await Printing.layoutPdf(
      name: 'PFCO_Loan_Voucher_$loanId.pdf',
      onLayout: (PdfPageFormat pageFormat) async {
        return buildLoanVoucherPdf(loan: loan);
      },
    );

    // ==========================================================
    // AUDIT LOG
    // ==========================================================

    try {
      await DatabaseHelper.addAuditLog(
        userId: SessionManager.userId,
        username: SessionManager.username,
        action: 'PRINT',
        module: 'Loan Vouchers',
        recordId: loanId,
        description:
            'Printed loan voucher $voucherNumber for '
            '${loan['name'] ?? 'Unknown borrower'}.',
        newData: {
          'voucher_number': voucherNumber,
          'loan_id': loanId,
          'borrower_id': loan['borrower_id'],
          'borrower_name': loan['name'],
          'printed_by': SessionManager.username,
          'printed_on': printedOn.toIso8601String(),
        },
      );
    } catch (_) {
      // A failed audit log should not stop voucher printing.
    }
  }

  // ============================================================
  // SHARE OR SAVE LOAN VOUCHER
  // ============================================================

  static Future<void> shareLoanVoucher({
    required Map<String, dynamic> loan,
  }) async {
    final loanId = int.tryParse(loan['id']?.toString() ?? '') ?? 0;

    final pdfBytes = await buildLoanVoucherPdf(loan: loan);

    await Printing.sharePdf(
      bytes: pdfBytes,
      filename: 'PFCO_Loan_Voucher_$loanId.pdf',
    );
  }
}
