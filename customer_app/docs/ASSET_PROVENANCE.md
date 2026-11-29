# Frontend asset provenance

Only existing, bundled frontend assets were copied. No remote product images or new third-party artwork were downloaded.

| Destination | Source | License information retained |
|---|---|---|
| `assets/fonts/PlusJakartaSans-*.ttf` | Existing customer app fonts plus `WearNow-Development/frontend-v2/assets/fonts/` | `assets/fonts/OFL.txt` retained; SIL Open Font License |
| `assets/icons/heart-filled.svg` | `WearNow-Development/frontend-v2/assets/icons/heart-filled.svg` | `assets/icons/lucide-LICENSE.txt` retained |
| `assets/icons/google_logo.svg` | `WearNow-Development/frontend-v2/assets/icons/google_logo.svg` | Existing legacy asset; source supplied no separate license. Used solely in the visual sign-in preview. Brand rights remain with the owner. |
| `assets/images/hero.png` | `WearNow-Development/frontend-v2/assets/images/hero.png` | Source supplied no separate image license. Provenance is preserved; publishing rights have not been independently verified. |
| `assets/branding/` | Pre-existing customer-app work | Preserved in place and in the local pre-migration backup |

The offline catalog intentionally reuses the legacy hero illustration. These are fictional catalog records, and the illustration does not claim to be a photograph of a merchant's product. The migrated image presenters read assets rather than making network image requests.

Generated model parts are retained only where their parent Dart models require them to compile. No generated platform project, build output, Firebase configuration, environment file or credential was copied from either legacy project.
