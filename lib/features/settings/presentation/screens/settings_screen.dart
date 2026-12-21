import 'package:flutter/material.dart';
import 'package:astrea/core/theme/app_theme.dart';
import 'package:astrea/core/widgets/widgets.dart';

/// Placeholder of the settings section, until its screens are built.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.page,
      appBar: AstreaAppBar(subtitle: 'Paramètres'),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: Text(
              'Les paramètres seront bientôt disponibles.',
              style: AppTypography.corpsMd,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
