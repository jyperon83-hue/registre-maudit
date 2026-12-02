/// Textes de l'interface. L'application est en français uniquement (SPEC §4).
abstract final class Strings {
  /// Nom provisoire : le nom public est un point ouvert (SPEC §7).
  static const appTitle = 'Feuille de bande';

  /// Mention obligatoire (SPEC §7, stratégie B).
  static const disclaimer = 'Application non officielle, non affiliée à Games Workshop.';

  static const availableWarbands = 'Bandes disponibles';
  static const loadingRules = 'Chargement des règles…';
  static const rulesErrorTitle = 'Données de règles invalides';
  static const rulesErrorIntro =
      "L'application ne peut pas démarrer : les fichiers de règles contiennent les erreurs suivantes.";
  static const startingGold = 'co de départ';
  static const warriorsRange = 'figurines';

  static String grade(String label) => 'Grade $label';
}
