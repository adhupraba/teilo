# Teilo app

Flutter client for Teilo (`app.teilo`), an offline-first expense-splitting app for Android and iOS.
The app is dark-only and bundles its OFL fonts (Archivo, Inter Tight, JetBrains Mono). All
user-facing copy lives in `lib/l10n/app_en.arb` and generated localizations under
`lib/l10n/generated/`.

## Common commands

Run these from `app/`:

```sh
flutter pub get
flutter gen-l10n
dart format --set-exit-if-changed .
flutter analyze --fatal-infos
flutter test
```

`app/tool/render_brandmark.sh` regenerates the checked-in brandmark PNGs
(`assets/icon/icon-1024.png`, `assets/icon/foreground.png`, `assets/splash/splash.png`) from the
geometry in `assets/icon/brandmark.svg` using only Python 3's standard library.

Launcher icons and the native splash are generated from `flutter_launcher_icons.yaml` and
`flutter_native_splash.yaml` with `dart run flutter_launcher_icons` and
`dart run flutter_native_splash:create`.
