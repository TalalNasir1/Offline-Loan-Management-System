import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../database/database_helper.dart';
import '../services/session_manager.dart';
import '../widgets/navigation_header.dart';

class BorrowersScreen extends StatefulWidget {
  final VoidCallback onBack;

  const BorrowersScreen({super.key, required this.onBack});

  @override
  State<BorrowersScreen> createState() => _BorrowersScreenState();
}

class _BorrowersScreenState extends State<BorrowersScreen> {
  List<Map<String, dynamic>> allBorrowers = [];
  List<Map<String, dynamic>> filteredBorrowers = [];

  final TextEditingController searchController = TextEditingController();

  @override
  void initState() {
    super.initState();

    loadBorrowers();

    searchController.addListener(() {
      filterBorrowers();
    });
  }

  // ============================================================
  // LOAD BORROWERS
  // ============================================================

  Future<void> loadBorrowers() async {
    final db = await DatabaseHelper.database;

    final result = await db.query('borrowers', orderBy: 'id DESC');

    if (!mounted) return;

    setState(() {
      allBorrowers = result;
      filteredBorrowers = result;
    });
  }

  // ============================================================
  // SEARCH
  // ============================================================

  void filterBorrowers() {
    final searchText = searchController.text.trim().toLowerCase();

    final filtered = allBorrowers.where((borrower) {
      final name = (borrower['name'] ?? '').toString().toLowerCase();

      final fatherHusbandName = (borrower['father_husband_name'] ?? '')
          .toString()
          .toLowerCase();

      final cnic = (borrower['cnic'] ?? '').toString().toLowerCase();

      final phone = (borrower['phone'] ?? '').toString().toLowerCase();

      final address = (borrower['address'] ?? '').toString().toLowerCase();

      return name.contains(searchText) ||
          fatherHusbandName.contains(searchText) ||
          cnic.contains(searchText) ||
          phone.contains(searchText) ||
          address.contains(searchText);
    }).toList();

    if (!mounted) return;

    setState(() {
      filteredBorrowers = filtered;
    });
  }

  // ============================================================
  // MESSAGE
  // ============================================================

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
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

  // ============================================================
  // VALIDATION
  // ============================================================

  bool validateBorrowerData({
    required String name,
    required String fatherHusbandName,
    required String cnic,
    required String phone,
    required String address,
  }) {
    if (name.isEmpty) {
      showMessage('Please enter the borrower name');
      return false;
    }

    if (fatherHusbandName.isEmpty) {
      showMessage('Please enter the father or husband name');
      return false;
    }

    if (cnic.isEmpty) {
      showMessage('CNIC is required');
      return false;
    }

    if (!RegExp(r'^\d{13}$').hasMatch(cnic)) {
      showMessage('CNIC must contain exactly 13 digits');
      return false;
    }

    if (phone.isEmpty) {
      showMessage('Phone number is required');
      return false;
    }

    if (!RegExp(r'^\d{11}$').hasMatch(phone)) {
      showMessage('Phone number must contain exactly 11 digits');
      return false;
    }

    if (address.isEmpty) {
      showMessage('Address is required');
      return false;
    }

    return true;
  }

  // ============================================================
  // ADD BORROWER
  // ============================================================

  Future<void> showAddBorrowerDialog() async {
    if (!SessionManager.canCreateBorrowers) {
      showMessage('Permission denied: you cannot add borrowers.');
      return;
    }

    final nameController = TextEditingController();

    final fatherHusbandNameController = TextEditingController();

    final cnicController = TextEditingController();

    final phoneController = TextEditingController();

    final addressController = TextEditingController();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Add New Borrower'),

          content: SizedBox(
            width: 500,

            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,

                children: [
                  TextField(
                    controller: nameController,

                    textCapitalization: TextCapitalization.words,

                    decoration: const InputDecoration(
                      labelText: 'Full Name *',

                      prefixIcon: Icon(Icons.person),

                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 15),

                  TextField(
                    controller: fatherHusbandNameController,

                    textCapitalization: TextCapitalization.words,

                    decoration: const InputDecoration(
                      labelText: 'Father/Husband Name *',

                      hintText: 'Enter father or husband name',

                      prefixIcon: Icon(Icons.family_restroom),

                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 15),

                  TextField(
                    controller: cnicController,

                    keyboardType: TextInputType.number,

                    maxLength: 13,

                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],

                    decoration: const InputDecoration(
                      labelText: 'CNIC *',

                      hintText: 'Exactly 13 digits',

                      prefixIcon: Icon(Icons.badge),

                      counterText: '',

                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 15),

                  TextField(
                    controller: phoneController,

                    keyboardType: TextInputType.phone,

                    maxLength: 11,

                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],

                    decoration: const InputDecoration(
                      labelText: 'Phone Number *',

                      hintText: 'Exactly 11 digits',

                      prefixIcon: Icon(Icons.phone),

                      counterText: '',

                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 15),

                  TextField(
                    controller: addressController,

                    maxLines: 3,

                    textCapitalization: TextCapitalization.sentences,

                    decoration: const InputDecoration(
                      labelText: 'Address *',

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

                final fatherHusbandName = fatherHusbandNameController.text
                    .trim();

                final cnic = cnicController.text.trim();

                final phone = phoneController.text.trim();

                final address = addressController.text.trim();

                final valid = validateBorrowerData(
                  name: name,

                  fatherHusbandName: fatherHusbandName,

                  cnic: cnic,

                  phone: phone,

                  address: address,
                );

                if (!valid) return;

                final db = await DatabaseHelper.database;

                final existing = await db.query(
                  'borrowers',

                  where: 'cnic = ?',

                  whereArgs: [cnic],

                  limit: 1,
                );

                if (existing.isNotEmpty) {
                  showMessage('A borrower with this CNIC already exists');

                  return;
                }

                int? borrowerId;

                try {
                  borrowerId = await db.insert('borrowers', {
                    'name': name,

                    'father_husband_name': fatherHusbandName,

                    'cnic': cnic,

                    'phone': phone,

                    'address': address,
                  });
                } catch (error) {
                  showMessage(
                    'Could not add borrower. This CNIC may already exist.',
                  );

                  return;
                }

                if (!dialogContext.mounted) return;

                Navigator.pop(dialogContext);

                await writeAuditLog(
                  action: 'CREATE',
                  module: 'Borrowers',
                  recordId: borrowerId,
                  description: 'Added borrower $name with CNIC $cnic.',
                  newData: {
                    'id': borrowerId,
                    'name': name,
                    'father_husband_name': fatherHusbandName,
                    'cnic': cnic,
                    'phone': phone,
                    'address': address,
                  },
                );

                await loadBorrowers();

                showMessage('Borrower added successfully');
              },

              child: const Text('SAVE'),
            ),
          ],
        );
      },
    );

    nameController.dispose();

    fatherHusbandNameController.dispose();

    cnicController.dispose();

    phoneController.dispose();

    addressController.dispose();
  }

  // ============================================================
  // EDIT BORROWER
  // ============================================================

  Future<void> showEditBorrowerDialog(Map<String, dynamic> borrower) async {
    if (!SessionManager.canEditBorrowers) {
      showMessage('Permission denied: you cannot edit borrowers.');
      return;
    }

    final nameController = TextEditingController(
      text: borrower['name']?.toString() ?? '',
    );

    final fatherHusbandNameController = TextEditingController(
      text: borrower['father_husband_name']?.toString() ?? '',
    );

    final cnicController = TextEditingController(
      text: borrower['cnic']?.toString() ?? '',
    );

    final phoneController = TextEditingController(
      text: borrower['phone']?.toString() ?? '',
    );

    final addressController = TextEditingController(
      text: borrower['address']?.toString() ?? '',
    );

    await showDialog(
      context: context,

      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Edit Borrower'),

          content: SizedBox(
            width: 500,

            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,

                children: [
                  TextField(
                    controller: nameController,

                    textCapitalization: TextCapitalization.words,

                    decoration: const InputDecoration(
                      labelText: 'Full Name *',

                      prefixIcon: Icon(Icons.person),

                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 15),

                  TextField(
                    controller: fatherHusbandNameController,

                    textCapitalization: TextCapitalization.words,

                    decoration: const InputDecoration(
                      labelText: 'Father/Husband Name *',

                      prefixIcon: Icon(Icons.family_restroom),

                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 15),

                  TextField(
                    controller: cnicController,

                    keyboardType: TextInputType.number,

                    maxLength: 13,

                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],

                    decoration: const InputDecoration(
                      labelText: 'CNIC *',

                      prefixIcon: Icon(Icons.badge),

                      counterText: '',

                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 15),

                  TextField(
                    controller: phoneController,

                    keyboardType: TextInputType.phone,

                    maxLength: 11,

                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],

                    decoration: const InputDecoration(
                      labelText: 'Phone Number *',

                      prefixIcon: Icon(Icons.phone),

                      counterText: '',

                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 15),

                  TextField(
                    controller: addressController,

                    maxLines: 3,

                    decoration: const InputDecoration(
                      labelText: 'Address *',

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

                final fatherHusbandName = fatherHusbandNameController.text
                    .trim();

                final cnic = cnicController.text.trim();

                final phone = phoneController.text.trim();

                final address = addressController.text.trim();

                final valid = validateBorrowerData(
                  name: name,

                  fatherHusbandName: fatherHusbandName,

                  cnic: cnic,

                  phone: phone,

                  address: address,
                );

                if (!valid) return;

                final db = await DatabaseHelper.database;

                final existing = await db.query(
                  'borrowers',

                  where: 'cnic = ? AND id != ?',

                  whereArgs: [cnic, borrower['id']],

                  limit: 1,
                );

                if (existing.isNotEmpty) {
                  showMessage('Another borrower already has this CNIC');

                  return;
                }

                final newBorrowerData = <String, dynamic>{
                  'id': borrower['id'],
                  'name': name,
                  'father_husband_name': fatherHusbandName,
                  'cnic': cnic,
                  'phone': phone,
                  'address': address,
                };

                await db.update(
                  'borrowers',

                  {
                    'name': name,

                    'father_husband_name': fatherHusbandName,

                    'cnic': cnic,

                    'phone': phone,

                    'address': address,
                  },

                  where: 'id = ?',

                  whereArgs: [borrower['id']],
                );

                await writeAuditLog(
                  action: 'UPDATE',
                  module: 'Borrowers',
                  recordId: borrower['id'] as int?,
                  description: 'Updated borrower $name.',
                  oldData: Map<String, dynamic>.from(borrower),
                  newData: newBorrowerData,
                );

                if (!dialogContext.mounted) return;

                Navigator.pop(dialogContext);

                await loadBorrowers();

                showMessage('Borrower updated successfully');
              },

              child: const Text('UPDATE'),
            ),
          ],
        );
      },
    );

    nameController.dispose();

    fatherHusbandNameController.dispose();

    cnicController.dispose();

    phoneController.dispose();

    addressController.dispose();
  }

  // ============================================================
  // DELETE BORROWER
  // ============================================================

  Future<void> deleteBorrower(Map<String, dynamic> borrower) async {
    if (!SessionManager.canDeleteBorrowers) {
      showMessage(
        'Permission denied: only administrators can delete borrowers.',
      );
      return;
    }

    final borrowerId = borrower['id'] as int;

    final db = await DatabaseHelper.database;

    final loans = await db.query(
      'loans',

      where: 'borrower_id = ?',

      whereArgs: [borrowerId],

      limit: 1,
    );

    if (loans.isNotEmpty) {
      showMessage('Cannot delete borrower because they have loan records');

      return;
    }

    final confirm = await showDialog<bool>(
      context: context,

      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Borrower?'),

          content: Text(
            'Are you sure you want to delete '
            '${borrower['name']}?',
          ),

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

    await db.delete('borrowers', where: 'id = ?', whereArgs: [borrowerId]);

    await writeAuditLog(
      action: 'DELETE',
      module: 'Borrowers',
      recordId: borrowerId,
      description: 'Deleted borrower ${borrower['name']}.',
      oldData: Map<String, dynamic>.from(borrower),
    );

    await loadBorrowers();

    showMessage('Borrower deleted successfully');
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
              title: 'Borrowers',

              subtitle: 'Manage village loan borrowers',

              onBack: widget.onBack,
            ),

            const SizedBox(height: 25),

            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: searchController,

                    decoration: InputDecoration(
                      hintText:
                          'Search by name, father/husband name, CNIC, phone, or address',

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
                ),

                const SizedBox(width: 15),

                ElevatedButton.icon(
                  onPressed: SessionManager.canCreateBorrowers
                      ? showAddBorrowerDialog
                      : null,

                  icon: const Icon(Icons.person_add),

                  label: const Text('ADD BORROWER'),
                ),
              ],
            ),

            const SizedBox(height: 20),

            Text(
              '${filteredBorrowers.length} borrower(s) found',

              style: const TextStyle(color: Colors.grey),
            ),

            const SizedBox(height: 10),

            Expanded(
              child: filteredBorrowers.isEmpty
                  ? Center(
                      child: Text(
                        allBorrowers.isEmpty
                            ? 'No borrowers added yet'
                            : 'No borrowers match your search',

                        style: const TextStyle(
                          fontSize: 18,

                          color: Colors.grey,
                        ),
                      ),
                    )
                  : Card(
                      child: ListView.builder(
                        itemCount: filteredBorrowers.length,

                        itemBuilder: (context, index) {
                          final borrower = filteredBorrowers[index];

                          final name = (borrower['name'] ?? '').toString();

                          final fatherHusbandName =
                              (borrower['father_husband_name'] ?? '')
                                  .toString();

                          final cnic = (borrower['cnic'] ?? '').toString();

                          final phone = (borrower['phone'] ?? '').toString();

                          final address = (borrower['address'] ?? '')
                              .toString();

                          return ListTile(
                            leading: CircleAvatar(
                              child: Text(
                                name.isNotEmpty ? name[0].toUpperCase() : '?',
                              ),
                            ),

                            title: Text(
                              name,

                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            subtitle: Text(
                              'Father/Husband: '
                              '$fatherHusbandName\n'
                              'CNIC: $cnic\n'
                              'Phone: $phone\n'
                              'Address: $address',
                            ),

                            isThreeLine: true,

                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,

                              children: [
                                IconButton(
                                  tooltip: 'Edit Borrower',

                                  icon: const Icon(
                                    Icons.edit,

                                    color: Colors.blue,
                                  ),

                                  onPressed: SessionManager.canEditBorrowers
                                      ? () {
                                          showEditBorrowerDialog(borrower);
                                        }
                                      : null,
                                ),

                                IconButton(
                                  tooltip: 'Delete Borrower',

                                  icon: const Icon(
                                    Icons.delete,

                                    color: Colors.red,
                                  ),

                                  onPressed: SessionManager.canDeleteBorrowers
                                      ? () {
                                          deleteBorrower(borrower);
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
