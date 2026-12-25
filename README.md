# MyMusicPlayer

[English](#english) | [Español](#español)

## English

**My card got declined. So I built my own music player.**

A streaming platform canceled my subscription, and I was not going to listen to ads between songs. I still had my own .mp3 files, so I turned them into an app: no subscription, no ads, no account, and no card to decline.

### What it does

- Plays the files already on your phone, without copying them
- Reads your tags and cover art, and browses by song, artist and album
- Searches songs, artists and albums, ignoring accents
- Full-screen player, plus controls in the notification and on the lock screen
- Fixes messy tags with [MusicBrainz](https://musicbrainz.org): you preview every change, and your files are never modified

It is offline. The only time it goes online is when you ask it to fix tags. And it is a lot lighter than your fancy music app.

### Download

Get the APK from [Releases](https://github.com/buseche/mymusicplayer/releases) and install it on Android 7.0 or newer. It has been tested on Android 16, mostly with MP3 files.

### Build it yourself

You need [Flutter](https://docs.flutter.dev/get-started) 3.50 or newer, the Android SDK (platform 37) and JDK 17 or newer.

```bash
git clone https://github.com/buseche/mymusicplayer.git
cd mymusicplayer
flutter pub get
flutter test
flutter build apk --release
```

The APK ends up in `build/app/outputs/flutter-apk/app-release.apk`. To install it on a phone with USB debugging enabled:

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Avoid `flutter install` for updates: it uninstalls the app first and you lose your library.

### Support

If you like it, leave a star. If you want to help pay for the tokens, you can [donate](https://paypal.me/BryanUseche). Looking for a project of your own? Visit [bucketcode.net](https://www.bucketcode.net).

If you want to modify it, go ahead: knowledge is meant to be shared.

## Español

**Me rebotó la tarjeta. Así que hice mi propio reproductor.**

Una plataforma de streaming me canceló la suscripción, y no pensaba escuchar publicidad entre canción y canción. Todavía tenía mis archivos .mp3, así que los convertí en una app: sin suscripción, sin publicidad, sin cuenta y sin tarjeta que rechazar.

### Qué hace

- Reproduce los archivos que ya están en tu teléfono, sin copiarlos
- Lee tus etiquetas y carátulas, y organiza por canción, artista y álbum
- Busca canciones, artistas y álbumes sin importar las tildes
- Reproductor a pantalla completa y controles en la notificación y la pantalla de bloqueo
- Arregla etiquetas desordenadas con [MusicBrainz](https://musicbrainz.org): ves cada cambio antes de aplicarlo y tus archivos nunca se modifican

Funciona sin conexión. Solo se conecta cuando le pides corregir etiquetas. Y es mucho más ligera que tu app fancy de música.

### Descargar

Baja el APK desde [Releases](https://github.com/buseche/mymusicplayer/releases) e instálalo en Android 7.0 o superior. Está probada en Android 16, sobre todo con archivos MP3.

### Compílala tú

Necesitas [Flutter](https://docs.flutter.dev/get-started) 3.50 o superior, el SDK de Android (plataforma 37) y JDK 17 o superior.

```bash
git clone https://github.com/buseche/mymusicplayer.git
cd mymusicplayer
flutter pub get
flutter test
flutter build apk --release
```

El APK queda en `build/app/outputs/flutter-apk/app-release.apk`. Para instalarlo en un teléfono con la depuración USB activada:

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

No uses `flutter install` para actualizar: primero desinstala la app y pierdes tu biblioteca.

### Apoya el proyecto

Si te gusta, deja un star. Si quieres ayudar a pagar los tokens, puedes [donar](https://paypal.me/BryanUseche). ¿Buscas un proyecto para ti? Visita [bucketcode.net](https://www.bucketcode.net).

Si la quieres modificar, adelante: el conocimiento es para compartirse.

## License / Licencia

[MIT](LICENSE)
