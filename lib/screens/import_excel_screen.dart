import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/excel_import_service.dart';

class ImportExcelScreen extends StatefulWidget {
  const ImportExcelScreen({super.key});

  @override
  State<ImportExcelScreen> createState() => _ImportExcelScreenState();
}

class _ImportExcelScreenState extends State<ImportExcelScreen> {
  String? selectedFilePath;
  String? selectedFileName;

  ExcelImportPreview? preview;

  bool isAnalyzing = false;
  bool isImporting = false;

  String? screenError;

  Future<void> pickExcelFile() async {
    if (isAnalyzing || isImporting) {
      return;
    }

    try {
      setState(() {
        screenError = null;
      });

      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['xlsx'],
        allowMultiple: false,
        withData: false,
      );

      if (result == null || result.files.isEmpty) {
        return;
      }

      final selectedFile = result.files.first;

      if (selectedFile.path == null || selectedFile.path!.trim().isEmpty) {
        setState(() {
          screenError = 'Unable to access the selected Excel file.';
        });

        return;
      }

      setState(() {
        selectedFilePath = selectedFile.path;
        selectedFileName = selectedFile.name;
        preview = null;
      });

      await analyzeSelectedFile();
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        screenError = 'Unable to select the Excel file: $error';
      });
    }
  }

  Future<void> analyzeSelectedFile() async {
    final filePath = selectedFilePath;

    if (filePath == null || filePath.trim().isEmpty) {
      setState(() {
        screenError = 'Please select an Excel file first.';
      });

      return;
    }

    setState(() {
      isAnalyzing = true;
      screenError = null;
      preview = null;
    });

    try {
      final result = await ExcelImportService.analyzeFile(filePath);

      if (!mounted) {
        return;
      }

      setState(() {
        preview = result;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        screenError = 'Unable to analyze the Excel file: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          isAnalyzing = false;
        });
      }
    }
  }

  Future<void> importAllData() async {
    final currentPreview = preview;

    if (currentPreview == null) {
      showMessage(
        title: 'No Excel File',
        message: 'Please select and analyze an Excel file first.',
        isError: true,
      );

      return;
    }

    if (!currentPreview.isValid) {
      showMessage(
        title: 'Validation Errors',
        message:
            'The Excel file contains validation errors. Correct the errors and select the file again.',
        isError: true,
      );

      return;
    }

    final confirmed = await showImportConfirmation(currentPreview);

    if (confirmed != true || !mounted) {
      return;
    }

    setState(() {
      isImporting = true;
      screenError = null;
    });

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return const _ImportProgressDialog();
      },
    );

    try {
      final result = await ExcelImportService.importData(currentPreview);

      if (!mounted) {
        return;
      }

      Navigator.of(context, rootNavigator: true).pop();

      setState(() {
        isImporting = false;
      });

      await showImportSuccessDialog(result);

      if (!mounted) {
        return;
      }

      setState(() {
        selectedFilePath = null;
        selectedFileName = null;
        preview = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      Navigator.of(context, rootNavigator: true).pop();

      setState(() {
        isImporting = false;
        screenError = 'Import failed: $error';
      });

      showMessage(
        title: 'Import Failed',
        message: 'No data was imported because the operation failed.\n\n$error',
        isError: true,
      );
    }
  }

  Future<bool?> showImportConfirmation(ExcelImportPreview currentPreview) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.orange),
              SizedBox(width: 12),
              Expanded(child: Text('Confirm Excel Import')),
            ],
          ),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'The following data will be imported into the software:',
                ),
                const SizedBox(height: 18),
                _ConfirmationRow(
                  label: 'Borrowers',
                  value: currentPreview.borrowerCount.toString(),
                ),
                _ConfirmationRow(
                  label: 'Loans',
                  value: currentPreview.loanCount.toString(),
                ),
                _ConfirmationRow(
                  label: 'Installments',
                  value: currentPreview.installmentCount.toString(),
                ),
                _ConfirmationRow(
                  label: 'Total loan principal',
                  value: formatCurrency(currentPreview.totalLoanPrincipal),
                ),
                _ConfirmationRow(
                  label: 'Total expected profit',
                  value: formatCurrency(currentPreview.totalExpectedProfit),
                ),
                _ConfirmationRow(
                  label: 'Total recoverable',
                  value: formatCurrency(currentPreview.totalRecoverable),
                ),
                if (currentPreview.warnings.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.orange.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      '${currentPreview.warnings.length} warning(s) were found. '
                      'Warnings do not prevent the import.',
                      style: const TextStyle(color: Colors.deepOrange),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                const Text(
                  'All records will be imported in one database transaction. '
                  'If any database error occurs, the complete import will be cancelled.',
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              icon: const Icon(Icons.upload_file),
              label: const Text('Import All Data'),
            ),
          ],
        );
      },
    );
  }

  Future<void> showImportSuccessDialog(ExcelImportResult result) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green, size: 30),
              SizedBox(width: 12),
              Expanded(child: Text('Import Completed')),
            ],
          ),
          content: SizedBox(
            width: 500,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SuccessResultRow(
                  icon: Icons.people_alt_outlined,
                  label: 'Borrowers imported',
                  value: result.borrowersImported.toString(),
                ),
                const SizedBox(height: 10),
                _SuccessResultRow(
                  icon: Icons.account_balance_wallet_outlined,
                  label: 'Loans imported',
                  value: result.loansImported.toString(),
                ),
                const SizedBox(height: 10),
                _SuccessResultRow(
                  icon: Icons.calendar_month_outlined,
                  label: 'Installments imported',
                  value: result.installmentsImported.toString(),
                ),
                const Divider(height: 30),
                _SuccessResultRow(
                  icon: Icons.data_usage,
                  label: 'Total new records',
                  value: result.totalRecordsImported.toString(),
                ),
                if (result.warnings.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Import completed with '
                      '${result.warnings.length} warning(s).',
                      style: const TextStyle(color: Colors.deepOrange),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }

  void clearSelectedFile() {
    if (isAnalyzing || isImporting) {
      return;
    }

    setState(() {
      selectedFilePath = null;
      selectedFileName = null;
      preview = null;
      screenError = null;
    });
  }

  void showMessage({
    required String title,
    required String message,
    required bool isError,
  }) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Row(
            children: [
              Icon(
                isError ? Icons.error_outline : Icons.info_outline,
                color: isError ? Colors.red : Colors.blue,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(title)),
            ],
          ),
          content: Text(message),
          actions: [
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  static String formatCurrency(double amount) {
    final text = amount.toStringAsFixed(2);
    final parts = text.split('.');

    final wholePart = parts.first;
    final decimalPart = parts.length > 1 ? parts[1] : '00';

    final buffer = StringBuffer();

    for (int index = 0; index < wholePart.length; index++) {
      final reverseIndex = wholePart.length - index;

      buffer.write(wholePart[index]);

      if (reverseIndex > 1 && reverseIndex % 3 == 1) {
        buffer.write(',');
      }
    }

    return 'Rs. ${buffer.toString()}.$decimalPart';
  }

  @override
  Widget build(BuildContext context) {
    final currentPreview = preview;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Import Data from Excel'),
        actions: [
          if (selectedFilePath != null)
            IconButton(
              tooltip: 'Clear selected file',
              onPressed: isAnalyzing || isImporting ? null : clearSelectedFile,
              icon: const Icon(Icons.delete_outline),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth < 700 ? 16.0 : 28.0;

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                22,
                horizontalPadding,
                32,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _PageIntroduction(),
                      const SizedBox(height: 22),
                      _FileSelectionCard(
                        selectedFileName: selectedFileName,
                        selectedFilePath: selectedFilePath,
                        isAnalyzing: isAnalyzing,
                        isImporting: isImporting,
                        onBrowse: pickExcelFile,
                        onAnalyze: analyzeSelectedFile,
                        onClear: clearSelectedFile,
                      ),
                      if (screenError != null) ...[
                        const SizedBox(height: 16),
                        _ScreenErrorCard(message: screenError!),
                      ],
                      if (isAnalyzing) ...[
                        const SizedBox(height: 22),
                        const _AnalyzingCard(),
                      ],
                      if (currentPreview != null && !isAnalyzing) ...[
                        const SizedBox(height: 22),
                        _ValidationStatusCard(preview: currentPreview),
                        const SizedBox(height: 18),
                        _StatisticsSection(preview: currentPreview),
                        const SizedBox(height: 18),
                        _FinancialSummaryCard(preview: currentPreview),
                        if (currentPreview.errors.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          _MessageListCard(
                            title: 'Validation Errors',
                            subtitle: 'Correct these errors before importing.',
                            icon: Icons.error_outline,
                            messages: currentPreview.errors,
                            color: Colors.red,
                          ),
                        ],
                        if (currentPreview.warnings.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          _MessageListCard(
                            title: 'Warnings',
                            subtitle: 'Warnings do not prevent the import.',
                            icon: Icons.warning_amber_rounded,
                            messages: currentPreview.warnings,
                            color: Colors.orange,
                          ),
                        ],
                        const SizedBox(height: 24),
                        _ImportActions(
                          preview: currentPreview,
                          isImporting: isImporting,
                          onImport: importAllData,
                          onSelectAnotherFile: pickExcelFile,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PageIntroduction extends StatelessWidget {
  const _PageIntroduction();

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Theme.of(
        context,
      ).colorScheme.primaryContainer.withValues(alpha: 0.45),
      child: const Padding(
        padding: EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.table_view_outlined, size: 36),
            SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bulk Excel Data Import',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 7),
                  Text(
                    'Import hundreds of borrowers, loans, and installments '
                    'from one Excel workbook. The workbook must contain the '
                    'Borrowers, Loans, and Installments sheets.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FileSelectionCard extends StatelessWidget {
  final String? selectedFileName;
  final String? selectedFilePath;

  final bool isAnalyzing;
  final bool isImporting;

  final VoidCallback onBrowse;
  final VoidCallback onAnalyze;
  final VoidCallback onClear;

  const _FileSelectionCard({
    required this.selectedFileName,
    required this.selectedFilePath,
    required this.isAnalyzing,
    required this.isImporting,
    required this.onBrowse,
    required this.onAnalyze,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final hasFile = selectedFilePath != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.upload_file),
                SizedBox(width: 10),
                Text(
                  'Select Excel Workbook',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: hasFile
                  ? Row(
                      children: [
                        const Icon(Icons.description_outlined, size: 34),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                selectedFileName ?? 'Selected Excel file',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                selectedFilePath!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove file',
                          onPressed: isAnalyzing || isImporting
                              ? null
                              : onClear,
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    )
                  : const Row(
                      children: [
                        Icon(Icons.insert_drive_file_outlined, size: 34),
                        SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            'No Excel file selected. Supported format: .xlsx',
                          ),
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: isAnalyzing || isImporting ? null : onBrowse,
                  icon: const Icon(Icons.folder_open),
                  label: Text(
                    hasFile ? 'Choose Another File' : 'Browse Excel File',
                  ),
                ),
                if (hasFile)
                  OutlinedButton.icon(
                    onPressed: isAnalyzing || isImporting ? null : onAnalyze,
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text('Analyze Again'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AnalyzingCard extends StatelessWidget {
  const _AnalyzingCard();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(22),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Analyzing Excel Workbook',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 5),
                  Text(
                    'Reading sheets, checking relationships, validating '
                    'CNIC values, loans, installments, and available funds...',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScreenErrorCard extends StatelessWidget {
  final String message;

  const _ScreenErrorCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.red.withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.error_outline, color: Colors.red),
            const SizedBox(width: 12),
            Expanded(
              child: Text(message, style: const TextStyle(color: Colors.red)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ValidationStatusCard extends StatelessWidget {
  final ExcelImportPreview preview;

  const _ValidationStatusCard({required this.preview});

  @override
  Widget build(BuildContext context) {
    final isValid = preview.isValid;
    final statusColor = isValid ? Colors.green : Colors.red;

    return Card(
      color: statusColor.withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Icon(
              isValid ? Icons.check_circle_outline : Icons.cancel_outlined,
              size: 38,
              color: statusColor,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isValid
                        ? 'Excel file is ready to import'
                        : 'Excel file contains validation errors',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    isValid
                        ? '${preview.warnings.length} warning(s) found. '
                              'You may continue with the import.'
                        : '${preview.errors.length} error(s) found. '
                              'Correct the Excel file before importing.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatisticsSection extends StatelessWidget {
  final ExcelImportPreview preview;

  const _StatisticsSection({required this.preview});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cards = [
          _StatisticCard(
            title: 'Borrowers',
            value: preview.borrowerCount.toString(),
            icon: Icons.people_alt_outlined,
          ),
          _StatisticCard(
            title: 'Loans',
            value: preview.loanCount.toString(),
            icon: Icons.account_balance_wallet_outlined,
          ),
          _StatisticCard(
            title: 'Installments',
            value: preview.installmentCount.toString(),
            icon: Icons.calendar_month_outlined,
          ),
          _StatisticCard(
            title: 'Errors',
            value: preview.errors.length.toString(),
            icon: Icons.error_outline,
          ),
          _StatisticCard(
            title: 'Warnings',
            value: preview.warnings.length.toString(),
            icon: Icons.warning_amber_outlined,
          ),
        ];

        if (constraints.maxWidth < 650) {
          return Column(
            children: cards
                .map(
                  (card) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: card,
                  ),
                )
                .toList(),
          );
        }

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: cards.map((card) {
            return SizedBox(
              width: constraints.maxWidth > 1000
                  ? (constraints.maxWidth - 48) / 5
                  : (constraints.maxWidth - 12) / 2,
              child: card,
            );
          }).toList(),
        );
      },
    );
  }
}

class _StatisticCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const _StatisticCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Row(
          children: [
            Icon(icon, size: 29),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    title,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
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
}

class _FinancialSummaryCard extends StatelessWidget {
  final ExcelImportPreview preview;

  const _FinancialSummaryCard({required this.preview});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.payments_outlined),
                SizedBox(width: 10),
                Text(
                  'Financial Summary',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _FinancialRow(
              label: 'Total loan principal',
              value: _ImportExcelScreenState.formatCurrency(
                preview.totalLoanPrincipal,
              ),
            ),
            _FinancialRow(
              label: 'Total expected profit',
              value: _ImportExcelScreenState.formatCurrency(
                preview.totalExpectedProfit,
              ),
            ),
            const Divider(height: 24),
            _FinancialRow(
              label: 'Total recoverable amount',
              value: _ImportExcelScreenState.formatCurrency(
                preview.totalRecoverable,
              ),
              bold: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _FinancialRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _FinancialRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageListCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final List<String> messages;
  final Color color;

  const _MessageListCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.messages,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        initiallyExpanded: true,
        leading: Icon(icon, color: color),
        title: Text(
          '$title (${messages.length})',
          style: TextStyle(fontWeight: FontWeight.bold, color: color),
        ),
        subtitle: Text(subtitle),
        children: [
          const Divider(height: 1),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 350),
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.all(14),
              itemCount: messages.length,
              separatorBuilder: (context, index) {
                return const Divider(height: 18);
              },
              itemBuilder: (context, index) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 13,
                      backgroundColor: color.withValues(alpha: 0.12),
                      child: Text(
                        '${index + 1}',
                        style: TextStyle(
                          fontSize: 11,
                          color: color,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: SelectableText(messages[index])),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ImportActions extends StatelessWidget {
  final ExcelImportPreview preview;
  final bool isImporting;

  final VoidCallback onImport;
  final VoidCallback onSelectAnotherFile;

  const _ImportActions({
    required this.preview,
    required this.isImporting,
    required this.onImport,
    required this.onSelectAnotherFile,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Expanded(
              child: Text(
                preview.isValid
                    ? 'Validation completed successfully. You can now import all records.'
                    : 'Import is disabled until all validation errors are corrected.',
                style: TextStyle(
                  color: preview.isValid ? Colors.green : Colors.red,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 16),
            OutlinedButton.icon(
              onPressed: isImporting ? null : onSelectAnotherFile,
              icon: const Icon(Icons.folder_open),
              label: const Text('Select Another'),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              onPressed: preview.isValid && !isImporting ? onImport : null,
              icon: isImporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_upload_outlined),
              label: Text(isImporting ? 'Importing...' : 'Import All Data'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImportProgressDialog extends StatelessWidget {
  const _ImportProgressDialog();

  @override
  Widget build(BuildContext context) {
    return const AlertDialog(
      content: SizedBox(
        width: 430,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: 38,
                height: 38,
                child: CircularProgressIndicator(),
              ),
              SizedBox(width: 20),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Importing Excel Data',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 7),
                    Text(
                      'Please wait. Borrowers, loans, and installments '
                      'are being added to the database.',
                    ),
                    SizedBox(height: 7),
                    Text(
                      'Do not close the application.',
                      style: TextStyle(color: Colors.red, fontSize: 12),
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
}

class _ConfirmationRow extends StatelessWidget {
  final String label;
  final String value;

  const _ConfirmationRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _SuccessResultRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _SuccessResultRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: Colors.green),
        const SizedBox(width: 12),
        Expanded(child: Text(label)),
        Text(
          value,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}
