# Brand assets

## Ownership

`scripts/brand` owns every drawing of the SnapyShock logo. `geometry.mjs` describes the shapes; `raster.mjs` turns them into PNG, the pixel-exact small cube and `.ico` files; `generate.mjs` writes each file where its runtime reads it. `bun run brand:generate` rewrites all of them; `bun run brand:generate --check` fails when a generated text file was edited by hand.

The logo has four drawings, each for a kind of place:

| Drawing | Where it shows |
|---|---|
| App icon, an Icon Composer document (`packages/electron/resources/icons/AppIcon.icon`) | macOS Dock and Finder, the iOS app. Its layers carry the six macOS appearances: Default, Dark, Clear and Tinted, light and dark |
| Icon without a tile: the open shell with a dark grey inside, white edges, black outline | The VS Code Marketplace; on a black square for Android |
| In-app logo: the open shell in one colour | Every splash, About, sign-in, empty states, README |
| Glyph: cube outline and two roof rings, one colour | macOS menu bar, VS Code activity bar and title buttons, model picker sprite, Android notification, Quick Settings tile and themed icon, iOS Control Center |
| The custom mark (`packages/ui/src/assets/snapyshock-logo.png`), a raster drawing the app shows in its logo | The Windows and Linux app and installer icons, the web tab, home screen and PWA icons, fitted into a square by `generate.mjs` |

SnapyShock Canary, the nightly build, has its own icons in `packages/electron/resources/icons-canary`, drawn by `canary.mjs`: the release cube on a blue tile with a yellow canary at its side. Its Icon Composer document `AppIcon.icon` is the master and is edited in Icon Composer; the Windows and Linux icon (the cube without a tile, flat in blue, with the rendered document's bird in front in a black outline), the `.ico` (blue pixel cubes below 32 px, each with a round pixel chick kept as text in `raster.mjs`), the menu bar templates (the glyph with the canary redrawn per pixel, kept as text in `canary.mjs`, standing over its lower right corner with a thin clear gap around it, in every state) and `Assets.car`/`icon.icns` come from it.

The macOS menu bar animation lives in `packages/electron/tray.mjs`; this module only draws its frames. `SnapyShockLogo.tsx` renders the in-app logo from the generated `openChamberLogoArt.ts` and owns its loading animation.

## Invariants

- Every logo file in the repository comes out of `generate.mjs`, except Canary's `AppIcon.icon`, the master its other files are generated from, and the custom mark in `packages/ui/src/assets`, which is a drawing and not a generated file. The Windows and Linux app icons, the web tab, home screen and PWA icons place it. A change to the logo is a change to `geometry.mjs` and a run of `bun run brand:generate`, never an edit of an output. One exception: the iOS widgets draw the in-app logo in SwiftUI (`CubeLogoView` in `packages/mobile/ios/App/SnapyShockWidget/WidgetShared.swift`), by hand from the same numbers. A change to the in-app logo updates it in the same change; `--check` does not cover it.
- The VS Code loader in `webviewHtml.ts`, the headless server page in `static-routes-runtime.ts` and `SnapyShockLogo.tsx` draw the same in-app logo. The HTML documents carry it between `<!-- brand:flat-logo:start -->` and `<!-- brand:flat-logo:end -->`; the generator rewrites only that region.
- The web `index.html` and the Electron splash in `early-startup.mjs` draw no logo: the window opens as an empty frame in the theme's background and the cached transcript appears into it, so a logo would only flash between the two.
- The in-app logo is drawn in `currentColor` (or the splash stroke colour), never a fixed colour, so it follows every theme.
- Text outputs are checked by `generate.test.mjs`; image bytes are not, because they depend on the libvips build.
- On macOS with Xcode 26 the generator also compiles `Assets.car` and `icon.icns` with `actool`, renders `dev-icon.png` with Icon Composer's `ictool`, writes every Canary icon, and writes the Control Center SF Symbol with `swiftdraw`. Elsewhere those files stay as they are.

## Decisions

### Why the desktop and web icons show the custom mark and not the glyph

The Windows and Linux app icons and the NSIS installer used the cube glyph, so an installed SnapyShock showed the old OpenChamber mark in the taskbar, Start menu and installer while the app itself showed the custom one. The web tab, home screen and install icons had the same problem. `imageOutputs` and `webIconOutputs` fit the mark into a square instead, on black for home screens and installs (the mark is pale chrome and needs the tile) and bare in the tab, taskbar and installer, where the system paints its own background. `favicon.svg` and `apple-touch-icon.svg` are gone: a vector file of a raster mark would only repeat the picture.

### Why one script and not exported files

The logo used to live in about forty hand-exported files and six inline drawings that had to be kept in step by hand. A redesign touched all of them. With the shapes in code, the next change is one edit and one run, and a test catches a file edited on its own.

### Why the app icon is layered and not one picture

macOS turns a single flat picture into a grey smudge in Clear and Tinted: it can only reduce it to its brightness. Separate layers (shell, three tiers) let the system draw each as its own glass. The tiers appear twice: white with baked opacity for the light Default, opaque and coloured for Dark, Clear and Tinted, so each tier keeps its own tone there. A layer hidden in an appearance keeps glass off in it, or its glass still shows.

### Why Canary's small Windows sizes are pixel art and not scaled vector

At 16 to 24 px the 30 degree edges of the cube fall between pixels and blur. Canary's `.ico` uses `pixelCube` for those sizes: 2:1 edges on whole pixels, no anti-aliasing, and a 1 px black outline for light taskbars. The release `.ico` is the custom mark, a raster picture, so every size scales the same drawing.

### Why the macOS dev icon is rendered by ictool and not drawn

The release Dock icon is glass rendered by the system. A flat drawing next to it looked like a different app. `ictool` renders the real document the way the Dock does, and the tape goes on top.

### Why Canary's icon is a picture and not geometry

Its bird and glass were drawn in Icon Composer, and the look that was approved is the one Icon Composer renders. Redrawing it as vector art would change it. The other Canary files are cut from that rendering, so a change to the document is one edit and one run, like the release icons.

### Why Canary's Windows and Linux cube is drawn flat and not cut from the document

The cube cut out of the rendered document carried its glass: a thin pale edge line under the black outline and glass on the top face, next to the release icon's thick white edges. On a taskbar the two apps looked like different families. `canary.mjs` draws the cube without a tile in the Canary blues (`CANARY_NO_TILE`) and takes only the bird from the document, so Canary stays a cube beside the release app's custom mark.
