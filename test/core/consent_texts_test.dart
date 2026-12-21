import 'package:flutter_test/flutter_test.dart';
import 'package:astrea/core/consent_texts.dart';

void main() {
  test('uses the Figma wording for consent', () {
    expect(ConsentTexts.withdraw, 'Retirer mon consentement');
    expect(
      ConsentTexts.agreement,
      "J'accepte que ma localisation et mon profil de mobilité soient "
      'traités pour calculer mes itinéraires. En savoir plus',
    );
  });
}
