# Brand assets

The shipping app icon is the source of truth: `docs/images/reposhell-icon.png`
(1024×1024) and `RepoShell/Assets.xcassets/AppIcon.appiconset`. It is a white Git
branch with a `>` prompt on a teal field, `#248288`. The SVGs below embed that
icon so the README, site and social card use the real app mark rather than a
generic terminal glyph.

**One repository, two modes.** Product-page palette: teal `#248288`, deep teal
`#15545A`, ink `#061A1D`, warm paper `#E4DED3`, and bright cyan `#78CBD0` for
dark-surface accents. Each README uses the banner in its own language:
`README.md` → `banner.png`, `README.zh-CN.md` → `banner-zh.png`,
`README.ja.md` → `banner-ja.png`. The showcase site uses the icon and palette
but no banner.

| File | Size | What it is | Where it is used |
|---|---|---|---|
| `icon.svg` | 512×512 | rounded app icon, clipped from the canonical PNG | favicon / avatar / site header |
| `icon-maskable.svg` | 512×512 | full-bleed maskable icon, 80% safe area | PWA / Android |
| `logo.svg` | 760×176 | icon + wordmark, light theme | light docs / README |
| `logo-dark.svg` | 760×176 | icon + wordmark, dark theme | dark README / releases |
| `wordmark.svg` | 760×120 | text-only lockup, light theme | slides / light docs |
| `wordmark-dark.svg` | 760×120 | text-only lockup, dark theme | dark docs / video |
| `banner.svg` | 1280×400 | dark hero with the app icon and fact chips | README hero |
| `banner.png` | 1280×400 | rasterized dark banner | release post / slides |
| `banner-light.svg` | 1280×400 | light hero | light docs / slides |
| `banner-light.png` | 1280×400 | rasterized light hero | light release post / slides |
| `banner-zh.svg` | 1280×400 | Chinese dark hero | [README.zh-CN.md](../README.zh-CN.md) |
| `banner-zh.png` | 1280×400 | rasterized Chinese dark hero | Chinese release post / slides |
| `banner-zh-light.svg` | 1280×400 | Chinese light hero | Chinese light docs |
| `banner-zh-light.png` | 1280×400 | rasterized Chinese light hero | Chinese light release post |
| `banner-ja.svg` | 1280×400 | Japanese dark hero | [README.ja.md](../README.ja.md) |
| `banner-ja.png` | 1280×400 | rasterized Japanese dark hero | Japanese release post / slides |
| `banner-ja-light.svg` | 1280×400 | Japanese light hero | Japanese light docs |
| `banner-ja-light.png` | 1280×400 | rasterized Japanese light hero | Japanese light release post |
| `social-preview.svg` | 1280×640 | social card | GitHub social preview |
| `social-preview.png` | 1280×640 | rasterized social card | GitHub Settings → Social preview |
| `brand-sheet.svg` | 1280×900 | icon, palette and contrast sheet | brand review |
| `brand-tokens.json` | — | palette tokens, contrast checks, type and spacing | design tooling / CI |

## Palette

| Token | Hex | Use |
|---|---|---|
| brand | `#248288` | the app icon field, primary buttons, links |
| deep | `#15545A` | depth, gradients, borders on light paper |
| ink | `#061A1D` | dark surfaces and headings on paper |
| cream | `#E4DED3` | paper and highlight text on dark teal |
| cyan | `#78CBD0` | accent text on dark surfaces (the app's dark-mode tint) |
| bg | `#081F23` | dark page background |
| border | `#1E5056` | hairlines and card borders |

## Contrast (WCAG 2.2)

| Pair | Colors | Ratio | Grade | Pass |
|---|---|---|---|---|
| Icon onBrand / brand | `#FFFFFF` / `#248288` | 4.54:1 | AA | ✅ |
| Body onDark / bg | `#F4F7FF` / `#081F23` | 15.92:1 | AAA | ✅ |
| Cream / ink | `#E4DED3` / `#061A1D` | 13.37:1 | AAA | ✅ |
| Accent cyan / bg | `#78CBD0` / `#081F23` | 9.14:1 | AAA | ✅ |
| Brand / bg (graphics) | `#248288` / `#081F23` | 3.76:1 | AA-large | ✅ |
| Muted / bg | `#9FC9CB` / `#081F23` | 9.5:1 | AAA | ✅ |
| Body onLight / cream | `#061A1D` / `#E4DED3` | 13.37:1 | AAA | ✅ |

## How these files are made

The layout and the embedded app icon are hand-built so the icon is exactly the
shipping asset, not a lookalike. The `dsh-plugin-tailor` palette for this
repository (`.tailor/styles/reposhell-product.json`) is set to the same teal, so
`repo_audit` / `repo_verify` judge the kit against the current brand.

If you regenerate with `repo_brand`, it will emit a placeholder prompt mark and
blue-leaning neutrals. Re-apply these rules afterwards:

1. Replace the 512×512 mark with `docs/images/reposhell-icon.png` and clip it to
   a rounded square (radius ≈ 22% of the side).
2. Use the palette above; never reintroduce the older green `#2E7D5B` or amber.
3. Keep the `NATIVE GIT · OFFLINE SHELL` caption and the `v0.1.0`, `GPLv3`,
   `iOS 18+`, `Offline shell` chips.
4. Re-export `banner.png` and `social-preview.png` with `sips`; GitHub does not
   accept SVG for the social preview upload.

```sh
sips -s format png assets/banner.svg --out assets/banner.png
sips -s format png assets/social-preview.svg --out assets/social-preview.png
```

The shipping app icon itself remains
`RepoShell/Assets.xcassets/AppIcon.appiconset/AppIcon.png`; the SVGs here are
repository and marketing graphics, not a replacement for the shipping icon.
