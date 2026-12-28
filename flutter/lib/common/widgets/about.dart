import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher_string.dart';

const _kSourceUrl = 'https://github.com/vinhhapm/rustdesk';

class AboutCredit extends StatelessWidget {
  final String version;

  const AboutCredit({Key? key, required this.version}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.asset('assets/vh.webp', width: 64, height: 59),
        ),
        const SizedBox(width: 16),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Created by VH', style: textTheme.titleMedium),
              const SizedBox(height: 4),
              // The AGPL requires a legal notice and a way to the source.
              InkWell(
                onTap: () => launchUrlString(_kSourceUrl),
                child: Text(
                  'Version $version · Based on RustDesk, '
                  '© Purslane Tech Pte. Ltd. · AGPL-3.0, no warranty · Source',
                  style: textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
