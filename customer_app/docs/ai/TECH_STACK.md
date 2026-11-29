# Technical stack
Verified locally on 27 October 2026; recheck versions before upgrades.

| Layer | Actual evidence |
|---|---|
| SDK | Flutter 3.47.7 stable, Dart 3.13.5 from local Flutter tool; [pubspec](../../pubspec.yaml) requires Dart ^3.13.5 |
| UI | Material 3, bundled PlusJakartaSans weights 400–800; Google Fonts package has runtime fetching disabled in [app](../../lib/app/app.dart) |
| State | flutter_riverpod ^3.4.3; Notifier, FutureProvider/StreamProvider, families and autoDispose |
| Routing | go_router ^18.1.1; StatefulShellRoute with four implemented branches and five visible slots |
| Icons/images | lucide_icons_flutter 3.1.21, flutter_svg 2.3.0; local and supplied network imagery with fallbacks |
| Other | google_fonts 8.2.1, intl ^0.20.2, share_plus ^13.3.1 |
| Checks | flutter_test, integration_test, flutter_lints ^6.0.0 |
| Backends | No Firebase/Supabase/HTTP backend client dependency in pubspec |
| Local agent | codex-cli 0.164.0-alpha.11.1; Claude command was not found on PATH |

These are manifest constraints, not a claim every dependency is latest. Exact resolved versions live in [pubspec.lock](../../pubspec.lock). Do not upgrade packages for unrelated tasks.

## Windows tools
Known current paths: `C:/src/flutter/bin/flutter.bat`, `C:/src/flutter/bin/dart.bat`; Android SDK under `C:/Users/Tharun/AppData/Local/Android/Sdk`. Prefer PATH when configured; inspect availability rather than guessing. No global tool/package installs are required by this AI system.
