import 'package:flutter/material.dart';

import '../database/database_helper.dart';
import '../services/session_manager.dart';

class UsersScreen extends StatefulWidget {
  final VoidCallback onBack;

  const UsersScreen({super.key, required this.onBack});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final searchController = TextEditingController();

  List<Map<String, dynamic>> users = [];
  List<Map<String, dynamic>> filteredUsers = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    searchController.addListener(filterUsers);
    loadUsers();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Future<void> loadUsers() async {
    if (mounted) {
      setState(() {
        isLoading = true;
      });
    }

    try {
      final data = await DatabaseHelper.getUsers();

      if (!mounted) {
        return;
      }

      setState(() {
        users = data;
        isLoading = false;
      });

      filterUsers();
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        isLoading = false;
      });

      showMessage('Unable to load users: $error', isError: true);
    }
  }

  void filterUsers() {
    final search = searchController.text.trim().toLowerCase();

    if (!mounted) {
      return;
    }

    setState(() {
      if (search.isEmpty) {
        filteredUsers = List<Map<String, dynamic>>.from(users);
        return;
      }

      filteredUsers = users.where((user) {
        final username = user['username']?.toString().toLowerCase() ?? '';
        final fullName = user['full_name']?.toString().toLowerCase() ?? '';
        final role = user['role']?.toString().toLowerCase() ?? '';

        return username.contains(search) ||
            fullName.contains(search) ||
            role.contains(search);
      }).toList();
    });
  }

  void showMessage(String message, {bool isError = false}) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : null,
      ),
    );
  }

  Future<void> writeAuditLog({
    required String action,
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
        module: 'User Management',
        recordId: recordId,
        description: description,
        oldData: oldData,
        newData: newData,
      );
    } catch (_) {
      // Audit logging must not interrupt user management operations.
    }
  }

  String formatDate(Object? value) {
    if (value == null || value.toString().trim().isEmpty) {
      return 'Never';
    }

    try {
      final date = DateTime.parse(value.toString());
      final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
      final minute = date.minute.toString().padLeft(2, '0');
      final period = date.hour >= 12 ? 'PM' : 'AM';

      return '${date.day}/${date.month}/${date.year} $hour:$minute $period';
    } catch (_) {
      return value.toString();
    }
  }

  bool isActive(Map<String, dynamic> user) {
    final value = user['is_active'];

    if (value is num) {
      return value.toInt() == 1;
    }

    return value?.toString() == '1' || value == true;
  }

  Future<void> showCreateUserDialog() async {
    final usernameController = TextEditingController();
    final fullNameController = TextEditingController();
    final passwordController = TextEditingController();
    final confirmPasswordController = TextEditingController();

    String selectedRole = 'Operator';
    bool active = true;
    bool hidePassword = true;

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Create User'),
              content: SizedBox(
                width: 500,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: fullNameController,
                        decoration: const InputDecoration(
                          labelText: 'Full Name',
                          prefixIcon: Icon(Icons.badge_outlined),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: usernameController,
                        decoration: const InputDecoration(
                          labelText: 'Username',
                          prefixIcon: Icon(Icons.person_outline),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        value: selectedRole,
                        decoration: const InputDecoration(
                          labelText: 'Role',
                          prefixIcon: Icon(Icons.admin_panel_settings_outlined),
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'Admin',
                            child: Text('Admin'),
                          ),
                          DropdownMenuItem(
                            value: 'Manager',
                            child: Text('Manager'),
                          ),
                          DropdownMenuItem(
                            value: 'Operator',
                            child: Text('Operator'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() {
                              selectedRole = value;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: passwordController,
                        obscureText: hidePassword,
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            onPressed: () {
                              setDialogState(() {
                                hidePassword = !hidePassword;
                              });
                            },
                            icon: Icon(
                              hidePassword
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: confirmPasswordController,
                        obscureText: hidePassword,
                        decoration: const InputDecoration(
                          labelText: 'Confirm Password',
                          prefixIcon: Icon(Icons.lock_reset),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Active account'),
                        subtitle: const Text(
                          'Inactive accounts cannot sign in.',
                        ),
                        value: active,
                        onChanged: (value) {
                          setDialogState(() {
                            active = value;
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('CANCEL'),
                ),
                ElevatedButton.icon(
                  icon: const Icon(Icons.person_add),
                  label: const Text('CREATE'),
                  onPressed: () async {
                    final username = usernameController.text.trim();
                    final fullName = fullNameController.text.trim();
                    final password = passwordController.text;
                    final confirmPassword = confirmPasswordController.text;

                    if (fullName.isEmpty || username.isEmpty) {
                      showMessage(
                        'Full name and username are required.',
                        isError: true,
                      );
                      return;
                    }

                    if (password.length < 6) {
                      showMessage(
                        'Password must contain at least 6 characters.',
                        isError: true,
                      );
                      return;
                    }

                    if (password != confirmPassword) {
                      showMessage('Passwords do not match.', isError: true);
                      return;
                    }

                    try {
                      final userId = await DatabaseHelper.createUser(
                        username: username,
                        password: password,
                        fullName: fullName,
                        role: selectedRole,
                        isActive: active,
                      );

                      await writeAuditLog(
                        action: 'CREATE',
                        recordId: userId,
                        description: 'Created user account $username.',
                        newData: {
                          'id': userId,
                          'username': username,
                          'full_name': fullName,
                          'role': selectedRole,
                          'is_active': active ? 1 : 0,
                        },
                      );

                      if (!dialogContext.mounted) {
                        return;
                      }

                      Navigator.pop(dialogContext);
                      await loadUsers();
                      showMessage('User created successfully.');
                    } catch (error) {
                      showMessage(
                        'Unable to create user: $error',
                        isError: true,
                      );
                    }
                  },
                ),
              ],
            );
          },
        );
      },
    );

    usernameController.dispose();
    fullNameController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
  }

  Future<void> showEditUserDialog(Map<String, dynamic> user) async {
    final usernameController = TextEditingController(
      text: user['username']?.toString() ?? '',
    );
    final fullNameController = TextEditingController(
      text: user['full_name']?.toString() ?? '',
    );

    String selectedRole = user['role']?.toString() ?? 'Operator';
    bool active = isActive(user);

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Edit User'),
              content: SizedBox(
                width: 500,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: fullNameController,
                      decoration: const InputDecoration(
                        labelText: 'Full Name',
                        prefixIcon: Icon(Icons.badge_outlined),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: usernameController,
                      decoration: const InputDecoration(
                        labelText: 'Username',
                        prefixIcon: Icon(Icons.person_outline),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      value: selectedRole,
                      decoration: const InputDecoration(
                        labelText: 'Role',
                        prefixIcon: Icon(Icons.admin_panel_settings_outlined),
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Admin', child: Text('Admin')),
                        DropdownMenuItem(
                          value: 'Manager',
                          child: Text('Manager'),
                        ),
                        DropdownMenuItem(
                          value: 'Operator',
                          child: Text('Operator'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() {
                            selectedRole = value;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Active account'),
                      value: active,
                      onChanged: (value) {
                        setDialogState(() {
                          active = value;
                        });
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('CANCEL'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final username = usernameController.text.trim();
                    final fullName = fullNameController.text.trim();

                    if (username.isEmpty || fullName.isEmpty) {
                      showMessage(
                        'Full name and username are required.',
                        isError: true,
                      );
                      return;
                    }

                    final oldData = Map<String, dynamic>.from(user);

                    try {
                      await DatabaseHelper.updateUser(
                        userId: user['id'] as int,
                        username: username,
                        fullName: fullName,
                        role: selectedRole,
                        isActive: active,
                      );

                      await writeAuditLog(
                        action: 'UPDATE',
                        recordId: user['id'] as int,
                        description: 'Updated user account $username.',
                        oldData: oldData,
                        newData: {
                          ...oldData,
                          'username': username,
                          'full_name': fullName,
                          'role': selectedRole,
                          'is_active': active ? 1 : 0,
                        },
                      );

                      if (!dialogContext.mounted) {
                        return;
                      }

                      Navigator.pop(dialogContext);
                      await loadUsers();
                      showMessage('User updated successfully.');
                    } catch (error) {
                      showMessage(
                        'Unable to update user: $error',
                        isError: true,
                      );
                    }
                  },
                  child: const Text('SAVE'),
                ),
              ],
            );
          },
        );
      },
    );

    usernameController.dispose();
    fullNameController.dispose();
  }

  Future<void> showChangePasswordDialog(Map<String, dynamic> user) async {
    final passwordController = TextEditingController();
    final confirmController = TextEditingController();
    bool hidePassword = true;

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('Reset Password - ${user['username']}'),
              content: SizedBox(
                width: 450,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: passwordController,
                      obscureText: hidePassword,
                      decoration: InputDecoration(
                        labelText: 'New Password',
                        prefixIcon: const Icon(Icons.lock_reset),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          onPressed: () {
                            setDialogState(() {
                              hidePassword = !hidePassword;
                            });
                          },
                          icon: Icon(
                            hidePassword
                                ? Icons.visibility
                                : Icons.visibility_off,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: confirmController,
                      obscureText: hidePassword,
                      decoration: const InputDecoration(
                        labelText: 'Confirm New Password',
                        prefixIcon: Icon(Icons.lock_outline),
                        border: OutlineInputBorder(),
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
                ElevatedButton(
                  onPressed: () async {
                    final password = passwordController.text;

                    if (password.length < 6) {
                      showMessage(
                        'Password must contain at least 6 characters.',
                        isError: true,
                      );
                      return;
                    }

                    if (password != confirmController.text) {
                      showMessage('Passwords do not match.', isError: true);
                      return;
                    }

                    try {
                      await DatabaseHelper.changePassword(
                        userId: user['id'] as int,
                        newPassword: password,
                      );

                      await writeAuditLog(
                        action: 'PASSWORD_RESET',
                        recordId: user['id'] as int,
                        description:
                            'Reset password for user ${user['username']}.',
                      );

                      if (!dialogContext.mounted) {
                        return;
                      }

                      Navigator.pop(dialogContext);
                      showMessage('Password changed successfully.');
                    } catch (error) {
                      showMessage(
                        'Unable to change password: $error',
                        isError: true,
                      );
                    }
                  },
                  child: const Text('CHANGE PASSWORD'),
                ),
              ],
            );
          },
        );
      },
    );

    passwordController.dispose();
    confirmController.dispose();
  }

  Future<void> toggleUserStatus(Map<String, dynamic> user) async {
    final currentStatus = isActive(user);
    final newStatus = !currentStatus;

    try {
      await DatabaseHelper.setUserActive(
        userId: user['id'] as int,
        isActive: newStatus,
      );

      await writeAuditLog(
        action: newStatus ? 'ACTIVATE' : 'DEACTIVATE',
        recordId: user['id'] as int,
        description:
            '${newStatus ? 'Activated' : 'Deactivated'} user ${user['username']}.',
        oldData: {'is_active': currentStatus ? 1 : 0},
        newData: {'is_active': newStatus ? 1 : 0},
      );

      await loadUsers();
      showMessage(
        newStatus ? 'User activated successfully.' : 'User deactivated.',
      );
    } catch (error) {
      showMessage('Unable to update user status: $error', isError: true);
    }
  }

  Future<void> deleteUser(Map<String, dynamic> user) async {
    if (user['id'] == SessionManager.userId) {
      showMessage('You cannot delete your own account.', isError: true);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete User?'),
          content: Text(
            'Delete ${user['full_name']} (${user['username']})?\n\n'
            'The account will no longer be able to sign in.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('DELETE'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    final oldData = Map<String, dynamic>.from(user);

    try {
      await DatabaseHelper.deleteUser(user['id'] as int);

      await writeAuditLog(
        action: 'DELETE',
        recordId: user['id'] as int,
        description: 'Deleted user account ${user['username']}.',
        oldData: oldData,
      );

      await loadUsers();
      showMessage('User deleted successfully.');
    } catch (error) {
      showMessage('Unable to delete user: $error', isError: true);
    }
  }

  Widget _compactActionButton({
    required String tooltip,
    required IconData icon,
    required Color color,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      padding: const EdgeInsets.all(6),
      icon: Icon(
        icon,
        color: onPressed == null ? Colors.grey : color,
        size: 21,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!SessionManager.canManageUsers) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock, size: 55, color: Colors.red),
            const SizedBox(height: 14),
            const Text(
              'Access denied',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text('Only administrators can manage users.'),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: widget.onBack,
              icon: const Icon(Icons.arrow_back),
              label: const Text('BACK'),
            ),
          ],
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
                      'User Management',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 5),
                    Text(
                      'Create accounts, assign roles, and control login access.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: loadUsers,
                icon: const Icon(Icons.refresh),
                label: const Text('REFRESH'),
              ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                onPressed: showCreateUserDialog,
                icon: const Icon(Icons.person_add),
                label: const Text('ADD USER'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          TextField(
            controller: searchController,
            decoration: const InputDecoration(
              labelText: 'Search Users',
              hintText: 'Search by name, username, or role',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : filteredUsers.isEmpty
                ? const Center(
                    child: Text(
                      'No users found',
                      style: TextStyle(color: Colors.grey, fontSize: 17),
                    ),
                  )
                : Card(
                    clipBehavior: Clip.antiAlias,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final tableWidth = constraints.maxWidth < 1040
                            ? 1040.0
                            : constraints.maxWidth;

                        return SingleChildScrollView(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: SizedBox(
                              width: tableWidth,
                              child: DataTable(
                                columnSpacing: 22,
                                horizontalMargin: 22,
                                headingRowColor: MaterialStatePropertyAll(
                                  Colors.indigo.withOpacity(0.08),
                                ),
                                columns: const [
                                  DataColumn(label: Text('Full Name')),
                                  DataColumn(label: Text('Username')),
                                  DataColumn(label: Text('Role')),
                                  DataColumn(label: Text('Status')),
                                  DataColumn(label: Text('Last Login')),
                                  DataColumn(label: Text('Actions')),
                                ],
                                rows: filteredUsers.map((user) {
                                  final active = isActive(user);
                                  final isCurrentUser =
                                      user['id'] == SessionManager.userId;
                                  final fullName =
                                      user['full_name']?.toString() ?? '';
                                  final username =
                                      user['username']?.toString() ?? '';
                                  final role = user['role']?.toString() ?? '';
                                  final initial = fullName.trim().isNotEmpty
                                      ? fullName.trim()[0].toUpperCase()
                                      : '?';

                                  return DataRow(
                                    cells: [
                                      DataCell(
                                        SizedBox(
                                          width: 220,
                                          child: Row(
                                            children: [
                                              CircleAvatar(
                                                radius: 16,
                                                child: Text(initial),
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  fullName,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                              if (isCurrentUser) ...[
                                                const SizedBox(width: 6),
                                                const Chip(
                                                  label: Text(
                                                    'YOU',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                    ),
                                                  ),
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        SizedBox(
                                          width: 125,
                                          child: Text(
                                            username,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Chip(
                                          label: Text(role),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                      ),
                                      DataCell(
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              active
                                                  ? Icons.check_circle
                                                  : Icons.cancel,
                                              color: active
                                                  ? Colors.green
                                                  : Colors.red,
                                              size: 18,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              active ? 'Active' : 'Inactive',
                                            ),
                                          ],
                                        ),
                                      ),
                                      DataCell(
                                        SizedBox(
                                          width: 125,
                                          child: Text(
                                            formatDate(user['last_login']),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            _compactActionButton(
                                              tooltip: 'Edit user',
                                              icon: Icons.edit,
                                              color: Colors.blue,
                                              onPressed: () =>
                                                  showEditUserDialog(user),
                                            ),
                                            _compactActionButton(
                                              tooltip: 'Reset password',
                                              icon: Icons.lock_reset,
                                              color: Colors.orange,
                                              onPressed: () =>
                                                  showChangePasswordDialog(
                                                    user,
                                                  ),
                                            ),
                                            _compactActionButton(
                                              tooltip: active
                                                  ? 'Deactivate user'
                                                  : 'Activate user',
                                              icon: active
                                                  ? Icons.person_off
                                                  : Icons.person_add_alt_1,
                                              color: active
                                                  ? Colors.deepOrange
                                                  : Colors.green,
                                              onPressed: isCurrentUser
                                                  ? null
                                                  : () =>
                                                        toggleUserStatus(user),
                                            ),
                                            _compactActionButton(
                                              tooltip: 'Delete user',
                                              icon: Icons.delete,
                                              color: Colors.red,
                                              onPressed: isCurrentUser
                                                  ? null
                                                  : () => deleteUser(user),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
