/// GitHub — rehberler ve ücretsiz belediye/kamu imkânları (`rehberler.json`).
abstract final class GithubRehberConfig {
  static const fileName = 'rehberler.json';

  static const rawUrl =
      'https://raw.githubusercontent.com/Serdarza/rotalink-data/refs/heads/main/rehberler.json';

  static Uri get uri => Uri.parse(rawUrl);
}
