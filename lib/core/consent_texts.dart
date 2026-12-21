/// Consent wording shared by every screen that asks for or withdraws the
/// processing agreement, so it stays identical to the Figma copy everywhere.
abstract final class ConsentTexts {
  /// Agreement asked when creating an account.
  static const String agreement =
      "J'accepte que ma localisation et mon profil de mobilité soient "
      'traités pour calculer mes itinéraires. En savoir plus';

  /// Action that withdraws the agreement (Figma « Retirer mon consentement »).
  static const String withdraw = 'Retirer mon consentement';
}
