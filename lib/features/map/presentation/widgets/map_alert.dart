import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:astrea/core/theme/app_theme.dart';
import 'package:astrea/core/widgets/widgets.dart';
import 'package:astrea/features/map/presentation/widgets/map_widgets.dart';

/// Problems shown on the map while it stays visible (Figma page 11,
/// « États transverses » › PanneauAlerteCarte and PastilleAlerte).
///
/// Each type carries the Figma copy: icon, title, message, the collapsed pill
/// label and the action labels. The callbacks are given by the screen.
enum MapAlertType {
  offline(
    icon: Icons.wifi_off_rounded,
    title: 'Vous êtes hors ligne',
    message:
        'Votre position reste disponible. Les alertes reprendront avec le '
        'réseau.',
    pillLabel: 'Hors ligne',
    primaryLabel: 'Réessayer',
  ),
  serverError(
    icon: Icons.cloud_off_rounded,
    title: 'Le service ne répond pas',
    message:
        "Ce n'est pas de votre faute : un problème est survenu de notre côté. "
        'Réessayez dans quelques instants.',
    pillLabel: 'Erreur serveur',
    primaryLabel: 'Réessayer',
  ),
  locationDenied(
    icon: Icons.location_off_rounded,
    title: 'Nous ne trouvons pas votre position',
    message:
        'Autorisez la localisation dans les réglages de votre appareil, ou '
        'saisissez votre point de départ.',
    pillLabel: 'Localisation refusée',
    primaryLabel: 'Saisir une adresse',
    secondaryLabel: 'Ouvrir les réglages',
  ),
  noAccessibleRoute(
    icon: Icons.accessible_forward_rounded,
    title: 'Aucun itinéraire accessible',
    message:
        'Le trajet en pointillés passe par une pente trop forte pour votre '
        'profil.',
    pillLabel: 'Aucun itinéraire',
    primaryLabel: 'Choisir une autre arrivée',
    secondaryLabel: 'Modifier mon profil',
    linkLabel: 'Voir le trajet quand même (non adapté)',
  );

  const MapAlertType({
    required this.icon,
    required this.title,
    required this.message,
    required this.pillLabel,
    required this.primaryLabel,
    this.secondaryLabel,
    this.linkLabel,
  });

  final IconData icon;
  final String title;
  final String message;

  /// Short label of the collapsed pill.
  final String pillLabel;
  final String primaryLabel;
  final String? secondaryLabel;
  final String? linkLabel;

  /// Accessible name of the collapsed pill (Figma: « Hors ligne, toucher pour
  /// rouvrir »).
  String get pillSemanticsLabel => '$pillLabel, toucher pour rouvrir';
}

/// Map alert that the user can collapse into a pill and reopen: the map stays
/// visible behind it.
///
/// Focus follows the Figma reading order: after « Réduire », the pill gets
/// the focus; after reopening, the panel title does.
class MapAlert extends StatefulWidget {
  const MapAlert({
    required this.type,
    required this.onPrimary,
    this.onSecondary,
    this.onLink,
    this.initiallyCollapsed = false,
    super.key,
  });

  final MapAlertType type;
  final VoidCallback onPrimary;
  final VoidCallback? onSecondary;
  final VoidCallback? onLink;
  final bool initiallyCollapsed;

  /// Duration of the panel ↔ pill cross-fade, skipped when the device asks to
  /// reduce animations.
  static const Duration transitionDuration = Duration(milliseconds: 200);

  @override
  State<MapAlert> createState() => _MapAlertState();
}

class _MapAlertState extends State<MapAlert> {
  late bool _collapsed = widget.initiallyCollapsed;
  final FocusNode _titleFocus = FocusNode(debugLabel: 'MapAlert title');
  final FocusNode _pillFocus = FocusNode(debugLabel: 'MapAlert pill');

  @override
  void dispose() {
    _titleFocus.dispose();
    _pillFocus.dispose();
    super.dispose();
  }

  void _setCollapsed(bool collapsed) {
    setState(() => _collapsed = collapsed);
    final FocusNode target = collapsed ? _pillFocus : _titleFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        target.requestFocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);

    return AnimatedSwitcher(
      duration: reduceMotion ? Duration.zero : MapAlert.transitionDuration,
      child: _collapsed
          ? MapAlertPill(
              key: const ValueKey<bool>(true),
              type: widget.type,
              focusNode: _pillFocus,
              onExpand: () => _setCollapsed(false),
            )
          : MapAlertPanel(
              key: const ValueKey<bool>(false),
              type: widget.type,
              titleFocusNode: _titleFocus,
              onCollapse: () => _setCollapsed(true),
              onPrimary: widget.onPrimary,
              onSecondary: widget.onSecondary,
              onLink: widget.onLink,
            ),
    );
  }
}

/// Figma « PanneauAlerteCarte »: white panel with the brand gradient stripe,
/// a strong border (3:1), the gradient icon badge, the title, a « Réduire »
/// button, the message and the actions.
///
/// The panel is a live region: the screen reader announces it as soon as it
/// appears, without moving the focus.
class MapAlertPanel extends StatelessWidget {
  const MapAlertPanel({
    required this.type,
    required this.onCollapse,
    required this.onPrimary,
    this.onSecondary,
    this.onLink,
    this.titleFocusNode,
    super.key,
  });

  final MapAlertType type;
  final VoidCallback onCollapse;
  final VoidCallback onPrimary;

  /// Shown only when the type has a secondary action.
  final VoidCallback? onSecondary;

  /// Shown only when the type has a link.
  final VoidCallback? onLink;
  final FocusNode? titleFocusNode;

  /// Gap between the badge, the title and the « Réduire » button.
  static const double _headerGap = 10;

  @override
  Widget build(BuildContext context) {
    final String? secondaryLabel = type.secondaryLabel;
    final String? linkLabel = type.linkLabel;
    final VoidCallback? onSecondary = this.onSecondary;
    final VoidCallback? onLink = this.onLink;

    return Semantics(
      container: true,
      liveRegion: true,
      explicitChildNodes: true,
      child: GradientAccentCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.sm,
          children: <Widget>[
            Row(
              spacing: _headerGap,
              children: <Widget>[
                ExcludeSemantics(child: _GradientIconBadge(icon: type.icon)),
                Expanded(
                  child: _ReadingOrder(
                    step: _PanelReadingStep.title,
                    child: Semantics(
                      header: true,
                      child: Focus(
                        focusNode: titleFocusNode,
                        child: Text(
                          type.title,
                          style: AppTypography.titreMd.copyWith(
                            height: 28 / 20,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                _ReadingOrder(
                  step: _PanelReadingStep.collapse,
                  child: _CollapseButton(onPressed: onCollapse),
                ),
              ],
            ),
            _ReadingOrder(
              step: _PanelReadingStep.message,
              child: Text(
                type.message,
                style: AppTypography.corpsMd.copyWith(
                  color: AppColors.muted,
                  height: 20 / 14,
                ),
              ),
            ),
            _ReadingOrder(
              step: _PanelReadingStep.primary,
              child: AstreaButton.primary(
                label: type.primaryLabel,
                onPressed: onPrimary,
              ),
            ),
            if (secondaryLabel != null && onSecondary != null)
              _ReadingOrder(
                step: _PanelReadingStep.secondary,
                child: AstreaButton.secondary(
                  label: secondaryLabel,
                  onPressed: onSecondary,
                ),
              ),
            if (linkLabel != null && onLink != null)
              _ReadingOrder(
                step: _PanelReadingStep.link,
                child: _AlertLink(label: linkLabel, onPressed: onLink),
              ),
          ],
        ),
      ),
    );
  }
}

/// Screen reader order of the panel (Figma: title, text, actions, then
/// « Réduire »), which differs from the visual order of the header row.
enum _PanelReadingStep { title, message, primary, secondary, link, collapse }

/// Gives [child] its own semantics node, placed at [step] in the panel's
/// reading order.
class _ReadingOrder extends StatelessWidget {
  const _ReadingOrder({required this.step, required this.child});

  final _PanelReadingStep step;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      sortKey: OrdinalSortKey(step.index.toDouble()),
      child: child,
    );
  }
}

/// Figma « PastilleAlerte »: the collapsed panel. It is never the only trace
/// of the problem: tapping it reopens the panel.
class MapAlertPill extends StatelessWidget {
  const MapAlertPill({
    required this.type,
    required this.onExpand,
    this.focusNode,
    super.key,
  });

  final MapAlertType type;
  final VoidCallback onExpand;
  final FocusNode? focusNode;

  static const EdgeInsets _padding = EdgeInsets.fromLTRB(6, 6, 14, 6);
  static const double _chevronSize = 20;

  @override
  Widget build(BuildContext context) {
    const StadiumBorder shape = StadiumBorder(
      side: BorderSide(color: AppColors.borderStrong),
    );

    return Semantics(
      container: true,
      button: true,
      label: type.pillSemanticsLabel,
      excludeSemantics: true,
      onTap: onExpand,
      child: Material(
        color: AppColors.surface,
        shape: shape,
        child: InkWell(
          focusNode: focusNode,
          customBorder: shape,
          onTap: onExpand,
          child: Padding(
            padding: _padding,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.sm,
              children: <Widget>[
                _GradientIconBadge(icon: type.icon),
                Text(type.pillLabel, style: AppTypography.corpsMdGras),
                const Icon(
                  Icons.keyboard_arrow_up_rounded,
                  size: _chevronSize,
                  color: AppColors.ink,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 36 px brand gradient ring around a white disc holding the state icon.
class _GradientIconBadge extends StatelessWidget {
  const _GradientIconBadge({required this.icon});

  final IconData icon;

  static const double _size = 36;
  static const double _ringWidth = 3;
  static const double _iconSize = 18;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _size,
      height: _size,
      padding: const EdgeInsets.all(_ringWidth),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            AppColors.brandGradientStart,
            AppColors.brandGradientEnd,
          ],
        ),
      ),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: _iconSize, color: AppColors.ink),
      ),
    );
  }
}

/// 48 × 48 round « Réduire l'alerte » button with a strong border (3:1).
class _CollapseButton extends StatelessWidget {
  const _CollapseButton({required this.onPressed});

  final VoidCallback onPressed;

  static const String semanticsLabel = "Réduire l'alerte";
  static const double _size = 48;
  static const double _iconSize = 20;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: semanticsLabel,
      excludeSemantics: true,
      onTap: onPressed,
      child: SizedBox.square(
        dimension: _size,
        child: Material(
          color: AppColors.surface,
          shape: const CircleBorder(
            side: BorderSide(color: AppColors.borderStrong),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: _iconSize,
              color: AppColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

/// Underlined accent link at the bottom of the panel (« Voir le trajet quand
/// même »), with a 52 px touch target.
class _AlertLink extends StatelessWidget {
  const _AlertLink({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      link: true,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.corpsMdGras.copyWith(
              color: AppColors.accentStrong,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.accentStrong,
            ),
          ),
        ),
      ),
    );
  }
}
