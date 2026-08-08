import 'dart:convert';

import 'package:flutter/material.dart';

import '../database/database_helper.dart';
import '../services/session_manager.dart';

class AuditHistoryScreen extends StatefulWidget {
  final VoidCallback onBack;

  const AuditHistoryScreen({super.key, required this.onBack});

  @override
  State<AuditHistoryScreen> createState() => _AuditHistoryScreenState();
}

class _AuditHistoryScreenState extends State<AuditHistoryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController tabController;

  final TextEditingController auditSearchController = TextEditingController();
  final TextEditingController loginSearchController = TextEditingController();

  bool isLoading = true;
  String? errorMessage;

  List<Map<String, dynamic>> allAuditLogs = [];
  List<Map<String, dynamic>> filteredAuditLogs = [];

  List<Map<String, dynamic>> allLoginHistory = [];
  List<Map<String, dynamic>> filteredLoginHistory = [];

  String selectedModule = 'All';
  String selectedAction = 'All';
  String selectedUsername = 'All';
  String selectedLoginStatus = 'All';

  DateTime? auditStartDate;
  DateTime? auditEndDate;
  DateTime? loginStartDate;
  DateTime? loginEndDate;

  @override
  void initState() {
    super.initState();
    tabController = TabController(length: 2, vsync: this);
    loadHistory();
  }

  @override
  void dispose() {
    tabController.dispose();
    auditSearchController.dispose();
    loginSearchController.dispose();
    super.dispose();
  }

  int integerValue(Object? value) {
    if (value is int) {
      return value;
    }

    if (value is num) {
      return value.toInt();
    }

    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  DateTime? parseDate(Object? value) {
    final text = value?.toString().trim() ?? '';

    if (text.isEmpty) {
      return null;
    }

    return DateTime.tryParse(text);
  }

  String twoDigits(int value) {
    return value.toString().padLeft(2, '0');
  }

  String formatDateTime(Object? value) {
    final date = parseDate(value);

    if (date == null) {
      return value?.toString() ?? 'Not available';
    }

    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '${twoDigits(date.day)}/${twoDigits(date.month)}/${date.year} '
        '$hour:${twoDigits(date.minute)} $period';
  }

  String formatDate(DateTime? value) {
    if (value == null) {
      return 'Any date';
    }

    return '${twoDigits(value.day)}/${twoDigits(value.month)}/${value.year}';
  }

  Future<void> loadHistory() async {
    if (!SessionManager.isAdmin) {
      setState(() {
        isLoading = false;
        errorMessage = 'Only an Admin user can view audit history.';
      });
      return;
    }

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final auditResult = await DatabaseHelper.getAuditLogs(limit: 5000);
      final loginResult = await DatabaseHelper.getLoginHistory(limit: 5000);

      if (!mounted) {
        return;
      }

      setState(() {
        allAuditLogs = auditResult;
        allLoginHistory = loginResult;
        isLoading = false;
      });

      applyAuditFilters();
      applyLoginFilters();
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        isLoading = false;
        errorMessage = 'Unable to load audit history: $error';
      });
    }
  }

  List<String> uniqueAuditValues(String key) {
    final values = allAuditLogs
        .map((row) => row[key]?.toString().trim() ?? '')
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList();

    values.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return ['All', ...values];
  }

  List<String> uniqueLoginStatuses() {
    final values = allLoginHistory
        .map((row) => row['status']?.toString().trim() ?? '')
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList();

    values.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return ['All', ...values];
  }

  bool isWithinDateRange(
    Object? rawDate,
    DateTime? startDate,
    DateTime? endDate,
  ) {
    final value = parseDate(rawDate);

    if (value == null) {
      return startDate == null && endDate == null;
    }

    final dateOnly = DateTime(value.year, value.month, value.day);

    if (startDate != null) {
      final normalizedStart = DateTime(
        startDate.year,
        startDate.month,
        startDate.day,
      );

      if (dateOnly.isBefore(normalizedStart)) {
        return false;
      }
    }

    if (endDate != null) {
      final normalizedEnd = DateTime(endDate.year, endDate.month, endDate.day);

      if (dateOnly.isAfter(normalizedEnd)) {
        return false;
      }
    }

    return true;
  }

  void applyAuditFilters() {
    final query = auditSearchController.text.trim().toLowerCase();

    final filtered = allAuditLogs.where((row) {
      final module = row['module']?.toString() ?? '';
      final action = row['action']?.toString() ?? '';
      final username = row['username']?.toString() ?? '';
      final description = row['description']?.toString() ?? '';
      final recordId = row['record_id']?.toString() ?? '';
      final oldData = row['old_data']?.toString() ?? '';
      final newData = row['new_data']?.toString() ?? '';

      final matchesSearch =
          query.isEmpty ||
          module.toLowerCase().contains(query) ||
          action.toLowerCase().contains(query) ||
          username.toLowerCase().contains(query) ||
          description.toLowerCase().contains(query) ||
          recordId.toLowerCase().contains(query) ||
          oldData.toLowerCase().contains(query) ||
          newData.toLowerCase().contains(query);

      final matchesModule = selectedModule == 'All' || module == selectedModule;
      final matchesAction = selectedAction == 'All' || action == selectedAction;
      final matchesUsername =
          selectedUsername == 'All' || username == selectedUsername;
      final matchesDate = isWithinDateRange(
        row['action_time'],
        auditStartDate,
        auditEndDate,
      );

      return matchesSearch &&
          matchesModule &&
          matchesAction &&
          matchesUsername &&
          matchesDate;
    }).toList();

    if (!mounted) {
      return;
    }

    setState(() {
      filteredAuditLogs = filtered;
    });
  }

  void applyLoginFilters() {
    final query = loginSearchController.text.trim().toLowerCase();

    final filtered = allLoginHistory.where((row) {
      final username = row['username']?.toString() ?? '';
      final status = row['status']?.toString() ?? '';
      final computerName = row['computer_name']?.toString() ?? '';

      final matchesSearch =
          query.isEmpty ||
          username.toLowerCase().contains(query) ||
          status.toLowerCase().contains(query) ||
          computerName.toLowerCase().contains(query);

      final matchesStatus =
          selectedLoginStatus == 'All' || status == selectedLoginStatus;
      final matchesDate = isWithinDateRange(
        row['login_time'],
        loginStartDate,
        loginEndDate,
      );

      return matchesSearch && matchesStatus && matchesDate;
    }).toList();

    if (!mounted) {
      return;
    }

    setState(() {
      filteredLoginHistory = filtered;
    });
  }

  void clearAuditFilters() {
    auditSearchController.clear();

    setState(() {
      selectedModule = 'All';
      selectedAction = 'All';
      selectedUsername = 'All';
      auditStartDate = null;
      auditEndDate = null;
    });

    applyAuditFilters();
  }

  void clearLoginFilters() {
    loginSearchController.clear();

    setState(() {
      selectedLoginStatus = 'All';
      loginStartDate = null;
      loginEndDate = null;
    });

    applyLoginFilters();
  }

  Future<DateTime?> pickDate(DateTime? currentValue) async {
    return showDatePicker(
      context: context,
      initialDate: currentValue ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
  }

  Future<void> selectAuditStartDate() async {
    final selected = await pickDate(auditStartDate);

    if (selected == null) {
      return;
    }

    setState(() {
      auditStartDate = selected;
    });

    applyAuditFilters();
  }

  Future<void> selectAuditEndDate() async {
    final selected = await pickDate(auditEndDate);

    if (selected == null) {
      return;
    }

    setState(() {
      auditEndDate = selected;
    });

    applyAuditFilters();
  }

  Future<void> selectLoginStartDate() async {
    final selected = await pickDate(loginStartDate);

    if (selected == null) {
      return;
    }

    setState(() {
      loginStartDate = selected;
    });

    applyLoginFilters();
  }

  Future<void> selectLoginEndDate() async {
    final selected = await pickDate(loginEndDate);

    if (selected == null) {
      return;
    }

    setState(() {
      loginEndDate = selected;
    });

    applyLoginFilters();
  }

  dynamic decodeJsonValue(Object? value) {
    final text = value?.toString().trim() ?? '';

    if (text.isEmpty) {
      return null;
    }

    try {
      return jsonDecode(text);
    } catch (_) {
      return text;
    }
  }

  String readableJson(Object? value) {
    final decoded = decodeJsonValue(value);

    if (decoded == null) {
      return 'No data recorded';
    }

    if (decoded is Map || decoded is List) {
      return const JsonEncoder.withIndent('  ').convert(decoded);
    }

    return decoded.toString();
  }

  Future<void> showAuditDetails(Map<String, dynamic> log) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.history, color: Colors.indigo),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${log['module'] ?? 'System'} - ${log['action'] ?? 'Action'}',
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 720,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  detailRow('Audit ID', log['id']),
                  detailRow(
                    'Date and time',
                    formatDateTime(log['action_time']),
                  ),
                  detailRow('User', log['username']),
                  detailRow('Module', log['module']),
                  detailRow('Action', log['action']),
                  detailRow(
                    'Record ID',
                    log['record_id'] ?? 'Not linked to a record',
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Description',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  selectableBox(log['description']?.toString() ?? ''),
                  const SizedBox(height: 16),
                  const Text(
                    'Previous data',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  selectableBox(readableJson(log['old_data'])),
                  const SizedBox(height: 16),
                  const Text(
                    'New data',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  selectableBox(readableJson(log['new_data'])),
                ],
              ),
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('CLOSE'),
            ),
          ],
        );
      },
    );
  }

  Widget detailRow(String label, Object? value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(child: SelectableText(value?.toString() ?? 'Not available')),
        ],
      ),
    );
  }

  Widget selectableBox(String value) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: SelectableText(value.trim().isEmpty ? 'No data recorded' : value),
    );
  }

  Color actionColor(String action) {
    final normalized = action.toUpperCase();

    if (normalized.contains('DELETE')) {
      return Colors.red;
    }

    if (normalized.contains('CREATE') || normalized.contains('ADD')) {
      return Colors.green;
    }

    if (normalized.contains('UPDATE') || normalized.contains('EDIT')) {
      return Colors.orange;
    }

    if (normalized.contains('LOGIN')) {
      return Colors.blue;
    }

    if (normalized.contains('LOGOUT')) {
      return Colors.purple;
    }

    if (normalized.contains('RESTORE')) {
      return Colors.deepOrange;
    }

    if (normalized.contains('BACKUP')) {
      return Colors.teal;
    }

    return Colors.indigo;
  }

  Color loginStatusColor(String status) {
    final normalized = status.toLowerCase();

    if (normalized.contains('success')) {
      return Colors.green;
    }

    if (normalized.contains('fail') ||
        normalized.contains('wrong') ||
        normalized.contains('inactive')) {
      return Colors.red;
    }

    return Colors.orange;
  }

  @override
  Widget build(BuildContext context) {
    if (!SessionManager.isAdmin) {
      return Center(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock, size: 55, color: Colors.red),
                const SizedBox(height: 15),
                const Text(
                  'Admin access required',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                const Text('Only an Admin user can view permanent history.'),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('BACK'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Back to Dashboard',
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Audit History',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 5),
                    Text(
                      'Permanent record of user activity and login attempts',
                      style: TextStyle(color: Colors.grey, fontSize: 15),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: isLoading ? null : loadHistory,
                icon: const Icon(Icons.refresh),
                label: const Text('REFRESH'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.amber.shade300),
            ),
            child: const Row(
              children: [
                Icon(Icons.security, color: Colors.orange),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Audit and login records are view-only. This screen intentionally has no delete option.',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          TabBar(
            controller: tabController,
            labelColor: Colors.indigo,
            unselectedLabelColor: Colors.grey,
            indicatorColor: Colors.indigo,
            tabs: const [
              Tab(icon: Icon(Icons.history), text: 'Activity History'),
              Tab(icon: Icon(Icons.login), text: 'Login History'),
            ],
          ),
          const SizedBox(height: 15),
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : errorMessage != null
                ? buildErrorState()
                : TabBarView(
                    controller: tabController,
                    children: [buildAuditTab(), buildLoginTab()],
                  ),
          ),
        ],
      ),
    );
  }

  Widget buildErrorState() {
    return Center(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 50),
              const SizedBox(height: 12),
              Text(
                errorMessage ?? 'Unknown error',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: loadHistory,
                icon: const Icon(Icons.refresh),
                label: const Text('TRY AGAIN'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildAuditTab() {
    final modules = uniqueAuditValues('module');
    final actions = uniqueAuditValues('action');
    final usernames = uniqueAuditValues('username');

    if (!modules.contains(selectedModule)) {
      selectedModule = 'All';
    }

    if (!actions.contains(selectedAction)) {
      selectedAction = 'All';
    }

    if (!usernames.contains(selectedUsername)) {
      selectedUsername = 'All';
    }

    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              children: [
                TextField(
                  controller: auditSearchController,
                  onChanged: (_) => applyAuditFilters(),
                  decoration: const InputDecoration(
                    labelText: 'Search activity history',
                    hintText:
                        'Search user, action, module, record or description',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    filterDropdown(
                      label: 'Module',
                      value: selectedModule,
                      values: modules,
                      onChanged: (value) {
                        setState(() {
                          selectedModule = value ?? 'All';
                        });
                        applyAuditFilters();
                      },
                    ),
                    filterDropdown(
                      label: 'Action',
                      value: selectedAction,
                      values: actions,
                      onChanged: (value) {
                        setState(() {
                          selectedAction = value ?? 'All';
                        });
                        applyAuditFilters();
                      },
                    ),
                    filterDropdown(
                      label: 'User',
                      value: selectedUsername,
                      values: usernames,
                      onChanged: (value) {
                        setState(() {
                          selectedUsername = value ?? 'All';
                        });
                        applyAuditFilters();
                      },
                    ),
                    dateButton(
                      label: 'From: ${formatDate(auditStartDate)}',
                      onPressed: selectAuditStartDate,
                    ),
                    dateButton(
                      label: 'To: ${formatDate(auditEndDate)}',
                      onPressed: selectAuditEndDate,
                    ),
                    OutlinedButton.icon(
                      onPressed: clearAuditFilters,
                      icon: const Icon(Icons.filter_alt_off),
                      label: const Text('CLEAR FILTERS'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Text(
              '${filteredAuditLogs.length} activity record(s)',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            Text(
              'Total stored: ${allAuditLogs.length}',
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: filteredAuditLogs.isEmpty
              ? emptyState(
                  icon: Icons.history_toggle_off,
                  message: 'No activity history matches the selected filters.',
                )
              : Card(
                  clipBehavior: Clip.antiAlias,
                  child: Scrollbar(
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SingleChildScrollView(
                        child: DataTable(
                          headingRowColor: WidgetStatePropertyAll(
                            Colors.indigo.shade50,
                          ),
                          columns: const [
                            DataColumn(label: Text('Date and Time')),
                            DataColumn(label: Text('User')),
                            DataColumn(label: Text('Module')),
                            DataColumn(label: Text('Action')),
                            DataColumn(label: Text('Record ID')),
                            DataColumn(label: Text('Description')),
                            DataColumn(label: Text('Details')),
                          ],
                          rows: filteredAuditLogs.map((log) {
                            final action = log['action']?.toString() ?? '';

                            return DataRow(
                              cells: [
                                DataCell(
                                  SizedBox(
                                    width: 145,
                                    child: Text(
                                      formatDateTime(log['action_time']),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  SizedBox(
                                    width: 110,
                                    child: Text(
                                      log['username']?.toString() ?? 'Unknown',
                                    ),
                                  ),
                                ),
                                DataCell(
                                  SizedBox(
                                    width: 120,
                                    child: Text(
                                      log['module']?.toString() ?? 'System',
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: actionColor(
                                        action,
                                      ).withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(15),
                                    ),
                                    child: Text(
                                      action,
                                      style: TextStyle(
                                        color: actionColor(action),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Text(log['record_id']?.toString() ?? '-'),
                                ),
                                DataCell(
                                  SizedBox(
                                    width: 330,
                                    child: Text(
                                      log['description']?.toString() ?? '',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                DataCell(
                                  IconButton(
                                    tooltip: 'View complete details',
                                    onPressed: () => showAuditDetails(log),
                                    icon: const Icon(
                                      Icons.visibility,
                                      color: Colors.indigo,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget buildLoginTab() {
    final statuses = uniqueLoginStatuses();

    if (!statuses.contains(selectedLoginStatus)) {
      selectedLoginStatus = 'All';
    }

    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              children: [
                TextField(
                  controller: loginSearchController,
                  onChanged: (_) => applyLoginFilters(),
                  decoration: const InputDecoration(
                    labelText: 'Search login history',
                    hintText: 'Search username, status or computer name',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    filterDropdown(
                      label: 'Status',
                      value: selectedLoginStatus,
                      values: statuses,
                      onChanged: (value) {
                        setState(() {
                          selectedLoginStatus = value ?? 'All';
                        });
                        applyLoginFilters();
                      },
                    ),
                    dateButton(
                      label: 'From: ${formatDate(loginStartDate)}',
                      onPressed: selectLoginStartDate,
                    ),
                    dateButton(
                      label: 'To: ${formatDate(loginEndDate)}',
                      onPressed: selectLoginEndDate,
                    ),
                    OutlinedButton.icon(
                      onPressed: clearLoginFilters,
                      icon: const Icon(Icons.filter_alt_off),
                      label: const Text('CLEAR FILTERS'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Text(
              '${filteredLoginHistory.length} login record(s)',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            Text(
              'Total stored: ${allLoginHistory.length}',
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: filteredLoginHistory.isEmpty
              ? emptyState(
                  icon: Icons.login,
                  message: 'No login history matches the selected filters.',
                )
              : Card(
                  clipBehavior: Clip.antiAlias,
                  child: Scrollbar(
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SingleChildScrollView(
                        child: DataTable(
                          headingRowColor: WidgetStatePropertyAll(
                            Colors.indigo.shade50,
                          ),
                          columns: const [
                            DataColumn(label: Text('Login Time')),
                            DataColumn(label: Text('Logout Time')),
                            DataColumn(label: Text('Username')),
                            DataColumn(label: Text('Status')),
                            DataColumn(label: Text('Computer')),
                          ],
                          rows: filteredLoginHistory.map((row) {
                            final status = row['status']?.toString() ?? '';

                            return DataRow(
                              cells: [
                                DataCell(
                                  SizedBox(
                                    width: 150,
                                    child: Text(
                                      formatDateTime(row['login_time']),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  SizedBox(
                                    width: 150,
                                    child: Text(
                                      row['logout_time'] == null
                                          ? 'Not recorded'
                                          : formatDateTime(row['logout_time']),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  SizedBox(
                                    width: 140,
                                    child: Text(
                                      row['username']?.toString() ?? 'Unknown',
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: loginStatusColor(
                                        status,
                                      ).withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(15),
                                    ),
                                    child: Text(
                                      status,
                                      style: TextStyle(
                                        color: loginStatusColor(status),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  SizedBox(
                                    width: 220,
                                    child: Text(
                                      row['computer_name']
                                                  ?.toString()
                                                  .trim()
                                                  .isEmpty ??
                                              true
                                          ? 'Not available'
                                          : row['computer_name'].toString(),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget filterDropdown({
    required String label,
    required String value,
    required List<String> values,
    required ValueChanged<String?> onChanged,
  }) {
    return SizedBox(
      width: 190,
      child: DropdownButtonFormField<String>(
        value: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
        ),
        items: values.map((item) {
          return DropdownMenuItem<String>(
            value: item,
            child: Text(item, overflow: TextOverflow.ellipsis),
          );
        }).toList(),
        onChanged: onChanged,
      ),
    );
  }

  Widget dateButton({required String label, required VoidCallback onPressed}) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.calendar_month),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 17),
      ),
    );
  }

  Widget emptyState({required IconData icon, required String message}) {
    return Card(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 55, color: Colors.grey),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey, fontSize: 16),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
