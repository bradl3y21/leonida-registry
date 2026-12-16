# Leonida Registry — live testing checklist

Installed for live testing in the isolated **BOOTLEG** install:

- Runner: `%LOCALAPPDATA%\Project-Kovak\bootleg.exe` (BOOTLEG v0.9.0 runtime)
- VISE: v0.6.2 runtime beside `bootleg.exe` (`xinput1_4.dll`, `vise_core.dll`, `ViceHook.dll`, `profiles/`, `plugins/`, `scripts/lib/`)
- Config: `Project-Kovak\vise.ini` with `enable_overlay = true`, `enable_luau_watch = true` (the apps themselves do **not** use the overlay; they draw on the handset through phone-kit's render target swap)
- Mod: `Project-Kovak\scripts\leonida_registry.luau` + `scripts\leonida_registry\map\`
- phone-kit v0.3.0 (vendored): `Project-Kovak\scripts\phone_kit_runtime.luau`, `scripts\phone_kit\` (SDK, `apps\wing-it`, `apps\berth-control`, `leonida_registry\` web assets), `plugins\phone-kit.asi`, `plugins\PhoneKit\phone-kit-host.exe`
- Save backups (BOOTLEG isolated saves only; official VODKA saves untouched):
  - `%LOCALAPPDATA%\Project-Kovak-save-backups\20261216-075003-before-testing\saves` — clean progress snapshot before price lowering / further testing (14 files, SHA-256 manifest). Restore helper (game closed): `...\Project-Kovak-save-backups\restore-saves.ps1`
  - `%LOCALAPPDATA%\Project-Kovak-backup-pre-vise-leonida-202612160705\` — pre-VISE-install backup

## v0.2 aircraft/boat workshop: native mod support + Customs feature verification (2026-12-17 ~00:30 UTC, probes 125-129)

- **Dormant aircraft/boat customization support confirmed in 1.0.2.1.** Probe125 enumerated the engine's vehicle mod kits for Obey Akane (car), P-996 LAZER, Buckingham Maverick, Bottcher Buzzard, Calder Shasa and Dingus Como. Every aircraft/boat model returned a fitted mod kit with 124-152 mod slots (car: 399) and model-specific presets; all have active PAINT1/PAINT2/PAINT3/SECONDARY slots with 249/276 available paint mod items resolved via `VEHICLE::_GET_PURCHASABLE_PAINT_RGB`, plus a LIVERY slot (`0x805D8F10`) and many body/trim slots. The story UI simply does not expose an aircraft/boat customs shop, but the engine mod-item pipeline accepts them.
- **Paint + livery + preset mutations work live.** Probe127/128 on test LAZER and Shasa: `_ADD_MOD_ITEM_TO_VEHICLE(veh, paintItem)` changed PAINT1/PAINT2 to nearest RGB (e.g. red 212,0,0; cyan 12,167,195); direct LIVERY items changed the LIVERY slot (LAZER accepted `0xF39F2510` and `0x1C73557D`); part slots changed (e.g. `0x2FBB0D9A` -> `0xEAA8AF33`); `_APPLY_VEHICLE_PRESET_BY_HASH(veh, presetHash)` applied model-specific factory presets (LAZER 3 presets changed 15 slots/paint; Shasa 4 presets changed 62 slots including livery/secondary paint). Universal tuning natives are active on both vehicle types: `GET_VEHICLE_ESTIMATED_MAX_SPEED` baseline 85.76, `MODIFY_VEHICLE_TOP_SPEED(+25)`, `_OVERRIDE_VEHICLE_MAX_SPEED(1.5x)`, `SET_VEHICLE_CHEAT_POWER_INCREASE(1.5)`, `_OVERRIDE_NITROUS_CAPACITY(100)` flipped `_HAS_NITROUS` false -> true, `_SET_NITROUS_LEVEL(1.0)`, `_SET_CUSTOM_VEHICLE_SPEED_MULTIPLIERS(1.2)` all returned ok. (The estimated-max-speed getter reflects stock handling and did not change with tuning modifiers.)
- **v0.2 Customs screen implemented and tested end-to-end (probe129).** Phone-bridge probe drove Wing It: open -> owned LAZER (Stored VCIA, tail N352TG) -> Retrieve -> Customize -> Primary Vice Pink, Secondary Sunset Orange, Body & livery Style 1 (3 presets available while live), Engine power S2 +30%, Top speed S1 +10%, Nitrous ON -> Apply refit showed $650 legacy-scale total (respray $100, style $100, power S2 $200, speed S1 $100, nitrous $150). Receipt listed all changes and "Refit applied to your vehicle."; after the 0.55 s preset settle, the live LAZER's PAINT1/PAINT2 slots read back `rgb(219,44,123)` / `rgb(245,106,42)`, tracker slot 0 and `_HAS_NITROUS=true`; the vehicle screen then showed `Finish: Vice Pink / Sunset Orange` and `Tuning: Power S2, Top speed S1, Nitr..`. Ledger stores the workshop token (`M=primary,secondary,preset,power,speed,nitro`) after the existing C/X record fields, and saved paint/tuning/body kit re-apply on retrieval. Story save slot `SARC0015` was unchanged vs backup after the final probe; probe script removed and game closed.
- **Earlier probe124 crash:** calling `_GET_MOD_ITEMS_FOR_SLOT` with a null filter pointer faulted at `game+0x4AB07EB`; replaced with safe `_GET_MOD_ITEMS_IN_SLOT_ON_VEHICLE`. `probe125` used 8-per-tick log flushing so no lines were dropped.

## v0.2 stored-vehicle native experiment (2026-12-17 ~00:00 UTC, probes 120-123)

Backed-up live probes on a temporary spawned P-996 LAZER at VCIA (the user's own story save slot `SARC0015...` was byte-identical to the pre-probe backup `%TEMP%\opencode\v02-save-backup-20261216-225027`; only the game's automatic `Player~...` profile file was rewritten on exit). Game and phone-kit host were closed after each probe, and the temporary probe script was removed.

- **Stored-state table = session-only vehicle snapshots, not ownership persistence.** `VEHICLE::_STORE_VEHICLE_STATE(h)->u32`, `_ADD_VEHICLE_TO_STORED_VEHICLES(h)->u32` and `_ADD_VEHICLE_TO_STORED_STATES(h,b)->u32` each allocate a 0xe0-byte entry in the engine's stored-state table (count at RVA `0xA4B9C2C`, pointer at `0xA4B9C30`), capture a tag bitmask plus vehicle data, and return a new random 32-bit state ID. The test vehicle stayed live and unchanged after all calls; no native in this family creates, saves, despawns or gives ownership of a vehicle. Tags observed: `_STORE_VEHICLE_STATE` = `0x00000001000000fc`; `_ADD_VEHICLE_TO_STORED_VEHICLES` = `0x00000001ffffffff` (captures all components, including mod/paint item list); `_ADD_VEHICLE_TO_STORED_STATES(false)` = `0x00000000ffffff03`; `_ADD_VEHICLE_TO_STORED_STATES(true)` = `0x00000000ffffffff`. Tag bit 32 is the class flag used by `_GET_ALL_STORED_VEHICLE_STATES(out*, bool)` (true returns bit32==0 entries, false returns bit32==1 entries); bit 2 is the "detailed" bit.
- **State inspection/flag calls work.** `GET_STORED_VEHICLE_STATE_DETAILED(i32)->b` returned the expected initial bit2 values for probe120's four IDs (`true,true,false,true` matching the tags above) and `SET_DETAILED_STORED_VEHICLE_STATE(i32,b)->b` toggled it (`true` then `false` read back exactly). IDs above `0x7FFFFFFF` must be passed as signed `i32`. `_GET_ALL_STORED_VEHICLE_STATES` needs an engine-allocated vector-like out struct, so it was not called directly.
- **Keep / bake / equip round-trip verified (probe123).** `_UPDATE_KEPT_VEHICLE_STATE(h,i32,b)->b` returned `true` and refreshes a state entry from the live vehicle (with bool `true`, marks the entry detailed if the 50-entry quota allows). `_BAKE_VEHICLE_SETUP_FROM_STORED_STATE(i32)->u32` returned a baked setup ID (e.g. `866347625`). `_EQUIP_VEHICLE_SETUP_IF_VALID(h,i32 stateId,i32 setupId,i32 flags)->b` (the SDK calls the last slot `u8`, but VISE signature token `u8` is rejected by the parser; pass it as `i32` because the handler reads the low byte at arg+0x20) returned `true` and applied the snapshot onto a second spawned LAZER. Round-trip proof: test LAZER A's `SET_VEHICLE_DIRT_LEVEL` was set to `0.85`, captured with `_ADD_VEHICLE_TO_STORED_VEHICLES`, baked, and applied to LAZER B; B's `GET_VEHICLE_DIRT_LEVEL` changed from `0.7616` to `0.8500000238`. `_EQUIP_VEHICLE_SETUP_FORCED` with flags 0/1 also returned `true`. `_CLEANUP_BAKED_VEHICLE_SETUP(setupId)` marks the baked setup slot unused.
- **Player storage request rail unavailable in probe:** `PLAYER::_HAS_PLAYER_STORED_CURRENT_VEHICLE(bool)->b` returned the default argument when no stored current vehicle exists (`false` baseline; probe120 false/true echoed false/true). `PLAYER::_TRIGGER_PLAYER_STORED_VEHICLE_REQUEST(buf: u32 mode, byte4, byte5)->b` with mode 3 and byte4 0/1 while seated in the test LAZER returned `false`, left `_HAS_PLAYER_STORED_CURRENT_VEHICLE(false)` false, and produced no visible/positional change. `PLAYER::_GET_STORED_INTERACTION_ENTITY()->h` returned a null handle (`handle_valid == false`). `TASK::_TASK_VEHICLE_STORAGE_INTERACTION(h,buf)->b` with a zeroed 128-byte buffer returned `false` safely; its real interaction struct is not mapped.
- **Parked flag works but is only a flag:** a freshly spawned LAZER reports `IS_PARKED` and `IS_PARKED_AND_UNCLAIMED` true; `_SET_VEHICLE_PARKED(h,false)` made `IS_PARKED` false and `(h,true)` restored it, with no other storage/persistence behavior observed.
- **Conclusion for v0.2:** the native stored-state table is a genuine snapshot/restore pipeline for a live vehicle's condition/mods (capture -> keep/update -> bake -> equip), but it does not replace the mod's ledger for ownership or persist vehicles across save reloads (state IDs are session-random and no cross-save handle was found). Leonida Registry keeps its ledger + `VISE::_CREATE_VEHICLE` path; optional session-only condition/mod preservation across Store/Retrieve using bake+equip is possible future work.

## Latest verified (2026-12-16 ~23:30 UTC): v0.1.2 trailing blip fix + heavy hangar door speed

- **Trailing live vehicle blips fixed:** owned aircraft/boat blips were coordinate blips refreshed only on the 0.4 s map sync, so fast planes/boats left a lagging blip (or a trail between syncs). Added `sync_live_vehicle_blips()` called every tick (before the 0.4 s sync gate) which re-reads each live owned entity's coords and calls `MAP::SET_BLIP_COORDS` when moved >0.1 m, so the blip tracks every frame. Entity-attached `MAP::BLIP_ADD_FOR_ENTITY` was tested (probe97) and returns no blip on 1.0.2.1 ("the game made no blip"); probe98 confirmed coordinate blips move exactly with `SET_BLIP_COORDS` (blip updated from -2119 to -2094 as expected) and retrieval still reaches `Retrieved Calder Shasa at Brian's.` with no tick errors.
- **Hangar 2 heavy door speed:** baseline probe102 (mod one-shot `_SET_DOOR_OPEN_RATIO(id, 1.0, false, 2)`) opened the two `prop_am_door_hangar_04a` leaves from 0 to 1.00 in ~1.5 s. Added `door_runtime.travel_seconds = 5.5` and `door_runtime.update_ramps(dt)`: when the target changes (open 1.0 or close 0.0), the mod ramps `commanded` from its current value toward the target over ~5.5 s and sends `_SET_DOOR_OPEN_RATIO(id, commanded, false, 2)` as it moves, giving heavy leaves a slow start-to-finish travel instead of a snap; user confirmed the resulting open/close speed looks good (probe10 measured open 0->1.00 over ~5.6-6.1 s and close 1->0 over ~5.6 s; probe16 closer to the doors measured a smooth 0->1.00 in 5.65 s). Native door experiments also established that `_START_DOOR_SWING_*` calls do not move these hangar leaves on 1.0.2.1 and `_OVERRIDE_DOOR_SPEED` is just a door-record resolver; `OBJECT::_SET_DOOR_OPEN_RATIO` with bool=true snaps the leaf immediately (used only for test resets, not by the mod).
- **Docs/version:** `mods.json` 0.1.2; README map/door/install sections updated; `luau-compile --binary` exit 0, strict validator 0 errors/0 warnings; `node --check` clean. Live script synced (hash 257987DE46D386C97C28675F8BB983D9443FD5A30AEA98DC061E7EB50F99BEE2).

## Latest verified (2026-12-16 ~22:00 UTC): v0.1.1 native polish bundle

- **Public pricing + legacy test migration:** new/public saves use full list prices and registration fees (5% rounded to $50, min $100). Legacy v0.1.0 ledgers with records and no `S|` line are decoded as 2% (`S|0.02`) and keep scaled prices; `S|` is always written so reloads are stable. A dev override can be forced with `vise.storage` key `price_scale`. Existing catalog records' `price` is refreshed after the scale is known so refunds/recovery fees match what was paid.
- **Receipts, tail numbers & slip codes:** purchases (vehicle/property), registrations, sales and recoveries end on a receipt screen (`Ref LR-YYYY-NNNN`, in-game date/time, item, amount, home). Vehicles get stable codes stored in the ledger (`Tail no.` `N472LR` style for aircraft/helicopters, `Slip no.` `SL-4821` style for boats) and show them in vehicle/sell screens and receipt lines. Old ledgers without codes are repaired deterministically on load.
- **Native notifications:** `EXTRA.notify` posts VISE's native `tip` HUD notice (dark top-left notification box) for purchases, registrations, retrieval readiness, sales, recovery and destruction. Live probe92 showed `GameUI.notice("toast", ...)` returns an internal error in 1.0.2.1 while `tip` renders correctly; probe94 captured `Berth Control: Calder Shasa ready at Brian's (SL-0917).` in the native box. Best-effort phone call overlay via `GameUI.phone.call_show` is gated to registered/can_launch call screens (probe90/91 saw `screen_registered=false can_launch=false` from a closed phone, so the HUD notice is the reliable path).
- **Store prompts & destruction recovery:** `VEHICLE_GUARD` shows a world prompt near an owned active spawned vehicle (`STORE AIRCRAFT` / `STORE HELICOPTER` / `STORE BOAT`) using the same `GameUI.prompt` pattern as the hangar door prompt; pressing it deletes the active entity and returns it to storage. A 1 s fate monitor tracks active vehicles; if one disappears while the player is within 300 m it is marked `destroyed` in the ledger and the vehicle screen offers **Recover vehicle** for 10% of purchase price (min $250), required before Retrieve/Sell; if it disappears far away it quietly returns to storage. Ledger encodes reg + optional `D` flag after the existing fields (backward compatible).
- **Phone UI:** branded loading splash while the first `registry.open` call is pending; two-page photo card (photo page + branded spec/details card) with honest 2-dot indicator, Left/Right or click toggles pages; **Set GPS waypoint** added to the buy-property preview for unowned venues.
- **Live probe results:** probe90 bridge checks confirmed legacy save prices ($3,600 Wild Hog, $13,000 VCIA, $250 Kayak floor) and codes (`Tail no. N352TG` for LAZER, `Slip no. SL-0917` for Shasa), photo `specs` arrays serialized, and buy-property preview had Set GPS returning `GPS set to Wild Hog.`; probe94 confirmed retrieval row `Retrieved Calder Shasa at Brian's.` plus native tip; probe96 confirmed corrected legacy refunds ($425 Shasa = 50% of $850; $18k LAZER = 50% of $36k) and no false destruction/storage events.
- **Checks:** `luau-compile.exe --binary` exit 0 (register limit satisfied by grouping helpers into `PRICE`/`REG`/`EXTRA`/`VEHICLE_GUARD` tables); strict validator 0 errors/0 warnings; `node --check` clean; phone-kit host offline render verified the splash screen and spec-card page (d-pad Left toggled from photo to spec card).

## Latest fixes verified (2026-12-16 ~21:00 UTC): all six VCIA perimeter boom gates auto-open and hold open

- **Correction from user:** all six airport gates have **boom arms**, not regular fence/pedestrian gates. The earlier five-gate implementation opened the fence/pedestrian gate door models and missed the near-hangar **Customs / Border Control checkpoint** at `(-2394, -125)` entirely; the previously stored "gate leaf" IDs for Southwest/South/East and North Hangar have been replaced by the boom-arm IDs for all six gates.
- **Boom arm identification:** `MISC::GET_MODEL_DIMENSIONS` proved boom-arm model `0x42F0ADC2C85035DA` is `5.15 × 0.39 × 1.01 m`; the North Hangar gate variant `0x3807750FB8B315AD` has the same `5.15 × 0.38 × 1.01 m` dimensions. Both are in the world-door registry (2 arms at Hangar/Customs, 3 at North Hangar, 3 at West, 3 at Southwest, 3 at South, 4 at East).
- **Hangar / Customs locked arms:** probe50/68/73 found the two boom arms `0xE6E2F0A81B8EC6B7` and `0x47A65C1A0FEEA420` start locked (`0x1836001`). Calling `_REQUEST_SET_DOOR_FLAGS` and `_SET_DOOR_OPEN_RATIO` in the same tick did not raise them (probe71/72 ratio stayed `0.00`). Sending the unlock request `_REQUEST_SET_DOOR_FLAGS(id, true, 1, 0, 0)`, waiting ~1.5 s for the door record to rebuild (probe73), then calling `_SET_DOOR_OPEN_RATIO(id, 1.0, false, 2)` drove both arms to `1.00` (EA `0x3BFD`, target `0x3C00`, mode 2). `update_vcia_gates` now uses that staged unlock → wait 1.5 s → set-ratio sequence and retries until arms move.
- **Auto-close discovered:** probe75/76 showed the game releases a raised boom arm a few seconds later even while the player stays at the gate: the door record's target `+0xEE` resets `3C00 → 0000` and drive mode `+0x100` flips `2 → 0`, letting the arm fall closed sequentially (North Hangar all `1.00` at t=8–10 s, then `1.00,0.03,0.00` by t=14 s and all `0.00` by t=24 s). The mod logged no close and still had the gate marked open.
- **Hold-open fix:** while a gate is open and VCIA is owned (and within the 55 m close hysteresis), `update_vcia_gates` now re-asserts `_SET_DOOR_OPEN_RATIO(id, 1.0, false, 2)` on every 0.5 s control tick. Probe77 (periodic re-assert every 0.5 s at North Hangar for 26 s) kept all three arms at `1.00` throughout; without hold-open they dropped by t=14 s.
- **Final baked boom arm IDs in `AIRPORTS.vcia.gates`:** Hangar/Customs `(-2394, -125)`: `0xE6E2F0A81B8EC6B7`, `0x47A65C1A0FEEA420`; North Hangar `(-2776, -103)`: `0xC8A1D5EBE4D002AA`, `0x4CE563EC72C8E4A4`, `0xE89FD4358035BE1B`; West `(-3623, -104)`: `0x954CAB2CB74F5221`, `0xFB08571AAB491484`, `0x51B5AA7B50A1F700`; Southwest `(-3295, -1033)`: `0x248D52BA7D426F7F`, `0x4EF638854082B003`, `0xB40B577CB24BFCE2`; South `(-2665, -1351)`: `0x54616AA8337D4F33`, `0x07D4540875AD1B3C`, `0x0DD444811B7E7FBD`; East `(-1898, -1554)`: `0x70A0FC1E4C9A10B0`, `0x1D1AC251D89ADF59`, `0x7BD67B68C5F664F9`, `0x86E42540870D276A`.
- **Live verified (probe78):** final script held each of the six gates for 12 s; every boom arm read `1.00` (Hangar/Customs `1.00 1.00`; North Hangar, West, Southwest, South `1.00 1.00 1.00`; East `1.00 1.00 1.00 1.00`), each transition logged `opening/closing airport gate (<name>)` once, and after teleporting away East's four arms read `0.00 0.00 0.00 0.00`. Earlier probe68 daylight scripted-camera capture at Hangar/Customs showed the red/white arm raised vertically at ratio 1.0 and horizontal across the lane at ratio 0.0; visual re-check probe81 at North Hangar (daylight scripted camera, no probe door calls) captured the red/white striped boom arm standing vertically raised while the mod held the gate open.

## Latest fixes verified (2026-12-16 ~20:00 UTC): gate auto-open + radio/wanted departure fixes

- **Gate coordinates from gtabase map:** user supplied five perimeter gate coordinates around VCIA: North Hangar `(-2776, -103)`, West `(-3623, -104)`, Southwest `(-3295, -1033)`, South `(-2665, -1351)`, East `(-1898, -1554)`. All five were validated live by probe47/48 (teleporting to each coordinate loaded gate doors there; `OBJECT::_GET_DOOR_OPEN_RATIO` moved to ~1.0 on all leaves with `_SET_DOOR_OPEN_RATIO(id, 1.0, false, 2)` and back to ~0.0 with `0.0`).
- **Baked gate leaves (18 world-door IDs) in `AIRPORTS.vcia.gates`:** North Hangar `0xC8A1D5EBE4D002AA`, `0x4CE563EC72C8E4A4`, `0xE89FD4358035BE1B` (model `0x3807750FB8B315AD`); West `0x954CAB2CB74F5221`, `0xFB08571AAB491484`, `0x51B5AA7B50A1F700`; Southwest `0x74F9C1C2C88D5649`, `0x6A425501C82369E7`, `0xEC8A77AA954EF1B5`; South `0xC1CADF3319FFF1A8`, `0xAC4972B2FE08F4E2`, `0x693219B5D276CD72`; East `0xDA4B93C28FCBC476`, `0x341569E3ADB8466C`, `0xF9CFCE59F82413F6`, `0xA923489DCCE0B3F2`, `0xBB8C03B4F7F8C8FF`, `0xD63C267B5B25A7B7` (6 leaves, 0.98–1.00 after 3 s). Gates auto-open within 35 m of their gate coordinate and auto-close beyond 55 m while VCIA is owned; no registry scanning is involved.
- **VCIA access radius widened to 1800 m** so all five gates (the east gate is ~1567 m from Hangar 2) are inside the owned airport perimeter. Probe49 started inside with `wanted=0 maxwanted=0` and logged `opening/closing airport gate (...)` for every gate; all gate ratios reached `0.98–1.00` automatically.
- **Radio chatter + 4-star departure fixes added:** extra LAW suppression (`_SUPPRESS_LAW_DETECTION_FOR_PED`, `_SUPPRESS_WITNESS_REPORTS_FOR_PED`, `_SUPPRESS_WITNESSES_FOR_PED`), `PLAYER::SET_MAX_WANTED_LEVEL(0)` while protected (saved/restored), `AUDIO::_SET_AMBIENT_POLICE_REPORTS_DISABLED`, and departure protection that keeps suppression active while in an owned aircraft (model matched against the ledger) plus a 15 s grace after exiting it (10 s after leaving the airport otherwise). `CLEAR_PLAYER_WANTED_LEVEL` still runs every 0.2 s while protected. No script errors in probe49; game ~30 fps.

## Latest fixes verified (2026-12-16 ~19:00 UTC): owned airport workers/security non-hostile

- **Problem:** user still got harassed by airport security (including at the airport gates) and by the workers inside owned Autograph Aviation Hangar 2. Existing law suppression only stopped police/trespass wanted, not private/ambient peds targeting the player.
- **Global peacekeeper flag:** `apply_airport_law_suppression` now also toggles `PLAYER::SET_EVERYONE_IGNORE_PLAYER(ped, on)` (the VISE Peacekeeper "Everyone Friendly" native, `h,b->`) on entering/leaving an owned airport perimeter, alongside the existing `SET_POLICE_IGNORE_PLAYER` + LAW ignore/suppression flags. This covers airport gates, terminal, apron, security and workers while inside the owned perimeter.
- **Targeted nearby-ped pacifier:** every 0.5 s inside an owned airport, `PED::GET_PED_NEARBY_PEDS` (RAGE 9 managed scrArray, count at array header `+0x08`, capacity high half `+0x0C`, element size `+0x10`, 16-byte handles at array `+0x28`) is read and each nearby non-player ped is pacified once per entry: relationship groups set to `RESPECT` (1) toward each other when valid (`SET_RELATIONSHIP_BETWEEN_GROUPS`), `SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(ped, true)`, GTA VI 1.0.2.1 config flags 16/17/25 true, 33 false, 45/50 true, and combat attributes 7/8/13/16/22/23 false. If a nearby ped is still `IS_PED_IN_COMBAT(ped, playerPed)`, its task is cleared (`TASK::CLEAR_PED_TASKS`). Peds are never deleted or moved.
- **Live verified:** probe42 teleported to the terminal, fake gate point, and inside Hangar 2 at `(-2481, -64, 4.9)`. Found **6 Hangar 2 workers** (3 on the upstairs balcony around `(-2476,-53,11.6)`..`(-2484,-50,12.2)` and 3 on the floor `(-2439,-60,4.3)`..`(-2432,-97,4.1)`). Mod logged `owned airport staff/security set non-hostile (2 peds near VCIA)` as workers streamed in; probe confirmed all 6 had config flag 25 (`DisableMelee`) set true and `IS_PED_IN_COMBAT` false. Game ran ~40 fps during the probe; no script errors. Log line on entry is now `entered owned airport perimeter (vcia); airport staff/security non-hostile`.

## Latest fixes verified (2026-12-16 ~18:00 UTC): lag fixed + manual hangar doors

- **Lag root cause found and removed:** `scan_hangar_doors_for` (walking the world-door registry in Luau: 128 group reads + ~1,250 record reads via checked `vise.memory.read`) benchmarked at **~1,290 ms per scan** in probe37. With the mod rescanning every 1.5 s near VCIA it stalled the game script thread continuously, matching the 1–5 fps drop and the user's report ("near the hangar the game starts lagging").
- **Baked door ids:** VCIA Hangar 2 now carries `known_doors` for its two leaves (`0xF6DA479C8B82E752` / `0x22E263DD3051D112`) in the venue table, so no registry walk runs during play at VCIA. Probe38 after the fix: **48.5 fps** at the airport-center save spot, **39.2 fps** at the Hangar 2 helipad (before: 5–10 fps), **44.7 fps** at the 280 m ring. Log now says `hangar scan near VCIA: 2 door(s) found (known building doors)`.
- **Swing-safe setter:** the mod no longer re-issues `_SET_DOOR_OPEN_RATIO` while a door's ratio is changing (that reset the heavy leaf physics every retry, so the left leaf never finished opening). It waits 1.5 s after the unlock request before the first ratio call and only retries if the ratio has been stationary for 6 s.
- **Manual doors (default Closed):** Wing It's property screen now offers **Hangar doors: Closed / Open** (manual). Default is Closed: being near the hangar no longer opens anything until you ask. **In-world prompt:** standing at Hangar 2's green doors shows the native game prompt **`F  OPEN HANGAR DOOR`** / **`F  CLOSE HANGAR DOOR`**; pressing F toggles the door mode and logs `opening/closing hangar doors at VCIA`. Confirmed live: prompt rendered in-game over the Hangar 2 doors and user pressed F to open the door. The prompt is created only while VCIA is owned and is removed on unload.

## Latest fixes verified (2026-12-16 ~09:00–09:45 UTC): real VCIA hangar + doors

- **Owned VCIA hangar mapped to the real building:** `vcia` now anchors to **Autograph Aviation Hangar 2** (the large green-door hangar on the west ramp, `(-2493.35, -106.85, 4.5)`), not the old airport-center spot. Property blip / Set GPS waypoint use the building; the property screen shows `Autograph Aviation Hangar 2`.
- **Helipad + apron spawns:** the yellow helipad ring directly in front of Hangar 2 was measured from a live scripted-camera capture as `(-2501.6, -136.2, 4.5)` (ring diameter ~12.5 m). `CALIBRATED_SLOTS.vcia` now uses the helipad as slot 1 for helicopters and three open-apron slots for planes (`helipad = true` shifts fixed-wing aircraft off the pad). Owned/stored aircraft blips and retrieval waypoints use those slots.
- **Hangar door discovery fixed:** resolved the relocated game image base (`0x7FFB36F00000` live) from a HUD localized-text pointer, switched the door-model table from wrong 32-bit JOAAT keys to the real 64-bit MM3-64 model hashes (`prop_am_door_hangar_04a_l` `0x0B9A2CBB6BDA8AE3`, `..._r` `0xDF673116CE4CCA2D`), and used packed sector-local door coordinates. VCIA scans a 65 m door radius around Hangar 2.
- **Hangar 2 doors live-confirmed:** autograph Hangar 2 pair IDs `0xF6DA479C8B82E752` (left) and `0x22E263DD3051D112` (right). Initial flags `0x01000001`; `_REQUEST_SET_DOOR_FLAGS(id, true, 1, 0, 0)` cleared them to `0x01000000`, then `_SET_DOOR_OPEN_RATIO(id, 1.0, false, 2)` drove both to `1.000` and the doors visibly opened with the hangar interior exposed (live scripted-camera capture); `0.0` closed them again. The mod no longer skips `0x01000001`; smoke log shows `hangar scan near VCIA: 2 door(s) found` → `opening hangar doors at VCIA` and raw records showed both doors `target=3C00 (1.0), mode=2`.
- **Leave-close guard:** in Auto/Closed mode, if you leave the apron quickly/teleport away, the mod now sends one close target for any door still aimed open.
- **Startup smoke:** VISE 5/5 plugins, phone-kit 0.3.0 loaded, both home tiles, `leonida_registry: ready`, story-save ledger loaded, owned VCIA airport access active, map blips ready, no script errors; game stopped and player position restored to the original save spot.

## Earlier fixes verified (2026-12-16 ~08:15–08:27 UTC)

- **Automatic venue coordinates:** an in-game calibration scan auto-resolved every marina boat berth (deep water) and every airport aircraft slot (flat dry apron/runway), now baked into `CALIBRATED_SLOTS` in `scripts/leonida_registry.luau`; dynamic scan code remains as fallback for custom venues.
- **Spawn finder:** `VEHICLE::GET_CLOSEST_VEHICLE` did not reliably find boats in 1.0.2.1; replaced with the VISE cookbook ItemSet path (`CREATE_ITEMSET` → `_GET_ENTITIES_NEAR_POINT` → `GET_INDEXED_ITEM_IN_ITEMSET` → `_GET_VEHICLE_FROM_INDEXED_ITEM` → model hash check). Probe confirmed the created Shasa was found via ItemSet.
- **Active limits:** max 2 active aircraft + 2 active boats, max 1 per venue; oldest non-occupied active vehicle is auto-returned to storage, player-occupied vehicles are never despawned. See README.
- **Final startup smoke:** VISE loaded 5/5 plugins, phone-kit 0.3.0 loaded, both home tiles landed, `leonida_registry: ready`, story-save ledger loaded, `map blips ready` (using baked slots for owned Brian's + Shasa), no errors; game stopped cleanly.

## Earlier live smoke (2026-12-16 ~07:29–07:30 UTC)

- VISE loaded **5/5 plugins** (`phone-kit.asi`, `vise-luau`, `vise-menu`, `vise-mnk`, `vise-vfs`); phone-kit plugin logged `plugin ready (keyboard on)` and started `plugins\PhoneKit\phone-kit-host.exe` on first app open.
- `[phone-kit] 0.3.0 loaded`; both tiles landed on the home grid (`[phone-kit] app berth-control on the home screen`, `[phone-kit] app wing-it on the home screen`).
- `leonida_registry: ready (Wing It + Berth Control via phone-kit)`; story-save ledger loaded; map blips ready.
- **Berth Control was opened live from its tile**: host logged `opened berth-control`, the page's `registry.open` call reached Luau (`leonida_registry: opened marine (berth-control)`), and frames `f1..f5` (690 × 1206) were loaded into the handset render target. Live frame `f5` showed real balances ($101,282 bank / $11,499 cash), `8:55 pm` clock, catalogue rows with photos, and the single-row highlight moved down three rows. No page, script or runtime errors.
- The smoke script auto-stopped BOOTLEG after its settle window; the log is saved as `logs\live-phonekit-smoke.log` and the previous log as `logs\vise.pre-phonekit-20261216-072954.log`.

Live play confirmed both Wing It and Berth Control open on the handset. First visual feedback fixes applied afterwards (game closed during sync):

- **Square top corners** — the handset screen is square-cornered; the header PNGs had rounded transparent corners that showed paper wedges at the top. Both header arts were regenerated opaque/square with calmer gradients.
- **Lower glare / less washed-out white** — paper and cards are now soft warm/cool greys instead of near-white/pure white; brand fills, prices and accent text are muted; photos are dimmed 12% and slightly desaturated.

- **Row selection fix** — clicking/selecting a vehicle, hangar or berth opened/acted on the row above it: the page sent a 0-based DOM row index to 1-based Luau rows. `app.js` now sends `data-row + 1` for activation and chooser left/right (all selectable rows).
- **Testing prices** — all vehicle/venue prices scaled to 2% of list (rounded to $50; vehicles min $250, venues min $1,000) and registration fees min $100 (unlisted $150 boat / $300 heli / $500 plane) so every flow is affordable on the ~$112k test balance. Set `TEST_PRICE_SCALE = 1.0` etc. to restore full prices.

Still to verify in normal play after the visual pass: Wing It/ Berth Control screens and choosers, buying/registering/retrieving/selling, map blips, hangar door scan/open/close, airport access, save reload.

## Fast iteration while testing

VISE hot-reloads top-level `.luau` scripts in `Project-Kovak\scripts`. After editing source in this project, sync it into the live install:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\sync-live.ps1
```

While BOOTLEG is running the script only copies scripts/scripts assets (no plugin/host swap). `phone_kit_runtime.luau` hot reloads; app pages are read from `scripts\phone_kit\apps\` each time an app opens, so `index.html`/`app.js`/`app.css` edits are picked up on the next open. Close the game before syncing a changed `phone-kit.asi` or host.

Logs to watch:

- `Project-Kovak\vise.log` — VISE, plugins, phone-kit runtime (`[phone-kit] ...`), and mod (`leonida_registry: ...`) lines.
- `Project-Kovak\phone_kit_host.log` (or `Project-Kovak\logs\phone_kit_host.log`) — WebView2 host log (app scan, open, page errors, calls).
- `Project-Kovak\logs\play.log` — BOOTLEG runtime log.

## Launch

Use the desktop shortcut **Grand Theft Auto VI (BOOTLEG)** or run `Project-Kovak\launch-bootleg.cmd`.

Expected `vise.log` startup lines with phone-kit installed:

- `[phone-kit] 0.3.0 loaded` (from `phone_kit_runtime.luau`)
- `[phone-kit] app berth-control on the home screen` and `[phone-kit] app wing-it on the home screen` (once the host answers the runtime's hello; the host starts when script ticking begins / on first open)
- `leonida_registry: ready (Wing It + Berth Control via phone-kit)`
- `leonida_registry: loaded story-save ledger`
- `leonida_registry: map blips ready ...`

The two tiles are added by phone-kit (`pk_wing-it`, `pk_berth-control`) with icons from `scripts\phone_kit\apps\*\icon.png`.

## Checklist

1. **Phone tiles**
   - Open the phone (D-pad Up on pad; keyboard mapping `DpadUp = Up` if using VISE MnK).
   - On the home grid check for **Wing It** and **Berth Control** tiles with their round icons.
   - Open each app from its tile.

2. **On the handset screen (not an overlay)**
   - The app must appear **on the phone's own screen in the player's hand**, replacing the home grid while open — no panel floating beside the phone.
   - `vise.log` should show `[phone-kit] opened wing-it` / `opened berth-control`; the host log shows `opened wing-it`, frame lines only when the page changes.
   - `vise.log` must **not** show `VISE overlay is unavailable` or old `phone UI drawing ...` lines; the old overlay renderer is gone.

3. **App UI / photos / controls**
   - Check header art, status-bar clock (`2:32 pm` style), balance card, thumbnails on My aircraft/boats, Buy aircraft/boats and venues, and the hero photo card on order / buy property / vehicle detail / sell / property screens.
   - **D-pad / arrows**: highlight moves row to row, skipping headers/balance/notes/photos/info; list scrolls to keep the highlight visible.
   - **A / Enter**: activates the highlighted row.
   - **Left / Right** on a chooser (`Hangar`, `Hangar doors`, `Home hangar/berth`): value changes and the row stays highlighted.
   - **B / Backspace**: on an inner screen goes back one screen to the app main screen; on the main screen closes the app back to the phone home grid.
   - Footer key caps match the active device (`ENTER/BKSP`, `A/B`, `X/O`).
   - If an app page fails to answer, it shows `Leonida Registry is not responding.` — check `phone_kit_host.log` and `vise.log` for the `registry.*` call error.

4. **Buying and owning**
   - Buy a hangar (testing price: Wild Hog Airfield `$3.6k`, or VCIA `$13k`) and a berth (Brian's Marina `$2.4k`). All list prices and fees are scaled to 2% for testing (`TEST_PRICE_SCALE = 0.02` in the script); full list prices are kept as `list_price`.
   - Venue anchors are automatic: marinas scan for deep water (depth >= 1.2 m) near the POI; airports scan for a flat dry apron (normal.z >= 0.92 with flat neighbours). The berth/hangar blip, stored-vehicle blip and retrieval waypoint all use the resolved slot, not the street POI.
   - **Active limits**: max 2 active aircraft + 2 active boats, and max 1 active per venue. Retrieving a second vehicle at the same venue (or over the cap) returns the previous active non-occupied vehicle to storage automatically. A vehicle you are sitting in is not despawned; the mod refuses and shows a notice instead.
   - Buy an aircraft/boat or register the current one; check it appears in My aircraft/boats with a photo.
   - Retrieve it: it should appear at the venue's resolved water/apron slot (for Brian's, the open-water berth about 105 m north-west of the street POI at `-2616.2, -5847.9`, water depth 2.2 m) and set a GPS waypoint on it; a `Retrieved ...` notice appears in the app when the spawn job finishes (the finder uses a fresh ItemSet near the spawn point and filters by model hash).
   - Sell it (50% refund) and confirm balance updates.

5. **Map blips**
   - Open pause map / radar: owned hangar shows a pink hangar tile; owned berth a periwinkle anchor tile; owned aircraft/helicopter/boat their plane/heli/boat tiles.
   - Live spawned vehicles move with the vehicle; stored vehicles sit near their home venue.
   - They should appear under the game's Safehouses filter like garages. Labels should read e.g. `VCIA Hangar`, `Lapwing Mallard`.

6. **Hangar doors**
   - Drive/fly to an owned airport hangar (VCIA = Autograph Aviation Hangar 2 on the west ramp; look for the green `HANGAR 2` sign and yellow helipad ring). Doors are **manual and default Closed** — approaching the hangar must NOT open them and must NOT lag the game.
   - Watch `vise.log` for `hangar scan near VCIA: 2 door(s) found (known building doors)` and `hangar door 0xF6DA479C8B82E752 (prop_am_door_hangar_04a_l) near VCIA` / `...0x22E263DD3051D112 (prop_am_door_hangar_04a_r)...`. No repeated registry scans should appear after this.
   - Walk up to the green doors: the native prompt **`F OPEN HANGAR DOOR`** appears; press F to open, wait for the leaves to swing, and press F again (text becomes `F CLOSE HANGAR DOOR`) to close. Watch for `opening hangar doors at VCIA` / `closing hangar doors at VCIA`.
   - Open Wing It -> owned VCIA property -> **Hangar doors: Closed / Open**: changing to Open should open the doors even from a distance; Closed should shut them and shut any door left open after leaving.
   - Confirm normal frame rate near the hangar (previously 1–5 fps from repeated 1.3 s registry scans; expected normal airport fps).
   - Open the owned hangar row in Wing It → property screen → **Hangar doors** (left/right changes it):
     - `Closed` holds them shut; `Open` holds them open; `Auto` opens near and closes on leaving.
   - If no doors open, note the log lines (`hangar doors unavailable (game image base not resolved)` means base resolution failed; wrong registry/object offsets would show `0 door(s) found`). This is the most likely area needing live calibration.

7. **Airport access & persistence**
   - Inside an owned airport, airport trespass police response should stay suppressed and any wanted stars raised while crossing the perimeter should clear within ~0.2 s; leaving restores normal law response. Watch `vise.log` for `entered owned airport perimeter (<venue>)` and `cleared trespass wanted level inside owned airport (<venue>)`.
   - **Aircraft/boat tracker removal:** retrieve or register an aircraft/boat and check `vise.log` for `tracker strip <name> slot before=... after=0`. Flying/driving an owned aircraft/boat should no longer set wanted stars; if `after` is still non-zero, note it for the tracker-free-preset fallback.
   - Save/reload and check owned property/vehicles and blips reload from the story save.

## Logs

- `Project-Kovak\vise.log` — VISE, plugin, phone-kit runtime, and mod `vise.log(...)` lines.
- `Project-Kovak\phone_kit_host.log` — phone-kit web host (WebView2) log.
- `Project-Kovak\logs\play.log` — BOOTLEG runtime log.
- Do not edit installed plugin/host files while the game is running.

## Rollback

Close the game, then remove `vise.ini`, `vise_core.dll`, `ViceHook.dll`, `xinput1_4.dll`, `profiles\`, `plugins\` (including `phone-kit.asi` and `PhoneKit\`), `scripts\lib\`, `scripts\leonida_registry.luau`, `scripts\leonida_registry\`, `scripts\phone_kit_runtime.luau`, `scripts\phone_kit\`, and restore saves from the backup folder above if needed. Settings (`data\7952987A\settings.ini`, hash `816498094774894743C0FC003A70EAEA4A0CAE2160A21B532A4FFF86723CAC3C`), bindings (`Sprint = none`), and launch scripts were left untouched.
