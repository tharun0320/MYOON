# Code quality
Use Effective Dart, two spaces, formatter output and const where useful. [analysis_options](../../analysis_options.yaml) includes flutter_lints. Analyzer success means no issues, not only no compiler errors.

- Prefer typed immutable domain data and explicit missing/invalid states.
- Reuse current Riverpod APIs and contract boundaries; do not introduce another state package or generated provider setup incidentally.
- Keep Money/selection/availability logic outside build methods; protect store and currency identity.
- Use stable IDs in routes and shared state. Preserve nullability; never replace unavailable pricing with fabricated zero.
- Avoid print in app code. Logs must not expose user contacts, addresses or secrets.
- Use supplied assets with documented provenance and safe loading/failure UI.
- Keep functions/widgets focused. Do not create unused abstractions or empty features.
- Run relevant tests; add behavior tests for meaningful changes rather than tests that mirror implementation strings.

For low-impact reversible edits, use proportionate checks. For screen/business-state changes, follow [testing](TESTING_STRATEGY.md). Do not broaden a completed passing test run without a new change, failure or unresolved concern.

Docs and skills use UTF-8 text and working repository-relative Markdown links. Commands assume PowerShell and quote paths safely. Keep data separate from shell code; never interpolate arbitrary prompt or secret text into executable commands.
