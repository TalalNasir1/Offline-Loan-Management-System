import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../database/database_helper.dart';
import '../services/session_manager.dart';

class VillageSettingsScreen extends StatefulWidget {
  final VoidCallback onBack;

  const VillageSettingsScreen({super.key, required this.onBack});

  @override
  State<VillageSettingsScreen> createState() => _VillageSettingsScreenState();
}

class _VillageSettingsScreenState extends State<VillageSettingsScreen> {
  // ============================================================
  // CONTROLLERS
  // ============================================================

  final TextEditingController villageNameController = TextEditingController();

  final TextEditingController farmerFundController = TextEditingController();

  final TextEditingController headFundController = TextEditingController();

  final TextEditingController maximumLoanController = TextEditingController();

  final TextEditingController logoPathController = TextEditingController();

  // ============================================================
  // STATE
  // ============================================================

  Map<String, dynamic>? settings;

  bool isLoading = true;

  bool isSaving = false;

  bool isBackingUp = false;

  bool isRestoring = false;

  bool isResettingData = false;

  List<String> usbDrives = [];

  String? selectedLogoPath;

  // ============================================================
  // INIT STATE
  // ============================================================

  @override
  void initState() {
    super.initState();

    loadSettings();
    loadUsbDrives();
  }

  // ============================================================
  // LOAD SETTINGS
  // ============================================================

  Future<void> loadSettings() async {
    try {
      final db = await DatabaseHelper.database;

      await ensureLogoColumn(db);

      final result = await db.query('village_settings', limit: 1);

      if (!mounted) {
        return;
      }

      if (result.isEmpty) {
        setState(() {
          settings = null;
          isLoading = false;
        });

        return;
      }

      final data = result.first;

      villageNameController.text = data['village_name']?.toString() ?? '';

      farmerFundController.text = data['initial_fund']?.toString() ?? '';

      headFundController.text = data['head_fund']?.toString() ?? '';

      maximumLoanController.text =
          data['maximum_loan_amount']?.toString() ?? '';

      selectedLogoPath = data['logo_path']?.toString();
      logoPathController.text = selectedLogoPath ?? '';

      setState(() {
        settings = data;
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
          content: Text('Unable to load village settings: $error'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> ensureLogoColumn(dynamic db) async {
    final columns = await db.rawQuery("PRAGMA table_info(village_settings)");
    final hasLogoPath = columns.any(
      (column) => column['name']?.toString() == 'logo_path',
    );

    if (!hasLogoPath) {
      await db.execute(
        'ALTER TABLE village_settings ADD COLUMN logo_path TEXT',
      );
    }
  }

  Future<void> pickVillageLogo() async {
    final result = await FilePicker.pickFiles(
      dialogTitle: 'Select PFCO Logo',
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg'],
      allowMultiple: false,
      lockParentWindow: true,
    );

    final path = result?.files.single.path;
    if (path == null || path.trim().isEmpty) return;

    setState(() {
      selectedLogoPath = path;
      logoPathController.text = path;
    });
  }

  void removeVillageLogo() {
    setState(() {
      selectedLogoPath = null;
      logoPathController.clear();
    });
  }

  Widget buildLogoSelector(bool busy) {
    final logoPath = selectedLogoPath;
    final logoExists = logoPath != null && File(logoPath).existsSync();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'PFCO Voucher Logo',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'This logo will appear at the top of every printed loan voucher.',
          style: TextStyle(color: Colors.grey),
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 110,
              height: 90,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(8),
              ),
              child: logoExists
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(File(logoPath), fit: BoxFit.contain),
                    )
                  : const Icon(
                      Icons.image_outlined,
                      size: 44,
                      color: Colors.grey,
                    ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    logoPath ?? 'No logo selected',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    children: [
                      ElevatedButton.icon(
                        onPressed: busy ? null : pickVillageLogo,
                        icon: const Icon(Icons.upload_file),
                        label: const Text('UPLOAD LOGO'),
                      ),
                      if (logoPath != null)
                        OutlinedButton.icon(
                          onPressed: busy ? null : removeVillageLogo,
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('REMOVE'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ============================================================
  // SAVE SETTINGS
  // ============================================================

  Future<void> saveSettings() async {
    if (!SessionManager.canEditVillageSettings) {
      showMessage(
        'Permission denied: only administrators can change village settings.',
        isError: true,
      );
      return;
    }

    if (isSaving) {
      return;
    }

    final villageName = villageNameController.text.trim();

    final farmerFund = double.tryParse(
      farmerFundController.text.trim().replaceAll(',', ''),
    );

    final headFund = double.tryParse(
      headFundController.text.trim().replaceAll(',', ''),
    );

    final maximumLoan = double.tryParse(
      maximumLoanController.text.trim().replaceAll(',', ''),
    );

    // ==========================================================
    // VALIDATION
    // ==========================================================

    if (villageName.isEmpty) {
      showMessage('Please enter the village name.', isError: true);

      return;
    }

    if (farmerFund == null || farmerFund <= 0) {
      showMessage('Please enter a valid farmer loan fund.', isError: true);

      return;
    }

    if (headFund == null || headFund <= 0) {
      showMessage(
        'Please enter a valid head administration fund.',
        isError: true,
      );

      return;
    }

    if (maximumLoan == null || maximumLoan <= 0) {
      showMessage('Please enter a valid maximum loan amount.', isError: true);

      return;
    }

    if (maximumLoan > farmerFund) {
      showMessage(
        'Maximum loan cannot be greater than the farmer loan fund.',
        isError: true,
      );

      return;
    }

    setState(() {
      isSaving = true;
    });

    try {
      final db = await DatabaseHelper.database;

      final existing = await db.query('village_settings', limit: 1);

      final data = <String, Object?>{
        'village_name': villageName,
        'initial_fund': farmerFund,
        'head_fund': headFund,
        'maximum_loan_amount': maximumLoan,
        'logo_path': selectedLogoPath,
      };

      await db.transaction((transaction) async {
        if (existing.isEmpty) {
          final settingsId = await transaction.insert('village_settings', data);

          final currentDate = DateTime.now().toIso8601String();

          await transaction.insert('fund_transactions', {
            'fund_type': 'FARMER',
            'transaction_type': 'INITIAL_FUND',
            'amount': farmerFund,
            'description': 'Initial farmer loan fund for $villageName',
            'transaction_date': currentDate,
            'reference_id': settingsId,
          });

          await transaction.insert('fund_transactions', {
            'fund_type': 'HEAD',
            'transaction_type': 'INITIAL_HEAD_FUND',
            'amount': headFund,
            'description': 'Initial head administration fund for $villageName',
            'transaction_date': currentDate,
            'reference_id': settingsId,
          });
        } else {
          final settingsId = existing.first['id'] as int;

          await transaction.update(
            'village_settings',
            data,
            where: 'id = ?',
            whereArgs: [settingsId],
          );

          /*
           * Initial-fund transactions are updated instead of
           * creating duplicate records every time settings are saved.
           */

          final farmerTransaction = await transaction.query(
            'fund_transactions',
            where: 'fund_type = ? AND transaction_type = ?',
            whereArgs: ['FARMER', 'INITIAL_FUND'],
            limit: 1,
          );

          if (farmerTransaction.isEmpty) {
            await transaction.insert('fund_transactions', {
              'fund_type': 'FARMER',
              'transaction_type': 'INITIAL_FUND',
              'amount': farmerFund,
              'description': 'Initial farmer loan fund for $villageName',
              'transaction_date': DateTime.now().toIso8601String(),
              'reference_id': settingsId,
            });
          } else {
            await transaction.update(
              'fund_transactions',
              {
                'amount': farmerFund,
                'description': 'Initial farmer loan fund for $villageName',
              },
              where: 'id = ?',
              whereArgs: [farmerTransaction.first['id']],
            );
          }

          final headTransaction = await transaction.query(
            'fund_transactions',
            where: 'fund_type = ? AND transaction_type = ?',
            whereArgs: ['HEAD', 'INITIAL_HEAD_FUND'],
            limit: 1,
          );

          if (headTransaction.isEmpty) {
            await transaction.insert('fund_transactions', {
              'fund_type': 'HEAD',
              'transaction_type': 'INITIAL_HEAD_FUND',
              'amount': headFund,
              'description':
                  'Initial head administration fund for $villageName',
              'transaction_date': DateTime.now().toIso8601String(),
              'reference_id': settingsId,
            });
          } else {
            await transaction.update(
              'fund_transactions',
              {
                'amount': headFund,
                'description':
                    'Initial head administration fund for $villageName',
              },
              where: 'id = ?',
              whereArgs: [headTransaction.first['id']],
            );
          }
        }
      });

      await loadSettings();

      if (!mounted) {
        return;
      }

      showMessage('Village settings saved successfully.');
    } catch (error) {
      if (!mounted) {
        return;
      }

      showMessage('Unable to save village settings: $error', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  // ============================================================
  // MESSAGE
  // ============================================================

  void showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  @override
  void dispose() {
    villageNameController.dispose();

    farmerFundController.dispose();

    headFundController.dispose();

    maximumLoanController.dispose();

    logoPathController.dispose();

    super.dispose();
  }

  // ============================================================
  // DATABASE BACKUP AND RESTORE
  // ============================================================

  Future<void> loadUsbDrives() async {
    final drives = await DatabaseHelper.getUsbDrivePaths();

    if (!mounted) {
      return;
    }

    setState(() {
      usbDrives = drives;
    });
  }

  String folderNameFromPath(String path) {
    final normalized = path.replaceAll('/', r'\');
    final parts = normalized
        .split(r'\')
        .where((part) => part.isNotEmpty)
        .toList();
    return parts.isEmpty ? path : parts.last;
  }

  Future<void> createBackupInFolder(
    String destinationPath, {
    required bool isUsb,
  }) async {
    if (isBackingUp || isRestoring) {
      return;
    }

    setState(() {
      isBackingUp = true;
    });

    try {
      final backupPath = await DatabaseHelper.createDatabaseBackup(
        destinationDirectory: destinationPath,
        filePrefix: 'VillageLoanBackup',
      );

      await DatabaseHelper.addAuditLog(
        userId: SessionManager.userId,
        username: SessionManager.username,
        action: 'BACKUP',
        module: 'Database Maintenance',
        description: isUsb
            ? 'Created a database backup on USB: $backupPath'
            : 'Created a database backup: $backupPath',
        newData: {
          'backup_path': backupPath,
          'backup_type': isUsb ? 'USB' : 'FOLDER',
        },
      );

      if (!mounted) {
        return;
      }

      showMessage(
        isUsb
            ? 'USB backup created successfully.\n$backupPath'
            : 'Database backup created successfully.\n$backupPath',
      );
    } catch (error) {
      if (!mounted) {
        return;
      }

      showMessage('Unable to create backup: $error', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          isBackingUp = false;
        });
      }
    }
  }

  Future<void> backupToSelectedFolder() async {
    final directoryPath = await FilePicker.getDirectoryPath(
      dialogTitle: 'Select Database Backup Folder',
      lockParentWindow: true,
    );

    if (directoryPath == null || directoryPath.trim().isEmpty) {
      return;
    }

    await createBackupInFolder(directoryPath, isUsb: false);
  }

  Future<void> backupToUsb() async {
    await loadUsbDrives();

    if (!mounted) {
      return;
    }

    String? selectedPath;

    if (usbDrives.isNotEmpty) {
      selectedPath = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Select USB Drive'),
            content: SizedBox(
              width: 430,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Choose the USB drive where the database backup should be saved.',
                  ),
                  const SizedBox(height: 16),
                  ...usbDrives.map(
                    (drive) => Card(
                      child: ListTile(
                        leading: const Icon(Icons.usb, color: Colors.indigo),
                        title: Text('USB Drive $drive'),
                        subtitle: const Text(
                          'Save backup in the root of this drive',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.pop(dialogContext, drive),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('CANCEL'),
              ),
              TextButton.icon(
                onPressed: () => Navigator.pop(dialogContext, '__browse__'),
                icon: const Icon(Icons.folder_open),
                label: const Text('BROWSE'),
              ),
            ],
          );
        },
      );
    } else {
      final browse = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('USB Drive Not Detected'),
            content: const Text(
              'No removable USB drive was detected automatically. Connect the USB and press Refresh, or browse and select the USB drive manually.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('CANCEL'),
              ),
              ElevatedButton.icon(
                onPressed: () => Navigator.pop(dialogContext, true),
                icon: const Icon(Icons.folder_open),
                label: const Text('BROWSE USB'),
              ),
            ],
          );
        },
      );

      if (browse == true) {
        selectedPath = '__browse__';
      }
    }

    if (selectedPath == '__browse__') {
      selectedPath = await FilePicker.getDirectoryPath(
        dialogTitle: 'Select USB Drive or USB Folder',
        lockParentWindow: true,
      );
    }

    if (selectedPath == null || selectedPath.trim().isEmpty) {
      return;
    }

    await createBackupInFolder(selectedPath, isUsb: true);
  }

  Future<void> restoreDatabase() async {
    if (isBackingUp || isRestoring) {
      return;
    }

    final result = await FilePicker.pickFiles(
      dialogTitle: 'Select Database Backup to Restore',
      type: FileType.custom,
      allowedExtensions: const ['db', 'sqlite', 'sqlite3', 'backup'],
      allowMultiple: false,
      lockParentWindow: true,
    );

    final backupPath = result?.files.single.path;

    if (backupPath == null || backupPath.trim().isEmpty) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Restore Database?'),
          content: Text(
            'Restoring will replace all current borrowers, loans, payments, employees, users, settings and history with the data from this backup.\n\n'
            'Selected file:\n$backupPath\n\n'
            'The application will return to the login screen after restoration.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('CANCEL'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.restore),
              label: const Text('RESTORE DATABASE'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    setState(() {
      isRestoring = true;
    });

    try {
      await DatabaseHelper.restoreDatabaseBackup(backupFilePath: backupPath);

      await DatabaseHelper.addAuditLog(
        userId: null,
        username: SessionManager.username,
        action: 'RESTORE',
        module: 'Database Maintenance',
        description: 'Restored the application database from $backupPath.',
        newData: {'restored_from': backupPath},
      );

      await SessionManager.endSession();

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Database restored successfully. Please sign in again.',
          ),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
    } catch (error) {
      if (!mounted) {
        return;
      }

      showMessage('Unable to restore database: $error', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          isRestoring = false;
        });
      }
    }
  }

  // ============================================================
  // DELETE ALL OPERATIONAL DATA
  // ============================================================

  Future<void> confirmOperationalDataReset() async {
    if (!SessionManager.canEditVillageSettings) {
      showMessage(
        'Permission denied: only administrators can delete operational data.',
        isError: true,
      );
      return;
    }

    if (isSaving || isBackingUp || isRestoring || isResettingData) return;

    final confirmationController = TextEditingController();
    bool confirmedText = false;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              icon: const Icon(
                Icons.warning_amber_rounded,
                color: Colors.red,
                size: 48,
              ),
              title: const Text('Delete All Operational Data?'),
              content: SizedBox(
                width: 620,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'The following records will be permanently deleted:',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        '• Borrowers\n'
                        '• Loans and guarantor details\n'
                        '• Installment schedules and payments\n'
                        '• Employees and salary payments\n'
                        '• Bills and other expenses\n'
                        '• Fund transaction history\n'
                        '• Previous audit history (one new RESET record will be created)',
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.green.withOpacity(0.35),
                          ),
                        ),
                        child: const Text(
                          'Preserved: login users, Village Settings, initial funds, maximum loan setting, and PFCO logo.',
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Create a backup first. This deletion cannot be undone without a backup.',
                        style: TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: confirmationController,
                        autofocus: true,
                        decoration: const InputDecoration(
                          labelText: 'Type DELETE to confirm',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.delete_forever),
                        ),
                        onChanged: (value) {
                          setDialogState(() {
                            confirmedText = value.trim() == 'DELETE';
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('CANCEL'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: confirmedText
                      ? () => Navigator.pop(dialogContext, true)
                      : null,
                  icon: const Icon(Icons.delete_sweep),
                  label: const Text('DELETE ALL OPERATIONAL DATA'),
                ),
              ],
            );
          },
        );
      },
    );

    confirmationController.dispose();

    if (confirmed != true || !mounted) return;

    await deleteAllOperationalData();
  }

  Future<void> deleteAllOperationalData() async {
    if (isResettingData) return;

    setState(() => isResettingData = true);

    try {
      final db = await DatabaseHelper.database;
      final settingsRows = await db.query('village_settings', limit: 1);

      if (settingsRows.isEmpty) {
        throw Exception(
          'Village Settings were not found. Save Village Settings first.',
        );
      }

      final savedSettings = Map<String, dynamic>.from(settingsRows.first);
      final tableRows = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final existingTables = tableRows
          .map((row) => row['name']?.toString() ?? '')
          .where((name) => name.isNotEmpty)
          .toSet();

      const deletionOrder = <String>[
        'payments',
        'installments',
        'loans',
        'borrowers',
        'salary_payments',
        'employees',
        'expenses',
        'fund_transactions',
        'audit_logs',
      ];

      final tablesToDelete = deletionOrder
          .where(existingTables.contains)
          .toList();

      await db.execute('PRAGMA foreign_keys = OFF');

      try {
        await db.transaction((transaction) async {
          for (final tableName in tablesToDelete) {
            await transaction.delete(tableName);
          }

          if (existingTables.contains('sqlite_sequence') &&
              tablesToDelete.isNotEmpty) {
            final placeholders = List.filled(
              tablesToDelete.length,
              '?',
            ).join(', ');

            await transaction.rawDelete(
              'DELETE FROM sqlite_sequence WHERE name IN ($placeholders)',
              tablesToDelete,
            );
          }

          if (existingTables.contains('fund_transactions')) {
            final settingsId = (savedSettings['id'] as num).toInt();
            final savedVillageName =
                savedSettings['village_name']?.toString() ?? 'Village';
            final farmerFund =
                (savedSettings['initial_fund'] as num?)?.toDouble() ?? 0;
            final administrationFund =
                (savedSettings['head_fund'] as num?)?.toDouble() ?? 0;
            final timestamp = DateTime.now().toIso8601String();

            await transaction.insert('fund_transactions', {
              'fund_type': 'FARMER',
              'transaction_type': 'INITIAL_FUND',
              'amount': farmerFund,
              'description': 'Initial farmer loan fund for $savedVillageName',
              'transaction_date': timestamp,
              'reference_id': settingsId,
            });

            await transaction.insert('fund_transactions', {
              'fund_type': 'HEAD',
              'transaction_type': 'INITIAL_HEAD_FUND',
              'amount': administrationFund,
              'description':
                  'Initial administration fund for $savedVillageName',
              'transaction_date': timestamp,
              'reference_id': settingsId,
            });
          }
        });
      } finally {
        await db.execute('PRAGMA foreign_keys = ON');
      }

      try {
        await DatabaseHelper.addAuditLog(
          userId: SessionManager.userId,
          username: SessionManager.username,
          action: 'RESET',
          module: 'Database Maintenance',
          description:
              'Deleted all operational data and restored opening fund balances.',
          newData: {
            'deleted_tables': tablesToDelete,
            'users_preserved': true,
            'village_settings_preserved': true,
            'logo_preserved': true,
          },
        );
      } catch (_) {
        // Reset remains successful if audit logging is unavailable.
      }

      await loadSettings();

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return AlertDialog(
            icon: const Icon(Icons.check_circle, color: Colors.green, size: 48),
            title: const Text('Operational Data Deleted'),
            content: const Text(
              'All operational records were deleted successfully. Your login users, Village Settings, funds, and PFCO logo were preserved. You can now add or import new data.',
            ),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('OK'),
              ),
            ],
          );
        },
      );
    } catch (error) {
      if (!mounted) return;

      showMessage('Unable to delete operational data: $error', isError: true);
    } finally {
      if (mounted) setState(() => isResettingData = false);
    }
  }

  Widget buildDangerZoneCard() {
    final busy = isSaving || isBackingUp || isRestoring || isResettingData;

    return Card(
      color: Colors.red.withOpacity(0.04),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.red.withOpacity(0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.red, size: 30),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Danger Zone',
                    style: TextStyle(
                      color: Colors.red,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Permanently delete borrowers, loans, installments, payments, employees, salaries, bills, expenses, fund history, and audit history.',
            ),
            const SizedBox(height: 8),
            const Text(
              'Login users, Village Settings, initial funds, maximum loan setting, and PFCO logo are preserved. Create a backup first.',
              style: TextStyle(color: Colors.redAccent),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                onPressed: busy ? null : confirmOperationalDataReset,
                icon: isResettingData
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.delete_forever),
                label: Text(
                  isResettingData
                      ? 'DELETING OPERATIONAL DATA...'
                      : 'DELETE ALL OPERATIONAL DATA',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildDatabaseMaintenanceCard() {
    final busy = isSaving || isBackingUp || isRestoring || isResettingData;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.storage, color: Colors.indigo, size: 28),
                SizedBox(width: 10),
                Text(
                  'Database Backup & Restore',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Protect your complete application data by saving a backup to this computer or directly to a USB drive.',
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 20),
            if (usbDrives.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.withOpacity(0.35)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.usb, color: Colors.green),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${usbDrives.length} USB drive${usbDrives.length == 1 ? '' : 's'} detected: ${usbDrives.join(', ')}',
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh USB drives',
                      onPressed: busy ? null : loadUsbDrives,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.withOpacity(0.35)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.usb_off, color: Colors.orange),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'No USB drive detected. Connect a USB drive and press Refresh, or use Browse USB.',
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh USB drives',
                      onPressed: busy ? null : loadUsbDrives,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 20),
            LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 760;
                final buttons = [
                  ElevatedButton.icon(
                    onPressed: busy ? null : backupToSelectedFolder,
                    icon: isBackingUp
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.backup),
                    label: const Text('BACKUP TO FOLDER'),
                  ),
                  ElevatedButton.icon(
                    onPressed: busy ? null : backupToUsb,
                    icon: const Icon(Icons.usb),
                    label: const Text('BACKUP TO USB'),
                  ),
                  OutlinedButton.icon(
                    onPressed: busy ? null : restoreDatabase,
                    icon: isRestoring
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.restore),
                    label: const Text('RESTORE BACKUP'),
                  ),
                ];

                if (narrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var index = 0; index < buttons.length; index++) ...[
                        SizedBox(height: 48, child: buttons[index]),
                        if (index != buttons.length - 1)
                          const SizedBox(height: 12),
                      ],
                    ],
                  );
                }

                return Wrap(spacing: 12, runSpacing: 12, children: buttons);
              },
            ),
            const SizedBox(height: 16),
            const Text(
              'Important: Do not remove the USB drive while a backup is being created. Restore only from a trusted backup file.',
              style: TextStyle(color: Colors.redAccent, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    if (!SessionManager.canAccessVillageSettings) {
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
              const Text('Only administrators can access Village Settings.'),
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

    final busy = isSaving || isBackingUp || isRestoring || isResettingData;

    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: busy ? null : widget.onBack,
                  icon: const Icon(Icons.arrow_back, size: 28),
                  tooltip: 'Back to Dashboard',
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Village Settings',
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Configure village funds and maintain database backups',
                        style: TextStyle(color: Colors.grey, fontSize: 16),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 35),
            Expanded(
              child: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : SingleChildScrollView(
                      child: Column(
                        children: [
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(30),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Village Information',
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    settings == null
                                        ? 'Enter the initial village funding information.'
                                        : 'Update the village funding information.',
                                    style: const TextStyle(color: Colors.grey),
                                  ),
                                  const SizedBox(height: 25),
                                  TextField(
                                    controller: villageNameController,
                                    enabled: !busy,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    decoration: const InputDecoration(
                                      labelText: 'Village Name',
                                      hintText: 'Enter village name',
                                      border: OutlineInputBorder(),
                                      prefixIcon: Icon(Icons.home),
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                  buildLogoSelector(busy),
                                  const Divider(height: 40),
                                  TextField(
                                    controller: farmerFundController,
                                    enabled: !busy,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    decoration: const InputDecoration(
                                      labelText: 'Farmer Loan Fund',
                                      hintText: 'Example: 20000000',
                                      prefixText: 'Rs. ',
                                      border: OutlineInputBorder(),
                                      prefixIcon: Icon(Icons.account_balance),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'This fund is used only for issuing loans to farmers. Recovered principal is returned to this fund.',
                                    style: TextStyle(color: Colors.grey),
                                  ),
                                  const SizedBox(height: 20),
                                  TextField(
                                    controller: headFundController,
                                    enabled: !busy,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    decoration: const InputDecoration(
                                      labelText: 'Head Administration Fund',
                                      hintText: 'Example: 2000000',
                                      prefixText: 'Rs. ',
                                      border: OutlineInputBorder(),
                                      prefixIcon: Icon(
                                        Icons.account_balance_wallet,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'This separate fund is used for employee salaries, electricity bills and other administrative expenses. Loan profit is credited to this fund.',
                                    style: TextStyle(color: Colors.grey),
                                  ),
                                  const SizedBox(height: 20),
                                  TextField(
                                    controller: maximumLoanController,
                                    enabled: !busy,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    decoration: const InputDecoration(
                                      labelText: 'Maximum Loan Per Borrower',
                                      hintText: 'Enter maximum allowed loan',
                                      prefixText: 'Rs. ',
                                      border: OutlineInputBorder(),
                                      prefixIcon: Icon(Icons.payments),
                                    ),
                                  ),
                                  const SizedBox(height: 30),
                                  SizedBox(
                                    width: double.infinity,
                                    height: 50,
                                    child: ElevatedButton.icon(
                                      onPressed: busy ? null : saveSettings,
                                      icon: isSaving
                                          ? const SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(Icons.save),
                                      label: Text(
                                        isSaving
                                            ? 'SAVING...'
                                            : 'SAVE VILLAGE SETTINGS',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          buildDatabaseMaintenanceCard(),
                          const SizedBox(height: 20),
                          buildDangerZoneCard(),
                          const SizedBox(height: 25),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
