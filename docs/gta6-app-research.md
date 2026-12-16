# GTA VI phone app research → Wing It & Berth Control

Study of public GTA VI (2026) phone/app captures and previews (Eurogamer, GTA BOOM, gta6.house, Vice Guides, Six Star Intel, Vice Manual) plus VISE's measured GTA VI UI look (`ui_kit_look.luau`). Goal: make Leonida Registry's phone apps feel like stock, in-world GTA VI apps instead of a generic overlay.

## What real GTA VI phone apps look like

### Phone hardware & home screen

- The in-game phone is the **iFruit**, a white/silver handset (rounded slab, top speaker slit, bottom camera dot) with a bright personal wallpaper (bokeh / teal-green abstracts).
- Home screen top shows **time in 12-hour lowercase** (`3:02 pm`, `11:06 am`) and a **weather temperature** (`73°`) — not carrier/5G bars.
- A dark translucent **Reminders widget** card sits under the status row (icon, title, notification count).
- Stock app icons are **glossy circular/gradient badges** in distinct brand colors (green phone, black camera, purple/blue media, orange/red, multi-color Fitness wheel, gear Settings). The focused tile shows a **dark translucent label pill** under it (`WhatUp`).
- Bottom-right controller hints are **uppercase words + circular button glyphs** (`SELECT ✕`, `EXIT ○`, `REMINDERS □`).

### Stock apps studied

| App | Visual language |
| --- | --- |
| **BuckMe** (banking) | Native consumer fintech app: **off-white background**, **purple gradient account card** with white balance (`$0`, `Checking Account` pill), white bold rounded pill buttons, grey illustration card (piggy bank), purple numerals, thin outline secondary buttons (`Family Savings`, `ATM Finder`), brand wordmark top-left, avatar chips top-right. |
| **Vice City Real Estate** | **White background**, deep purple/navy header band with frosted white title + pink house glyph, **full-bleed photo card** with carousel dots, bold dark title (`Garaje de 7th Avenue`), **hot-pink price** (`15 000 $`), icon-led feature rows, dark navy footer band. |
| **WAiNK** (vehicle scanner) | Dark translucent HUD panel: tinted header with vehicle name, **condensed uppercase labels left / values right**, thin divider rules, right-hand icon column (`ACCESS`, `SECURITY`, `TRACKER`). |
| **Fitness** | Dark, near-black panels with slim rounded outline cards, **pink progress bar**, mint/lavender category labels, white data text, circular progress rings. |
| **Weather** | Sky-gradient background with **translucent white rounded cards** and a two-day forecast list. |
| **WhatUp / Camera / News / Settings** | Same branded consumer-app pattern: each app has its own hero color/illustration, clean bold sans, generous rounded cards and compact lowercase-friendly labels. |

### Cross-app GTA VI design idioms

- **Every app has its own brand identity**, like a real consumer app: saturated hero color, logo/glyph, playful title-case wordmark, rounded cards, pill chips/buttons, and a little personality copy.
- **Typography is a clean modern sans** (Barlow-style grotesk), not Pricedown: bold title-case headers and money figures, medium labels, small caps only for micro-labels/tags. VISE's measured pause/settings UI uses condensed tracked capitals for system menus, but phone apps are friendlier and title-case.
- **BuckMe / Real Estate / Weather are light-mode apps** with a strong color card/header; Fitness and WAiNK are dark. A bright branded app is authentic to GTA VI's phone, not a compromise.
- **Money is loud**: large bold balance figures on a colored account card; prices in the app's accent color.
- **Rounded geometry everywhere**: ~10–12px card radius on a 336px-wide screen, pill buttons, circular icons and badges.
- **Satirical American consumer naming**: `BuckMe` (banking, "buck yourself"), `RydeMe`, `Scooter Bros`, `WAiNK`, `WhatUp`, `iFruit` — brand puns that play on American finance, ride-hail, delivery, insurance and phone culture.

## How Leonida Registry applies it

| Decision | Implementation |
| --- | --- |
| Parody in-world app names | **Wing It** (*"Just file it and fly."*) for aircraft; **Berth Control** (*"No slip-ups."*) for boat berths — aviation "wing it" + marina "berth control" puns, with `PILOT` / `CAPTAIN` role chips. |
| Distinct brand per app | Wing It: sunset coral→amber header with contrail/paper plane, warm cloud-white paper, coral account card. Berth Control: harbor teal→aqua header with ripples + hot-pink/white lifebuoy, mint-white paper, deep-teal account card with pink price accents. |
| Light consumer-app shell | Rounded 16px glass, gradient header PNG with baked rounded corners, 34px circular app icon, bold wordmark + tagline, role pill chip, 12-hour lowercase clock + white status glyphs. |
| Account card | Brand-colored rounded card with `BANK` / `CASH` columns and bold white amounts (BuckMe-style). |
| Rows & cards | White rounded cards with hairline borders; selected card filled brand color with white text; prices bold in brand price color; statuses (`Owned`) in accent; choice rows outlined in brand color with `< value >`; empty-detail actions show a subtle `>` chevron. |
| Section headers | Condensed bold uppercase in dark brand accent with a small brand bar and hairline rule (GTA VI condensed-caps nod, adapted to light paper). |
| Notices | Soft-tinted rounded banner with accent bar (replaces plain info text). |
| Soft keys | Floating dark rounded bar pinned to the bottom with key chips (`ENTER`/`BKSP`, or `X`/`O`, `A`/`B` depending on pad) and `Select` / `Back` labels. |
| Typography | Barlow / Barlow Condensed (SIL OFL 1.1), loaded through `vise.ui.load_font(path, size_px)` and cached per size; all layout scales with phone screen width (`w / 336`). |
| Reference palette | VISE-measured GTA VI UI accents kept in mind: pink `rgb(253,138,180)`, dark panel `rgb(32,32,44)`, white `rgb(249,249,249)`, divider `rgba(255,255,255,0.13)`, footer `rgb(134,134,140)`. |

## Real pictures of vehicles, hangars and berths

GTA VI's own phone apps are picture-led: Vice City Real Estate leads each listing with a full-bleed photo card with carousel dots, title, pink price and icon rows; WAiNK shows the scanned vehicle itself as a card/panel; vehicle catalogue sites use a photo per model. Leonida Registry now follows that pattern with real GTA VI captures:

- **Catalogue rows** (`My aircraft/boats`, `Buy aircraft/boats`, `Hangars`, `Marina berths`) show a rounded 48×27 thumbnail of the actual model or venue next to the name and price.
- **Order / buy property / register / owned vehicle / sell screens** open with a full-width rounded photo card of exactly what is being bought, registered, retrieved or sold (tag pill such as `AIRCRAFT`, `BOAT`, `HANGAR`, `BERTH`; three carousel dots like GTA VI Real Estate).
- Unlisted custom registrations fall back to `generic_plane.jpg`, `generic_heli.jpg` or `generic_boat.jpg`.
- Rounded photo corners in-game are cut out with small paper-coloured corner-mask PNGs (one set per app) drawn over the otherwise square `draw_image` texture.
- Rounded corners on thumbnails and photo cards use the same masks scaled down.
- Photos live in `scripts/phone_kit/leonida_registry/photos/` (hero 640×314 + thumbnail 320×180); sources are recorded in `docs/image-credits.md`.

While sourcing pictures, two catalogue entries were found to be misclassified in the VISE showcase data and removed: **Airmule** is VCIA's airport people-mover train, and **Voyager** is a Willard camping trailer. The catalogue now holds 30 boats, 8 helicopters and 11 planes.

## Map presence & hangar doors

GTA VI's map uses **rounded-square tiles with a thick near-black border, a muted pastel fill and a black silhouette glyph** (pink home/garage tile, periwinkle anchor tile, soft blue plane tile, grey-blue helicopter tile, etc.), not GTA V's white-on-bright circular sprites. Leonida Registry's map icons follow that language: custom 128×128 tiles in `scripts/leonida_registry/map/` (`hangar.png` dusty pink hangar, `berth.png` periwinkle anchor, `plane.png`, `heli.png`, `boat.png`), baked through `GameUI.map.sprite` with `frame = "none"` and used by `GameUI.map.style` styles parented to `BLIP_STYLE_SAFEHOUSE`, so owned hangars/berths and owned/spawned aircraft and boats sit on radar and pause map beside garages.

- Owned hangar/berth blips: one coordinate blip at each owned venue, labelled `<Venue> Hangar` / `<Venue> Berth`.
- Owned aircraft/helicopter/boat blips: coordinate blips updated as live/spawned vehicles move, or parked in a small ring around their home venue while stored. They are removed when sold or unloaded.
- Hangar doors at owned airports are discovered by walking the world-door registry (checked `vise.memory` reads; no bulk door-hash lookup), matching loaded door objects from the object pool against GTA VI hangar door models (`prop_am_door_hangar_*`, `prop_am_door_tr_*_hangar_*`, residential hangar doors, `tr_abi_18_hangardoor_*` from the GTA 6 hash database game-files entries). Control uses VISE's in-game-verified door natives (`_REQUEST_SET_DOOR_FLAGS` unlock + `_SET_DOOR_OPEN_RATIO`).
- Owned hangar property screen adds a phone-first **Hangar doors** choice: `Auto` (open when near, close when away), `Open`, `Closed`, plus `Set GPS waypoint`.

## Visual mockups

- Interactive mockup: `docs/mockup.html`
- Screenshots: `docs/mockup-home.png`, `docs/mockup-wing-order.png`, `docs/mockup-wing-hangar.png`, `docs/mockup-wing-property.png`, `docs/mockup-berth-vehicle.png`, `docs/mockup-berth-berth.png`

Mockup HTML uses the real shipped header art, icons, photos, map icon tiles and Barlow font files so it mirrors the Luau renderer.
