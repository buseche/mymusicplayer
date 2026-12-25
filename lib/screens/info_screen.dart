import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

typedef LinkOpener = Future<bool> Function(Uri uri);

final _donation = Uri.parse('https://paypal.me/BryanUseche');
final _repository = Uri.parse('https://github.com/buseche/mymusicplayer');
final _website = Uri.parse('https://www.bucketcode.net');

class _InfoTexts {
  final String title;
  final String story;
  final String request;
  final String project;
  final String donate;
  final String star;
  final String linkError;

  const _InfoTexts({
    required this.title,
    required this.story,
    required this.request,
    required this.project,
    required this.donate,
    required this.star,
    required this.linkError,
  });
}

const _spanish = _InfoTexts(
  title: 'Información',
  story:
      'Esta aplicación la creé después de que una plataforma de música '
      'cancelara mi suscripción porque la tarjeta no pasó. Si bien con esto '
      'de la IA se hace en menos de un fin de semana, los tokens no son nada '
      'baratos.',
  request:
      'Así que te pido que, si te gustó la app, dejes un star en GitHub (si '
      'tienes cuenta, claro), y si no, dejes una donación en este enlace; lo '
      'que sea ayudará a que siga creando más apps de este estilo.',
  project: 'Y si quieres un proyecto personal, ve a:',
  donate: 'Donar',
  star: 'Star en GitHub',
  linkError: 'No se pudo abrir el enlace',
);

const _english = _InfoTexts(
  title: 'About',
  story:
      'I created this app after a music streaming service canceled my '
      'subscription because my card was declined. While AI makes this '
      "possible in less than a weekend, tokens aren't exactly cheap.",
  request:
      'So, if you liked the app, please leave a star on GitHub (if you have '
      'an account, of course), and if not, please make a donation via this '
      'link—any amount will help me keep creating more apps like this.',
  project: "And if you're looking for a personal project, check out:",
  donate: 'Donate',
  star: 'Star on GitHub',
  linkError: 'Could not open the link',
);

Future<bool> _openInBrowser(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

class InfoScreen extends StatelessWidget {
  const InfoScreen({super.key, this.openLink = _openInBrowser});

  final LinkOpener openLink;

  Future<void> _open(BuildContext context, Uri uri, String error) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await openLink(uri);
    } on Exception catch (cause) {
      debugPrint('Could not open $uri: $cause');
    }
    if (!opened)
      messenger.showSnackBar(SnackBar(content: Text('$error: $uri')));
  }

  @override
  Widget build(BuildContext context) {
    // El resto de la app no declara localizaciones, asi que se consulta el
    // idioma del dispositivo y no el de MaterialApp.
    final language = View.of(context).platformDispatcher.locale.languageCode;
    final texts = language == 'es' ? _spanish : _english;

    return Scaffold(
      appBar: AppBar(title: Text(texts.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(texts.story),
            const SizedBox(height: 16),
            Text(texts.request),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.favorite),
              label: Text(texts.donate),
              onPressed: () => _open(context, _donation, texts.linkError),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.star_border),
              label: Text(texts.star),
              onPressed: () => _open(context, _repository, texts.linkError),
            ),
            const SizedBox(height: 32),
            Text(texts.project),
            TextButton(
              onPressed: () => _open(context, _website, texts.linkError),
              child: const Text('www.bucketcode.net'),
            ),
          ],
        ),
      ),
    );
  }
}
