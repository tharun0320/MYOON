# Synthetic Fixture Product Thumbnails

These 13 square (`160×160`) garment flat-lay images are local synthetic thumbnails generated solely for the MYOON Seller Portal fixture preview (`--mode fixtures`).

- They do **not** represent real sellers, live catalog media, or production inventory.
- Remaining unmapped SKUs (e.g. `tie-dye-scarf`, `kantha-jacket`, `silk-blend-saree`, `myoon-basics-cotton-tee`, `mul-cotton-palazzo`, `linen-trousers`, and draft items) intentionally resolve to `null` and exercise `.thumb--placeholder` tinted initial fallbacks.
- They are imported only inside `src/fixtures/demo-thumbs.ts` and exposed through `FixtureControls.getDemoThumbnail`, which is excluded from production builds (`dist/`).
