import 'package:flutter/material.dart';

import '../database/database_helper.dart';

class LoanDetailsScreen extends StatefulWidget {
  final int loanId;

  const LoanDetailsScreen({super.key, required this.loanId});

  @override
  State<LoanDetailsScreen> createState() => _LoanDetailsScreenState();
}

class _LoanDetailsScreenState extends State<LoanDetailsScreen> {
  Map<String, dynamic>? loan;

  List<Map<String, dynamic>> installments = [];

  bool isLoading = true;

  @override
  void initState() {
    super.initState();

    loadLoanDetails();
  }

  Future<void> loadLoanDetails() async {
    final db = await DatabaseHelper.database;

    final loanResult = await db.rawQuery(
      '''
      SELECT
        loans.id,
        loans.borrower_id,
        borrowers.name,
        borrowers.cnic,
        borrowers.phone,
        borrowers.address,
        loans.loan_amount,
        loans.total_paid,
        loans.remaining_amount,
        loans.loan_date,
        loans.status
      FROM loans
      JOIN borrowers
      ON loans.borrower_id = borrowers.id
      WHERE loans.id = ?
      ''',
      [widget.loanId],
    );

    final installmentResult = await db.query(
      'installments',
      where: 'loan_id = ?',
      whereArgs: [widget.loanId],
      orderBy: 'installment_number ASC',
    );

    if (!mounted) return;

    setState(() {
      if (loanResult.isNotEmpty) {
        loan = loanResult.first;
      }

      installments = installmentResult;

      isLoading = false;
    });
  }

  String formatAmount(dynamic amount) {
    return 'Rs. ${(amount as num).toDouble().toStringAsFixed(0)}';
  }

  String formatDate(dynamic date) {
    final parsedDate = DateTime.parse(date as String);

    return '${parsedDate.day}/${parsedDate.month}/${parsedDate.year}';
  }

  Color getStatusColor(String status) {
    if (status == 'Completed') {
      return Colors.green;
    }

    if (status == 'Active') {
      return Colors.orange;
    }

    return Colors.grey;
  }

  Future<void> deleteLoan() async {
    if (loan == null) return;

    final shouldDelete = await showDialog<bool>(
      context: context,

      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Loan?'),

          content: const Text(
            'This will permanently delete this loan, all installments, and all payment records. This action cannot be undone.',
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

    if (shouldDelete != true) {
      return;
    }

    final db = await DatabaseHelper.database;

    await db.delete(
      'payments',

      where: 'loan_id = ?',

      whereArgs: [widget.loanId],
    );

    await db.delete(
      'installments',

      where: 'loan_id = ?',

      whereArgs: [widget.loanId],
    );

    await db.delete('loans', where: 'id = ?', whereArgs: [widget.loanId]);

    if (!mounted) return;

    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (loan == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Loan Details')),

        body: Center(
          child: ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
            },

            icon: const Icon(Icons.arrow_back),

            label: const Text('BACK TO LOANS'),
          ),
        ),
      );
    }

    final status = loan!['status'] as String;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Loan Details'),

        leading: IconButton(
          icon: const Icon(Icons.arrow_back),

          onPressed: () {
            Navigator.pop(context);
          },
        ),

        actions: [
          IconButton(
            icon: const Icon(Icons.delete),

            tooltip: 'Delete Loan',

            onPressed: deleteLoan,
          ),
        ],
      ),

      body: Padding(
        padding: const EdgeInsets.all(25),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,

              children: [
                const Text(
                  'Loan Information',

                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                ),

                Chip(
                  label: Text(
                    status,

                    style: const TextStyle(
                      color: Colors.white,

                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  backgroundColor: getStatusColor(status),
                ),
              ],
            ),

            const SizedBox(height: 25),

            Card(
              child: Padding(
                padding: const EdgeInsets.all(25),

                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Text(
                      'Borrower: ${loan!['name']}',

                      style: const TextStyle(
                        fontSize: 22,

                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 15),

                    Text('CNIC: ${loan!['cnic'] ?? 'Not provided'}'),

                    Text('Phone: ${loan!['phone'] ?? 'Not provided'}'),

                    Text('Address: ${loan!['address'] ?? 'Not provided'}'),

                    const Divider(height: 30),

                    Text('Loan Date: ${formatDate(loan!['loan_date'])}'),

                    const SizedBox(height: 10),

                    Text('Total Loan: ${formatAmount(loan!['loan_amount'])}'),

                    Text('Total Paid: ${formatAmount(loan!['total_paid'])}'),

                    Text(
                      'Remaining: ${formatAmount(loan!['remaining_amount'])}',
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 25),

            const Text(
              'Installment Schedule',

              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 15),

            Expanded(
              child: installments.isEmpty
                  ? const Center(child: Text('No installments found'))
                  : Card(
                      child: ListView.builder(
                        itemCount: installments.length,

                        itemBuilder: (context, index) {
                          final installment = installments[index];

                          final amount = (installment['amount'] as num)
                              .toDouble();

                          final paidAmount = (installment['paid_amount'] as num)
                              .toDouble();

                          final remaining = amount - paidAmount;

                          final installmentStatus =
                              installment['status'] as String;

                          return ListTile(
                            leading: CircleAvatar(
                              child: Text(
                                '${installment['installment_number']}',
                              ),
                            ),

                            title: Text(
                              'Installment ${installment['installment_number']}',

                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            subtitle: Text(
                              'Amount: ${formatAmount(amount)}\n'
                              'Paid: ${formatAmount(paidAmount)}\n'
                              'Remaining: ${formatAmount(remaining)}\n'
                              'Due Date: ${formatDate(installment['due_date'])}',
                            ),

                            isThreeLine: true,

                            trailing: Text(
                              installmentStatus,

                              style: TextStyle(
                                fontWeight: FontWeight.bold,

                                color: installmentStatus == 'Paid'
                                    ? Colors.green
                                    : Colors.orange,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),

            const SizedBox(height: 15),

            SizedBox(
              width: double.infinity,

              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                },

                icon: const Icon(Icons.arrow_back),

                label: const Text('BACK TO LOANS'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
