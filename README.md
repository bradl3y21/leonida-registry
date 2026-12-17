# Leonida Registry

Phone-first aircraft, boat and superyacht ownership for **GTA VI 1.0.2.1** on **VISE**.

Three satirical, in-world apps are added to the phone's home grid:

- **Wing It** — *"Just file it and fly."* Aircraft purchase/registration, hangars, airport access
- **Berth Control** — *"No slip-ups."* Boat purchase/registration, marina berths
- **Yachts Baby!** - *"Because you're worth it."* Buy-only real static GTA VI superyachts (Calypso, Otaria, Undaunted) at their authentic moorings, zero humility

Open the phone and choose **Wing It**, **Berth Control** or **Yachts Baby!**. There is no F-key menu, no separate window and no cursor overlay. The apps render **on the real 3D iFruit handset screen in the player's hand**, through the open-source [phone-kit](https://github.com/dazacode/phone-kit) runtime (vendored MIT/Apache-2.0, v0.3.0): phone-kit swaps a 690 × 1206 render target onto the handset while one of the apps is open, draws the app page on it every change, gives the handset screen back on close, and forwards the phone's own controls.

## Controls

Operation matches a normal GTA VI phone app:

- **D-pad / arrow keys** move the highlighted row cursor (section headers, balance cards, notes, photos and info lines are skipped) and scroll the list to keep it in view
- **A / Enter** selects the highlighted row (opens screens, confirms purchases, retrieves, toggles a chooser)
- **Left / Right** change the focused chooser (`Hangar: < VCIA >`, `Hangar doors: < Closed / Open >`); on other rows they flip a photo card between the photo and its details card (clicking the photo does the same; the dots show the current page)
- **B / Backspace** goes back one screen; on the app's main screen it closes the app and returns to the phone home grid
- Putting the phone away closes the app and gives the handset its stock screen back
- The footer shows the active phone's key caps (`ENTER`/`BKSP`, `A`/`B`, or `X`/`O`), sampled from the input device
- In-world prompts: **F — OPEN HANGAR DOOR / CLOSE HANGAR DOOR** at VCIA Hangar 2, and **F — STORE AIRCRAFT / STORE HELICOPTER / STORE BOAT** beside one of your active spawned owned vehicles

## Requirements

- GTA VI **1.0.2.1** on a VISE-capable port (BOOTLEG / VODKA). Live-tested on BOOTLEG 0.9.0 with VISE 0.6.2.
- **VISE 0.5.2 or newer** (phone-kit needs `scripts/lib/ui_kit_draw.luau` and the phone hooks bundled with VISE; 0.6.2 is the tested bundle).
- **Microsoft Edge WebView2 runtime** (included with Windows 11).
- `enable_overlay` is **not** required for these apps (they draw into the game's handset render target, not the DX12 overlay).

## How the apps are rendered

- `scripts/leonida_registry.luau` - game logic: ledger/persistence, purchases, registration, retrieval, sales, airport access, hangar doors, map blips, and the `registry.*` phone-kit bridge. For every screen it builds the row list on the game tick and returns plain rows (`header`, `info`, `note`, `balance`, `photo`, `action`, `choice`) to the page. Static venue/catalog/slot tables live in `scripts/lib/leonida_registry_data.luau` (loaded via VISE's sandboxed `require("leonida_registry_data")`) to stay under the 256 KiB per-script watcher limit.
- `scripts/phone_kit_runtime.luau` — vendored phone-kit runtime: registers one home-screen tile per app folder, opens the web host on demand, swaps the handset render target, forwards d-pad/A/B/X/Y to the page, and routes `phone.call()` into Luau.
- `plugins/phone-kit.asi` + `plugins/PhoneKit/phone-kit-host.exe` — vendored phone-kit plugin and WebView2 host (the host renders pages at 345 × 603 CSS px, captured at 2x = 690 × 1206 and written as JPEG only when the page changes).
- `scripts/phone_kit/apps/wing-it/`, `scripts/phone_kit/apps/berth-control/` and `scripts/phone_kit/apps/yachts-baby/` - the three app folders (`app.json`, `index.html`, `icon.png`). All share `scripts/phone_kit/leonida_registry/app.js` and `app.css` plus the header art, fonts, icons and photos under `scripts/phone_kit/leonida_registry/`.
- `scripts/leonida_registry/map/` - the six game-side map blip sprite PNGs loaded with `picture_load` (hangar, berth, plane, heli, boat and the gold Yachts Baby! yacht tile).

The page handles only presentation and the highlight cursor. Every action is a round-trip to Luau (`registry.open`, `registry.state`, `registry.activate`, `registry.change`, `registry.back`), which runs inside `vise.on_tick` where natives are safe. Asynchronous results (for example a retrieval finishing its model load) are pushed back to the open page as a fresh view.

## Look & feel

- **Branded consumer-app headers** (muted terracotta for Wing It, harbor teal with subdued pink lifebuoy for Berth Control, midnight navy with champagne art-deco sunburst and gold yacht silhouette for **Yachts Baby!**) with **square opaque corners matching the handset screen**, soft warm/cool grey cards on tinted grey paper for Wing It/Berth Control, and a **midnight-and-champagne private-club dark theme** for Yachts Baby! (gold balance card, champagne accents, dark cards, gold focus rows), a branded bank/cash balance card, pill chips, notice banners and a dark floating soft-key bar. Yachts Baby! also has its own gold `YB` app icon and splash copy (`Chilling the champagne...`).
- UI fonts: **Barlow** and **Barlow Condensed** (SIL Open Font License 1.1; license texts in `scripts/phone_kit/leonida_registry/fonts/`).
- **Pictures in the app**: every catalogue row has a photo thumbnail of the actual aircraft/boat or hangar/marina; order, registration, owned-vehicle, sell and property screens show a full-width photo card with type tag and two-page dots — photo on page 1, a branded details/spec card on page 2 (tail/slip code, home, price, status). Photos are real GTA VI captures credited in `docs/image-credits.md`.
- **Branded loading splash**: while the registry answers its first call, each app shows its icon, wordmark, tagline and a short progress bar instead of an empty page.

## Native world polish

- **Receipts & registration codes**: every purchase, registration, sale and recovery ends on a **receipt screen** with a reference (`LR-YYYY-NNNN`), in-game date/time, item/property, amount and home venue. Aircraft and helicopters get a tail number (`N472LR` style); boats get a slip code (`SL-4821` style). Codes live in the story-save ledger and are shown on the vehicle screen, sell screen and receipts (old saves are assigned stable codes on first load).
- **Native notifications**: purchases, registrations, retrieval readiness, sales, recovery and destruction post a native HUD notification (the game's dark top-left tip box, e.g. `Wing It: Registration approved: Lapwing Mallard (N472LR).`). A native phone call-screen overlay is attempted when VISE reports a registered call screen; otherwise the HUD notification is used.
- **Storing active vehicles**: walk up to an owned active spawned aircraft, helicopter or boat and press the world prompt **F — STORE AIRCRAFT / STORE HELICOPTER / STORE BOAT**; it returns to its home venue without waiting for another retrieval or the active-slot cap.
- **Destruction recovery**: if an active owned vehicle disappears near you (destroyed), it is marked **Destroyed** in the registry and a notification shows the recovery fee. Open the vehicle in the app and choose **Recover vehicle** (10% of purchase price, minimum $250) to return it to storage; recovering is required before retrieving or selling it again.
- **GPS on unowned venues**: the buy-property preview screen now has **Set GPS waypoint** too, so you can navigate to a hangar or marina before buying it.
- **On the map**: owned hangars and berths get GTA VI-style map tiles (pink hangar, periwinkle anchor), and every owned aircraft/helicopter/boat gets a map blip too — live/spawned ones are tracked with `MAP::SET_BLIP_COORDS` every frame (no 0.4 s sync lag, so fast planes and boats no longer trail behind their blips), stored ones sit at their home venue. Entity-attached blips (`BLIP_ADD_FOR_ENTITY`) are not reliable on 1.0.2.1 (probe97 returned no blip). Map styles are parented to the game's safehouse style. Icons are custom GTA VI-style rounded tiles (`scripts/leonida_registry/map/*.png`): dark outline, muted pastel fill, black silhouette.
- **Hangar doors (manual, heavy speed)**: doors are manual by default (`Closed`) so they never auto-open or cause stutter. Two ways to operate VCIA Hangar 2: (1) walk up to the door and press the on-screen world prompt (**F — OPEN HANGAR DOOR / CLOSE HANGAR DOOR**) beside the green doors; or (2) open the owned hangar in Wing It → **Hangar doors: Closed / Open**. The leaves travel over about **5.5 s** (the mod ramps the door target smoothly each tick instead of snapping it in one call, which previously opened them in ~1.5 s) and close at the same heavy pace. Open holds the doors open even when you leave; Closed shuts them (and shuts a door left open even if you are away). Locked hangar doors (including the `0x01000001` flags on VCIA Hangar 2) are unlocked with `_REQUEST_SET_DOOR_FLAGS` before `_SET_DOOR_OPEN_RATIO`. VCIA's owned hangar is mapped to the real **Autograph Aviation Hangar 2** building and its two green `prop_am_door_hangar_04a` leaves; the neighboring hangar is left untouched.
- **In-game clock** in GTA VI's 12-hour lowercase style (`2:32 pm`), read from the game's `clock` call.
- Design research and mockups: `docs/gta6-app-research.md`, `docs/mockup.html`, `docs/mockup-*.png` (the visual design is unchanged; the mockup's 336 × 524 screen is now scaled to phone-kit's 345 × 603 handset page).

## Install

### Via BOOTLEG's Mods page (once VISE is installed)

1. Open **Mods → Advanced mod conveniences**
2. Click **Choose ZIP** and pick `leonida-registry-0.4.0.zip` (download it from the GitHub Releases page, or run `build-mod.ps1` to create `dist/leonida-registry-0.4.0.zip`)
3. Confirm the preview: root `scripts/` files go into VISE's scripts folder and root `plugins/` files (`phone-kit.asi`, `PhoneKit/phone-kit-host.exe`) go into VISE's plugins folder.

### Manually

Close the game, then copy both `scripts/` and `plugins/` from this package into the runner directory (next to `xinput1_4.dll` / `bootleg.exe`):

```text
scripts/leonida_registry.luau
scripts/lib/leonida_registry_data.luau
scripts/leonida_registry/map/*.png
scripts/phone_kit_runtime.luau
scripts/phone_kit/sdk/phone-kit.js
scripts/phone_kit/sdk/phone-kit.css
scripts/phone_kit/apps/wing-it/{app.json,index.html,icon.png}
scripts/phone_kit/apps/berth-control/{app.json,index.html,icon.png}
scripts/phone_kit/apps/yachts-baby/{app.json,index.html,icon.png}
scripts/phone_kit/leonida_registry/app.css
scripts/phone_kit/leonida_registry/app.js
scripts/phone_kit/leonida_registry/art/*.png
scripts/phone_kit/leonida_registry/icons/*.png
scripts/phone_kit/leonida_registry/fonts/*.ttf, OFL*.txt
scripts/phone_kit/leonida_registry/icons/*.png
scripts/phone_kit/leonida_registry/photos/vehicles/*.jpg, thumbs/*.jpg
scripts/phone_kit/leonida_registry/photos/venues/*.jpg, thumbs/*.jpg
plugins/phone-kit.asi
plugins/PhoneKit/phone-kit-host.exe
```

Do not overwrite VISE's own `scripts/lib/` files - `ui_kit_draw`, `game_ui` and the rest are bundled with VISE. The mod only adds `scripts/lib/leonida_registry_data.luau` (its static data module).

## Using the apps

Open the phone with the normal phone key, then choose **Wing It**, **Berth Control** or **Yachts Baby!**.

- **Buy a hangar / berth** — highlight **Buy VCIA** (or any listed venue), review the photo and price, then **Confirm purchase**.
- **Buy new aircraft / boat** — select a model, choose an owned home hangar/berth with left/right, then **Confirm purchase**.
- **Register current** — sit in a boat or aircraft, choose **Register current**, choose a home base, then **Confirm registration**. The fee is 5% of the current catalog price, rounded to $50 (minimum $100; unlisted models use fixed fees: $150 boat, $300 helicopter, $500 plane).
- **My aircraft / My boats** — select an owned vehicle to retrieve it at its home base, move its home base between owned venues, or sell it for 50% of its purchase price.
- **Owned hangars / berths** - select an owned venue to open its property screen: photo, slot usage, hangar door mode (Closed / Open, hangars only) and Set GPS waypoint.
- **Retrieval** - spawns the vehicle at its home venue and sets a GPS waypoint to the exact spawn point. Boat spawns use a deep-water berth slot found automatically near the marina; aircraft use a flat dry apron slot found automatically at the airport. At VCIA (Hangar 2) helicopters use the yellow helipad ring in front of the doors and fixed-wing aircraft use the apron slots. If a live copy already exists, it is moved to the venue instead of duplicating it.
- **Active limits (no piling)** — stored aircraft/boats can be many (4 per venue), but only **2 active aircraft** and **2 active boats** may be spawned at once, and only **1 per venue**. Retrieving another aircraft/boat at the same venue returns the previous active one to storage; reaching the 2-active cap returns the oldest non-occupied one to storage (a vehicle you are currently in is never despawned — retrieve a different one or move it first). This mirrors GTA's two personal vehicle slots while keeping spawn points clear.
- **Customize (Customs workshop, v0.2)** - open an owned aircraft or boat and choose **Customize** for a phone-first refit screen: **Respray** Primary/Secondary in 12 named colours (plus Factory finish via GTA VI paint mod items), choose a model-specific **Body & livery** factory preset kit when the vehicle is active (the presets swap body parts, trim and liveries), and fit **Engine power** stages 1-3 (+15%/+30%/+50%), **Top speed** stages 1-3 (+10%/+20%/+35%) and a **Nitrous kit**. Selections accumulate in a draft; **Apply refit** charges the total (respray $2,500, body/livery kit $6,000, power/speed stages $4,000/$9,000/$16,000, nitrous $7,500 - scaled with the save's price scale), writes a Customs receipt, saves to the ledger and applies immediately to the live vehicle (factory body style restores on next retrieval). Saved paint/tuning is re-applied whenever the vehicle is retrieved; the Vehicle screen shows Finish, Style and Tuning status. GTA VI's engine already has mod-item slots, paints, liveries and model-specific factory presets for aircraft and boats even though the story UI does not expose a shop for them; the workshop drives those natives directly.
- **Yachts Baby! (v0.4)** - a buy-only, ultra-luxury brokerage for the **real static GTA VI superyachts**, each at its authentic in-game mooring: **Calypso** ($120M, Calypso-class 59 m superyacht at Starfish Island Roads), **Otaria** ($165M, the 59 m OTARIA party mega-yacht at Rialto Roads) and **Undaunted** ($48M, the abandoned black-and-white cartel flybridge yacht at Bobcat Deep, 2 km west of Bobcat Key). No registration and no small-boat stand-ins: **Calypso and Otaria are mission-held world map layers**, so buying one requests the real GTA VI map IPLs (`raulshouseboat_02` + `raulshouseboat_02_int`, or `billionare_fun_calypso_yacht`) and the actual superyacht streams in at its true location with full hull, decks, props and collision; selling it unloads those layers again. **Undaunted** is the base game's stationary `dibnah` yacht at Bobcat Deep and needs no map layer. Prices scale with the save's price scale (legacy 2% test saves: $2.40M Calypso, $3.30M Otaria, $960k Undaunted). Pick a yacht and **Wire the money**; each owned superyacht gets hull numbers (`YB-1234` style), a gold/navy `yacht.png` map blip at its mooring, **Set GPS waypoint** (so you can boat or fly out to visit/board), and **Broker buyback** (50% of purchase price). The six small Calder yacht-class models (Shasa, Torlan, CB69, Dibnah, Yakuruna, Marquis) are back on sale in **Berth Control**; v0.3.0 saves that owned them as Yachts Baby! entries migrate automatically to boats in My boats. Yachts Baby! keeps its midnight/champagne private-club theme, gold `YB` icon, header art, `"Chilling the champagne..."` splash and satirical brokerage copy.
- **Browse liveries (v0.2.1)** - **Customize -> Browse liveries** opens a paged **live 3D preview** browser over the model's available LIVERY mod items (`0x805D8F10`): Left/Right swaps the livery on your retrieved vehicle in the world behind the phone instantly, with 12 per page, -/+10-page jumps, a random picker, Save ($1,200 list, scaled) and Cancel preview (restores the livery that was fitted when you opened the browser). There are **no thumbnail images** in the phone list - the preview is the real vehicle changing in-world. The Customize screen always shows the **Browse liveries** and **Body parts** rows: while the vehicle is stored they are marked `Retrieve first` and clicking them explains that retrieval is required for live previews. Preview checks reject liveries the model will not accept instead of saving a dead choice. Saved liveries are stored in the ledger and re-applied on retrieval. GTA VI 1.0.2.1 exposes livery items as hashes without display-name labels, so liveries are listed by their model-list number (`Livery #13 of 1702`).
- **Body parts (v0.2.1)** - **Customize -> Body parts** lists the vehicle's named, cosmetic mod slots - Badges, Front/Rear bumper, Left/Right wing, Bonnet, Roof, Boot, Spoiler, Splitter, Skirts, Rims, Tyres, Exhaust, Headlights, Grille, Seats, Windows, Aerials, Neons and more (engine/handling/brakes/tracker/livery/paint and unknown internal slots are left out). Pick a slot, then Left/Right swaps that real part on the retrieved vehicle in the world (**live 3D preview, no option pictures**); **Reset preview**/ **Cancel preview** restore the fitted parts, and **Save body parts** charges $800 per changed slot (list price, scaled), writes a Customs receipt and stores each slot's item hash in the ledger. Options the current model rejects are detected automatically, removed from the list and replaced with the previous valid choice so only working parts are saved. Saved parts are re-applied on retrieval; the Vehicle screen shows `Body parts: N fitted`.

Costs are paid from the **bank first, then wallet**, with a split debit when needed, using `VISE::_ADD_CASH`. Balances are shown in the account card at the top of each app.

**Pricing:** public/new saves use the **full list prices** in the tables below and in `CATALOG`. Registration fees are 5% of the catalog price, rounded to $50 (minimum $100; unlisted models keep fixed fees of $150 boat / $300 helicopter / $500 plane). Saves created with the v0.1.0 test pricing are migrated automatically: a legacy ledger with vehicles/properties and no `S|` price line gets `S|0.02` and keeps the old 2% prices (rounded to $50; vehicles minimum $250, venues minimum $1,000 — e.g. Brian's Marina $2,400, Wild Hog Airfield $3,600, VCIA $13,000, Lapwing Mallard $6,000 with $300 fee, P-996 LAZER $36,000 with $1,800 fee). New saves write `S|1`. For local testing, set the `vise.storage` key `price_scale` to a number (for example `0.02`) to force a scale; it is read when the script loads/reloads. All original prices remain in `list_price`.

## Ownership & persistence

- Owned vehicles, hangars and berths are stored **inside the current story save** via `vise.gameui.save_get` / `save_set` under the name `Leonida Registry` (compact 4 KiB-safe payload). Loading a different story save reloads the registry.
- If the save bridge is unavailable, the mod falls back to `vise.storage`.
- Each hangar/berth holds **4** aircraft/boats.
- The registry remembers ownership across restarts; active spawned vehicles are not persistent game entities, so retrieval at the home venue is how they come back after a reload.

## Airport access

Owning a hangar at an airport unlocks that airport as an aircraft home base and, like GTA V, suppresses the airport's trespass police response while you are inside that airport's perimeter. Leaving the perimeter or unloading the script restores normal police behavior.

While inside an owned airport zone the mod applies the player police-ignore + everyone-ignore flags together with the `LAW::` per-ped law/police ignore and reaction-suppression flags (`_SET_ALL_LAW_IGNORE_PED`, `_SET_ALL_POLICE_IGNORE_PED`, `_SUPPRESS_LAW_REACTIONS_TO_PED`, `_SUPPRESS_LAW_DETECTION_FOR_PED`, `_SUPPRESS_WITNESS_REPORTS_FOR_PED`, `_SUPPRESS_WITNESSES_FOR_PED`, `_SET_ALL_PEDS_IGNORE_PED_CRIMES`) plus global wanted suppression (`_SET_WANTED_SUPPRESSED`). It also pins `PLAYER::SET_MAX_WANTED_LEVEL` to `0` while protected (original max restored on leaving), disables ambient police/airport radio reporting with `AUDIO::_SET_AMBIENT_POLICE_REPORTS_DISABLED`, and clears any wanted level raised while protected (`PLAYER::CLEAR_PLAYER_WANTED_LEVEL`, re-checked every 0.2 s). Airport zones use a wide `access_radius` (VCIA 1800 m — covers all six perimeter gates, Wild Hog 700 m, Seaplane Base 600 m, HJ Edwards 800 m, Hangar Services Vice 1000 m); if the game reports the player trespassing and an owned airport is within ~900 m of that radius, the zone also counts as inside. All flags are restored on leaving the zone and on script unload/reload.

**Departure protection:** after leaving an owned airport in an owned plane or helicopter, law suppression stays active for as long as the player is in that owned aircraft (matched by model hash against the registry ledger) and for a 15 s grace period after exiting it; simply leaving the airport on foot/vehicle keeps a 10 s grace. This prevents the 4-star wanted level that previously appeared as a plane crossed the airport perimeter.

**VCIA perimeter gates auto-open (boom arms):** six baked boom-gate locations around VCIA are wired to their **boom-arm** world-door objects (the 5.15 m long, 0.38 m deep, 1.01 m high arm models: `0x42F0ADC2C85035DA` at five gates and the identical-dimension north-hangar variant `0x3807750FB8B315AD`): Hangar / Customs `(-2394, -125)` (2 arms, IDs `0xE6E2F0A81B8EC6B7`, `0x47A65C1A0FEEA420`, flags `0x1836001` locked → unlock request + ratio), North Hangar `(-2776, -103)` (3 arms, `0xC8A1D5EBE4D002AA`, `0x4CE563EC72C8E4A4`, `0xE89FD4358035BE1B`), West `(-3623, -104)` (3 arms, `0x954CAB2CB74F5221`, `0xFB08571AAB491484`, `0x51B5AA7B50A1F700`), Southwest `(-3295, -1033)` (3 arms, `0x248D52BA7D426F7F`, `0x4EF638854082B003`, `0xB40B577CB24BFCE2`), South `(-2665, -1351)` (3 arms, `0x54616AA8337D4F33`, `0x07D4540875AD1B3C`, `0x0DD444811B7E7FBD`), and East `(-1898, -1554)` (4 arms, `0x70A0FC1E4C9A10B0`, `0x1D1AC251D89ADF59`, `0x7BD67B68C5F664F9`, `0x86E42540870D276A`). The regular fence/pedestrian gate doors near those checkpoints (`0xCE3B32D4ED27E198`, `0x03897E2AF6FB10DA`, `0x88F138E46C040E39`, `0x49757FAC9442D0DB`) are no longer used. While VCIA is owned, approaching within 35 m sends the unlock request (`_REQUEST_SET_DOOR_FLAGS(id, true, 1, 0, 0)`), waits 1.5 s for the door record to rebuild, then raises the boom arms (`_SET_DOOR_OPEN_RATIO(id, 1.0, false, 2)`); moving beyond 55 m lowers them (`0.0`), with hysteresis; the mod logs `opening/closing airport gate (<name>)`. **Hold-open:** live probing found the game's boom-arm/door logic releases a raised arm a few seconds later (target `+0xEE` resets to 0, drive mode `+0x100` flips 2 → 0) even while the player stays at the gate; while a gate is open the mod therefore re-asserts `_SET_DOOR_OPEN_RATIO(id, 1.0, false, 2)` every tick (0.5 s) to keep the arms raised (probe75/76 found the auto-close; probe77 confirmed re-asserting keeps all three North Hangar arms at `1.00` for 26 s). All other gates/doors are left untouched, and gates stay closed when VCIA is not owned. Visual tests at Hangar / Customs confirmed the 5.15 m arm rotates from horizontal across the lane to vertical when ratio = 1.0, and back to horizontal at ratio = 0.0 (probe68); probe74/78 verified all six boom gates auto-open to `1.00` (probe78 with hold-open) and close after leaving. The north-hangar boom-arm variant `0x3807750FB8B315AD` was verified at 5.15 × 0.38 × 1.01 m (probe70).

**Owned airport staff/security are non-hostile:** the mod also enables VISE's Peacekeeper `PLAYER::SET_EVERYONE_IGNORE_PLAYER(ped, true)` while inside an owned airport perimeter (covers the airport gates, terminal, apron, security guards and the hangar workers). On top of that, every 0.5 s it lists nearby peds (`PED::GET_PED_NEARBY_PEDS`, same-tick RAGE 9 managed array) and, once per ped, applies a targeted non-hostile profile: `SET_RELATIONSHIP_BETWEEN_GROUPS(RESPECT, ...)` between the ped's relationship group and the player's group (when valid), `PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(ped, true)`, 1.0.2.1 config flags 16/17 (no explosion/fire reactions), 25 (no melee), 33 off (`CanAttackFriendly`), 45/50 (law only attacks if wanted), and combat attributes 7/8/13/16/22/23 off (AlwaysFight, AlwaysFlee, CanArrest, CanCharge, CanExecuteTarget, CanFightArmedPedsWhenNotArmed). If a nearby ped is still in combat with the player, the mod clears its task (`TASK::CLEAR_PED_TASKS`). Workers/guards stay alive, stay in place and keep their own scenario; they just ignore the owner. The global ignore flag is cleared when leaving the perimeter or unloading; the per-ped profile is not destructive and `vise.log` records `owned airport staff/security set non-hostile (N peds near <venue>)`.

**No tracker on owned vehicles:** GTA VI spawned/bought vehicles come with a tracker part that makes the game report them to police (wanted stars while flying/driving). On spawn and registration — and re-checked every second while a live or driven owned vehicle exists — the mod removes every tracker item (`basic_tracker` `0x8BC8BE8D`, `integrated_tracker` `0x3A402C7E`, `advanced_tracker` `0xBCD8A25F`, `military_tracker` `0x6CFDDD3E`, `0x2147F71C`) and the `TRACKER` slot (`0x8C570222`) with `VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE` and reads the slot back with `_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE`. `vise.log` records `tracker strip <vehicle> slot before=... after=...` once per vehicle.

## Hangar doors & map blips

- **Hangar doors (manual + fast)**: VCIA Hangar 2 uses baked world-door ids (`0xF6DA479C8B82E752` left, `0x22E263DD3051D112` right) from the model's stable door hashes, so **no door-registry walk runs during play**; the mod only calls the lock/ratio natives for those two doors. This fixed a severe stall: the full Luau registry walk (128 groups + ~1,250 record reads through checked `vise.memory.read`) took **~1.29 s per scan** and was being repeated every 1.5 s near the hangar, dropping the game to 1–5 fps. With baked ids the frame rate stays at normal airport levels (~39–48 fps in probe; measured near the helipad).
- For custom/other owned airports without baked ids, the fallback registry walker is kept but runs at most once when empty (retry every 8 s only while no door object has been found) and never resets/re-issues the setter while a door is already physically swinging. It matches known 64-bit MM3-64 hangar-door model hashes (`prop_am_door_hangar_02a/03a/04a_*`, `prop_am_door_tr_abi_18_hangar_*`, `prop_am_door_tr_mari_hangar_*`, residential hangar doors), resolves the relocated game image base from a live HUD pointer, and uses packed sector-local door coordinates (`world = local + 32 × sector`).
- Locked doors, including `0x01000001`, get `_REQUEST_SET_DOOR_FLAGS(id, true, 1, 0, 0)`; for baked ids the mod waits for the request to apply before driving `_SET_DOOR_OPEN_RATIO`. Once a door starts swinging, the setter is not re-issued (a re-issue restarts the heavy leaf physics). An Auto mode remains in code as a fallback but is not exposed in the manual app chooser; legacy `0x01000001` doors are no longer skipped.
- **VCIA = Autograph Aviation Hangar 2**: the owned `vcia` property anchor is the real Hangar 2 building on the west ramp at `(-2493.35, -106.85, 4.5)`, with the yellow helipad ring out front as the helicopter slot `(-2501.6, -136.2, 4.5)` and fixed-wing apron slots beside/in front of it. The owned hangar map blip and Set GPS waypoint point at the building, not an arbitrary airport parking spot; the property screen also shows `Autograph Aviation Hangar 2`.
- **Map blips** use `GameUI.map` custom sprites (5 icons: hangar, berth, plane, helicopter, boat) and safehouse-parented styles, so they appear with owned property on pause map and radar. Free-text labels are attached via the game UI text hook when available.
- **Automatic venue coordinates** — no hand-confirmed spawn coordinates are needed. An in-game calibration scan automatically resolved every marina's deep-water berth slots and every airport's flat dry apron/runway slots; the results are baked into `CALIBRATED_SLOTS` in `scripts/leonida_registry.luau` (generated, not hand-entered). For any other/custom venue the runtime fallback scans outward for open water with at least 1.2 m depth (water height minus ground height from `GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD`; ground-nil open water counts as deep) or for the largest flat dry ground patch (upward ground normal >= 0.95 with flat neighbours, no water). Stored boat/aircraft blips and the owned berth/hangar blips sit on these water/apron slots, not on the entrance road at the POI.
- Retest notes: door registry/object layouts and custom map style calls are based on VISE's 1.0.2.1 reverse-engineering docs; nothing calls the dangerous bulk door-hash lookup. If a build cannot resolve the image base or door registry, the mod logs `hangar doors unavailable` / `no loaded hangar door objects found` and leaves doors untouched while the rest of the mod works.

## Venues

Airports:

| ID | Venue | Price | Slots |
| --- | --- | ---: | ---: |
| `wild_hog` | Wild Hog Airfield | $180,000 | 4 |
| `seaplane_base` | J. F. Seaplane Base | $220,000 | 4 |
| `hj_edwards` | H J Edwards Airport | $300,000 | 4 |
| `hangar_vice` | Hangar Services Vice | $400,000 | 4 |
| `vcia` | Vice City International (VCIA) — Hangar 2, Autograph Aviation | $650,000 | 4 |

Marinas:

| ID | Venue | Price | Slots |
| --- | --- | ---: | ---: |
| `brians` | Brian's Marina | $120,000 | 4 |
| `brooks` | Brooks Boatworks | $180,000 | 4 |
| `cpt_omalley` | Cpt. O'Malley Marina | $220,000 | 4 |
| `overkeel` | Overkeel Boatyard | $220,000 | 4 |
| `royal_bay` | Royal Bay Marina | $260,000 | 4 |
| `marina_building` | Marina Building | $280,000 | 4 |
| `harrison` | Harrison Harbor | $320,000 | 4 |
| `vc_boat_storage` | V. C. Boat Storage | $350,000 | 4 |

The table lists the full list prices used by new/public saves; legacy v0.1.0 test-priced saves keep 2% pricing via their `S|0.02` ledger line (e.g. Wild Hog $3,600, VCIA $13,000, Brian's $2,400). Venue coordinates and spawn points live in `AIRPORTS` and `MARINAS` at the top of `scripts/leonida_registry.luau`. They come from VISE's 1.0.2.1 Leonida POI catalog and may need small live calibration for clean tarmac/berth spawns.

## Catalog

- **30 boats / watercraft**: Crest Kayak through Sea Enchantress
- **8 helicopters**: Maverick through Cargobob
- **11 planes**: Dodo, Mallard, Duster, Mammatus, 300-H, Nimbus, Shamal, Streamer 216-C, Bottcher 020, Bottcher 015A, and P-996 LAZER

Model hashes are verified 1.0.2.1 `mm3_64` hashes from VISE's vehicle catalog. Prices are configurable in `CATALOG`.

A `0x2D3AD15FD56BCBC0` (Voyager, a Willard camping trailer) and `0x36D5B35F2DB4DECF` (Airmule, VCIA's airport people mover) were dropped from the catalogue after checking their real in-game models: neither is a boat or aircraft.

## Current status / known limits

- **v0.4.0** rebuilds **Yachts Baby!** around the **real static GTA VI superyachts**: **Calypso** (IPLs `raulshouseboat_02` + `raulshouseboat_02_int`), **Otaria** (IPL `billionare_fun_calypso_yacht`) and **Undaunted** (stationary `dibnah` yacht at Bobcat Deep). Buying loads the real map layers; selling unloads them; owned yachts get fixed-mooring map blips and GPS; the six small Calder boats return to Berth Control; v0.3.0 yacht saves migrate to boats automatically. Static data and the new photo assets are in `scripts/lib/leonida_registry_data.luau` and `scripts/phone_kit/leonida_registry/photos/`.
- **v0.3.0** introduced **Yachts Baby!**; its six small driveable Calder models were replaced in v0.4.0 by the real static superyachts above and returned to Berth Control. The midnight/champagne theme, gold map tile, satirical copy and phone-kit handset rendering introduced in v0.3.0 remain.
- **v0.2.2** clarifies the preview model in the UI: **Browse liveries** and **Body parts** stay visible while the vehicle is stored (marked `Retrieve first`), and both browsers state that previews are **live 3D** on the retrieved vehicle in the world behind the phone, not thumbnail images.
- **v0.2.1** adds direct **Browse liveries** and **Body parts** live-preview browsers to the Customs workshop, with ledger persistence and re-apply on retrieval (verified in probes 130-133). Livery item hashes in 1.0.2.1 have no text-label mapping, so liveries are numbered; named body-part slots use the 71 slot names cracked from the game's data metadata, and any model-rejected option is pruned automatically at preview time.
- **v0.2.0** uses the safe mod-owned ledger + `VISE::_CREATE_VEHICLE` spawning path and adds the phone-first **Customs workshop** (resprays, factory body/livery kits, engine/top-speed stages, nitrous) stored per owned vehicle in the ledger.
- **v0.2 stored-vehicle native experiment (probes 120–123):** GTA VI's stored-vehicle natives are a **session-only snapshot/restore system**, not an ownership or persistence API. `_STORE_VEHICLE_STATE` / `_ADD_VEHICLE_TO_STORED_VEHICLES` / `_ADD_VEHICLE_TO_STORED_STATES` create 0xe0-byte state entries with random 32-bit IDs in the engine's stored-state table (vehicles stay live; nothing is saved or despawned). `_UPDATE_KEPT_VEHICLE_STATE(vehicle, stateId, true)` refreshes an entry from the live vehicle, `_BAKE_VEHICLE_SETUP_FROM_STORED_STATE(stateId)` bakes a setup, and `_EQUIP_VEHICLE_SETUP_IF_VALID(vehicle, stateId, setupId, flags)` applies it; probe123 verified a round-trip by capturing a test Lazer's dirt level (`0.85`) and restoring it onto a second spawned Lazer (`GET_VEHICLE_DIRT_LEVEL` went from `0.7616` to `0.8500`). `VEHICLE::_SET_VEHICLE_PARKED` only toggles the parked flag, and `PLAYER::_TRIGGER_PLAYER_STORED_VEHICLE_REQUEST` returned `false` with no state change in live probes. Because the native entries have no cross-save ownership handle, the mod keeps the ledger + `VISE::_CREATE_VEHICLE` path; optional session-only condition/mod restoration via bake+equip is a possible future enhancement (details in `docs/live-testing.md`).
- phone-kit's WebView2 host uses roughly 300–500 MB of memory once an app has been opened, and updates the phone page at up to 30 fps (only when the page changes).
- VISE adds at most 8 home tiles in total across mods; Leonida Registry uses 3 (Wing It, Berth Control, Yachts Baby!).
- Door registry/object layouts and custom map styles need live verification against an owned airport/marina (see `docs/live-testing.md`).

## Third-party

- **phone-kit v0.3.0** by dazacode — MIT OR Apache-2.0 — https://github.com/dazacode/phone-kit. Vendored runtime, SDK, plugin and web host, with license texts in `docs/third-party/` and `scripts/phone_kit/leonida_registry/phone-kit-*.txt`.
- **Barlow / Barlow Condensed** fonts — SIL Open Font License 1.1 (`OFL.txt`, `OFL-BarlowCondensed.txt`).
- Real GTA VI vehicle/venue captures are credited in `docs/image-credits.md` and remain the property of their respective rights holders.

## License

Original mod code, layout, map icons and documentation are released under the **MIT License** (`LICENSE`). Bundled third-party components keep their own licenses (phone-kit MIT OR Apache-2.0; Barlow fonts SIL OFL 1.1); see `THIRD-PARTY-NOTICES.md` for details and photo credits.

## Disclaimer

Leonida Registry is a free, unofficial fan modification. It is not affiliated with, endorsed by, or sponsored by Rockstar Games or Take-Two Interactive. Grand Theft Auto VI and related names, vehicles and imagery are trademarks and copyrights of their respective owners. This package contains no game executables or game data; you need your own copy of the game. Vehicle and venue photographs in the app are publicly available GTA VI captures or model renders credited in `docs/image-credits.md`.

## Validation

- `luau-compile --binary scripts/leonida_registry.luau` and `scripts/lib/leonida_registry_data.luau` - clean (0 compile errors; main script 261,286 bytes, under the 262,144-byte watcher limit)
- `validate-luau-scripts.py --strict --check scripts/leonida_registry.luau scripts/lib/leonida_registry_data.luau` - **0 errors, 0 warnings**
- `node --check scripts/phone_kit/leonida_registry/app.js` — clean
- phone-kit host offline render (`phone-kit-host.exe --render ...`) of the app pages at 690 × 1206 covering main, order/buy, property, vehicle, choice change, d-pad focus movement, splash and photo/spec card
- Live BOOTLEG smoke tests (probes 90–96): pricing migration, receipts/codes, native notifications, unowned-venue GPS, retrieval toast and legacy-price refunds — see `docs/live-testing.md`
- Live BOOTLEG workshop test (probe129): phone-bridge drove Wing It end-to-end on an owned P-996 LAZER - retrieve -> Customize -> pick Vice Pink / Sunset Orange, body & livery Style 1, Power S2, Top speed S1, Nitrous -> Apply refit ($650 legacy-scale receipt) -> live LAZER slots read back `rgb(219,44,123)` / `rgb(245,106,42)`, `HAS_NITROUS=true`, tracker slot 0; vehicle screen shows Finish/Tuning. Engine enumeration verified paint/livery/preset/tuning support on aircraft, helicopters and boats (probes 125-128).
- Live BOOTLEG livery/body-part tests (probes 130-133): `Browse liveries` on the owned LAZER saved Livery #13 -> native LIVERY slot `0x805D8F10 = 0xAD16552D` -> $100 legacy-scale receipt; `Body parts` selected Badges Option #2, which the model rejected and the preview check removed, falling back to Option #1 -> native slot `0x3F7F3587 = 0x8178A2B9` -> $100 receipt; auto-store by retrieving a second VCIA aircraft and re-retrieving the LAZER restored both slots (`0xAD16552D` / `0x8178A2B9`) and the vehicle screen showed `Livery: Custom` / `Body parts: 1 fitted`. Loading a different livery sample range (8 items spread across 1..1702) all applied live; Part 01 slot items were rejected for the LAZER, which is why unknown slots are omitted and invalid options are pruned. Story save slot `SARC0015` restored byte-for-byte after tests; temp probe removed; game/phone-kit closed.
- Live BOOTLEG Yachts Baby! tests (v0.4.0): phone-bridge bought Calypso ($2.40M legacy-scale), Otaria ($3.30M) and Undaunted ($960k) through the real Yachts Baby! screens; receipts, hull numbers (`YB-2183`, `YB-9328`, `YB-7914`), owned rows, ledger save `C|m_calypso|starfish_roads|YB-2183`, bank debits and Broker buyback all verified. Purchase logged `requested yacht map layer raulshouseboat_02`, `raulshouseboat_02_int` and `billionare_fun_calypso_yacht`; the real OTARIA mega-yacht and the Calypso-class superyacht rendered at their map-layer moorings; Calypso buyback logged unload of both Calypso IPLs and the same Starfish camera showed the yacht gone. Story save `SARC0015` and Player profile restored byte-for-byte (15/15 files); temp probe removed; game/phone-kit closed. (Historical v0.3.0 probe 135-137 notes remain in `docs/live-testing.md`.)

## Files

```text
mods.json
README.md
LICENSE
THIRD-PARTY-NOTICES.md
.gitignore
build-mod.ps1
docs/mockup.html
docs/mockup-home.png
docs/mockup-wing-order.png
docs/mockup-wing-hangar.png
docs/mockup-wing-property.png
docs/mockup-berth-vehicle.png
docs/mockup-berth-berth.png
docs/gta6-app-research.md
docs/image-credits.md
docs/live-testing.md
docs/third-party/phone-kit-LICENSE-*.txt
docs/third-party/phone-kit-NOTICE.md
tools/sync-live.ps1
plugins/phone-kit.asi
plugins/PhoneKit/phone-kit-host.exe
scripts/leonida_registry.luau
scripts/lib/leonida_registry_data.luau
scripts/leonida_registry/map/*.png
scripts/phone_kit_runtime.luau
scripts/phone_kit/sdk/phone-kit.js, phone-kit.css
scripts/phone_kit/apps/wing-it/{app.json,index.html,icon.png}
scripts/phone_kit/apps/berth-control/{app.json,index.html,icon.png}
scripts/phone_kit/apps/yachts-baby/{app.json,index.html,icon.png}
scripts/phone_kit/leonida_registry/app.css, app.js
scripts/phone_kit/leonida_registry/art/*.png
scripts/phone_kit/leonida_registry/fonts/*.ttf, OFL*.txt
scripts/phone_kit/leonida_registry/icons/*.png
scripts/phone_kit/leonida_registry/photos/vehicles/*.jpg, thumbs/*.jpg
scripts/phone_kit/leonida_registry/photos/venues/*.jpg, thumbs/*.jpg
scripts/phone_kit/leonida_registry/photos/masks/*.png
dist/leonida-registry-0.4.0.zip   (built by build-mod.ps1; distributed via GitHub Releases)
```
