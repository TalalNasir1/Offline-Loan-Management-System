import 'package:flutter/material.dart';

class NavigationHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onBack;

  const NavigationHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 8),

            Text(
              subtitle,
              style: const TextStyle(color: Colors.grey, fontSize: 16),
            ),
          ],
        ),

        Row(
          children: [
            OutlinedButton.icon(
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back),
              label: const Text('BACK'),
            ),

            const SizedBox(width: 10),

            ElevatedButton.icon(
              onPressed: onBack,
              icon: const Icon(Icons.dashboard),
              label: const Text('DASHBOARD'),
            ),
          ],
        ),
      ],
    );
  }
}
