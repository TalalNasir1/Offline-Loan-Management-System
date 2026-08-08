import 'dart:io';

import 'package:excel/excel.dart';

import '../database/database_helper.dart';
import 'session_manager.dart';

class ExcelImportService {
  ExcelImportService._();

  // ============================================================
  // REQUIRED SHEET NAMES
  // ============================================================

  static const String borrowersSheetName = 'Borrowers';
  static const String loansSheetName = 'Loans';
  static const String installmentsSheetName = 'Installments';

  // ============================================================
  // ANALYZE EXCEL FILE
  // ============================================================

  static Future<ExcelImportPreview> analyzeFile(String filePath) async {
    final errors = <String>[];
    final warnings = <String>[];

    final borrowerRows = <BorrowerImportRow>[];
    final loanRows = <LoanImportRow>[];
    final installmentRows = <InstallmentImportRow>[];

    try {
      final file = File(filePath);

      if (!await file.exists()) {
        return ExcelImportPreview(
          filePath: filePath,
          borrowers: const [],
          loans: const [],
          installments: const [],
          errors: const ['The selected Excel file does not exist.'],
          warnings: const [],
        );
      }

      final extension = filePath.toLowerCase();

      if (!extension.endsWith('.xlsx') && !extension.endsWith('.xls')) {
        return ExcelImportPreview(
          filePath: filePath,
          borrowers: const [],
          loans: const [],
          installments: const [],
          errors: const [
            'Invalid file type. Please select an .xlsx or .xls file.',
          ],
          warnings: const [],
        );
      }

      final bytes = await file.readAsBytes();
      final excel = Excel.decodeBytes(bytes);

      final borrowerSheet = _findSheet(excel, borrowersSheetName);

      final loanSheet = _findSheet(excel, loansSheetName);

      final installmentSheet = _findSheet(excel, installmentsSheetName);

      if (borrowerSheet == null) {
        errors.add('Required sheet "$borrowersSheetName" was not found.');
      }

      if (loanSheet == null) {
        errors.add('Required sheet "$loansSheetName" was not found.');
      }

      if (installmentSheet == null) {
        errors.add('Required sheet "$installmentsSheetName" was not found.');
      }

      if (errors.isNotEmpty) {
        return ExcelImportPreview(
          filePath: filePath,
          borrowers: const [],
          loans: const [],
          installments: const [],
          errors: errors,
          warnings: warnings,
        );
      }

      borrowerRows.addAll(_readBorrowerSheet(borrowerSheet!, errors, warnings));

      loanRows.addAll(_readLoanSheet(loanSheet!, errors, warnings));

      installmentRows.addAll(
        _readInstallmentSheet(installmentSheet!, errors, warnings),
      );

      await _validateAllData(
        borrowers: borrowerRows,
        loans: loanRows,
        installments: installmentRows,
        errors: errors,
        warnings: warnings,
      );
    } catch (error) {
      errors.add('Unable to read the Excel workbook: $error');
    }

    return ExcelImportPreview(
      filePath: filePath,
      borrowers: borrowerRows,
      loans: loanRows,
      installments: installmentRows,
      errors: errors,
      warnings: warnings,
    );
  }

  // ============================================================
  // IMPORT VALIDATED DATA
  // ============================================================

  static Future<ExcelImportResult> importData(
    ExcelImportPreview preview,
  ) async {
    if (!preview.isValid) {
      throw StateError(
        'The Excel file contains validation errors and cannot be imported.',
      );
    }

    final database = await DatabaseHelper.database;

    int borrowersImported = 0;
    int loansImported = 0;
    int installmentsImported = 0;

    final borrowerIdByCode = <String, int>{};
    final loanIdByCode = <String, int>{};

    await database.transaction((transaction) async {
      // ========================================================
      // IMPORT BORROWERS
      // ========================================================

      for (final borrower in preview.borrowers) {
        final existing = await transaction.query(
          'borrowers',
          columns: ['id'],
          where: 'cnic = ?',
          whereArgs: [_normalizeCnic(borrower.cnic)],
          limit: 1,
        );

        int borrowerId;

        if (existing.isNotEmpty) {
          borrowerId = existing.first['id'] as int;
        } else {
          borrowerId = await transaction.insert('borrowers', {
            'name': borrower.name,
            'father_husband_name': borrower.fatherHusbandName,
            'cnic': borrower.cnic,
            'phone': borrower.phone,
            'address': borrower.address,
          });

          borrowersImported++;
        }

        borrowerIdByCode[_normalizeCode(borrower.borrowerCode)] = borrowerId;
      }

      // ========================================================
      // IMPORT LOANS
      // ========================================================

      for (final loan in preview.loans) {
        final borrowerId = borrowerIdByCode[_normalizeCode(loan.borrowerCode)];

        if (borrowerId == null) {
          throw StateError(
            'Borrower code ${loan.borrowerCode} was not imported.',
          );
        }

        final relatedInstallments = preview.installments.where((installment) {
          return _normalizeCode(installment.loanCode) ==
              _normalizeCode(loan.loanCode);
        }).toList();

        final totalPaid = relatedInstallments.fold<double>(
          0,
          (total, installment) => total + installment.paidAmount,
        );

        final totalRecoverable = loan.loanAmount + loan.expectedProfit;

        final principalPaid = totalPaid > loan.loanAmount
            ? loan.loanAmount
            : totalPaid;

        final profitPaid = totalPaid > loan.loanAmount
            ? totalPaid - loan.loanAmount
            : 0.0;

        final remainingAmount = totalRecoverable - totalPaid;

        final calculatedStatus = remainingAmount <= 0.01
            ? 'Completed'
            : loan.status;

        final loanId = await transaction.insert('loans', {
          'borrower_id': borrowerId,
          'loan_amount': loan.loanAmount,
          'expected_profit': loan.expectedProfit,
          'principal_paid': principalPaid,
          'profit_paid': profitPaid,
          'total_paid': totalPaid,
          'remaining_amount': remainingAmount < 0 ? 0.0 : remainingAmount,
          'loan_date': loan.loanDate.toIso8601String(),
          'status': calculatedStatus,
          'guarantor_name': loan.guarantorName,
          'guarantor_cnic': loan.guarantorCnic,
          'guarantor_phone': loan.guarantorPhone,
          'guarantor_address': loan.guarantorAddress,
        });

        loanIdByCode[_normalizeCode(loan.loanCode)] = loanId;

        await transaction.insert('fund_transactions', {
          'fund_type': 'FARMER',
          'transaction_type': 'LOAN_ISSUED',
          'amount': loan.loanAmount,
          'description': 'Loan imported from Excel for borrower ID $borrowerId',
          'transaction_date': loan.loanDate.toIso8601String(),
          'reference_id': loanId,
        });

        loansImported++;
      }

      // ========================================================
      // IMPORT INSTALLMENTS
      // ========================================================

      for (final installment in preview.installments) {
        final loanId = loanIdByCode[_normalizeCode(installment.loanCode)];

        if (loanId == null) {
          throw StateError(
            'Loan code ${installment.loanCode} was not imported.',
          );
        }

        await transaction.insert('installments', {
          'loan_id': loanId,
          'installment_number': installment.installmentNumber,
          'amount': installment.amount,
          'due_date': installment.dueDate.toIso8601String(),
          'paid_amount': installment.paidAmount,
          'status': _calculateInstallmentStatus(
            amount: installment.amount,
            paidAmount: installment.paidAmount,
            suppliedStatus: installment.status,
          ),
        });

        installmentsImported++;
      }
    });

    try {
      await DatabaseHelper.addAuditLog(
        userId: SessionManager.userId,
        username: SessionManager.username,
        action: 'IMPORT',
        module: 'Excel Data Import',
        description:
            'Imported $borrowersImported borrowers, '
            '$loansImported loans and '
            '$installmentsImported installments from Excel.',
        newData: {
          'file_path': preview.filePath,
          'borrowers_in_file': preview.borrowers.length,
          'borrowers_imported': borrowersImported,
          'loans_imported': loansImported,
          'installments_imported': installmentsImported,
          'warnings': preview.warnings,
          'imported_by': SessionManager.username,
          'imported_on': DateTime.now().toIso8601String(),
        },
      );
    } catch (_) {
      // Audit failure must not reverse a completed import.
    }

    return ExcelImportResult(
      borrowersImported: borrowersImported,
      loansImported: loansImported,
      installmentsImported: installmentsImported,
      warnings: preview.warnings,
    );
  }

  // ============================================================
  // FIND SHEET
  // ============================================================

  static Sheet? _findSheet(Excel excel, String expectedName) {
    for (final sheetName in excel.tables.keys) {
      if (_normalizeHeader(sheetName) == _normalizeHeader(expectedName)) {
        return excel.tables[sheetName];
      }
    }

    return null;
  }

  // ============================================================
  // READ BORROWERS SHEET
  // ============================================================

  static List<BorrowerImportRow> _readBorrowerSheet(
    Sheet sheet,
    List<String> errors,
    List<String> warnings,
  ) {
    final result = <BorrowerImportRow>[];

    if (sheet.rows.isEmpty) {
      errors.add('The "$borrowersSheetName" sheet is empty.');

      return result;
    }

    final headers = _createHeaderMap(sheet.rows.first);

    final borrowerCodeColumn = _findHeaderIndex(headers, [
      'borrower code',
      'borrower id',
      'code',
    ]);

    final nameColumn = _findHeaderIndex(headers, ['name', 'borrower name']);

    final fatherColumn = _findHeaderIndex(headers, [
      'father husband name',
      'father/husband name',
      'father name',
      'husband name',
    ]);

    final cnicColumn = _findHeaderIndex(headers, ['cnic', 'borrower cnic']);

    final phoneColumn = _findHeaderIndex(headers, [
      'phone',
      'mobile',
      'phone number',
      'mobile number',
    ]);

    final addressColumn = _findHeaderIndex(headers, [
      'address',
      'borrower address',
    ]);

    _requireColumn(
      borrowerCodeColumn,
      borrowersSheetName,
      'Borrower Code',
      errors,
    );

    _requireColumn(nameColumn, borrowersSheetName, 'Name', errors);

    _requireColumn(cnicColumn, borrowersSheetName, 'CNIC', errors);

    if (borrowerCodeColumn == null ||
        nameColumn == null ||
        cnicColumn == null) {
      return result;
    }

    for (int index = 1; index < sheet.rows.length; index++) {
      final row = sheet.rows[index];
      final excelRowNumber = index + 1;

      if (_isEmptyRow(row)) {
        continue;
      }

      final borrowerCode = _cellText(_cellAt(row, borrowerCodeColumn));

      final name = _cellText(_cellAt(row, nameColumn));

      final fatherHusbandName = fatherColumn == null
          ? ''
          : _cellText(_cellAt(row, fatherColumn));

      final cnic = _cellText(_cellAt(row, cnicColumn));

      final phone = phoneColumn == null
          ? ''
          : _cellText(_cellAt(row, phoneColumn));

      final address = addressColumn == null
          ? ''
          : _cellText(_cellAt(row, addressColumn));

      if (borrowerCode.isEmpty) {
        errors.add(
          '$borrowersSheetName row $excelRowNumber: '
          'Borrower Code is required.',
        );
      }

      if (name.isEmpty) {
        errors.add(
          '$borrowersSheetName row $excelRowNumber: '
          'Borrower Name is required.',
        );
      }

      if (cnic.isEmpty) {
        errors.add(
          '$borrowersSheetName row $excelRowNumber: '
          'CNIC is required.',
        );
      } else if (!_isValidCnic(cnic)) {
        errors.add(
          '$borrowersSheetName row $excelRowNumber: '
          'CNIC "$cnic" must contain 13 digits.',
        );
      }

      if (phone.isEmpty) {
        warnings.add(
          '$borrowersSheetName row $excelRowNumber: '
          'Phone number is empty.',
        );
      }

      result.add(
        BorrowerImportRow(
          excelRowNumber: excelRowNumber,
          borrowerCode: borrowerCode,
          name: name,
          fatherHusbandName: fatherHusbandName,
          cnic: cnic,
          phone: phone,
          address: address,
        ),
      );
    }

    if (result.isEmpty) {
      errors.add(
        'The "$borrowersSheetName" sheet contains no borrower records.',
      );
    }

    return result;
  }

  // ============================================================
  // READ LOANS SHEET
  // ============================================================

  static List<LoanImportRow> _readLoanSheet(
    Sheet sheet,
    List<String> errors,
    List<String> warnings,
  ) {
    final result = <LoanImportRow>[];

    if (sheet.rows.isEmpty) {
      errors.add('The "$loansSheetName" sheet is empty.');

      return result;
    }

    final headers = _createHeaderMap(sheet.rows.first);

    final loanCodeColumn = _findHeaderIndex(headers, [
      'loan code',
      'loan id',
      'code',
    ]);

    final borrowerCodeColumn = _findHeaderIndex(headers, [
      'borrower code',
      'borrower id',
    ]);

    final loanAmountColumn = _findHeaderIndex(headers, [
      'loan amount',
      'principal',
      'principal amount',
    ]);

    final expectedProfitColumn = _findHeaderIndex(headers, [
      'expected profit',
      'profit',
      'profit amount',
    ]);

    final loanDateColumn = _findHeaderIndex(headers, [
      'loan date',
      'date',
      'issue date',
    ]);

    final statusColumn = _findHeaderIndex(headers, ['status', 'loan status']);

    final guarantorNameColumn = _findHeaderIndex(headers, ['guarantor name']);

    final guarantorCnicColumn = _findHeaderIndex(headers, ['guarantor cnic']);

    final guarantorPhoneColumn = _findHeaderIndex(headers, [
      'guarantor phone',
      'guarantor mobile',
    ]);

    final guarantorAddressColumn = _findHeaderIndex(headers, [
      'guarantor address',
    ]);

    _requireColumn(loanCodeColumn, loansSheetName, 'Loan Code', errors);

    _requireColumn(borrowerCodeColumn, loansSheetName, 'Borrower Code', errors);

    _requireColumn(loanAmountColumn, loansSheetName, 'Loan Amount', errors);

    _requireColumn(
      expectedProfitColumn,
      loansSheetName,
      'Expected Profit',
      errors,
    );

    _requireColumn(loanDateColumn, loansSheetName, 'Loan Date', errors);

    _requireColumn(
      guarantorNameColumn,
      loansSheetName,
      'Guarantor Name',
      errors,
    );

    _requireColumn(
      guarantorCnicColumn,
      loansSheetName,
      'Guarantor CNIC',
      errors,
    );

    if (loanCodeColumn == null ||
        borrowerCodeColumn == null ||
        loanAmountColumn == null ||
        expectedProfitColumn == null ||
        loanDateColumn == null ||
        guarantorNameColumn == null ||
        guarantorCnicColumn == null) {
      return result;
    }

    for (int index = 1; index < sheet.rows.length; index++) {
      final row = sheet.rows[index];
      final excelRowNumber = index + 1;

      if (_isEmptyRow(row)) {
        continue;
      }

      final loanCode = _cellText(_cellAt(row, loanCodeColumn));

      final borrowerCode = _cellText(_cellAt(row, borrowerCodeColumn));

      final loanAmount = _cellDouble(_cellAt(row, loanAmountColumn));

      final expectedProfit = _cellDouble(_cellAt(row, expectedProfitColumn));

      final loanDate = _cellDate(_cellAt(row, loanDateColumn));

      final statusText = statusColumn == null
          ? 'Active'
          : _cellText(_cellAt(row, statusColumn));

      final status = _normalizeLoanStatus(statusText);

      final guarantorName = _cellText(_cellAt(row, guarantorNameColumn));

      final guarantorCnic = _cellText(_cellAt(row, guarantorCnicColumn));

      final guarantorPhone = guarantorPhoneColumn == null
          ? ''
          : _cellText(_cellAt(row, guarantorPhoneColumn));

      final guarantorAddress = guarantorAddressColumn == null
          ? ''
          : _cellText(_cellAt(row, guarantorAddressColumn));

      if (loanCode.isEmpty) {
        errors.add(
          '$loansSheetName row $excelRowNumber: Loan Code is required.',
        );
      }

      if (borrowerCode.isEmpty) {
        errors.add(
          '$loansSheetName row $excelRowNumber: '
          'Borrower Code is required.',
        );
      }

      if (loanAmount == null || loanAmount <= 0) {
        errors.add(
          '$loansSheetName row $excelRowNumber: '
          'Loan Amount must be greater than zero.',
        );
      }

      if (expectedProfit == null || expectedProfit < 0) {
        errors.add(
          '$loansSheetName row $excelRowNumber: '
          'Expected Profit cannot be negative.',
        );
      }

      if (loanDate == null) {
        errors.add(
          '$loansSheetName row $excelRowNumber: '
          'Loan Date is invalid.',
        );
      }

      if (status == null) {
        errors.add(
          '$loansSheetName row $excelRowNumber: '
          'Status must be Active or Completed.',
        );
      }

      if (guarantorName.isEmpty) {
        errors.add(
          '$loansSheetName row $excelRowNumber: '
          'Guarantor Name is required.',
        );
      }

      if (guarantorCnic.isEmpty) {
        errors.add(
          '$loansSheetName row $excelRowNumber: '
          'Guarantor CNIC is required.',
        );
      } else if (!_isValidCnic(guarantorCnic)) {
        errors.add(
          '$loansSheetName row $excelRowNumber: '
          'Guarantor CNIC "$guarantorCnic" must contain 13 digits.',
        );
      }

      if (guarantorPhone.isEmpty) {
        warnings.add(
          '$loansSheetName row $excelRowNumber: '
          'Guarantor phone is empty.',
        );
      }

      result.add(
        LoanImportRow(
          excelRowNumber: excelRowNumber,
          loanCode: loanCode,
          borrowerCode: borrowerCode,
          loanAmount: loanAmount ?? 0,
          expectedProfit: expectedProfit ?? 0,
          loanDate: loanDate ?? DateTime.now(),
          status: status ?? 'Active',
          guarantorName: guarantorName,
          guarantorCnic: guarantorCnic,
          guarantorPhone: guarantorPhone,
          guarantorAddress: guarantorAddress,
        ),
      );
    }

    if (result.isEmpty) {
      errors.add('The "$loansSheetName" sheet contains no loan records.');
    }

    return result;
  }

  // ============================================================
  // READ INSTALLMENTS SHEET
  // ============================================================

  static List<InstallmentImportRow> _readInstallmentSheet(
    Sheet sheet,
    List<String> errors,
    List<String> warnings,
  ) {
    final result = <InstallmentImportRow>[];

    if (sheet.rows.isEmpty) {
      errors.add('The "$installmentsSheetName" sheet is empty.');

      return result;
    }

    final headers = _createHeaderMap(sheet.rows.first);

    final loanCodeColumn = _findHeaderIndex(headers, ['loan code', 'loan id']);

    final installmentNumberColumn = _findHeaderIndex(headers, [
      'installment number',
      'installment no',
      'installment',
      'number',
    ]);

    final amountColumn = _findHeaderIndex(headers, [
      'amount',
      'installment amount',
    ]);

    final dueDateColumn = _findHeaderIndex(headers, [
      'due date',
      'installment date',
      'date',
    ]);

    final paidAmountColumn = _findHeaderIndex(headers, [
      'paid amount',
      'amount paid',
      'paid',
    ]);

    final statusColumn = _findHeaderIndex(headers, [
      'status',
      'installment status',
    ]);

    _requireColumn(loanCodeColumn, installmentsSheetName, 'Loan Code', errors);

    _requireColumn(
      installmentNumberColumn,
      installmentsSheetName,
      'Installment Number',
      errors,
    );

    _requireColumn(amountColumn, installmentsSheetName, 'Amount', errors);

    _requireColumn(dueDateColumn, installmentsSheetName, 'Due Date', errors);

    if (loanCodeColumn == null ||
        installmentNumberColumn == null ||
        amountColumn == null ||
        dueDateColumn == null) {
      return result;
    }

    for (int index = 1; index < sheet.rows.length; index++) {
      final row = sheet.rows[index];
      final excelRowNumber = index + 1;

      if (_isEmptyRow(row)) {
        continue;
      }

      final loanCode = _cellText(_cellAt(row, loanCodeColumn));

      final installmentNumber = _cellInt(_cellAt(row, installmentNumberColumn));

      final amount = _cellDouble(_cellAt(row, amountColumn));

      final dueDate = _cellDate(_cellAt(row, dueDateColumn));

      final paidAmount = paidAmountColumn == null
          ? 0.0
          : _cellDouble(_cellAt(row, paidAmountColumn)) ?? 0.0;

      final status = statusColumn == null
          ? ''
          : _cellText(_cellAt(row, statusColumn));

      if (loanCode.isEmpty) {
        errors.add(
          '$installmentsSheetName row $excelRowNumber: '
          'Loan Code is required.',
        );
      }

      if (installmentNumber == null || installmentNumber <= 0) {
        errors.add(
          '$installmentsSheetName row $excelRowNumber: '
          'Installment Number must be greater than zero.',
        );
      }

      if (amount == null || amount <= 0) {
        errors.add(
          '$installmentsSheetName row $excelRowNumber: '
          'Installment Amount must be greater than zero.',
        );
      }

      if (dueDate == null) {
        errors.add(
          '$installmentsSheetName row $excelRowNumber: '
          'Due Date is invalid.',
        );
      }

      if (paidAmount < 0) {
        errors.add(
          '$installmentsSheetName row $excelRowNumber: '
          'Paid Amount cannot be negative.',
        );
      }

      if (amount != null && paidAmount > amount) {
        errors.add(
          '$installmentsSheetName row $excelRowNumber: '
          'Paid Amount cannot exceed Installment Amount.',
        );
      }

      if (status.isEmpty) {
        warnings.add(
          '$installmentsSheetName row $excelRowNumber: '
          'Status was empty and will be calculated automatically.',
        );
      }

      result.add(
        InstallmentImportRow(
          excelRowNumber: excelRowNumber,
          loanCode: loanCode,
          installmentNumber: installmentNumber ?? 0,
          amount: amount ?? 0,
          dueDate: dueDate ?? DateTime.now(),
          paidAmount: paidAmount,
          status: status,
        ),
      );
    }

    if (result.isEmpty) {
      errors.add('The "$installmentsSheetName" sheet contains no records.');
    }

    return result;
  }

  // ============================================================
  // VALIDATE COMPLETE WORKBOOK
  // ============================================================

  static Future<void> _validateAllData({
    required List<BorrowerImportRow> borrowers,
    required List<LoanImportRow> loans,
    required List<InstallmentImportRow> installments,
    required List<String> errors,
    required List<String> warnings,
  }) async {
    final database = await DatabaseHelper.database;

    final borrowerCodes = <String, BorrowerImportRow>{};
    final cnicRows = <String, BorrowerImportRow>{};

    for (final borrower in borrowers) {
      final normalizedCode = _normalizeCode(borrower.borrowerCode);

      final normalizedCnic = _normalizeCnic(borrower.cnic);

      if (normalizedCode.isNotEmpty) {
        final previous = borrowerCodes[normalizedCode];

        if (previous != null) {
          errors.add(
            '$borrowersSheetName row ${borrower.excelRowNumber}: '
            'Borrower Code "${borrower.borrowerCode}" is duplicated. '
            'It was already used on row ${previous.excelRowNumber}.',
          );
        } else {
          borrowerCodes[normalizedCode] = borrower;
        }
      }

      if (normalizedCnic.isNotEmpty) {
        final previous = cnicRows[normalizedCnic];

        if (previous != null) {
          errors.add(
            '$borrowersSheetName row ${borrower.excelRowNumber}: '
            'CNIC "${borrower.cnic}" is duplicated. '
            'It was already used on row ${previous.excelRowNumber}.',
          );
        } else {
          cnicRows[normalizedCnic] = borrower;
        }
      }
    }

    final existingBorrowers = await database.query(
      'borrowers',
      columns: ['id', 'name', 'cnic'],
    );

    for (final borrower in borrowers) {
      final normalizedCnic = _normalizeCnic(borrower.cnic);

      final existing = existingBorrowers.where((record) {
        return _normalizeCnic(record['cnic']?.toString() ?? '') ==
            normalizedCnic;
      });

      if (existing.isNotEmpty) {
        warnings.add(
          '$borrowersSheetName row ${borrower.excelRowNumber}: '
          'CNIC "${borrower.cnic}" already exists. '
          'The existing borrower will be used instead of creating a duplicate.',
        );
      }
    }

    final loanCodes = <String, LoanImportRow>{};

    for (final loan in loans) {
      final normalizedLoanCode = _normalizeCode(loan.loanCode);

      final normalizedBorrowerCode = _normalizeCode(loan.borrowerCode);

      if (normalizedLoanCode.isNotEmpty) {
        final previous = loanCodes[normalizedLoanCode];

        if (previous != null) {
          errors.add(
            '$loansSheetName row ${loan.excelRowNumber}: '
            'Loan Code "${loan.loanCode}" is duplicated. '
            'It was already used on row ${previous.excelRowNumber}.',
          );
        } else {
          loanCodes[normalizedLoanCode] = loan;
        }
      }

      if (!borrowerCodes.containsKey(normalizedBorrowerCode)) {
        errors.add(
          '$loansSheetName row ${loan.excelRowNumber}: '
          'Borrower Code "${loan.borrowerCode}" does not exist '
          'in the Borrowers sheet.',
        );
      }
    }

    final installmentKeys = <String, InstallmentImportRow>{};

    for (final installment in installments) {
      final normalizedLoanCode = _normalizeCode(installment.loanCode);

      if (!loanCodes.containsKey(normalizedLoanCode)) {
        errors.add(
          '$installmentsSheetName row '
          '${installment.excelRowNumber}: '
          'Loan Code "${installment.loanCode}" does not exist '
          'in the Loans sheet.',
        );
      }

      final uniqueKey = '$normalizedLoanCode:${installment.installmentNumber}';

      final previous = installmentKeys[uniqueKey];

      if (previous != null) {
        errors.add(
          '$installmentsSheetName row '
          '${installment.excelRowNumber}: '
          'Installment Number ${installment.installmentNumber} '
          'is duplicated for Loan Code "${installment.loanCode}". '
          'It was already used on row ${previous.excelRowNumber}.',
        );
      } else {
        installmentKeys[uniqueKey] = installment;
      }
    }

    for (final loan in loans) {
      final relatedInstallments = installments.where((installment) {
        return _normalizeCode(installment.loanCode) ==
            _normalizeCode(loan.loanCode);
      }).toList();

      if (relatedInstallments.isEmpty) {
        errors.add(
          '$loansSheetName row ${loan.excelRowNumber}: '
          'Loan Code "${loan.loanCode}" has no installments.',
        );

        continue;
      }

      relatedInstallments.sort((first, second) {
        return first.installmentNumber.compareTo(second.installmentNumber);
      });

      for (int index = 0; index < relatedInstallments.length; index++) {
        final expectedNumber = index + 1;
        final actualNumber = relatedInstallments[index].installmentNumber;

        if (actualNumber != expectedNumber) {
          warnings.add(
            'Loan Code "${loan.loanCode}" has a non-sequential '
            'installment number. Expected $expectedNumber '
            'but found $actualNumber.',
          );
        }
      }

      final installmentTotal = relatedInstallments.fold<double>(0, (
        total,
        installment,
      ) {
        return total + installment.amount;
      });

      final totalRecoverable = loan.loanAmount + loan.expectedProfit;

      if ((installmentTotal - totalRecoverable).abs() > 0.01) {
        errors.add(
          'Loan Code "${loan.loanCode}": '
          'Installments total Rs. '
          '${installmentTotal.toStringAsFixed(2)}, but the total '
          'recoverable amount is Rs. '
          '${totalRecoverable.toStringAsFixed(2)}.',
        );
      }
    }

    final settingsData = await database.query('village_settings', limit: 1);

    if (settingsData.isEmpty) {
      errors.add(
        'Village settings have not been configured. '
        'Configure the village fund and maximum loan amount first.',
      );

      return;
    }

    final settings = settingsData.first;

    final initialFund = (settings['initial_fund'] as num?)?.toDouble() ?? 0;

    final maximumLoan =
        (settings['maximum_loan_amount'] as num?)?.toDouble() ?? 0;

    if (initialFund <= 0) {
      errors.add('The configured farmer loan fund is invalid.');
    }

    if (maximumLoan <= 0) {
      errors.add('The configured maximum loan amount is invalid.');
    }

    for (final loan in loans) {
      if (maximumLoan > 0 && loan.loanAmount > maximumLoan) {
        errors.add(
          '$loansSheetName row ${loan.excelRowNumber}: '
          'Loan amount Rs. ${loan.loanAmount.toStringAsFixed(2)} '
          'exceeds the maximum allowed loan of '
          'Rs. ${maximumLoan.toStringAsFixed(2)}.',
        );
      }
    }

    final outstandingResult = await database.rawQuery('''
      SELECT COALESCE(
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
        (outstandingResult.first['outstanding_principal'] as num?)
            ?.toDouble() ??
        0;

    final availableFund = initialFund - outstandingPrincipal;

    final importedActivePrincipal = loans.fold<double>(0, (total, loan) {
      if (loan.status == 'Completed') {
        return total;
      }

      final relatedInstallments = installments.where((installment) {
        return _normalizeCode(installment.loanCode) ==
            _normalizeCode(loan.loanCode);
      });

      final totalPaid = relatedInstallments.fold<double>(0, (
        paid,
        installment,
      ) {
        return paid + installment.paidAmount;
      });

      final principalPaid = totalPaid > loan.loanAmount
          ? loan.loanAmount
          : totalPaid;

      final outstanding = loan.loanAmount - principalPaid;

      return total + (outstanding < 0 ? 0 : outstanding);
    });

    if (importedActivePrincipal > availableFund + 0.01) {
      errors.add(
        'The imported active loan principal is '
        'Rs. ${importedActivePrincipal.toStringAsFixed(2)}, '
        'but only Rs. '
        '${availableFund.toStringAsFixed(2)} is available in '
        'the farmer loan fund.',
      );
    }
  }

  // ============================================================
  // HEADER HELPERS
  // ============================================================

  static Map<String, int> _createHeaderMap(List<Data?> headerRow) {
    final headers = <String, int>{};

    for (int index = 0; index < headerRow.length; index++) {
      final heading = _normalizeHeader(_cellText(headerRow[index]));

      if (heading.isNotEmpty) {
        headers[heading] = index;
      }
    }

    return headers;
  }

  static int? _findHeaderIndex(
    Map<String, int> headers,
    List<String> possibleNames,
  ) {
    for (final possibleName in possibleNames) {
      final normalized = _normalizeHeader(possibleName);

      if (headers.containsKey(normalized)) {
        return headers[normalized];
      }
    }

    return null;
  }

  static void _requireColumn(
    int? columnIndex,
    String sheetName,
    String columnName,
    List<String> errors,
  ) {
    if (columnIndex == null) {
      errors.add(
        'Sheet "$sheetName" is missing the required '
        '"$columnName" column.',
      );
    }
  }

  // ============================================================
  // CELL HELPERS
  // ============================================================

  static Data? _cellAt(List<Data?> row, int columnIndex) {
    if (columnIndex < 0 || columnIndex >= row.length) {
      return null;
    }

    return row[columnIndex];
  }

  static bool _isEmptyRow(List<Data?> row) {
    for (final cell in row) {
      if (_cellText(cell).trim().isNotEmpty) {
        return false;
      }
    }

    return true;
  }

  static String _cellText(Data? cell) {
    final CellValue? value = cell?.value;

    if (value == null) {
      return '';
    }

    return switch (value) {
      TextCellValue() => value.toString().trim(),
      IntCellValue() => value.value.toString(),
      DoubleCellValue() => _cleanDoubleText(value.value),
      BoolCellValue() => value.value ? 'true' : 'false',
      DateCellValue() => value.asDateTimeLocal().toIso8601String(),
      DateTimeCellValue() => value.asDateTimeLocal().toIso8601String(),
      TimeCellValue() => value.asDuration().toString(),
      FormulaCellValue() => value.formula.trim(),
    };
  }

  static double? _cellDouble(Data? cell) {
    final CellValue? value = cell?.value;

    if (value == null) {
      return null;
    }

    if (value is IntCellValue) {
      return value.value.toDouble();
    }

    if (value is DoubleCellValue) {
      return value.value;
    }

    final text = _cellText(cell)
        .replaceAll(',', '')
        .replaceAll('Rs.', '')
        .replaceAll('rs.', '')
        .replaceAll('RS.', '')
        .trim();

    return double.tryParse(text);
  }

  static int? _cellInt(Data? cell) {
    final CellValue? value = cell?.value;

    if (value == null) {
      return null;
    }

    if (value is IntCellValue) {
      return value.value;
    }

    if (value is DoubleCellValue) {
      return value.value.toInt();
    }

    final parsed = double.tryParse(_cellText(cell).replaceAll(',', '').trim());

    return parsed?.toInt();
  }

  static DateTime? _cellDate(Data? cell) {
    final CellValue? value = cell?.value;

    if (value == null) {
      return null;
    }

    if (value is DateCellValue) {
      return value.asDateTimeLocal();
    }

    if (value is DateTimeCellValue) {
      return value.asDateTimeLocal();
    }

    final text = _cellText(cell).trim();

    if (text.isEmpty) {
      return null;
    }

    final directDate = DateTime.tryParse(text);

    if (directDate != null) {
      return directDate;
    }

    final cleaned = text.replaceAll('.', '/').replaceAll('-', '/');

    final parts = cleaned.split('/');

    if (parts.length == 3) {
      final first = int.tryParse(parts[0].trim());
      final second = int.tryParse(parts[1].trim());
      final third = int.tryParse(parts[2].trim());

      if (first == null || second == null || third == null) {
        return null;
      }

      int year;
      int month;
      int day;

      if (first > 999) {
        year = first;
        month = second;
        day = third;
      } else {
        day = first;
        month = second;
        year = third;
      }

      if (year < 100) {
        year += 2000;
      }

      try {
        final date = DateTime(year, month, day);

        if (date.year != year || date.month != month || date.day != day) {
          return null;
        }

        return date;
      } catch (_) {
        return null;
      }
    }

    return null;
  }

  // ============================================================
  // NORMALIZATION
  // ============================================================

  static String _normalizeHeader(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll('&', 'and')
        .replaceAll(RegExp(r'[/_\-]+'), ' ')
        .replaceAll(RegExp(r'[^a-z0-9 ]'), '')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  static String _normalizeCode(String value) {
    return value.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
  }

  static String _normalizeCnic(String value) {
    return value.replaceAll(RegExp(r'[^0-9]'), '');
  }

  static bool _isValidCnic(String value) {
    return _normalizeCnic(value).length == 13;
  }

  static String? _normalizeLoanStatus(String value) {
    final normalized = value.trim().toLowerCase();

    if (normalized.isEmpty ||
        normalized == 'active' ||
        normalized == 'pending' ||
        normalized == 'open') {
      return 'Active';
    }

    if (normalized == 'completed' ||
        normalized == 'complete' ||
        normalized == 'paid' ||
        normalized == 'closed') {
      return 'Completed';
    }

    return null;
  }

  static String _calculateInstallmentStatus({
    required double amount,
    required double paidAmount,
    required String suppliedStatus,
  }) {
    if (paidAmount >= amount - 0.01) {
      return 'Paid';
    }

    if (paidAmount > 0) {
      return 'Partially Paid';
    }

    return 'Pending';
  }

  static String _cleanDoubleText(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }

    return value.toString();
  }
}

// ============================================================
// PREVIEW MODEL
// ============================================================

class ExcelImportPreview {
  final String filePath;

  final List<BorrowerImportRow> borrowers;
  final List<LoanImportRow> loans;
  final List<InstallmentImportRow> installments;

  final List<String> errors;
  final List<String> warnings;

  const ExcelImportPreview({
    required this.filePath,
    required this.borrowers,
    required this.loans,
    required this.installments,
    required this.errors,
    required this.warnings,
  });

  bool get isValid => errors.isEmpty;

  int get borrowerCount => borrowers.length;

  int get loanCount => loans.length;

  int get installmentCount => installments.length;

  double get totalLoanPrincipal {
    return loans.fold<double>(0, (total, loan) => total + loan.loanAmount);
  }

  double get totalExpectedProfit {
    return loans.fold<double>(0, (total, loan) => total + loan.expectedProfit);
  }

  double get totalRecoverable {
    return totalLoanPrincipal + totalExpectedProfit;
  }
}

// ============================================================
// IMPORT RESULT MODEL
// ============================================================

class ExcelImportResult {
  final int borrowersImported;
  final int loansImported;
  final int installmentsImported;

  final List<String> warnings;

  const ExcelImportResult({
    required this.borrowersImported,
    required this.loansImported,
    required this.installmentsImported,
    required this.warnings,
  });

  int get totalRecordsImported {
    return borrowersImported + loansImported + installmentsImported;
  }
}

// ============================================================
// BORROWER ROW MODEL
// ============================================================

class BorrowerImportRow {
  final int excelRowNumber;

  final String borrowerCode;
  final String name;
  final String fatherHusbandName;
  final String cnic;
  final String phone;
  final String address;

  const BorrowerImportRow({
    required this.excelRowNumber,
    required this.borrowerCode,
    required this.name,
    required this.fatherHusbandName,
    required this.cnic,
    required this.phone,
    required this.address,
  });
}

// ============================================================
// LOAN ROW MODEL
// ============================================================

class LoanImportRow {
  final int excelRowNumber;

  final String loanCode;
  final String borrowerCode;

  final double loanAmount;
  final double expectedProfit;

  final DateTime loanDate;
  final String status;

  final String guarantorName;
  final String guarantorCnic;
  final String guarantorPhone;
  final String guarantorAddress;

  const LoanImportRow({
    required this.excelRowNumber,
    required this.loanCode,
    required this.borrowerCode,
    required this.loanAmount,
    required this.expectedProfit,
    required this.loanDate,
    required this.status,
    required this.guarantorName,
    required this.guarantorCnic,
    required this.guarantorPhone,
    required this.guarantorAddress,
  });

  double get totalRecoverable {
    return loanAmount + expectedProfit;
  }
}

// ============================================================
// INSTALLMENT ROW MODEL
// ============================================================

class InstallmentImportRow {
  final int excelRowNumber;

  final String loanCode;
  final int installmentNumber;

  final double amount;
  final DateTime dueDate;
  final double paidAmount;
  final String status;

  const InstallmentImportRow({
    required this.excelRowNumber,
    required this.loanCode,
    required this.installmentNumber,
    required this.amount,
    required this.dueDate,
    required this.paidAmount,
    required this.status,
  });

  double get remainingAmount {
    final remaining = amount - paidAmount;

    return remaining < 0 ? 0 : remaining;
  }
}
