import 'package:flutter/material.dart';
import '../database/database_helper.dart';

class VillageSetupScreen extends StatefulWidget {
  const VillageSetupScreen({super.key});

  @override
  State<VillageSetupScreen> createState() => _VillageSetupScreenState();
}

class _VillageSetupScreenState extends State<VillageSetupScreen> {
  final villageNameController = TextEditingController();

  final initialFundController = TextEditingController(text: '20000000');

  final maximumLoanController = TextEditingController();

  bool isSaving = false;

  Future<void> saveVillageSettings() async {
    final villageName = villageNameController.text.trim();
    final initialFund = double.tryParse(initialFundController.text);
    final maximumLoan = double.tryParse(maximumLoanController.text);

    if (villageName.isEmpty) {
      showMessage('Please enter the village name');
      return;
    }

    if (initialFund == null || initialFund <= 0) {
      showMessage('Please enter a valid initial fund');
      return;
    }

    if (maximumLoan == null || maximumLoan <= 0) {
      showMessage('Please enter a valid maximum loan amount');
      return;
    }

    setState(() {
      isSaving = true;
    });

    final db = await DatabaseHelper.database;

    await db.insert('village_settings', {
      'village_name': villageName,
      'initial_fund': initialFund,
      'maximum_loan_amount': maximumLoan,
    });

    setState(() {
      isSaving = false;
    });

    if (!mounted) return;

    showMessage('Village settings saved successfully');
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    villageNameController.dispose();
    initialFundController.dispose();
    maximumLoanController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Village Setup'),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
      ),

      body: Center(
        child: SizedBox(
          width: 500,

          child: Card(
            elevation: 5,

            child: Padding(
              padding: const EdgeInsets.all(30),

              child: Column(
                mainAxisSize: MainAxisSize.min,

                children: [
                  const Icon(
                    Icons.location_city,
                    size: 60,
                    color: Colors.indigo,
                  ),

                  const SizedBox(height: 20),

                  const Text(
                    'Village Fund Setup',
                    style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 30),

                  TextField(
                    controller: villageNameController,

                    decoration: const InputDecoration(
                      labelText: 'Village Name',
                      hintText: 'Enter village name',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.location_on),
                    ),
                  ),

                  const SizedBox(height: 20),

                  TextField(
                    controller: initialFundController,

                    keyboardType: TextInputType.number,

                    decoration: const InputDecoration(
                      labelText: 'Initial Fund',
                      prefixText: 'Rs. ',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.account_balance),
                    ),
                  ),

                  const SizedBox(height: 20),

                  TextField(
                    controller: maximumLoanController,

                    keyboardType: TextInputType.number,

                    decoration: const InputDecoration(
                      labelText: 'Maximum Loan Amount',
                      prefixText: 'Rs. ',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.money),
                    ),
                  ),

                  const SizedBox(height: 30),

                  SizedBox(
                    width: double.infinity,
                    height: 50,

                    child: ElevatedButton(
                      onPressed: isSaving ? null : saveVillageSettings,

                      child: isSaving
                          ? const CircularProgressIndicator()
                          : const Text(
                              'SAVE VILLAGE SETTINGS',
                              style: TextStyle(fontSize: 16),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
