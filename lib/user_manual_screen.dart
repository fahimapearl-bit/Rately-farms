import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'user_manual/manual_content.dart';

/// User Guide screen.
///
/// Renders directly from the generated single source of truth
/// [kManualEn] (lib/user_manual/manual_content.dart, produced from the
/// Word manual by tools/gen_manual.py), so the screen and the AI
/// assistant always show the same text.
class UserManualScreen extends StatelessWidget {
  const UserManualScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final widgets = <Widget>[
      Card(
        elevation: 0,
        color: colors.brandSoft,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                kManualMeta['title'] ?? 'Rately Farms User Manual',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: colors.ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Version ${kManualMeta['document_version'] ?? '1.0'}'
                '  •  Last reviewed: ${kManualMeta['last_reviewed'] ?? '—'}',
                style: TextStyle(fontSize: 12, color: colors.muted),
              ),
              if ((kManualMeta['audience'] ?? '').isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  kManualMeta['audience']!,
                  style:
                      TextStyle(fontSize: 12, color: colors.muted, height: 1.4),
                ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      ..._buildSections(context, colors),
      const SizedBox(height: 16),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('User Guide',
            style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: widgets,
      ),
    );
  }

  List<Widget> _buildSections(BuildContext context, AppColors colors) {
    final out = <Widget>[];
    for (final key in kManualSectionKeys) {
      final body = kManualEn[key];
      if (body == null) continue;
      final lines = body.split('\n');
      String? sectionTitle;
      final children = <Widget>[];
      for (final line in lines) {
        if (line.startsWith('## ')) {
          sectionTitle = line.substring(3).trim();
        } else if (line.startsWith('### ')) {
          children.add(_subHeading(context, colors, line.substring(4).trim()));
        } else if (line.startsWith('- ')) {
          children.add(_bullet(context, colors, line.substring(2).trim()));
        } else if (line.startsWith('> ')) {
          children.add(_important(context, colors, line.substring(2).trim()));
        } else if (line.trim().isNotEmpty) {
          children.add(_para(context, colors, line.trim()));
        }
      }
      out.add(_card(
        colors,
        title: sectionTitle ?? key,
        children: children,
      ));
      out.add(const SizedBox(height: 12));
    }
    return out;
  }

  Widget _card(
    AppColors colors, {
    required String title,
    required List<Widget> children,
  }) {
    return Card(
      elevation: 0,
      color: colors.soft,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: colors.ink,
              ),
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _subHeading(BuildContext context, AppColors colors, String t) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Text(
        t,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: colors.ink,
        ),
      ),
    );
  }

  Widget _para(BuildContext context, AppColors colors, String t) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        t,
        style: TextStyle(fontSize: 13, color: colors.inkAlt, height: 1.4),
      ),
    );
  }

  Widget _bullet(BuildContext context, AppColors colors, String t) {
    return Padding(
      padding: const EdgeInsets.only(left: 12, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: colors.brand,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              t,
              style:
                  TextStyle(fontSize: 13, color: colors.inkAlt, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _important(BuildContext context, AppColors colors, String t) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.brandSoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 16, color: colors.brand),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              t,
              style: TextStyle(fontSize: 13, color: colors.ink, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
