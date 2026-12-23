import 'package:flutter/services.dart';

import '../core/material.dart';
import '../core/theme.dart';

/// The privacy policy, read from the same file that is published online.
class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: context.colors.ground,
        title: Text('Privacy policy', style: context.text.titleLarge),
      ),
      body: FutureBuilder(
        future: rootBundle.loadString('assets/privacy_policy.md'),
        builder: (context, snapshot) => ListView(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 40),
          children: [
            for (final block in (snapshot.data ?? '').trim().split('\n\n'))
              // The page already shows the title.
              if (!block.startsWith('# '))
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: block.startsWith('## ')
                      ? Text(
                          block.substring(3),
                          style: context.text.titleMedium,
                        )
                      : Text(
                          block.replaceAll('\n', ' '),
                          style: context.text.bodyLarge,
                        ),
                ),
          ],
        ),
      ),
    );
  }
}
