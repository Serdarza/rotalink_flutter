/// GitHub — konaklama rezervasyon linki + kurumsal e-posta (`tesisler_rezervasyon.json`).
abstract final class GithubRezervasyonConfig {
  static const fileName = 'tesisler_rezervasyon.json';

  static const rawUrl =
      'https://raw.githubusercontent.com/Serdarza/rotalink-data/refs/heads/main/tesisler_rezervasyon.json';

  static Uri get uri => Uri.parse(rawUrl);
}
