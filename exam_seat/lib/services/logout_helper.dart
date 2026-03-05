import 'package:exam_seat/Login Pages/login.dart';
import 'package:exam_seat/services/token_storage.dart';
import 'package:flutter/material.dart';

Future<void> confirmAndLogout(BuildContext context) async {
  final shouldLogout = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('Logout'),
        content: const Text('Do you want to logout from this account?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Logout'),
          ),
        ],
      );
    },
  );

  if (shouldLogout != true) {
    return;
  }

  await TokenStorage.clear();
  if (!context.mounted) {
    return;
  }

  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const AdvancedLoginPage()),
    (route) => false,
  );
}
