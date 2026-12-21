import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:astrea/core/theme/app_theme.dart';

/// Branded splash shown while the session and the profile are resolved.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Full-screen brand gradient, like the Android launch screen it follows.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[
                AppColors.brandGradientStart,
                AppColors.brandGradientEnd,
              ],
            ),
          ),
          child: SizedBox.expand(
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                // Same position and size as the Android 12+ system splash
                // icon, so the hand-over only changes the background.
                // Decorative: the progress indicator carries the meaning.
                Image.asset(
                  'assets/images/astrea_pedestrian.png',
                  width: 172,
                  height: 172,
                  filterQuality: FilterQuality.high,
                  excludeFromSemantics: true,
                ),
                const Align(
                  alignment: Alignment(0, 0.5),
                  child: CircularProgressIndicator(
                    color: AppColors.surface,
                    semanticsLabel: 'Chargement en cours',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
