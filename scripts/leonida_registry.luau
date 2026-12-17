-- Leonida Registry for GTA VI 1.0.2.1 (VISE Luau)
-- Phone-first aircraft, boat and superyacht ownership: Wing It + Berth Control + Yachts Baby.
--
-- Open the in-game phone. Three home-screen apps are added:
--   Wing It       - aircraft registry, hangars, airport access ("Just file it and fly.")
--   Berth Control - boat registry, marina berths ("No slip-ups.")
--   Yachts Baby   - buy-only static GTA VI superyachts (Calypso, Otaria, Undaunted)
--                   at their real moorings ("Because you're worth it.")
--
-- Ownership is stored inside the current story save via vise.gameui.save_get/save_set.
-- Buying a hangar unlocks that airport as an aircraft home base and suppresses
-- airport trespass police response while you are inside its perimeter.
-- No F-key menu is used; navigation is the normal phone UI (arrow keys/D-pad,
-- Enter/A, Backspace/B).

local GameUI = nil
do
    local ok_gui, gui = pcall(require, "game_ui") -- vise-validate: ignore (VISE built-in library)
    if ok_gui and type(gui) == "table" then
        GameUI = gui
    end
end

local DATA = require("leonida_registry_data")

local SAVE_NAME = "Leonida Registry"
local SAVE_TAG = "LR1"
local SLOTS_PER_PROPERTY = 4
local MAX_VEHICLES = 64
-- Concurrency: keep retrieved/active aircraft and boats from piling up. Stored vehicles
-- can be many (4 per venue), but only 2 may be spawned per app and 1 per venue at a time.
local MAX_ACTIVE_PER_APP = 2
local MAX_ACTIVE_PER_VENUE = 1

-- VISE 1.0.2.1 verified currency pathset hashes.
local WALLET = 0x96F2DE61 -- PATHSET_PLAYER_CURRENCY
local BANK = 0x545AA73A -- PATHSET_PLAYER_CURRENCY_BANK

-- Pricing: public saves use the full list prices in the tables below. Saves created
-- with the v0.1.0 2% testing scale are migrated automatically (ledger line "S|0.02")
-- and keep their scaled prices. Set vise.storage key "price_scale" to a number
-- (for example 0.02) to force a dev/test scale on a local save.
local PRICE = {
    full = 1.0,
    legacy = 0.02,
    step = 50,
    vehicle_min = 250,
    venue_min = 1000,
    fee_min = 100,
}

function PRICE.scale(value, min_price, scale)
    local s = tonumber(scale) or PRICE.full
    local base = tonumber(value) or 0
    if s >= 0.999 then
        return math.max(0, math.floor(base + 0.5))
    end
    local scaled = math.floor(base * s / PRICE.step + 0.5) * PRICE.step
    return math.max(min_price or PRICE.vehicle_min, scaled)
end

local function fit(text, max_len)
    local s = tostring(text or "")
    if #s <= max_len then
        return s
    end
    return string.sub(s, 1, math.max(1, max_len - 2)) .. ".."
end

local function sanitize_label(text)
    local s = string.gsub(tostring(text or ""), "[^%w%s%-_().]", "")
    s = string.match(s, "^%s*(.-)%s*$") or ""
    if s == "" then
        s = "Unlisted"
    end
    return fit(s, 28)
end

local function format_money(value)
    local n = math.max(0, math.floor(tonumber(value) or 0))
    local s = tostring(n)
    local formatted = s
    local out = string.gsub(s, "^(-?)(%d+)$", function(sign, digits)
        local rev = string.reverse(digits)
        local parts = {}
        for i = 1, #rev, 3 do
            table.insert(parts, string.sub(rev, i, i + 2))
        end
        local joined = table.concat(parts, ",")
        return sign .. string.reverse(joined)
    end)
    if type(out) == "string" then
        formatted = out
    end
    return "$" .. formatted
end

local function price_short(value)
    local n = math.max(0, math.floor(tonumber(value) or 0))
    if n >= 1000000 then
        return string.format("$%.2fM", n / 1000000)
    elseif n >= 10000 then
        return string.format("$%dk", math.floor(n / 1000 + 0.5))
    elseif n >= 1000 then
        return string.format("$%.1fk", n / 1000)
    end
    return "$" .. tostring(n)
end

local REG = { letters = "ABCDEFGHJKLMNPQRSTUVWXYZ" }

function REG.hash(text)
    local h = 2166136261
    local s = tostring(text or "")
    for i = 1, #s do
        h = (h * 131 + string.byte(s, i)) % 2147483647
    end
    return h
end

function REG.sanitize(text)
    local s = string.upper(tostring(text or ""))
    s = string.gsub(s, "[^A-Z0-9%-]", "")
    if #s < 3 or #s > 10 then
        return nil
    end
    return s
end

-- Tail number for aircraft/helicopters (N472LR style), slip code for boats (SL-4821),
-- hull number for yachts (YB-4821).
function REG.code(kind, seed_text, used)
    for attempt = 0, 63 do
        local h = REG.hash(tostring(seed_text or "") .. ":" .. tostring(attempt))
        local code
        if kind == "yacht" then
            code = string.format("YB-%04d", h % 10000)
        elseif kind == "boat" then
            code = string.format("SL-%04d", h % 10000)
        else
            local digits = 100 + (h % 900)
            local a_idx = math.floor(h / 1000) % #REG.letters + 1
            local b_idx = math.floor(h / 37000) % #REG.letters + 1
            code = string.format(
                "N%d%s%s",
                digits,
                string.sub(REG.letters, a_idx, a_idx),
                string.sub(REG.letters, b_idx, b_idx)
            )
        end
        if used == nil or used[code] == nil then
            if used ~= nil then
                used[code] = true
            end
            return code
        end
    end
    if kind == "yacht" then
        return "YB-0001"
    end
    return if kind == "boat" then "SL-0001" else "N100AA"
end

function REG.label(kind)
    if kind == "yacht" then
        return "Hull no."
    elseif kind == "boat" then
        return "Slip no."
    end
    return "Tail no."
end

local function split_text(text, sep)
    local out = {}
    local start = 1
    while true do
        local i = string.find(text, sep, start, true)
        if i == nil then
            local part = string.sub(text, start)
            if #part > 0 then
                table.insert(out, part)
            end
            break
        end
        local part = string.sub(text, start, i - 1)
        if #part > 0 then
            table.insert(out, part)
        end
        start = i + #sep
    end
    return out
end

-- ---------------------------------------------------------------------------
-- Venues (coordinates from VISE's 1.0.2.1 Leonida POI catalog)
-- ---------------------------------------------------------------------------

local AIRPORTS = DATA.airports

local MARINAS = DATA.marinas

-- Yachts Baby private anchorages: free choice with every yacht (no property purchase).
-- IDs reuse the shipped marina venue photos and calibrated deep-water slots; only the
-- display names are upgraded to private-club addresses.
local YACHT_ANCHORAGES = DATA.yacht_anchorages

local VENUES = { aero = AIRPORTS, marine = MARINAS, yacht = YACHT_ANCHORAGES }

for _, list in ipairs({ AIRPORTS, MARINAS }) do
    for _, venue in ipairs(list) do
        venue.list_price = venue.price
    end
end

local function venue_by_id(app, id)
    for _, venue in ipairs(VENUES[app]) do
        if venue.id == id then
            return venue
        end
    end
    return nil
end

-- ---------------------------------------------------------------------------
-- Verified 1.0.2.1 vehicle catalog (VISE showcase vehicle catalog hashes)
-- ---------------------------------------------------------------------------

local CATALOG = {
    -- Boats & watercraft (30)
    { id = "kayak", label = "Crest Kayak", kind = "boat", hash = "0x590417B30B283C70", price = 3500 }, -- vise-validate: model-hash
    { id = "inflatableflamingo", label = "Inflatable Flamingo", kind = "boat", hash = "0x3B2B126772B99471", price = 4500 }, -- vise-validate: model-hash
    { id = "inflatabletowring", label = "Inflatable Towring", kind = "boat", hash = "0xB65A13C589DAA389", price = 5000 }, -- vise-validate: model-hash
    { id = "seashark", label = "Hydroblast", kind = "boat", hash = "0x22E9AE3CD4DC5EFF", price = 12000 }, -- vise-validate: model-hash
    { id = "azure", label = "Seashark Azure", kind = "boat", hash = "0x56A1339AB42CC155", price = 14000 }, -- vise-validate: model-hash
    { id = "sedna", label = "Seashark Sedna", kind = "boat", hash = "0x5C11A6E01395A464", price = 16000 }, -- vise-validate: model-hash
    { id = "airgator", label = "Airgator Airboat 09", kind = "boat", hash = "0x10880FEC5B245C35", price = 28000 }, -- vise-validate: model-hash
    { id = "dinghy", label = "Dingus Como", kind = "boat", hash = "0xCA0D7CD291657C2A", price = 32000 }, -- vise-validate: model-hash
    { id = "nepa", label = "Dingus Nepa", kind = "boat", hash = "0x32C29D59D28ACF7A", price = 38000 }, -- vise-validate: model-hash
    { id = "shasa", label = "Calder Shasa", kind = "boat", hash = "0x59428F74A4FF74E6", price = 42000 }, -- vise-validate: model-hash
    { id = "skivvy", label = "Lure Predator L20S", kind = "boat", hash = "0xAF87F68524660D3C", price = 48000 }, -- vise-validate: model-hash
    { id = "rhode", label = "Rugger Rhode", kind = "boat", hash = "0x9B5FFA9D722EF2D7", price = 55000 }, -- vise-validate: model-hash
    { id = "crake", label = "Decker Crake", kind = "boat", hash = "0x785D0AEFE4DFABBB", price = 68000 }, -- vise-validate: model-hash
    { id = "torlan", label = "Calder Torlan", kind = "boat", hash = "0x132AA45AE110FEDB", price = 75000 }, -- vise-validate: model-hash
    { id = "calder", label = "Calder CB69", kind = "boat", hash = "0x7929BE798B1D0469", price = 85000 }, -- vise-validate: model-hash
    { id = "dibnah", label = "Calder Dibnah", kind = "boat", hash = "0x253F459366E7DC59", price = 95000 }, -- vise-validate: model-hash
    { id = "flatdeck", label = "Hulls Flatdeck", kind = "boat", hash = "0xC5BD523449A93C6F", price = 110000 }, -- vise-validate: model-hash
    { id = "fortune", label = "Rugger Fortune", kind = "boat", hash = "0x14B868D41CBF2B96", price = 125000 }, -- vise-validate: model-hash
    { id = "hemming", label = "Rugger Hemming", kind = "boat", hash = "0x743D62FABE07D567", price = 140000 }, -- vise-validate: model-hash
    { id = "jetmax", label = "Jetmax", kind = "boat", hash = "0x71C465A140565342", price = 165000 }, -- vise-validate: model-hash
    { id = "seacab", label = "Hulls Seacab", kind = "boat", hash = "0x00408EADCA42BEF4", price = 180000 }, -- vise-validate: model-hash
    { id = "lurepredator", label = "L35P", kind = "boat", hash = "0x4788466D317AC90C", price = 195000 }, -- vise-validate: model-hash
    { id = "cretacean", label = "Rugger Cretacean", kind = "boat", hash = "0xEB823EA1DAEE0460", price = 220000 }, -- vise-validate: model-hash
    { id = "squalo", label = "Shitzu Squalo", kind = "boat", hash = "0x1894B0C683E7E218", price = 250000 }, -- vise-validate: model-hash
    { id = "pontoon", label = "Hulls Pontoon", kind = "boat", hash = "0x786497C08FD081F8", price = 290000 }, -- vise-validate: model-hash
    { id = "yakuruna", label = "Calder Yakuruna", kind = "boat", hash = "0x13BE53D008CE965F", price = 340000 }, -- vise-validate: model-hash
    { id = "bombora", label = "Bombora S23 CCS", kind = "boat", hash = "0xC82C4ABAAC7897A2", price = 390000 }, -- vise-validate: model-hash
    { id = "speeder700gt", label = "Speeder 700 GT", kind = "boat", hash = "0xEED924E131E0F119", price = 450000 }, -- vise-validate: model-hash
    { id = "marquis", label = "Calder Marquis", kind = "boat", hash = "0xBACEFD457E065833", price = 520000 }, -- vise-validate: model-hash
    { id = "seaenchantress", label = "Sea Enchantress", kind = "boat", hash = "0x1D607A69053F1E1D", price = 650000 }, -- vise-validate: model-hash

    -- Helicopters (8)
    { id = "maverick", label = "Buckingham Maverick", kind = "heli", hash = "0x7261F9EAA39B720E", price = 450000 }, -- vise-validate: model-hash
    { id = "seasparrow", label = "Nagasaki Sea Sparrow", kind = "heli", hash = "0xA71A14DE62ABC578", price = 550000 }, -- vise-validate: model-hash
    { id = "buzzard", label = "Bottcher Buzzard", kind = "heli", hash = "0x964E35F77D2E6F77", price = 650000 }, -- vise-validate: model-hash
    { id = "annihilator", label = "Annihilator", kind = "heli", hash = "0x1D2791CEE56C976B", price = 750000 }, -- vise-validate: model-hash
    { id = "swift", label = "Buckingham Swift", kind = "heli", hash = "0x82DB2B6C2C21A79A", price = 800000 }, -- vise-validate: model-hash
    { id = "supervolito", label = "SuperVolito", kind = "heli", hash = "0x1B71D2901009EB57", price = 900000 }, -- vise-validate: model-hash
    { id = "volatus", label = "Buckingham Volatus", kind = "heli", hash = "0xD1AC77F0E14DBC67", price = 950000 }, -- vise-validate: model-hash
    { id = "cargobob", label = "Hauners Cargobob", kind = "heli", hash = "0x27169B29EB40B641", price = 1100000 }, -- vise-validate: model-hash

    -- Planes (10 + P-996 LAZER)
    { id = "dodo", label = "Mammoth Dodo", kind = "plane", hash = "0xAFBE251620DAF34D", price = 240000 }, -- vise-validate: model-hash
    { id = "mallard", label = "Lapwing Mallard", kind = "plane", hash = "0xF9C61F0E90752BED", price = 300000 }, -- vise-validate: model-hash
    { id = "duster", label = "Bottcher Duster", kind = "plane", hash = "0xA44599A225B944EE", price = 320000 }, -- vise-validate: model-hash
    { id = "mammatus", label = "Lapwing Mammatus", kind = "plane", hash = "0x67A1CBFE0ADDFD54", price = 380000 }, -- vise-validate: model-hash
    { id = "duster2", label = "Lapwing 300-H", kind = "plane", hash = "0x01707A893E970344", price = 420000 }, -- vise-validate: model-hash
    { id = "nimbus", label = "Lapwing Nimbus", kind = "plane", hash = "0xE083106878133705", price = 850000 }, -- vise-validate: model-hash
    { id = "shamal", label = "Buckingham Shamal", kind = "plane", hash = "0xA12D0ADFB58E0BC1", price = 950000 }, -- vise-validate: model-hash
    { id = "216cstreamer", label = "Streamer 216-C", kind = "plane", hash = "0xA10BB1F7EDA7D841", price = 1200000 }, -- vise-validate: model-hash
    { id = "jet", label = "Bottcher 020", kind = "plane", hash = "0x719E595BD68E4625", price = 1500000 }, -- vise-validate: model-hash
    { id = "jet2", label = "Bottcher 015A", kind = "plane", hash = "0xC4B9356855245200", price = 1700000 }, -- vise-validate: model-hash
    { id = "lazer", label = "Hauners P-996 LAZER", kind = "plane", hash = "0x6C0088BE0B1440A1", price = 1800000 }, -- vise-validate: model-hash
}

-- Yachts Baby catalog: the real static GTA VI superyachts (Calypso, Otaria and the
-- Undaunted cartel yacht) sold buy-only at their authentic in-game moorings. Buying one
-- requests its real map layer (IPL) so the actual superyacht appears in the world.
local YACHT_CATALOG = DATA.yacht_catalog
local LEGACY_YACHT_TO_BOAT = {
    y_shasa = "shasa", y_torlan = "torlan", y_cb69 = "calder",
    y_dibnah = "dibnah", y_yakuruna = "yakuruna", y_marquis = "marquis",
}

for _, entry in ipairs(YACHT_CATALOG) do
    table.insert(CATALOG, entry)
end

local CATALOG_BY_ID = {}

local function app_of_kind(kind)
    if kind == "yacht" then
        return "yacht"
    elseif kind == "boat" then
        return "marine"
    end
    return "aero"
end

local function registration_fee_for(entry)
    local base = math.floor((entry.price or 0) * 0.05 / PRICE.step + 0.5) * PRICE.step
    return math.max(PRICE.fee_min, base)
end

for _, entry in ipairs(CATALOG) do
    entry.list_price = entry.price
    entry.app = app_of_kind(entry.kind)
    CATALOG_BY_ID[entry.id] = entry
end

function PRICE.apply(scale)
    local s = tonumber(scale) or PRICE.full
    if s <= 0 then
        s = PRICE.full
    end
    for _, list in ipairs({ AIRPORTS, MARINAS }) do
        for _, venue in ipairs(list) do
            venue.price = PRICE.scale(venue.list_price, PRICE.venue_min, s)
        end
    end
    for _, entry in ipairs(CATALOG) do
        entry.price = PRICE.scale(entry.list_price, PRICE.vehicle_min, s)
        entry.fee = registration_fee_for(entry)
    end
end

PRICE.apply(PRICE.full)

-- Vehicle and venue photos shipped with the mod (real GTA VI captures).
-- These paths are served to the phone-kit page from scripts/phone_kit/leonida_registry/.
local function vehicle_photo(catalog_id, kind, thumb)
    local sub = if thumb then "thumbs/" else ""
    local file = nil
    if catalog_id ~= nil and catalog_id ~= "" then
        local entry = CATALOG_BY_ID[tostring(catalog_id)]
        local photo_id = if entry ~= nil and entry.photo ~= nil then tostring(entry.photo) else tostring(catalog_id)
        file = photo_id .. ".jpg"
    elseif kind == "yacht" or kind == "boat" then
        file = "generic_boat.jpg"
    elseif kind == "heli" or kind == "plane" then
        file = "generic_" .. kind .. ".jpg"
    else
        file = "generic_plane.jpg"
    end
    return "leonida_registry/photos/vehicles/" .. sub .. file
end

local function vehicle_thumb(catalog_id, kind)
    return vehicle_photo(catalog_id, kind, true)
end

local function venue_photo(app, venue_id, thumb)
    local fallback = if app == "marine"
        then "brians"
        elseif app == "yacht"
            then "vc_boat_storage"
            else "vcia"
    local sub = if thumb then "thumbs/" else ""
    return "leonida_registry/photos/venues/" .. sub .. tostring(venue_id or fallback) .. ".jpg"
end

local function venue_thumb(app, venue_id)
    return venue_photo(app, venue_id, true)
end

local function custom_registration_fee(kind)
    if kind == "boat" then
        return 150
    elseif kind == "heli" then
        return 300
    end
    return 500
end

local function kind_label(kind)
    if kind == "yacht" then
        return "Superyacht"
    elseif kind == "boat" then
        return "Boat"
    elseif kind == "heli" then
        return "Helicopter"
    elseif kind == "plane" then
        return "Aircraft"
    end
    return "Vehicle"
end

local function property_noun(app)
    if app == "aero" then
        return "Hangar"
    elseif app == "yacht" then
        return "Anchorage"
    end
    return "Berth"
end

local function property_noun_plural(app)
    if app == "aero" then
        return "Hangars"
    elseif app == "yacht" then
        return "Anchorages"
    end
    return "Marina berths"
end

local function vehicle_noun(app)
    if app == "aero" then
        return "aircraft"
    elseif app == "yacht" then
        return "yachts"
    end
    return "boats"
end

local function register_hint(app)
    if app == "aero" then
        return "Sit in an aircraft to register."
    elseif app == "yacht" then
        return "Yachts are bought, never registered."
    end
    return "Sit in a boat to register."
end

-- ---------------------------------------------------------------------------
-- Ledger & persistence (per story save, with a storage fallback for offline runs)
-- ---------------------------------------------------------------------------

local ledger = {
    props = { aero = {}, marine = {}, yacht = {} },
    vehicles = {},
    price_scale = PRICE.full,
}

-- ---------------------------------------------------------------------------
-- v0.2 aircraft / boat workshop: paints, factory body/livery styles, tuning
-- ---------------------------------------------------------------------------
local CUSTOM = {
    palette = {
        { name = "Factory", r = nil, g = nil, b = nil },
        { name = "Vice Pink", r = 255, g = 35, b = 136 },
        { name = "Sunset Orange", r = 255, g = 120, b = 40 },
        { name = "Ocean Teal", r = 20, g = 180, b = 200 },
        { name = "Cobalt Blue", r = 30, g = 80, b = 200 },
        { name = "Emerald", r = 20, g = 138, b = 82 },
        { name = "Rosso Red", r = 200, g = 29, b = 37 },
        { name = "Midnight", r = 26, g = 34, b = 51 },
        { name = "Pearl White", r = 244, g = 240, b = 233 },
        { name = "Gold", r = 220, g = 178, b = 69 },
        { name = "Violet", r = 128, g = 60, b = 200 },
        { name = "Lime", r = 120, g = 220, b = 40 },
        { name = "Graphite", r = 70, g = 74, b = 80 },
    },
    power = {
        { label = "Stock", mult = 1.00, price = 0 },
        { label = "Stage 1 +15%", mult = 1.15, price = 4000 },
        { label = "Stage 2 +30%", mult = 1.30, price = 9000 },
        { label = "Stage 3 +50%", mult = 1.50, price = 16000 },
    },
    speed = {
        { label = "Stock", pct = 0.0, price = 0 },
        { label = "Stage 1 +10%", pct = 10.0, price = 4000 },
        { label = "Stage 2 +20%", pct = 20.0, price = 9000 },
        { label = "Stage 3 +35%", pct = 35.0, price = 16000 },
    },
    respray_price = 2500,
    style_price = 6000,
    nitro_price = 7500,
    livery_price = 1200,
    part_price = 800,
    pending = {},
    paint_cache = {},
    slot_names = {},
}

CUSTOM.slot_names = DATA.slot_names

CUSTOM.slot_pretty = DATA.slot_pretty

function CUSTOM.price(base)
    return PRICE.scale(base, 100, ledger.price_scale)
end

function CUSTOM.defaults(rec)
    if rec == nil then
        return
    end
    rec.paint_primary = math.clamp(math.floor(tonumber(rec.paint_primary) or 1), 1, #CUSTOM.palette)
    rec.paint_secondary = math.clamp(math.floor(tonumber(rec.paint_secondary) or 1), 1, #CUSTOM.palette)
    rec.preset_hash = math.floor(tonumber(rec.preset_hash) or 0)
    rec.power_lvl = math.clamp(math.floor(tonumber(rec.power_lvl) or 0), 0, #CUSTOM.power - 1)
    rec.speed_lvl = math.clamp(math.floor(tonumber(rec.speed_lvl) or 0), 0, #CUSTOM.speed - 1)
    rec.nitro_lvl = if (tonumber(rec.nitro_lvl) or 0) > 0 then 1 else 0
    rec.livery_hash = math.floor(tonumber(rec.livery_hash) or 0)
    if type(rec.parts) ~= "table" then
        rec.parts = {}
    end
end

function CUSTOM.has_saved(rec)
    if rec == nil then
        return false
    end
    return (tonumber(rec.paint_primary) or 1) ~= 1
        or (tonumber(rec.paint_secondary) or 1) ~= 1
        or (tonumber(rec.preset_hash) or 0) ~= 0
        or (tonumber(rec.power_lvl) or 0) ~= 0
        or (tonumber(rec.speed_lvl) or 0) ~= 0
        or (tonumber(rec.nitro_lvl) or 0) ~= 0
        or (tonumber(rec.livery_hash) or 0) ~= 0
        or (type(rec.parts) == "table" and next(rec.parts) ~= nil)
end

function CUSTOM.encode_token(rec)
    if not CUSTOM.has_saved(rec) then
        return ""
    end
    return string.format(
        "M=%d,%d,%08X,%d,%d,%d,%08X",
        math.floor(tonumber(rec.paint_primary) or 1),
        math.floor(tonumber(rec.paint_secondary) or 1),
        math.floor(tonumber(rec.preset_hash) or 0),
        math.floor(tonumber(rec.power_lvl) or 0),
        math.floor(tonumber(rec.speed_lvl) or 0),
        math.floor(tonumber(rec.nitro_lvl) or 0),
        math.floor(tonumber(rec.livery_hash) or 0)
    )
end

function CUSTOM.decode_token(rec, token)
    if rec == nil or type(token) ~= "string" or string.sub(token, 1, 2) ~= "M=" then
        return
    end
    local f = split_text(string.sub(token, 3), ",")
    rec.paint_primary = tonumber(f[1]) or 1
    rec.paint_secondary = tonumber(f[2]) or 1
    if f[3] ~= nil and f[3] ~= "" then
        rec.preset_hash = tonumber(f[3], 16) or 0
    end
    rec.power_lvl = tonumber(f[4]) or 0
    rec.speed_lvl = tonumber(f[5]) or 0
    rec.nitro_lvl = tonumber(f[6]) or 0
    if f[7] ~= nil and f[7] ~= "" then
        rec.livery_hash = tonumber(f[7], 16) or 0
    end
    CUSTOM.defaults(rec)
end

function CUSTOM.paint_text(rec)
    local p1 = CUSTOM.palette[math.clamp(math.floor(tonumber(rec.paint_primary) or 1), 1, #CUSTOM.palette)]
    local p2 = CUSTOM.palette[math.clamp(math.floor(tonumber(rec.paint_secondary) or 1), 1, #CUSTOM.palette)]
    if p1.name == "Factory" and p2.name == "Factory" then
        return "Factory finish"
    end
    return p1.name .. " / " .. p2.name
end

function CUSTOM.style_text(rec)
    if (tonumber(rec.preset_hash) or 0) ~= 0 then
        return "Custom body & livery kit"
    end
    return "Factory body & livery"
end

function CUSTOM.tuning_text(rec)
    local parts = {}
    local pw = math.floor(tonumber(rec.power_lvl) or 0)
    local sp = math.floor(tonumber(rec.speed_lvl) or 0)
    if pw > 0 then
        table.insert(parts, "Power S" .. tostring(pw))
    end
    if sp > 0 then
        table.insert(parts, "Top speed S" .. tostring(sp))
    end
    if (tonumber(rec.nitro_lvl) or 0) > 0 then
        table.insert(parts, "Nitrous")
    end
    if #parts == 0 then
        return "Stock tuning"
    end
    return table.concat(parts, ", ")
end

function CUSTOM.parts_count(rec)
    local n = 0
    if rec ~= nil and type(rec.parts) == "table" then
        for _, item in pairs(rec.parts) do
            local num = tonumber(item)
            if num ~= nil and num ~= 0 then
                n += 1
            end
        end
    end
    return n
end

function CUSTOM.draft_from(rec)
    CUSTOM.defaults(rec)
    return {
        primary = rec.paint_primary,
        secondary = rec.paint_secondary,
        preset_hash = rec.preset_hash,
        power = rec.power_lvl,
        speed = rec.speed_lvl,
        nitro = rec.nitro_lvl,
    }
end

function CUSTOM.has_changes(rec, draft)
    CUSTOM.defaults(rec)
    return draft.primary ~= rec.paint_primary
        or draft.secondary ~= rec.paint_secondary
        or (draft.preset_hash or 0) ~= rec.preset_hash
        or draft.power ~= rec.power_lvl
        or draft.speed ~= rec.speed_lvl
        or draft.nitro ~= rec.nitro_lvl
end

function CUSTOM.total_cost(rec, draft)
    CUSTOM.defaults(rec)
    local cost = 0
    if draft.primary ~= rec.paint_primary or draft.secondary ~= rec.paint_secondary then
        cost += CUSTOM.price(CUSTOM.respray_price)
    end
    local new_preset = math.floor(tonumber(draft.preset_hash) or 0)
    if new_preset ~= rec.preset_hash and new_preset ~= 0 then
        cost += CUSTOM.price(CUSTOM.style_price)
    end
    if draft.power > rec.power_lvl then
        local old_t = CUSTOM.power[rec.power_lvl + 1]
        local new_t = CUSTOM.power[draft.power + 1]
        cost += CUSTOM.price((new_t.price or 0) - (old_t.price or 0))
    end
    if draft.speed > rec.speed_lvl then
        local old_t = CUSTOM.speed[rec.speed_lvl + 1]
        local new_t = CUSTOM.speed[draft.speed + 1]
        cost += CUSTOM.price((new_t.price or 0) - (old_t.price or 0))
    end
    if draft.nitro > rec.nitro_lvl then
        cost += CUSTOM.price(CUSTOM.nitro_price)
    end
    return math.max(0, cost)
end

function CUSTOM.copy_draft(draft)
    if type(draft) ~= "table" then
        return nil
    end
    return {
        primary = draft.primary,
        secondary = draft.secondary,
        preset_hash = draft.preset_hash,
        power = draft.power,
        speed = draft.speed,
        nitro = draft.nitro,
    }
end

function CUSTOM.preset_label(presets, preset_hash)
    if preset_hash == 0 then
        return "Factory"
    end
    if type(presets) == "table" then
        for i, ph in ipairs(presets) do
            if ph == preset_hash then
                return "Style " .. tostring(i)
            end
        end
    end
    return "Saved style"
end

-- Forward declarations shared by persistence and UI code.
local apps = {}
local views = {
    aero = { screen = "main", nav = nil, home_index = 1, rows = {}, dirty = false },
    marine = { screen = "main", nav = nil, home_index = 1, rows = {}, dirty = false },
    yacht = { screen = "main", nav = nil, home_index = 1, rows = {}, dirty = false },
}
local rebuild_rows
local refresh_views_after_external_load
local publish_view
local serialize_view

local save_generation = nil
local save_mode = nil -- "save" | "storage" | nil
local save_loaded = false
local pending_save = false
local save_flush_timer = 0.0
local sync_timer = 0.0
local load_revision = 0
local mega_ipl_state = { requested = {}, timer = 0.0 }

local function find_catalog_entry(id)
    return CATALOG_BY_ID[id]
end

local function make_record(entry, home)
    local rec = {
        id = entry.id,
        catalog_id = entry.id,
        kind = entry.kind,
        hash = entry.hash,
        label = entry.label,
        price = entry.price,
        home = home,
        reg = nil,
        destroyed = false,
    }
    CUSTOM.defaults(rec)
    return rec
end

function REG.used()
    local used = {}
    for _, item in ipairs(ledger.vehicles) do
        if type(item.reg) == "string" and item.reg ~= "" then
            used[item.reg] = true
        end
    end
    return used
end

function REG.assign(rec)
    rec.reg = REG.code(
        rec.kind,
        tostring(rec.id or rec.catalog_id or rec.hash or "vehicle") .. "|" .. tostring(rec.home or ""),
        REG.used()
    )
    return rec.reg
end

function REG.ensure(state)
    local used = {}
    local added = false
    for _, rec in ipairs(state.vehicles) do
        local code = if type(rec.reg) == "string" then REG.sanitize(rec.reg) else nil
        if code == nil or used[code] ~= nil then
            rec.reg = REG.code(
                rec.kind,
                tostring(rec.id or rec.catalog_id or rec.hash or "vehicle") .. "|" .. tostring(rec.home or ""),
                used
            )
            added = true
        else
            rec.reg = code
            used[code] = true
        end
    end
    state.regs_added = added
end

local function record_hash(rec)
    return string.upper(tostring(rec.hash or ""))
end

local function remove_record(id)
    for i, rec in ipairs(ledger.vehicles) do
        if rec.id == id then
            table.remove(ledger.vehicles, i)
            return rec
        end
    end
    return nil
end

local function encode_ledger()
    local lines = { SAVE_TAG }
    table.insert(lines, "S|" .. tostring(ledger.price_scale or PRICE.full))
    for _, venue in ipairs(AIRPORTS) do
        if ledger.props.aero[venue.id] then
            table.insert(lines, "H|" .. venue.id)
        end
    end
    for _, venue in ipairs(MARINAS) do
        if ledger.props.marine[venue.id] then
            table.insert(lines, "B|" .. venue.id)
        end
    end
    local part_lines = {}
    for _, rec in ipairs(ledger.vehicles) do
        local reg = tostring(rec.reg or "")
        local dead = if rec.destroyed then "|D" else ""
        local modtok = CUSTOM.encode_token(rec)
        local extra = if modtok ~= "" then "|" .. modtok else ""
        if rec.catalog_id ~= nil and find_catalog_entry(rec.catalog_id) ~= nil then
            table.insert(lines, "C|" .. rec.catalog_id .. "|" .. rec.home .. "|" .. reg .. dead .. extra)
        else
            table.insert(
                lines,
                "X|"
                    .. rec.kind
                    .. "|"
                    .. record_hash(rec)
                    .. "|"
                    .. sanitize_label(rec.label)
                    .. "|"
                    .. rec.home
                    .. "|"
                    .. reg
                    .. dead
                    .. extra
            )
        end
        if type(rec.parts) == "table" and next(rec.parts) ~= nil then
            local keys = {}
            for slot_hash in pairs(rec.parts) do
                table.insert(keys, slot_hash)
            end
            table.sort(keys)
            local entries = {}
            for _, slot_hash in ipairs(keys) do
                local item_hash = tonumber(rec.parts[slot_hash])
                local slot_num = tonumber(slot_hash)
                if item_hash ~= nil and item_hash ~= 0 and slot_num ~= nil then
                    table.insert(
                        entries,
                        string.format("%08X=%08X", math.floor(slot_num) % 4294967296, math.floor(item_hash) % 4294967296)
                    )
                end
            end
            if #entries > 0 then
                table.insert(part_lines, "P|" .. tostring(rec.id) .. "|" .. table.concat(entries, ";"))
            end
        end
    end
    for _, line in ipairs(part_lines) do
        table.insert(lines, line)
    end
    return table.concat(lines, "\n")
end

local function decode_ledger(payload)
    local fresh = {
        props = { aero = {}, marine = {}, yacht = {} },
        vehicles = {},
        price_scale = PRICE.full,
    }
    if type(payload) ~= "string" or payload == "" then
        return fresh
    end
    local lines = {}
    for line in string.gmatch(payload, "[^\r\n]+") do
        table.insert(lines, line)
    end
    if #lines == 0 or lines[1] ~= SAVE_TAG then
        return fresh
    end
    local seen_ids = {}
    local saw_scale = false
    local record_count = 0
    local pending_parts = {}
    for i = 2, #lines do
        local f = split_text(lines[i], "|")
        local tag = f[1]
        if tag == "S" and f[2] ~= nil then
            local sc = tonumber(f[2])
            if sc ~= nil and sc > 0 and sc <= 10 then
                fresh.price_scale = sc
                saw_scale = true
            end
        elseif tag == "H" and f[2] ~= nil and venue_by_id("aero", f[2]) ~= nil then
            fresh.props.aero[f[2]] = true
        elseif tag == "B" and f[2] ~= nil and venue_by_id("marine", f[2]) ~= nil then
            fresh.props.marine[f[2]] = true
        elseif tag == "C" and f[2] ~= nil and f[3] ~= nil then
            local mapped = LEGACY_YACHT_TO_BOAT[f[2]]
            local entry = find_catalog_entry(if mapped ~= nil then mapped else f[2])
            local home = f[3]
            if entry ~= nil and mapped ~= nil and venue_by_id(entry.app, home) == nil then
                home = MARINAS[1].id
            end
            if entry ~= nil and venue_by_id(entry.app, home) ~= nil and not seen_ids[entry.id] then
                if #fresh.vehicles < MAX_VEHICLES then
                    seen_ids[entry.id] = true
                    if mapped ~= nil then
                        fresh.migrated = true
                    end
                    local rec = make_record(entry, home)
                    if f[4] ~= nil then
                        rec.reg = REG.sanitize(f[4])
                    end
                    for j = 5, #f do
                        local tok = f[j]
                        if tok == "D" then
                            rec.destroyed = true
                        elseif string.sub(tok, 1, 2) == "M=" then
                            CUSTOM.decode_token(rec, tok)
                        end
                    end
                    table.insert(fresh.vehicles, rec)
                    record_count += 1
                end
            end
        elseif tag == "P" and f[2] ~= nil and f[3] ~= nil then
            pending_parts[f[2]] = f[3]
        elseif tag == "X" and f[2] ~= nil and f[3] ~= nil and f[4] ~= nil and f[5] ~= nil then
            local kind = f[2]
            local hash = string.upper(f[3])
            if
                (kind == "boat" or kind == "plane" or kind == "heli")
                and string.match(hash, "^0X%x+$") ~= nil
                and #hash <= 18
            then
                local app = app_of_kind(kind)
                if venue_by_id(app, f[5]) ~= nil then
                    local id = "x:" .. string.lower(hash)
                    if not seen_ids[id] and #fresh.vehicles < MAX_VEHICLES then
                        seen_ids[id] = true
                        local rec = {
                            id = id,
                            catalog_id = nil,
                            kind = kind,
                            hash = hash,
                            label = sanitize_label(f[4]),
                            price = 0,
                            home = f[5],
                            reg = if f[6] ~= nil then REG.sanitize(f[6]) else nil,
                            destroyed = false,
                        }
                        CUSTOM.defaults(rec)
                        for j = 7, #f do
                            local tok = f[j]
                            if tok == "D" then
                                rec.destroyed = true
                            elseif string.sub(tok, 1, 2) == "M=" then
                                CUSTOM.decode_token(rec, tok)
                            end
                        end
                        table.insert(fresh.vehicles, rec)
                        record_count += 1
                    end
                end
            end
        end
    end
    for rec_id, payload in pairs(pending_parts) do
        for _, rec in ipairs(fresh.vehicles) do
            if rec.id == rec_id then
                CUSTOM.defaults(rec)
                for entry in string.gmatch(payload, "[^;]+") do
                    local eq = string.find(entry, "=", 1, true)
                    if eq ~= nil then
                        local slot_num = tonumber(string.sub(entry, 1, eq - 1), 16)
                        local item_num = tonumber(string.sub(entry, eq + 1), 16)
                        if slot_num ~= nil and item_num ~= nil and slot_num ~= 0 and item_num ~= 0 then
                            rec.parts[slot_num] = item_num
                        end
                    end
                end
                break
            end
        end
    end
    -- v0.1.0 saves were written before the S line existed and used the 2% test scale.
    if not saw_scale and record_count > 0 then
        fresh.price_scale = PRICE.legacy
    end
    REG.ensure(fresh)
    return fresh
end

local function mark_dirty()
    pending_save = true
    save_flush_timer = 0.0
end

local function load_ledger_from_payload(payload)
    ledger = decode_ledger(payload)
    PRICE.apply(ledger.price_scale)
    if type(vise.storage) == "table" and type(vise.storage.get) == "function" then
        local ok_override, override = pcall(vise.storage.get, "price_scale")
        if ok_override and type(override) == "number" and override > 0 and override <= 10 then
            ledger.price_scale = override
            PRICE.apply(override)
        end
    end
    -- Catalog record prices follow the active price scale (decoded records may have been
    -- built before the ledger's S line/legacy scale was known).
    for _, rec in ipairs(ledger.vehicles) do
        if rec.catalog_id ~= nil then
            local entry = find_catalog_entry(rec.catalog_id)
            if entry ~= nil then
                rec.price = entry.price
            end
        end
    end
    save_loaded = true
    load_revision += 1
    pending_save = false
    CUSTOM.pending = {}
    mega_ipl_state.timer = 0.0
    if ledger.regs_added or ledger.migrated then
        mark_dirty()
    end
    -- Reset navigation after a story save load so stale vehicle references never linger.
    if views ~= nil then
        views.aero.screen = "main"
        views.aero.nav = nil
        views.aero.home_index = 1
        views.marine.screen = "main"
        views.marine.nav = nil
        views.marine.home_index = 1
        if views.yacht ~= nil then
            views.yacht.screen = "main"
            views.yacht.nav = nil
            views.yacht.home_index = 1
            views.yacht.dirty = true
        end
        views.aero.dirty = true
        views.marine.dirty = true
    end
end

local function use_storage_fallback()
    save_mode = "storage"
    local ok, payload = pcall(vise.storage.get, "ledger")
    if ok and type(payload) == "string" then
        load_ledger_from_payload(payload)
    else
        save_loaded = true
        pending_save = false
    end
end

local function sync_save_state()
    if save_mode == nil then
        if type(vise.gameui) == "table" and type(vise.gameui.save_get) == "function" then
            local ok, gen, payload, err = pcall(vise.gameui.save_get, SAVE_NAME)
            if ok and type(gen) == "number" then
                if err == "not_read" then
                    use_storage_fallback()
                    return
                end
                save_mode = "save"
                save_generation = gen
                load_ledger_from_payload(if type(payload) == "string" then payload else "")
                vise.log("leonida_registry: loaded story-save ledger")
                return
            elseif ok and gen == false then
                use_storage_fallback()
                return
            end
        else
            use_storage_fallback()
            return
        end
        return
    end

    if save_mode == "save" and type(vise.gameui) == "table" and type(vise.gameui.save_get) == "function" then
        local ok, gen, payload = pcall(vise.gameui.save_get, SAVE_NAME)
        if ok and type(gen) == "number" and gen ~= save_generation then
            save_generation = gen
            load_ledger_from_payload(if type(payload) == "string" then payload else "")
            refresh_views_after_external_load()
        end
    end
end

local function flush_pending_save(dt)
    if not pending_save then
        return
    end
    save_flush_timer -= dt
    if save_flush_timer > 0.0 then
        return
    end
    save_flush_timer = 0.25
    local payload = encode_ledger()
    if #payload > 3900 then
        vise.log("leonida_registry: ledger exceeds save blob budget; keeping previous save")
        pending_save = false
        return
    end
    if save_mode == "save" and save_generation ~= nil and type(vise.gameui) == "table" then
        local ok, saved = pcall(vise.gameui.save_set, SAVE_NAME, save_generation, payload)
        if ok and saved == true then
            pending_save = false
        end
    elseif save_mode == "storage" then
        local ok, saved = pcall(vise.storage.set, "ledger", payload)
        if ok and saved ~= false then
            pending_save = false
        end
    end
end

-- ---------------------------------------------------------------------------
-- Native helpers (called only from vise.on_tick / process_pending)
-- ---------------------------------------------------------------------------

local function read_balance(pathset)
    local ok, value = pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", pathset, 0)
    if ok and value ~= nil then
        local n = tonumber(value)
        if n ~= nil and n >= 0 then
            return math.floor(n)
        end
    end
    return nil
end

local function add_cash(pathset, delta)
    local ok, value = pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", pathset, delta)
    if ok and value ~= nil then
        local n = tonumber(value)
        if n ~= nil and n >= 0 then
            return math.floor(n)
        end
    end
    return nil
end

local function read_balances()
    local bank = read_balance(BANK)
    local wallet = read_balance(WALLET)
    return bank, wallet
end

-- Returns true, nil or false, reason. Bank is used first, then wallet, then split.
local function charge_money(amount)
    local needed = math.floor(tonumber(amount) or 0)
    if needed <= 0 then
        return true, nil
    end
    local bank = read_balance(BANK)
    local wallet = read_balance(WALLET)
    if bank ~= nil and bank >= needed then
        local next_bank = add_cash(BANK, -needed)
        if next_bank ~= nil then
            return true, nil
        end
    end
    if wallet ~= nil and wallet >= needed then
        local next_wallet = add_cash(WALLET, -needed)
        if next_wallet ~= nil then
            return true, nil
        end
    end
    if bank ~= nil and wallet ~= nil and bank + wallet >= needed then
        local from_bank = bank
        local from_wallet = needed - bank
        if from_bank > 0 then
            local after_bank = add_cash(BANK, -from_bank)
            if after_bank == nil then
                return false, "Bank debit failed."
            end
        end
        if from_wallet > 0 then
            local after_wallet = add_cash(WALLET, -from_wallet)
            if after_wallet == nil then
                if from_bank > 0 then
                    add_cash(BANK, from_bank)
                end
                return false, "Cash debit failed."
            end
        end
        return true, nil
    end
    local available = (bank or 0) + (wallet or 0)
    local missing = math.max(0, needed - available)
    return false, "Need " .. format_money(missing) .. " more."
end

local function refund_money(amount)
    local value = math.floor(tonumber(amount) or 0)
    if value <= 0 then
        return true
    end
    local after_bank = add_cash(BANK, value)
    if after_bank ~= nil then
        return true
    end
    local after_wallet = add_cash(WALLET, value)
    return after_wallet ~= nil
end

local function handle_is_valid(handle)
    return type(handle) == "string" and vise.native.handle_valid(handle)
end

local function entity_exists(handle)
    if not handle_is_valid(handle) then
        return false
    end
    local ok, exists = pcall(vise.native.call, "ENTITY::DOES_ENTITY_EXIST", "h->b", handle)
    return ok and exists == true
end

local function get_player_ped()
    local ok, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
    if ok and handle_is_valid(ped) then
        return ped
    end
    return nil
end

local function get_player_vehicle(ped)
    if not handle_is_valid(ped) then
        return nil
    end
    local ok, veh = pcall(vise.native.call, "PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    if ok and entity_exists(veh) then
        return veh
    end
    return nil
end

local function normalize_hash(value)
    if type(value) == "string" then
        local h = string.upper(value)
        if string.sub(h, 1, 2) ~= "0X" then
            h = "0X" .. h
        end
        return h
    elseif type(value) == "number" then
        return string.upper(string.format("0x%016X", value))
    end
    return ""
end

local function read_current_vehicle_info()
    if not vise.native.available() then
        return nil
    end
    local ped = get_player_ped()
    if ped == nil then
        return nil
    end
    local veh = get_player_vehicle(ped)
    if veh == nil then
        return nil
    end
    local ok, model = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
    if not ok or model == nil then
        return nil
    end
    local hash = normalize_hash(model)
    if hash == "" then
        return nil
    end
    for _, entry in ipairs(CATALOG) do
        if string.upper(entry.hash) == hash then
            return {
                handle = veh,
                hash = hash,
                kind = entry.kind,
                label = entry.label,
                app = entry.app,
                catalog_id = entry.id,
                fee = entry.fee,
                yacht_model = entry.yacht_model == true,
            }
        end
    end
    local kind = nil
    local ok_boat, is_boat = pcall(vise.native.call, "VEHICLE::IS_THIS_MODEL_A_BOAT", "u64->b", hash)
    if ok_boat and is_boat == true then
        kind = "boat"
    else
        local ok_heli, is_heli = pcall(vise.native.call, "VEHICLE::IS_THIS_MODEL_A_HELI", "u64->b", hash)
        if ok_heli and is_heli == true then
            kind = "heli"
        else
            local ok_plane, is_plane = pcall(vise.native.call, "VEHICLE::IS_THIS_MODEL_A_PLANE", "u64->b", hash)
            if ok_plane and is_plane == true then
                kind = "plane"
            end
        end
    end
    if kind == nil then
        return nil
    end
    return {
        handle = veh,
        hash = hash,
        kind = kind,
        label = "Unlisted " .. string.lower(kind_label(kind)),
        app = app_of_kind(kind),
        catalog_id = nil,
        fee = custom_registration_fee(kind),
    }
end

local function water_height_at(x, y, ref_z)
    local out = buffer.create(4)
    local ok, hit = pcall(
        vise.native.call,
        "WATER::GET_WATER_HEIGHT_NO_WAVES",
        "v3,buf->b",
        x,
        y,
        ref_z,
        out
    )
    if ok and hit == true then
        local z = buffer.readf32(out, 0)
        if z == z and z > -50.0 and z < 300.0 then
            return z
        end
    end
    return nil
end

local function ground_height_at(x, y, ref_z)
    local out_z = buffer.create(4)
    local out_n = buffer.create(16)
    local ok, hit = pcall(
        vise.native.call,
        "MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD",
        "v3,buf,buf->b",
        x,
        y,
        ref_z,
        out_z,
        out_n
    )
    if ok and hit == true then
        local z = buffer.readf32(out_z, 0)
        local nz = buffer.readf32(out_n, 8)
        if z == z then
            if nz ~= nz or nz == 0.0 then
                nz = 1.0
            end
            return z, nz
        end
    end
    return nil, nil
end

local function water_hit_at(x, y, ref_high, ref_low)
    local h = water_height_at(x, y, ref_high)
    if h == nil then
        h = water_height_at(x, y, ref_low)
    end
    return h
end

local function water_depth_at(x, y, h)
    local gz = ground_height_at(x, y, math.max(h or 0.0, 0.0) + 25.0)
    if gz == nil then
        -- No seabed collision here: open/deep water (or unstreamed area treated as deep for berth scans).
        return 12.0, nil
    end
    return h - gz, gz
end

local WATER_SEARCH_RINGS = { 0, 15, 30, 45, 60, 75, 90, 105, 120, 140, 160, 180, 210, 240, 280, 320, 360, 400, 450, 500 }
local WATER_SEARCH_DIRS = {
    { 0.0, 1.0 }, { 0.383, 0.924 }, { 0.707, 0.707 }, { 0.924, 0.383 },
    { 1.0, 0.0 }, { 0.924, -0.383 }, { 0.707, -0.707 }, { 0.383, -0.924 },
    { 0.0, -1.0 }, { -0.383, -0.924 }, { -0.707, -0.707 }, { -0.924, -0.383 },
    { -1.0, 0.0 }, { -0.924, 0.383 }, { -0.707, 0.707 }, { -0.383, 0.924 },
}

-- Finds navigable open water near a marina: water hit plus enough depth (seabed below the surface)
-- so boats spawn afloat instead of on the road or in a puddle. Falls back to the nearest shallow hit.
local function find_water_near(venue)
    local ref_high = math.max(venue.z, 0.0) + 40.0
    local ref_low = venue.z + 3.0
    local shallow = nil
    for _, dist in ipairs(WATER_SEARCH_RINGS) do
        for _, d in ipairs(WATER_SEARCH_DIRS) do
            local x = venue.x + d[1] * dist
            local y = venue.y + d[2] * dist
            local h = water_hit_at(x, y, ref_high, ref_low)
            if h ~= nil and h > venue.z - 35.0 and h < venue.z + 20.0 then
                local depth = water_depth_at(x, y, h)
                if depth ~= nil and depth >= 1.2 then
                    return x, y, h + 0.35, true
                elseif depth ~= nil and depth > 0.05 and shallow == nil then
                    shallow = { x = x, y = y, z = h + 0.35 }
                end
            end
        end
    end
    if shallow ~= nil then
        return shallow.x, shallow.y, shallow.z, true
    end
    return venue.x, venue.y, math.max(0.0, venue.z - 2.0), false
end

-- Auto-calibrated slots for every shipped venue (generated by the probe/calibration scan:
-- deep water berths for marinas, flat dry apron/tarmac spots for airports). Dynamic scans
-- below stay as the fallback for custom venues or if a table entry is missing.
local CALIBRATED_SLOTS = DATA.calibrated_slots

-- Cached water berth anchors for marinas: used by both the map blips and boat retrieval
-- so stored boats show on water (not on the road at the POI) and spawn where the blip is.
local venue_boat_slots = {}

local function calibrated_slot(venue, slot_index, kind)
    local baked = CALIBRATED_SLOTS[venue.id]
    if baked == nil or #baked == 0 then
        return nil
    end
    local idx = math.floor(tonumber(slot_index) or 0)
    -- Airports with a helipad out front keep slot 1 for rotorcraft; planes use the apron slots.
    if venue.helipad and kind ~= nil and kind ~= "heli" then
        idx += 1
    end
    idx = ((idx % #baked) + #baked) % #baked + 1
    local s = baked[idx]
    return { x = s.x, y = s.y, z = s.z }
end

local function boat_slot_position(venue, slot_index)
    local baked = calibrated_slot(venue, slot_index)
    if baked ~= nil then
        return baked
    end
    local slots = venue_boat_slots[venue.id]
    if slots == nil then
        slots = {}
        local bx, by, bz, found = nil, nil, nil, false
        if venue.boat_x ~= nil and venue.boat_y ~= nil then
            bx = venue.boat_x
            by = venue.boat_y
            local h = water_height_at(bx, by, math.max(venue.z, 0.0) + 40.0)
            if h == nil then
                h = water_height_at(bx, by, venue.z + 3.0)
            end
            bz = (if h ~= nil then h else (venue.boat_z or venue.z)) + 0.35
            found = h ~= nil
        end
        if not found then
            bx, by, bz, found = find_water_near(venue)
        end
        if found and bx ~= nil then
            local base_h = bz - 0.35
            local base_depth = water_depth_at(bx, by, base_h)
            local min_depth = math.max(0.9, (base_depth or 1.2) - 0.6)
            local offsets = {
                { 0.0, 0.0 }, { 10.0, 0.0 }, { 0.0, 10.0 }, { -10.0, 0.0 }, { 0.0, -10.0 },
                { 10.0, 10.0 }, { 10.0, -10.0 }, { -10.0, 10.0 }, { -10.0, -10.0 },
                { 20.0, 0.0 }, { 0.0, 20.0 }, { -20.0, 0.0 }, { 0.0, -20.0 },
            }
            local ref = math.max(base_h, 0.0) + 12.0
            for _, off in ipairs(offsets) do
                local x = bx + off[1]
                local y = by + off[2]
                local h = water_hit_at(x, y, ref, base_h + 4.0)
                if h ~= nil and math.abs(h - base_h) <= 0.9 then
                    local depth = water_depth_at(x, y, h)
                    if depth ~= nil and depth >= min_depth then
                        table.insert(slots, { x = x, y = y, z = h + 0.4 })
                    end
                end
            end
            if #slots == 0 then
                table.insert(slots, { x = bx, y = by, z = bz })
            end
        end
        venue_boat_slots[venue.id] = slots
    end
    if #slots == 0 then
        return nil
    end
    local idx = ((math.floor(tonumber(slot_index) or 0) % #slots) + #slots) % #slots + 1
    return slots[idx]
end


local function set_waypoint(x, y, z)
    pcall(vise.native.call, "HUD::_SET_NEW_WAYPOINT_AT_COORD", "f32,f32,f32,i32->", x, y, z, 0)
end

local function delete_entity_handle(handle)
    if not entity_exists(handle) then
        return true
    end
    pcall(vise.native.call, "ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", handle, true, true)
    local ok = pcall(vise.native.call, "ENTITY::DELETE_ENTITY", "buf->", buffer.fromstring(handle))
    return ok
end

-- ---------------------------------------------------------------------------
-- App/UI state
-- ---------------------------------------------------------------------------

local active_app = nil
local notices = { aero = "", marine = "", yacht = "" }
local preview_checks = {}
local balances = { bank = nil, wallet = nil }
local current_info = nil
local pending_action = nil
local live_vehicles = {}
local live_meta = {} -- rec.id -> { order, venue, app }
local live_order = 0
local spawn_job = nil
local law_override_active = false
local law_check_timer = 0.0
local current_vehicle_timer = 0.0
local balance_timer = 0.0
local input_timer = 0.0

local handle_back -- forward declaration for app navigation callbacks

local pad_kind = "none"

apps.aero = { visible = false, id = "wing-it" }
apps.marine = { visible = false, id = "berth-control" }
apps.yacht = { visible = false, id = "yachts-baby" }

-- ---------------------------------------------------------------------------
-- Map blips: owned hangars/berths and owned / spawned aircraft and boats
-- ---------------------------------------------------------------------------

local map_layer = {
    ready = false,
    disabled = false,
    warned = false,
    next_init = 0.0,
    sync_timer = 0.0,
    sprites = {},
    styles = {},
    blips = {}, -- key -> { id, x, y, z, style_key }
}

local MAP_SPRITE_DEFS = {
    hangar = { image = "leonida_registry/map/hangar.png", size = 1.0 },
    berth = { image = "leonida_registry/map/berth.png", size = 1.0 },
    plane = { image = "leonida_registry/map/plane.png", size = 0.85 },
    heli = { image = "leonida_registry/map/heli.png", size = 0.85 },
    boat = { image = "leonida_registry/map/boat.png", size = 0.85 },
    yacht = { image = "leonida_registry/map/yacht.png", size = 0.9 },
}

-- Auto-resolved aircraft parking slots for airports: scans flat, open, dry ground around the
-- airport POI (normal pointing up, 8 flat neighbours, no water) so aircraft spawn on tarmac rather
-- than on the entrance road or a roof. Cached per airport like the marina water slots.
local venue_air_slots = {}
local AIR_NEIGHBOR_OFFSETS = {
    { 25.0, 0.0 }, { -25.0, 0.0 }, { 0.0, 25.0 }, { 0.0, -25.0 },
    { 18.0, 18.0 }, { 18.0, -18.0 }, { -18.0, 18.0 }, { -18.0, -18.0 },
}

local function flat_ground_at(x, y, ref_z)
    local gz, nz = ground_height_at(x, y, ref_z)
    if gz == nil then
        return nil
    end
    if nz ~= nil and nz < 0.95 then
        return nil
    end
    local h = water_hit_at(x, y, math.max(gz, 0.0) + 30.0, gz + 4.0)
    if h ~= nil and gz < h + 0.6 then
        return nil
    end
    return gz
end

local function airport_anchor(venue)
    local ref = math.max(venue.z, 0.0) + 12.0
    local radius = math.max(tonumber(venue.radius) or 240.0, 200.0)
    local best = nil
    local dist = math.max(45.0, math.min(110.0, radius * 0.3))
    while dist <= radius do
        for _, d in ipairs(WATER_SEARCH_DIRS) do
            local x = venue.x + d[1] * dist
            local y = venue.y + d[2] * dist
            local gz = flat_ground_at(x, y, ref)
            if gz ~= nil then
                local count = 1
                for _, off in ipairs(AIR_NEIGHBOR_OFFSETS) do
                    local nz2 = flat_ground_at(x + off[1], y + off[2], ref)
                    if nz2 ~= nil and math.abs(nz2 - gz) <= 1.25 then
                        count += 1
                    end
                end
                if count >= 6 then
                    local score = count * 1000.0 - dist * 0.15
                    if best == nil or score > best.score then
                        best = { x = x, y = y, z = gz, score = score, count = count }
                    end
                    if count == 8 then
                        return x, y, gz
                    end
                end
            end
        end
        dist += 22.0
    end
    if best ~= nil then
        return best.x, best.y, best.z
    end
    local gz = flat_ground_at(venue.x, venue.y, ref)
    return venue.x, venue.y, (if gz ~= nil then gz else venue.z)
end

local function airport_slot_position(venue, slot_index, kind)
    local baked = calibrated_slot(venue, slot_index, kind)
    if baked ~= nil then
        return baked
    end
    local slots = venue_air_slots[venue.id]
    if slots == nil then
        slots = {}
        local ax, ay, az = airport_anchor(venue)
        local ref = math.max(venue.z, 0.0) + 12.0
        table.insert(slots, { x = ax, y = ay, z = az })
        local offsets = {
            { 25.0, 0.0 }, { 0.0, 25.0 }, { -25.0, 0.0 }, { 0.0, -25.0 },
            { 50.0, 0.0 }, { 0.0, 50.0 }, { -50.0, 0.0 }, { 0.0, -50.0 },
            { 25.0, 25.0 }, { 25.0, -25.0 }, { -25.0, 25.0 }, { -25.0, -25.0 },
        }
        for _, off in ipairs(offsets) do
            if #slots >= 4 then
                break
            end
            local x = ax + off[1]
            local y = ay + off[2]
            local gz = flat_ground_at(x, y, ref)
            if gz ~= nil and math.abs(gz - az) <= 1.5 then
                table.insert(slots, { x = x, y = y, z = gz })
            end
        end
        venue_air_slots[venue.id] = slots
    end
    local idx = ((math.floor(tonumber(slot_index) or 0) % #slots) + #slots) % #slots + 1
    return slots[idx]
end

local function vehicle_slot_index_for(rec)
    local slot = 0
    local app = app_of_kind(rec.kind)
    for _, item in ipairs(ledger.vehicles) do
        if item.id == rec.id then
            break
        end
        if item.home == rec.home and app_of_kind(item.kind) == app then
            slot += 1
        end
    end
    return slot
end

local function cleanup_map_layer()
    if GameUI == nil or type(GameUI.map) ~= "table" then
        map_layer.blips = {}
        map_layer.styles = {}
        map_layer.sprites = {}
        map_layer.ready = false
        return
    end
    local map = GameUI.map
    if type(map.remove_blip) == "function" then
        for _, entry in pairs(map_layer.blips) do
            pcall(map.remove_blip, entry.id)
        end
    end
    map_layer.blips = {}
    if type(map.remove_style) == "function" then
        for key in pairs(map_layer.styles) do
            pcall(map.remove_style, "lr_" .. key)
        end
    end
    map_layer.styles = {}
    if type(map.remove_sprite) == "function" then
        for key in pairs(map_layer.sprites) do
            pcall(map.remove_sprite, "lr_" .. key)
        end
    end
    map_layer.sprites = {}
    map_layer.ready = false
end

local function init_map_layer()
    if map_layer.ready then
        return true
    end
    if map_layer.disabled then
        return false
    end
    if GameUI == nil or type(GameUI.map) ~= "table" then
        map_layer.disabled = true
        if not map_layer.warned then
            map_layer.warned = true
            vise.log("leonida_registry: map blips unavailable (game_ui map bridge missing)")
        end
        return false
    end
    local map = GameUI.map
    if type(map.sprite) ~= "function" or type(map.style) ~= "function" or type(map.blip) ~= "function" then
        map_layer.disabled = true
        if not map_layer.warned then
            map_layer.warned = true
            vise.log("leonida_registry: map blips unavailable (map style/sprite calls missing)")
        end
        return false
    end
    local keys = { "hangar", "berth", "plane", "heli", "boat", "yacht" }
    for _, key in ipairs(keys) do
        local def = MAP_SPRITE_DEFS[key]
        local sprite, sprite_err = map.sprite("lr_" .. key, {
            image = def.image,
            frame = "none",
        })
        if type(sprite) ~= "number" or sprite == 0 then
            if not map_layer.warned then
                map_layer.warned = true
                vise.log("leonida_registry: map sprite failed (" .. key .. "): " .. tostring(sprite_err or "unavailable"))
            end
            cleanup_map_layer()
            return false
        end
        map_layer.sprites[key] = sprite
        local style, style_err = map.style("lr_" .. key, {
            sprite = sprite,
            size = def.size,
        })
        if type(style) ~= "number" or style == 0 then
            if not map_layer.warned then
                map_layer.warned = true
                vise.log("leonida_registry: map style failed (" .. key .. "): " .. tostring(style_err or "unavailable"))
            end
            cleanup_map_layer()
            return false
        end
        map_layer.styles[key] = style
    end
    map_layer.ready = true
    vise.log("leonida_registry: map blips ready (owned hangars/berths and aircraft/boats/yachts)")
    return true
end

local function vehicle_map_style(kind)
    if kind == "yacht" then
        return "yacht"
    elseif kind == "boat" then
        return "boat"
    elseif kind == "heli" then
        return "heli"
    end
    return "plane"
end

local function stored_vehicle_position(venue, slot_index, kind)
    if kind == "yacht" then
        -- Static superyachts sit at their real mooring (no slots or per-venue offsets).
        return venue.x, venue.y, venue.z
    elseif kind == "boat" then
        local pos = boat_slot_position(venue, slot_index)
        if pos ~= nil then
            return pos.x, pos.y, pos.z
        end
    else
        local pos = airport_slot_position(venue, slot_index, kind)
        if pos ~= nil then
            return pos.x, pos.y, pos.z + 0.3
        end
    end
    local angle = (slot_index % 8) * 0.7853981634
    local radius = 36.0
    return venue.x + math.cos(angle) * radius, venue.y + math.sin(angle) * radius, venue.z + 1.0
end

-- Move live owned aircraft/boat blips every frame (not only on the 0.4 s map sync) so fast
-- vehicles never leave a lagging/trailing blip on the radar and pause map. Entity-attached
-- BLIP_ADD_FOR_ENTITY blips are not reliable on 1.0.2.1 (probe97 returned no blip).
local function sync_live_vehicle_blips()
    if map_layer.disabled or not map_layer.ready or not vise.native.available() then
        return
    end
    for rec_id, handle in pairs(live_vehicles) do
        local entry = map_layer.blips["vehicle:" .. rec_id]
        if entry ~= nil and handle ~= nil and entity_exists(handle) then
            local ok_c, cx, cy, cz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", handle, true)
            if ok_c and type(cx) == "number" and type(cy) == "number" and type(cz) == "number" then
                local dx = entry.x - cx
                local dy = entry.y - cy
                local dz = entry.z - cz
                if dx * dx + dy * dy + dz * dz > 0.0001 then
                    local ok = pcall(
                        vise.native.call,
                        "MAP::SET_BLIP_COORDS",
                        "i32,v3->b",
                        entry.id,
                        cx,
                        cy,
                        cz
                    )
                    if ok then
                        entry.x = cx
                        entry.y = cy
                        entry.z = cz
                    end
                end
            end
        end
    end
end

local function sync_map_layer(dt)
    if type(GameUI) == "table" and type(GameUI.update) == "function" then
        pcall(GameUI.update)
    end
    if map_layer.disabled then
        return
    end
    sync_live_vehicle_blips()
    map_layer.next_init -= dt
    map_layer.sync_timer -= dt
    if map_layer.sync_timer > 0.0 then
        return
    end
    map_layer.sync_timer = 0.4
    if not vise.native.available() then
        return
    end
    if not map_layer.ready then
        if map_layer.next_init > 0.0 then
            return
        end
        map_layer.next_init = 8.0
        if not init_map_layer() then
            return
        end
    end
    local map = GameUI.map
    local desired = {}
    for _, app in ipairs({ "aero", "marine" }) do
        for _, venue in ipairs(VENUES[app]) do
            if ledger.props[app][venue.id] then
                local style_key = if app == "aero" then "hangar" else "berth"
                local suffix = if app == "aero" then " Hangar" else " Berth"
                local vx, vy, vz = venue.x, venue.y, venue.z + 1.0
                if app == "marine" then
                    local berth = boat_slot_position(venue, 0)
                    if berth ~= nil then
                        vx, vy, vz = berth.x, berth.y, berth.z
                    end
                elseif venue.building_blip then
                    vx, vy, vz = venue.x, venue.y, venue.z + 1.0
                else
                    local apron = airport_slot_position(venue, 0)
                    if apron ~= nil then
                        vx, vy, vz = apron.x, apron.y, apron.z + 0.3
                    end
                end
                desired["venue:" .. app .. ":" .. venue.id] = {
                    style_key = style_key,
                    text = venue.short .. suffix,
                    x = vx,
                    y = vy,
                    z = vz,
                }
            end
        end
    end
    local stored_slots = {}
    for _, rec in ipairs(ledger.vehicles) do
        local style_key = vehicle_map_style(rec.kind)
        local x, y, z = nil, nil, nil
        local handle = live_vehicles[rec.id]
        if handle ~= nil and entity_exists(handle) then
            local ok_c, cx, cy, cz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", handle, true)
            if ok_c and type(cx) == "number" and type(cy) == "number" and type(cz) == "number" then
                x, y, z = cx, cy, cz
            end
        end
        if x == nil then
            local app = app_of_kind(rec.kind)
            local venue = venue_by_id(app, rec.home)
            if venue ~= nil then
                local slot_key = venue.id
                if venue.helipad then
                    slot_key = venue.id .. ":" .. (if rec.kind == "heli" then "heli" else "plane")
                end
                local slot = stored_slots[slot_key] or 0
                stored_slots[slot_key] = slot + 1
                x, y, z = stored_vehicle_position(venue, slot, rec.kind)
            end
        end
        if x ~= nil then
            desired["vehicle:" .. rec.id] = {
                style_key = style_key,
                text = rec.label,
                x = x,
                y = y,
                z = z,
            }
        end
    end
    for key, entry in pairs(map_layer.blips) do
        if desired[key] == nil then
            pcall(map.remove_blip, entry.id)
            map_layer.blips[key] = nil
        end
    end
    for key, target in pairs(desired) do
        local existing = map_layer.blips[key]
        if existing ~= nil then
            local dx = existing.x - target.x
            local dy = existing.y - target.y
            local dz = existing.z - target.z
            if dx * dx + dy * dy + dz * dz > 0.25 then
                local ok = pcall(
                    vise.native.call,
                    "MAP::SET_BLIP_COORDS",
                    "i32,v3->b",
                    existing.id,
                    target.x,
                    target.y,
                    target.z
                )
                if ok then
                    existing.x = target.x
                    existing.y = target.y
                    existing.z = target.z
                end
            end
        else
            local style = map_layer.styles[target.style_key]
            if style ~= nil then
                local id = map.blip({ x = target.x, y = target.y, z = target.z }, { style = style, text = target.text })
                if id == nil then
                    id = map.blip({ x = target.x, y = target.y, z = target.z }, { style = style })
                end
                if type(id) == "number" and id ~= 0 then
                    map_layer.blips[key] = {
                        id = id,
                        x = target.x,
                        y = target.y,
                        z = target.z,
                        style_key = target.style_key,
                    }
                end
            end
        end
    end
end


-- ---------------------------------------------------------------------------
-- Hangar doors: walk the world-door registry, find hangar door objects at
-- owned airports, then unlock and open/close them on demand.
-- ---------------------------------------------------------------------------

-- GTA VI 1.0.2.1 model hashes are 64-bit MM3-64 values (not GTA V JOAAT32).
local HANGAR_DOOR_MODEL_64 = {
    ["0x0B9A2CBB6BDA8AE3"] = "prop_am_door_hangar_04a_l", -- vise-validate: model-hash
    ["0xDF673116CE4CCA2D"] = "prop_am_door_hangar_04a_r", -- vise-validate: model-hash
    ["0xBB30E8034B39C5D2"] = "prop_am_door_hangar_03a_l", -- vise-validate: model-hash
    ["0x67A9A92152DA686A"] = "prop_am_door_hangar_03a_r", -- vise-validate: model-hash
    ["0x3685F787CC17C26D"] = "prop_am_door_hangar_02a_l", -- vise-validate: model-hash
    ["0xA71D764C1D1A2EF1"] = "prop_am_door_hangar_02a_r", -- vise-validate: model-hash
    ["0x8626ED6E86EB3EAE"] = "prop_am_door_hangar_01a_l", -- vise-validate: model-hash
    ["0x15E89DDDB2845B92"] = "prop_am_door_hangar_01a_r", -- vise-validate: model-hash
    ["0x1A0E0867692C3BCC"] = "prop_am_door_tr_abi_18_hangar_01a_l", -- vise-validate: model-hash
    ["0xB5B1F10E31EA793F"] = "prop_am_door_tr_abi_18_hangar_01a_r", -- vise-validate: model-hash
    ["0x2310AAF3CC25A857"] = "prop_am_door_tr_mari_hangar_01a_l", -- vise-validate: model-hash
    ["0x6F3C741726091560"] = "prop_am_door_tr_mari_hangar_01a_r", -- vise-validate: model-hash
    ["0x24C6D1CFA3E572F3"] = "prop_am_door_tr_mari_hangar_02a_l", -- vise-validate: model-hash
    ["0x39531470AB9EF03B"] = "prop_am_door_tr_mari_hangar_02a_r", -- vise-validate: model-hash
    ["0x817C5543C33FAC91"] = "prop_am_door_res_hangar_01a_16m5x5m", -- vise-validate: model-hash
    ["0x7A04F36A0572328B"] = "prop_am_door_res_hangar_01a_16m6x10m", -- vise-validate: model-hash
    ["0xBDA070A0F025D8FF"] = "tr_abi_18_hangardoor_l", -- vise-validate: model-hash
    ["0xCAC9D5708B437696"] = "tr_abi_18_hangardoor_r", -- vise-validate: model-hash
    ["0x86E5CECE4064AEC6"] = "tr_abi_18_hangardoor_damaged", -- vise-validate: model-hash
}

local door_runtime = {
    base = nil,
    next_base_try = 0.0,
    scan_timer = 0.0,
    control_timer = 0.0,
    now = 0.0,
    modes = {},
    discovered = {},
    scan_logged = {},
    logged_state = {},
    model_64 = nil,
    warned_base = false,
    prompt = nil,
    prompt_text = nil,
    prompt_failed_at = -100.0,
    travel_seconds = 5.5,
}
local airport_gate_runtime = {}

local function read_u64_num(addr)
    if type(vise.memory) ~= "table" or type(vise.memory.read) ~= "function" then
        return nil
    end
    local b = vise.memory.read(addr, 8)
    if b == nil then
        return nil
    end
    local lo = buffer.readu32(b, 0)
    local hi = buffer.readu32(b, 4)
    return lo + hi * 4294967296.0
end

local function looks_like_game_image(base)
    if type(vise.memory) ~= "table" or type(vise.memory.read) ~= "function" then
        return false
    end
    if type(base) ~= "number" or base < 0x10000 then
        return false
    end
    local hdr = vise.memory.read(base, 2)
    if hdr == nil or buffer.readu8(hdr, 0) ~= 0x4D or buffer.readu8(hdr, 1) ~= 0x5A then
        return false
    end
    local reg = vise.memory.read(base + 0x7C22880, 16)
    if reg == nil then
        return false
    end
    local groups = buffer.readu32(reg, 0)
    local doors = buffer.readu32(reg, 4)
    local gp_lo = buffer.readu32(reg, 8)
    local gp_hi = buffer.readu32(reg, 12)
    local groups_ptr = gp_lo + gp_hi * 4294967296.0
    if groups < 4 or groups > 4096 or groups % 2 ~= 0 then
        return false
    end
    local n = groups
    while n > 1 do
        if n % 2 ~= 0 then
            return false
        end
        n = math.floor(n / 2)
    end
    if doors < 1 or doors > 200000 or groups_ptr < 0x10000 then
        return false
    end
    local probe = vise.memory.read(groups_ptr, 16)
    return probe ~= nil
end

local function get_game_image_base()
    if door_runtime.base ~= nil then
        return door_runtime.base
    end
    if door_runtime.next_base_try > 0.0 then
        return nil
    end
    if type(vise.memory) ~= "table" or type(vise.memory.read) ~= "function" then
        door_runtime.next_base_try = 5.0
        return nil
    end
    local preferred = 0x140000000
    if looks_like_game_image(preferred) then
        door_runtime.base = preferred
        return preferred
    end
    local ok, ptr = pcall(vise.native.call, "HUD::_CREATE_EMPTY_LOCALIZED_TEXT", "->u64")
    if ok and type(ptr) == "string" and ptr ~= "0x0000000000000000" then
        local b = vise.memory.read(ptr, 32)
        if b ~= nil then
            -- The returned text object holds pointers into the game module. Scan down in 64 KiB
            -- PE-alignment steps from each pointer for the MZ header and verify the door registry.
            for qi = 0, 3 do
                local lo = buffer.readu32(b, qi * 8)
                local hi = buffer.readu32(b, qi * 8 + 4)
                local qword = hi * 4294967296.0 + lo
                if qword > 0x10000 then
                    local cand = math.floor(qword / 65536.0) * 65536.0
                    for _ = 1, 4096 do
                        if cand < 0x10000 then
                            break
                        end
                        local hdr = vise.memory.read(cand, 2)
                        if hdr ~= nil and buffer.readu8(hdr, 0) == 0x4D and buffer.readu8(hdr, 1) == 0x5A then
                            if looks_like_game_image(cand) then
                                door_runtime.base = cand
                                vise.log(string.format("leonida_registry: game image base resolved 0x%X", cand))
                                return cand
                            end
                        end
                        cand -= 65536.0
                    end
                end
            end
        end
    end
    door_runtime.next_base_try = 8.0
    if not door_runtime.warned_base then
        door_runtime.warned_base = true
        vise.log("leonida_registry: hangar doors unavailable (game image base not resolved)")
    end
    return nil
end

local function get_object_pool()
    local base = door_runtime.base
    if base == nil or type(vise.memory) ~= "table" or type(vise.memory.read) ~= "function" then
        return nil
    end
    local raw = read_u64_num(base + 0xABBE2E8)
    local candidates = {}
    if raw ~= nil then
        table.insert(candidates, raw)
    end
    table.insert(candidates, base + 0xABBE2E8)
    for _, addr in ipairs(candidates) do
        local hb = vise.memory.read(addr, 64)
        if hb ~= nil then
            local items_lo = buffer.readu32(hb, 0)
            local items_hi = buffer.readu32(hb, 4)
            local items = items_lo + items_hi * 4294967296.0
            local item_size = buffer.readu32(hb, 8)
            local capacity = buffer.readu32(hb, 12)
            if
                items > 0x10000
                and item_size >= 0x80
                and item_size <= 0x400
                and capacity >= 1000
                and capacity <= 100000
            then
                return { items = items, item_size = item_size, capacity = capacity }
            end
        end
    end
    return nil
end

local function door_model_name(arch_addr)
    local b = vise.memory.read(arch_addr + 0x60, 8)
    if b == nil then
        return nil
    end
    local lo = buffer.readu32(b, 0)
    local hi = buffer.readu32(b, 4)
    local hex = string.format("0x%08X%08X", hi, lo)
    return HANGAR_DOOR_MODEL_64[hex]
end

local function resolve_door_object(pool, handle)
    local idx = handle % 0x20000
    if idx >= pool.capacity then
        return nil
    end
    local obj_addr = pool.items + idx * pool.item_size
    local ob = vise.memory.read(obj_addr, 0x80)
    if ob == nil then
        return nil
    end
    local arch_lo = buffer.readu32(ob, 0x20)
    local arch_hi = buffer.readu32(ob, 0x24)
    local arch = arch_lo + arch_hi * 4294967296.0
    if arch < 0x10000 then
        return nil
    end
    local model = door_model_name(arch)
    if model == nil then
        return nil
    end
    local lx = buffer.readf32(ob, 0x70)
    local ly = buffer.readf32(ob, 0x74)
    local lz = buffer.readf32(ob, 0x78)
    local tx = buffer.readi16(ob, 0x7C)
    local ty = buffer.readi16(ob, 0x7E)
    local x = lx + tx * 32.0
    local y = ly + ty * 32.0
    local z = lz
    if x ~= x or y ~= y or z ~= z then
        return nil
    end
    if x < -30000 or x > 30000 or y < -30000 or y > 30000 then
        x = lx
        y = ly
        z = lz
    end
    return { model = model, x = x, y = y, z = z }
end

local function scan_hangar_doors_for(venue)
    local base = get_game_image_base()
    if base == nil then
        return nil, 0
    end
    local reg = vise.memory.read(base + 0x7C22880, 16)
    if reg == nil then
        return nil, 0
    end
    local group_count = buffer.readu32(reg, 0)
    local gp_lo = buffer.readu32(reg, 8)
    local gp_hi = buffer.readu32(reg, 12)
    local groups_ptr = gp_lo + gp_hi * 4294967296.0
    if group_count < 4 or group_count > 4096 or groups_ptr < 0x10000 then
        return nil, 0
    end
    local pool = get_object_pool()
    local found = {}
    local scanned = 0
    local limit = tonumber(venue.door_radius) or (venue.radius + 180.0)
    local limit2 = limit * limit
    for gi = 0, group_count - 1 do
        local gb = vise.memory.read(groups_ptr + gi * 0x110, 0x110)
        if gb ~= nil then
            for si = 0, 15 do
                local ctrl = buffer.readu8(gb, si)
                if ctrl < 0x80 then
                    local off = 16 + si * 16
                    local id_lo = buffer.readu32(gb, off)
                    local id_hi = buffer.readu32(gb, off + 4)
                    local rec_lo = buffer.readu32(gb, off + 8)
                    local rec_hi = buffer.readu32(gb, off + 12)
                    local rec_ptr = rec_lo + rec_hi * 4294967296.0
                    if rec_ptr > 0x10000 then
                        local rb = vise.memory.read(rec_ptr, 0x38)
                        if
                            rb ~= nil
                            and buffer.readu32(rb, 0x10) == id_lo
                            and buffer.readu32(rb, 0x14) == id_hi
                        then
                            scanned += 1
                            local obj_handle = buffer.readu32(rb, 0x2C)
                            local flags = buffer.readu32(rb, 0x34)
                            if pool ~= nil and obj_handle ~= 0x1FFFF and obj_handle ~= 0 then
                                local info = resolve_door_object(pool, obj_handle)
                                if info ~= nil then
                                    local dx = info.x - venue.x
                                    local dy = info.y - venue.y
                                    local dz = info.z - venue.z
                                    if dx * dx + dy * dy + dz * dz <= limit2 then
                                        local id_hex = string.format("0x%08X%08X", id_hi, id_lo)
                                        found[id_hex] = {
                                            id_hex = id_hex,
                                            rec_ptr = rec_ptr,
                                            flags = flags,
                                            model = info.model,
                                            x = info.x,
                                            y = info.y,
                                            z = info.z,
                                            target = nil,
                                            last_set = -100.0,
                                            last_ratio = nil,
                                            last_ratio_change = -100.0,
                                            unlock_sent = false,
                                            last_unlock = -100.0,
                                            skipped = false,
                                            logged_target = nil,
                                            commanded = nil,
                                            ratio_target = nil,
                                            ramping = false,
                                        }
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return found, scanned
end

local function known_doors_for(venue)
    local out = {}
    if venue.known_doors == nil then
        return out
    end
    for _, d in ipairs(venue.known_doors) do
        out[d.id] = {
            id_hex = d.id,
            rec_ptr = nil,
            flags = if d.locked then 0x01000001 else 0,
            model = d.model,
            x = d.x,
            y = d.y,
            z = d.z,
            target = nil,
            last_set = -100.0,
            last_ratio = nil,
            last_ratio_change = -100.0,
            unlock_sent = false,
            last_unlock = -100.0,
            unlock_ready_at = 0.0,
            skipped = false,
            logged_target = nil,
            known = true,
            locked = d.locked == true,
            commanded = nil,
            ratio_target = nil,
            ramping = false,
        }
    end
    return out
end

local function door_current_flags(rec)
    if rec.rec_ptr ~= nil and type(vise.memory) == "table" and type(vise.memory.read) == "function" then
        local b = vise.memory.read(rec.rec_ptr + 0x34, 4)
        if b ~= nil then
            return buffer.readu32(b, 0)
        end
    end
    return rec.flags or 0
end

local function door_current_ratio(rec)
    local ok, ratio = pcall(vise.native.call, "OBJECT::_GET_DOOR_OPEN_RATIO", "u64->f32", rec.id_hex)
    if ok and type(ratio) == "number" then
        return ratio
    end
    return nil
end

local function apply_hangar_door(rec, want_open, now)
    if rec.known then
        -- Baked door ids have no record pointer, so track the lock ourselves: send the
        -- unlock request once, wait one control tick, then drive the door ratio.
        if rec.locked then
            if not want_open then
                return false
            end
            if not rec.unlock_sent then
                rec.unlock_sent = true
                rec.last_unlock = now
                rec.unlock_ready_at = now + 1.5
                pcall(
                    vise.native.call,
                    "OBJECT::_REQUEST_SET_DOOR_FLAGS",
                    "u64,b,i32,i32,i32->",
                    rec.id_hex,
                    true,
                    1,
                    0,
                    0
                )
            end
            if now < (rec.unlock_ready_at or 0.0) then
                return false
            end
            rec.locked = false
            rec.unlock_sent = false
        end
    else
        local flags = door_current_flags(rec)
        rec.flags = flags
        if flags % 2 == 1 then
            if not rec.unlock_sent or now - (rec.last_unlock or -100.0) > 4.0 then
                rec.unlock_sent = true
                rec.last_unlock = now
                pcall(
                    vise.native.call,
                    "OBJECT::_REQUEST_SET_DOOR_FLAGS",
                    "u64,b,i32,i32,i32->",
                    rec.id_hex,
                    true,
                    1,
                    0,
                    0
                )
            end
            return false
        end
        rec.unlock_sent = false
    end
    local target = if want_open then 1.0 else 0.0
    local ratio = door_current_ratio(rec)
    if ratio ~= nil then
        if rec.last_ratio == nil or math.abs(ratio - rec.last_ratio) > 0.005 then
            rec.last_ratio = ratio
            rec.last_ratio_change = now
        end
    end
    if rec.commanded == nil then
        rec.commanded = if ratio ~= nil then math.clamp(ratio, -1.0, 1.0) else 0.0
    end
    if rec.ratio_target ~= target then
        -- Drive the heavy leaf gradually over door_runtime.travel_seconds instead of
        -- snapping the whole target in one call (which opens the big hangar leaf in ~1.5 s).
        rec.ratio_target = target
        rec.target = target
        rec.ramping = math.abs(rec.commanded - target) > 0.001
        rec.last_set = now
        if not rec.ramping then
            pcall(
                vise.native.call,
                "OBJECT::_SET_DOOR_OPEN_RATIO",
                "u64,f32,b,i32->",
                rec.id_hex,
                target,
                false,
                2
            )
        end
        if rec.logged_target ~= target then
            rec.logged_target = target
            return true
        end
    end
    return false
end

function door_runtime.update_ramps(dt)
    local step = dt / (door_runtime.travel_seconds or 5.5)
    if step <= 0.0 then
        return
    end
    for _, venue in ipairs(AIRPORTS) do
        if ledger.props.aero[venue.id] then
            local dst = door_runtime.discovered[venue.id]
            if dst ~= nil then
                for _, rec in pairs(dst) do
                    if rec.ramping then
                        local goal = rec.ratio_target or rec.target or rec.commanded or 0.0
                        local cur = rec.commanded or 0.0
                        if cur < goal then
                            cur = math.min(goal, cur + step)
                        elseif cur > goal then
                            cur = math.max(goal, cur - step)
                        else
                            cur = goal
                        end
                        rec.commanded = cur
                        pcall(
                            vise.native.call,
                            "OBJECT::_SET_DOOR_OPEN_RATIO",
                            "u64,f32,b,i32->",
                            rec.id_hex,
                            cur,
                            false,
                            2
                        )
                        if math.abs(cur - goal) <= 0.0001 then
                            rec.ramping = false
                            rec.commanded = goal
                        end
                    end
                end
            end
        end
    end
end

local function door_mode_name(venue_id)
    -- Manual by default: doors stay shut until opened from the phone app or the door prompt.
    return door_runtime.modes[venue_id] or "closed"
end

local function door_mode_index(venue_id)
    local mode = door_mode_name(venue_id)
    if mode == "open" then
        return 2
    elseif mode == "auto" then
        return 3
    end
    return 1
end

local function set_door_mode_index(venue_id, idx)
    local mode = "closed"
    if idx == 2 then
        mode = "open"
    elseif idx == 3 then
        mode = "auto"
    end
    door_runtime.modes[venue_id] = mode
    door_runtime.control_timer = 0.0
    door_runtime.scan_timer = math.min(door_runtime.scan_timer, 0.0)
end

local function update_door_interaction_prompt(now)
    local wants_prompt = ledger.props.aero.vcia == true and GameUI ~= nil and type(GameUI.prompt) == "function"
    if wants_prompt then
        local mode = door_mode_name("vcia")
        local text = if mode == "open" then "CLOSE HANGAR DOOR" else "OPEN HANGAR DOOR"
        if door_runtime.prompt == nil then
            if now - (door_runtime.prompt_failed_at or -100.0) < 3.0 then
                return
            end
            local handle, _err = GameUI.prompt({
                text = text,
                at = { x = -2494.7, y = -111.7, z = 4.7 },
                on_press = function()
                    local cur = door_mode_name("vcia")
                    local next_mode = if cur == "open" then "closed" else "open"
                    door_runtime.modes.vcia = next_mode
                    door_runtime.control_timer = 0.0
                    door_runtime.scan_timer = math.min(door_runtime.scan_timer, 0.0)
                    notices.aero = if next_mode == "open" then "Hangar doors opening." else "Hangar doors closing."
                    if apps.aero ~= nil and apps.aero.visible then
                        rebuild_rows("aero")
                    end
                end,
            })
            if handle ~= nil then
                door_runtime.prompt = handle
                door_runtime.prompt_text = text
            else
                door_runtime.prompt_failed_at = now
            end
        elseif door_runtime.prompt_text ~= text then
            local ok = pcall(door_runtime.prompt.set_text, door_runtime.prompt, text)
            if ok then
                door_runtime.prompt_text = text
            end
        end
    elseif door_runtime.prompt ~= nil then
        pcall(door_runtime.prompt.remove, door_runtime.prompt)
        door_runtime.prompt = nil
        door_runtime.prompt_text = nil
    end
end

local function gate_boom_ratio(id)
    local ok, r = pcall(vise.native.call, "OBJECT::_GET_DOOR_OPEN_RATIO", "u64->f32", id)
    if ok and type(r) == "number" then
        return math.abs(r)
    end
    return 0.0
end

local function unlock_gate_boom_arms(gate)
    for _, id in ipairs(gate.ids) do
        pcall(vise.native.call, "OBJECT::_REQUEST_SET_DOOR_FLAGS", "u64,b,i32,i32,i32->", id, true, 1, 0, 0)
    end
end

local function set_gate_boom_ratio(gate, want_open)
    local target = if want_open then 1.0 else 0.0
    for _, id in ipairs(gate.ids) do
        pcall(vise.native.call, "OBJECT::_SET_DOOR_OPEN_RATIO", "u64,f32,b,i32->", id, target, false, 2)
    end
end

local function gate_boom_moving(gate)
    for _, id in ipairs(gate.ids) do
        if gate_boom_ratio(id) > 0.01 then
            return true
        end
    end
    return false
end

local function update_vcia_gates(now, px, py)
    local venue = nil
    for _, v in ipairs(AIRPORTS) do
        if v.id == "vcia" then
            venue = v
            break
        end
    end
    if venue == nil or venue.gates == nil then
        return
    end
    local owned = ledger.props.aero.vcia == true
    local open_r2 = 35.0 * 35.0
    local close_r2 = 55.0 * 55.0
    for gi, gate in ipairs(venue.gates) do
        local dx = px - gate.x
        local dy = py - gate.y
        local d2 = dx * dx + dy * dy
        local state = airport_gate_runtime[gi]
        if state == nil then
            state = { open = false, opening = false, stage = "unlock", last_set = -100.0 }
            airport_gate_runtime[gi] = state
        end
        local beyond_close = d2 > close_r2
        if state.open then
            if (not owned) or beyond_close then
                set_gate_boom_ratio(gate, false)
                state.open = false
                state.opening = false
                state.last_set = now
                if owned then
                    vise.log("leonida_registry: closing airport gate (" .. gate.name .. ")")
                end
            else
                -- The game's boom-arm/door logic releases the arm (target -> 0, drive mode 0)
                -- a few seconds after it is raised. Re-assert the open target every tick
                -- (0.5 s) so the arm stays raised while the owner is at the gate.
                set_gate_boom_ratio(gate, true)
                state.last_set = now
            end
        elseif state.opening then
            if (not owned) or beyond_close then
                set_gate_boom_ratio(gate, false)
                state.opening = false
                state.last_set = now
                if owned then
                    vise.log("leonida_registry: closing airport gate (" .. gate.name .. ")")
                end
            elseif state.stage == "unlock" then
                -- Let the unlock request rebuild the door record before driving the ratio.
                if now - (state.last_set or -100.0) >= 1.5 then
                    set_gate_boom_ratio(gate, true)
                    state.stage = "set"
                    state.last_set = now
                end
            elseif gate_boom_moving(gate) then
                state.opening = false
                state.open = true
            elseif now - (state.last_set or -100.0) >= 1.5 then
                set_gate_boom_ratio(gate, true)
                state.last_set = now
            end
        elseif owned and d2 <= open_r2 then
            state.opening = true
            state.stage = "unlock"
            state.last_set = now
            unlock_gate_boom_arms(gate)
            vise.log("leonida_registry: opening airport gate (" .. gate.name .. ")")
        end
    end
end

local function update_hangar_doors(dt)
    if type(vise.memory) ~= "table" or type(vise.memory.read) ~= "function" or not vise.native.available() then
        return
    end
    door_runtime.update_ramps(dt)
    door_runtime.next_base_try -= dt
    door_runtime.control_timer -= dt
    if door_runtime.control_timer > 0.0 then
        return
    end
    door_runtime.control_timer = 0.5
    door_runtime.now += 0.5
    local now = door_runtime.now
    update_door_interaction_prompt(now)
    local ped = get_player_ped()
    if ped == nil then
        return
    end
    local ok_c, px, py, pz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if not ok_c or type(px) ~= "number" or type(py) ~= "number" then
        return
    end
    update_vcia_gates(now, px, py)
    local nearest = nil
    local nearest_d2 = nil
    for _, venue in ipairs(AIRPORTS) do
        if ledger.props.aero[venue.id] then
            local dx = px - venue.x
            local dy = py - venue.y
            local dz = pz - venue.z
            local d2 = dx * dx + dy * dy + dz * dz
            local scan_limit = venue.radius + 250.0
            if d2 <= scan_limit * scan_limit and (nearest == nil or d2 < nearest_d2) then
                nearest = venue
                nearest_d2 = d2
            end
        end
    end
    door_runtime.scan_timer -= 0.5
    if nearest ~= nil then
        local dst = door_runtime.discovered[nearest.id]
        local need_populate = dst == nil
        if not need_populate then
            local count = 0
            for _ in pairs(dst) do
                count += 1
            end
            need_populate = count == 0
        end
        if need_populate then
            if nearest.known_doors ~= nil then
                -- Venue has baked door ids: no registry walk at all during play.
                local known = known_doors_for(nearest)
                door_runtime.discovered[nearest.id] = known
                local count = 0
                for id_hex, rec in pairs(known) do
                    count += 1
                    if rec.locked and not rec.unlock_sent then
                        rec.unlock_sent = true
                        rec.last_unlock = now
                        rec.unlock_ready_at = now + 1.5
                        pcall(
                            vise.native.call,
                            "OBJECT::_REQUEST_SET_DOOR_FLAGS",
                            "u64,b,i32,i32,i32->",
                            rec.id_hex,
                            true,
                            1,
                            0,
                            0
                        )
                    end
                    vise.log(
                        "leonida_registry: hangar door "
                            .. tostring(id_hex)
                            .. " ("
                            .. tostring(rec.model)
                            .. ") near "
                            .. nearest.short
                    )
                end
                local log_key = nearest.id .. ":" .. tostring(count)
                if not door_runtime.scan_logged[log_key] then
                    door_runtime.scan_logged[log_key] = true
                    vise.log(
                        "leonida_registry: hangar scan near "
                            .. nearest.short
                            .. ": "
                            .. tostring(count)
                            .. " door(s) found (known building doors)"
                    )
                end
            elseif door_runtime.scan_timer <= 0.0 then
                -- Fallback for custom venues without baked door ids. Walk the registry only
                -- once (or retry slowly if the door objects were not streamed yet); a full
                -- Luau registry walk takes well over a second, so never loop it every 1.5 s.
                door_runtime.scan_timer = 8.0
                local found, scanned = scan_hangar_doors_for(nearest)
                if found ~= nil then
                    local merged = door_runtime.discovered[nearest.id] or {}
                    for id_hex, rec in pairs(found) do
                        local existing = merged[id_hex]
                        if existing ~= nil then
                            existing.rec_ptr = rec.rec_ptr
                            existing.flags = rec.flags
                            existing.model = rec.model
                            existing.x = rec.x
                            existing.y = rec.y
                            existing.z = rec.z
                        else
                            merged[id_hex] = rec
                            vise.log(
                                "leonida_registry: hangar door "
                                    .. tostring(id_hex)
                                    .. " ("
                                    .. tostring(rec.model)
                                    .. ") near "
                                    .. nearest.short
                            )
                        end
                    end
                    door_runtime.discovered[nearest.id] = merged
                    local count = 0
                    for _ in pairs(merged) do
                        count += 1
                    end
                    local log_key = nearest.id .. ":" .. tostring(count)
                    if not door_runtime.scan_logged[log_key] then
                        door_runtime.scan_logged[log_key] = true
                        vise.log(
                            "leonida_registry: hangar scan near "
                                .. nearest.short
                                .. ": "
                                .. tostring(count)
                                .. " door(s) found (registry "
                                .. tostring(scanned or 0)
                                .. " doors)"
                        )
                    end
                end
            end
        end
    end
    for _, venue in ipairs(AIRPORTS) do
        if ledger.props.aero[venue.id] then
            local dst = door_runtime.discovered[venue.id]
            if dst ~= nil then
                local dx = px - venue.x
                local dy = py - venue.y
                local dz = pz - venue.z
                local d2 = dx * dx + dy * dy + dz * dz
                local near_limit = venue.radius + 130.0
                local apply_limit = venue.radius + 190.0
                local near = d2 <= near_limit * near_limit
                local apply_near = d2 <= apply_limit * apply_limit
                local mode = door_mode_name(venue.id)
                local want_open = false
                if mode == "open" then
                    want_open = true
                elseif mode == "closed" then
                    want_open = false
                else
                    want_open = near
                end
                if apply_near then
                    for _, rec in pairs(dst) do
                        local changed = apply_hangar_door(rec, want_open, now)
                        if changed then
                            local state_key = venue.id .. (if want_open then ":open" else ":close")
                            local opposite_key = venue.id .. (if want_open then ":close" else ":open")
                            door_runtime.logged_state[opposite_key] = nil
                            if not door_runtime.logged_state[state_key] then
                                door_runtime.logged_state[state_key] = true
                                vise.log(
                                    "leonida_registry: "
                                        .. (if want_open then "opening" else "closing")
                                        .. " hangar doors at "
                                        .. venue.short
                                )
                            end
                        end
                    end
                elseif mode ~= "open" then
                    -- If the player leaves the apron quickly (or teleports/flies off), the auto/closed
                    -- mode still sends one close request for any door that was left open.
                    for _, rec in pairs(dst) do
                        if rec.target == 1.0 then
                            local changed = apply_hangar_door(rec, false, now)
                            if changed and not door_runtime.logged_state[venue.id .. ":close"] then
                                door_runtime.logged_state[venue.id .. ":close"] = true
                                door_runtime.logged_state[venue.id .. ":open"] = nil
                                vise.log("leonida_registry: closing hangar doors at " .. venue.short)
                            end
                        end
                    end
                end
            end
        end
    end
end

local EXTRA = {
    receipts = { aero = nil, marine = nil, yacht = nil },
    seq = 0,
    call = { id = nil, phase = nil, at = 0.0, until_at = 0.0 },
}

function EXTRA.app_title(which)
    if which == "aero" then
        return "Wing It"
    elseif which == "yacht" then
        return "Yachts Baby!"
    end
    return "Berth Control"
end

function EXTRA.game_clock_fields()
    local function num(name, fallback)
        if not vise.native.available() then
            return fallback
        end
        local ok, v = pcall(vise.native.call, name, "->i32")
        if ok and type(v) == "number" then
            return math.floor(v)
        end
        return fallback
    end
    return num("CLOCK::GET_CLOCK_HOURS", 12),
        num("CLOCK::GET_CLOCK_MINUTES", 0),
        num("CLOCK::GET_CLOCK_DAY_OF_MONTH", 1),
        num("CLOCK::GET_CLOCK_MONTH", 1),
        num("CLOCK::GET_CLOCK_YEAR", 2026)
end

function EXTRA.clock_time_text(h, m)
    local hh = ((h % 24) + 24) % 24
    local suffix = if hh >= 12 then "pm" else "am"
    local h12 = hh % 12
    if h12 == 0 then
        h12 = 12
    end
    return string.format("%d:%02d %s", h12, m % 60, suffix)
end

function EXTRA.receipt_when_text()
    local h, m, day, month, year = EXTRA.game_clock_fields()
    return string.format(
        "%04d-%02d-%02d %s",
        year % 10000,
        math.clamp(month, 1, 12),
        math.clamp(day, 1, 31),
        EXTRA.clock_time_text(h, m)
    )
end

function EXTRA.next_receipt_ref()
    EXTRA.seq += 1
    local h, m, _, _, year = EXTRA.game_clock_fields()
    return string.format("LR-%04d-%04d", year % 10000, (EXTRA.seq * 37 + h * 13 + m * 7) % 10000)
end

function EXTRA.build_receipt(which, opts)
    local lines = {}
    for _, line in ipairs(opts.lines or {}) do
        table.insert(lines, tostring(line))
    end
    EXTRA.receipts[which] = {
        title = tostring(opts.title or "Receipt"),
        tag = tostring(opts.tag or EXTRA.app_title(which)),
        ref = EXTRA.next_receipt_ref(),
        when = EXTRA.receipt_when_text(),
        lines = lines,
        footer = tostring(opts.footer or ("Thank you for choosing " .. EXTRA.app_title(which) .. ".")),
    }
end

function EXTRA.notify(title, body, seconds)
    if not vise.native.available() then
        return
    end
    if GameUI ~= nil and type(GameUI.notice) == "function" then
        local text = tostring(body or "")
        if title ~= nil and tostring(title) ~= "" then
            text = tostring(title) .. ": " .. text
        end
        -- VISE's "tip" notice renders the native dark notification box (top-left);
        -- the "toast" kind returns an internal error in 1.0.2.1.
        pcall(GameUI.notice, "tip", "", text, { seconds = seconds or 6 })
    end
end

-- Best-effort native call-screen overlay: VISE can only drive UiCallScreen while it is
-- already registered/can launch, so skip arm-for-later when unavailable and rely on the toast.
function EXTRA.try_phone_call(caller, status, seconds)
    if GameUI == nil then
        return
    end
    local phone_api = GameUI.phone
    if type(phone_api) ~= "table" or type(phone_api.call_show) ~= "function" then
        return
    end
    local can_show = false
    if type(phone_api.call_state) == "function" then
        local ok, st = pcall(phone_api.call_state)
        if ok and type(st) == "table" and (st.screen_registered == true or st.can_launch == true) then
            can_show = true
        end
    end
    if not can_show then
        return
    end
    if EXTRA.call.id ~= nil and type(phone_api.call_end) == "function" then
        pcall(phone_api.call_end, EXTRA.call.id)
    end
    local okc, id = pcall(phone_api.call_show, {
        caller = tostring(caller or "Leonida Registry"),
        status = tostring(status or "Update"),
        state = "ringing",
    })
    if okc and type(id) == "number" then
        EXTRA.call.id = id
        EXTRA.call.phase = "ringing"
        EXTRA.call.at = 0.0
        EXTRA.call.until_at = seconds or 6.0
    end
end

function EXTRA.update_phone_call(dt)
    local id = EXTRA.call.id
    if id == nil or GameUI == nil or type(GameUI.phone) ~= "table" then
        return
    end
    local phone_api = GameUI.phone
    EXTRA.call.at += dt
    if EXTRA.call.phase == "ringing" and EXTRA.call.at >= 1.2 then
        EXTRA.call.phase = "connected"
        if type(phone_api.call_update) == "function" then
            pcall(phone_api.call_update, id, { state = "connected" })
        end
    end
    if EXTRA.call.at >= (EXTRA.call.until_at or 6.0) then
        if type(phone_api.call_end) == "function" then
            pcall(phone_api.call_end, id)
        end
        EXTRA.call.id = nil
        EXTRA.call.phase = nil
    end
end

function EXTRA.recovery_fee(rec)
    local base = math.floor((tonumber(rec.price) or 0) * 0.10 / PRICE.step + 0.5) * PRICE.step
    return math.max(250, base)
end

local function set_notice(which, text)
    notices[which] = tostring(text or "")
end

local function owned_records(which)
    local out = {}
    for _, rec in ipairs(ledger.vehicles) do
        if app_of_kind(rec.kind) == which then
            table.insert(out, rec)
        end
    end
    return out
end

local function owned_venues(which)
    local out = {}
    if which == "yacht" then
        -- Private anchorages are included with every Yachts Baby purchase.
        for _, venue in ipairs(YACHT_ANCHORAGES) do
            table.insert(out, venue)
        end
        return out
    end
    for _, venue in ipairs(VENUES[which] or {}) do
        if ledger.props[which] ~= nil and ledger.props[which][venue.id] then
            table.insert(out, venue)
        end
    end
    return out
end

local function venue_usage(which, venue_id)
    local count = 0
    for _, rec in ipairs(ledger.vehicles) do
        if app_of_kind(rec.kind) == which and rec.home == venue_id then
            count += 1
        end
    end
    return count
end

local function find_owned_record(which, id)
    for _, rec in ipairs(ledger.vehicles) do
        if rec.id == id and app_of_kind(rec.kind) == which then
            return rec
        end
    end
    return nil
end

local function find_record_by_catalog(which, catalog_id)
    for _, rec in ipairs(ledger.vehicles) do
        if rec.catalog_id == catalog_id and app_of_kind(rec.kind) == which then
            return rec
        end
    end
    return nil
end

local function find_record_by_hash(hash)
    local upper = string.upper(hash)
    for _, rec in ipairs(ledger.vehicles) do
        if record_hash(rec) == upper then
            return rec
        end
    end
    return nil
end

local function refresh_balances()
    if not vise.native.available() then
        return false
    end
    local bank, wallet = read_balances()
    local changed = bank ~= balances.bank or wallet ~= balances.wallet
    balances.bank = bank
    balances.wallet = wallet
    return changed
end

local function queue(which, action)
    action.which = which
    pending_action = action
end

local function go_screen(which, screen, nav)
    local v = views[which]
    v.screen = screen
    v.nav = nav
    v.home_index = 1
    if apps[which] ~= nil and apps[which].visible then
        rebuild_rows(which)
    end
end

local function open_app(which)
    local app = apps[which]
    if app == nil then
        return
    end
    for _, other in pairs(apps) do
        if other ~= app then
            other.visible = false
        end
    end
    active_app = which
    app.visible = true
    views[which].screen = "main"
    views[which].nav = nil
    views[which].home_index = 1
    views[which].dirty = false
    notices[which] = ""
    refresh_balances()
    refresh_views_after_external_load()
    rebuild_rows(which)
    vise.log("leonida_registry: opened " .. which .. " (" .. tostring(app.id) .. ")")
end

local function hide_app(which)
    if apps[which] ~= nil then
        apps[which].visible = false
    end
    if active_app == which then
        active_app = nil
    end
end

handle_back = function(which)
    local v = views[which]
    if v.screen ~= "main" then
        if v.screen == "sell" and v.nav ~= nil then
            local id = v.nav.id
            go_screen(which, "vehicle", { id = id })
        elseif v.screen == "customize" and v.nav ~= nil and v.nav.id ~= nil then
            go_screen(which, "vehicle", { id = v.nav.id })
        elseif (v.screen == "livery" or v.screen == "parts") and v.nav ~= nil and v.nav.id ~= nil then
            queue(which, { op = if v.screen == "livery" then "cancel_livery" else "cancel_parts", id = v.nav.id })
        elseif v.screen == "vehicle" and v.nav ~= nil and v.nav.back ~= nil then
            go_screen(which, "main")
        else
            go_screen(which, "main")
        end
    else
        hide_app(which)
    end
end

-- Builds the current app page. Callbacks only queue work; native calls happen in tick.
rebuild_rows = function(which)
    local app = apps[which]
    if app == nil then
        return
    end
    local v = views[which]
    local rows = {}
    local function header(text)
        table.insert(rows, { kind = "header", label = text })
    end
    local function info(text)
        table.insert(rows, { kind = "info", label = text })
    end
    local function note(text)
        table.insert(rows, { kind = "info", style = "note", label = text })
    end
    local function balance()
        table.insert(rows, { kind = "info", style = "balance", bank = balances.bank, wallet = balances.wallet })
    end
    local function photo(image, tag, specs, spec_title)
        table.insert(rows, {
            kind = "info",
            style = "photo",
            image = image,
            tag = tag or "",
            specs = specs or {},
            spec_title = spec_title or tag or "",
        })
    end
    local function action(label, detail, fn, image)
        table.insert(rows, {
            kind = "action",
            label = label,
            detail = detail or "",
            on_select = fn,
            image = image,
        })
    end
    local function choice(label, choices, value, on_change)
        table.insert(rows, {
            kind = "choice",
            label = label,
            choices = choices,
            value = value,
            on_change = on_change,
        })
    end

    if v.screen == "main" then
        balance()
        if notices[which] ~= "" then
            note(fit(notices[which], 40))
        end
        if not save_loaded then
            info("Loading registry...")
            v.rows = rows
            if app.visible and publish_view ~= nil then
                publish_view(which)
            end
            return
        end

        if which == "yacht" then
            local records = owned_records(which)
            header("My superyachts (" .. tostring(#records) .. ")")
            if #records == 0 then
                info("None yet. Tragically empty.")
            else
                for _, rec in ipairs(records) do
                    local venue = venue_by_id(which, rec.home)
                    local venue_name = if venue ~= nil then venue.short else "Unknown"
                    action(fit(rec.label, 22), "Moored " .. venue_name, function()
                        queue(which, { op = "open_vehicle", id = rec.id })
                    end, vehicle_thumb(rec.catalog_id, rec.kind))
                end
            end

            header("Superyachts for sale")
            info("Buy-only. Real GTA VI superyachts. No haggling.")
            for _, entry in ipairs(CATALOG) do
                if entry.app == "yacht" then
                    local owned = find_record_by_catalog(which, entry.id) ~= nil
                    action(fit(entry.label, 22), if owned then "Owned" else price_short(entry.price), function()
                        if owned then
                            queue(which, { op = "open_vehicle", id = entry.id })
                        else
                            queue(which, { op = "open_buy", id = entry.id })
                        end
                    end, vehicle_thumb(entry.id, entry.kind))
                end
            end

            header("The lifestyle")
            info("Three real superyachts. Zero humility.")
            info("Static, colossal and permanently moored.")
            info("Crew, champagne and an NDA included.")
        else
            header("Register " .. string.upper(property_noun(which) == "Hangar" and "aircraft" or "boat"))
            if current_info ~= nil and current_info.app == which and not current_info.yacht_model then
                info("Current: " .. fit(current_info.label, 26))
                action(
                    "Register current",
                    price_short(current_info.fee),
                    function()
                        queue(which, { op = "open_register" })
                    end,
                    vehicle_thumb(current_info.catalog_id, current_info.kind)
                )
            elseif which == "marine" and current_info ~= nil and current_info.yacht_model then
                info("Yachts are bought in Yachts Baby!.")
            else
                info(register_hint(which))
            end

            local records = owned_records(which)
            header("My " .. vehicle_noun(which) .. " (" .. tostring(#records) .. ")")
            if #records == 0 then
                info("None registered yet.")
            else
                for _, rec in ipairs(records) do
                    local venue = venue_by_id(which, rec.home)
                    local venue_name = if venue ~= nil then venue.short else "Unknown"
                    local detail = if rec.destroyed then "Destroyed" else "Stored " .. venue_name
                    action(fit(rec.label, 22), detail, function()
                        queue(which, { op = "open_vehicle", id = rec.id })
                    end, vehicle_thumb(rec.catalog_id, rec.kind))
                end
            end

            header("Buy " .. vehicle_noun(which))
            for _, entry in ipairs(CATALOG) do
                if entry.app == which and not entry.yacht_model then
                    local owned = find_record_by_catalog(which, entry.id) ~= nil
                    action(fit(entry.label, 22), if owned then "Owned" else price_short(entry.price), function()
                        if owned then
                            queue(which, { op = "open_vehicle", id = entry.id })
                        else
                            queue(which, { op = "open_buy", id = entry.id })
                        end
                    end, vehicle_thumb(entry.id, entry.kind))
                end
            end

            header(property_noun_plural(which))
            if which == "aero" then
                info("Owned hangars grant airport access.")
            else
                info("Owned berths store and retrieve boats.")
            end
            for _, venue in ipairs(VENUES[which]) do
                if ledger.props[which][venue.id] then
                    local used = venue_usage(which, venue.id)
                    action(fit(venue.short, 18), "Owned " .. tostring(used) .. "/" .. tostring(SLOTS_PER_PROPERTY), function()
                        queue(which, { op = "open_property", id = venue.id })
                    end, venue_thumb(which, venue.id))
                else
                    action("Buy " .. fit(venue.short, 18), price_short(venue.price), function()
                        queue(which, { op = "open_buy_property", id = venue.id })
                    end, venue_thumb(which, venue.id))
                end
            end
        end
    elseif v.screen == "buy" then
        local entry = if v.nav ~= nil and v.nav.id ~= nil then find_catalog_entry(v.nav.id) else nil
        if entry == nil or entry.app ~= which then
            go_screen(which, "main")
            return
        end
        if which == "yacht" then
            local anch = if entry.home ~= nil then venue_by_id(which, entry.home) else nil
            photo(vehicle_photo(entry.id, entry.kind), "SUPERYACHT", {
                entry.label,
                entry.yacht_class or "Superyacht",
                "Price " .. format_money(entry.price),
                "Mooring: " .. (if anch ~= nil then anch.short else "-"),
            }, entry.label)
            if notices[which] ~= "" then
                note(fit(notices[which], 40))
            end
            header("Acquire a superyacht")
            info(fit(entry.label, 32))
            info("Price " .. format_money(entry.price))
            info(fit(entry.tagline or "For the discerning billionaire.", 48))
            info(fit(entry.blurb or "", 48))
            if entry.amenity ~= nil then
                info(fit(entry.amenity, 48))
            end
            if entry.length ~= nil then
                info(fit(entry.length .. "  |  " .. (entry.decks or "Superyacht") .. "  |  " .. (entry.crew or "Crew included"), 46))
            end
            if anch ~= nil then
                info("Mooring: " .. fit(anch.name, 34))
                if anch.blurb ~= nil then
                    info(fit(anch.blurb, 48))
                end
            end
            info("The real GTA VI yacht loads at this mooring.")
            action("Wire the money", price_short(entry.price), function()
                queue(which, { op = "buy_vehicle", id = entry.id })
            end)
            action("Cancel", "", function()
                queue(which, { op = "go_main" })
            end)
        else
            photo(vehicle_photo(entry.id, entry.kind), string.upper(kind_label(entry.kind)), {
                entry.label,
                kind_label(entry.kind),
                "Price " .. format_money(entry.price),
                "Registration " .. format_money(entry.fee),
            }, entry.label)
            if notices[which] ~= "" then
                note(fit(notices[which], 40))
            end
            header("Order " .. kind_label(entry.kind))
            info(fit(entry.label, 32))
            info("Price " .. format_money(entry.price))
            local venues = owned_venues(which)
            if #venues == 0 then
                info("Buy a " .. string.lower(property_noun(which)) .. " first.")
            else
                local names = {}
                for _, venue in ipairs(venues) do
                    table.insert(names, venue.short)
                end
                local idx = math.clamp(tonumber(v.home_index) or 1, 1, #venues)
                v.home_index = idx
                choice(property_noun(which), names, idx, function(next_idx)
                    v.home_index = next_idx
                end)
                info("Stored at " .. venues[idx].short)
                action("Confirm purchase", price_short(entry.price), function()
                    queue(which, { op = "buy_vehicle", id = entry.id, home_index = v.home_index })
                end)
            end
            action("Cancel", "", function()
                queue(which, { op = "go_main" })
            end)
        end
    elseif v.screen == "buy_property" then
        local venue = if v.nav ~= nil and v.nav.id ~= nil then venue_by_id(which, v.nav.id) else nil
        if venue == nil then
            go_screen(which, "main")
            return
        end
        photo(venue_photo(which, venue.id), string.upper(property_noun(which)), {
            venue.name,
            property_noun(which),
            "Price " .. format_money(venue.price),
            if which == "aero"
                then "Airport access + " .. tostring(SLOTS_PER_PROPERTY) .. " slots"
                else "Stores up to " .. tostring(SLOTS_PER_PROPERTY) .. " boats",
        }, venue.name)
        if notices[which] ~= "" then
            note(fit(notices[which], 40))
        end
        header("Buy " .. property_noun(which))
        info(fit(venue.name, 34))
        info("Price " .. format_money(venue.price))
        if which == "aero" then
            info("Airport access + " .. tostring(SLOTS_PER_PROPERTY) .. " aircraft slots.")
        else
            info("Stores up to " .. tostring(SLOTS_PER_PROPERTY) .. " boats.")
        end
        action("Set GPS waypoint", "", function()
            queue(which, { op = "property_waypoint", id = venue.id })
        end)
        action("Confirm purchase", price_short(venue.price), function()
            queue(which, { op = "buy_property", id = venue.id })
        end)
        action("Cancel", "", function()
            queue(which, { op = "go_main" })
        end)
    elseif v.screen == "register" then
        local has_current = current_info ~= nil and current_info.app == which
        if has_current then
            photo(vehicle_photo(current_info.catalog_id, current_info.kind), string.upper(kind_label(current_info.kind)), {
                current_info.label,
                kind_label(current_info.kind),
                "Registration fee " .. format_money(current_info.fee),
            }, current_info.label)
        end
        if notices[which] ~= "" then
            note(fit(notices[which], 40))
        end
        if not has_current then
            info(register_hint(which))
            action("Back", "", function()
                queue(which, { op = "go_main" })
            end)
        else
            header("Register " .. kind_label(current_info.kind))
            info("Current: " .. fit(current_info.label, 26))
            info("Fee " .. format_money(current_info.fee))
            local venues = owned_venues(which)
            if #venues == 0 then
                info("Buy a " .. string.lower(property_noun(which)) .. " first.")
            else
                local names = {}
                for _, venue in ipairs(venues) do
                    table.insert(names, venue.short)
                end
                local idx = math.clamp(tonumber(v.home_index) or 1, 1, #venues)
                v.home_index = idx
                choice(property_noun(which), names, idx, function(next_idx)
                    v.home_index = next_idx
                end)
                info("Home base: " .. venues[idx].short)
                action("Confirm registration", price_short(current_info.fee), function()
                    queue(which, { op = "register_vehicle", home_index = v.home_index })
                end)
            end
            action("Cancel", "", function()
                queue(which, { op = "go_main" })
            end)
        end
    elseif v.screen == "vehicle" then
        local rec = if v.nav ~= nil and v.nav.id ~= nil then find_owned_record(which, v.nav.id) else nil
        if rec == nil then
            go_screen(which, "main")
            return
        end
        if which == "yacht" then
            local venue = venue_by_id(which, rec.home)
            local venue_name = if venue ~= nil then venue.name else "Unknown"
            local reg = tostring(rec.reg or "-")
            local cat_entry = if rec.catalog_id ~= nil then find_catalog_entry(rec.catalog_id) else nil
            local specs = {
                rec.label,
                if cat_entry ~= nil then (cat_entry.yacht_class or "Superyacht") else "Superyacht",
                REG.label(rec.kind) .. " " .. reg,
                "Mooring: " .. (if venue ~= nil then venue.short else "-"),
            }
            if cat_entry ~= nil and cat_entry.length ~= nil then
                table.insert(specs, cat_entry.length .. "  |  " .. (cat_entry.decks or "Superyacht") .. "  |  " .. (cat_entry.crew or "Crew included"))
            end
            photo(vehicle_photo(rec.catalog_id, rec.kind), "SUPERYACHT", specs, rec.label)
            if notices[which] ~= "" then
                note(fit(notices[which], 40))
            end
            header(fit(rec.label, 30))
            info("Superyacht  |  Hull no. " .. reg)
            info("Moored: " .. fit(venue_name, 34))
            if cat_entry ~= nil then
                if cat_entry.tagline ~= nil then info(fit(cat_entry.tagline, 48)) end
                if cat_entry.blurb ~= nil then info(fit(cat_entry.blurb, 48)) end
                if cat_entry.amenity ~= nil then info(fit(cat_entry.amenity, 48)) end
            end
            if venue ~= nil then
                if venue.blurb ~= nil then info(fit(venue.blurb, 48)) end
            end
            action("Set GPS waypoint", "Visit", function()
                queue(which, { op = "yacht_waypoint", id = rec.id })
            end)
            action("Broker buyback", price_short(math.floor((rec.price or 0) * 0.5)), function()
                queue(which, { op = "open_sell", id = rec.id })
            end)
            action("Back", "", function()
                queue(which, { op = "go_main" })
            end)
            v.rows = rows
            if app.visible and publish_view ~= nil then
                publish_view(which)
            end
            return
        end
        local venue = venue_by_id(which, rec.home)
        local venue_name = if venue ~= nil then venue.short else "Unknown"
        local reg = tostring(rec.reg or "-")
        local cat_entry = if rec.catalog_id ~= nil then find_catalog_entry(rec.catalog_id) else nil
        local specs = {
            rec.label,
            kind_label(rec.kind),
            REG.label(rec.kind) .. " " .. reg,
            (if which == "yacht" then "Anchorage: " else "Home: ") .. venue_name,
        }
        if which == "yacht" and cat_entry ~= nil then
            table.insert(specs, cat_entry.yacht_class or "Yacht")
        end
        if rec.destroyed then
            table.insert(specs, "Status: destroyed")
        end
        CUSTOM.defaults(rec)
        table.insert(specs, "Finish: " .. CUSTOM.paint_text(rec))
        table.insert(specs, "Style: " .. CUSTOM.style_text(rec))
        table.insert(specs, "Tuning: " .. CUSTOM.tuning_text(rec))
        photo(vehicle_photo(rec.catalog_id, rec.kind), string.upper(kind_label(rec.kind)), specs, rec.label)
        if notices[which] ~= "" then
            note(fit(notices[which], 40))
        end
        header(fit(rec.label, 30))
        info(kind_label(rec.kind) .. "  |  " .. REG.label(rec.kind) .. " " .. reg)
        if rec.destroyed then
            info("Status: destroyed - recovery needed")
            action("Recover vehicle", price_short(EXTRA.recovery_fee(rec)), function()
                queue(which, { op = "recover_vehicle", id = rec.id })
            end)
        else
            if which == "yacht" then
                info("Anchored: " .. venue_name)
                if cat_entry ~= nil then
                    if cat_entry.tagline ~= nil then
                        info(fit(cat_entry.tagline, 36))
                    end
                    if cat_entry.blurb ~= nil then
                        info(fit(cat_entry.blurb, 40))
                    end
                end
            else
                info("Stored: " .. venue_name)
            end
            info("Finish: " .. fit(CUSTOM.paint_text(rec), 30))
            info("Livery: " .. (if rec.livery_hash ~= 0 then "Custom" else "Factory"))
            info("Body parts: " .. (if CUSTOM.parts_count(rec) > 0 then tostring(CUSTOM.parts_count(rec)) .. " fitted" else "Factory"))
            info("Tuning: " .. fit(CUSTOM.tuning_text(rec), 30))
            local venues = owned_venues(which)
            if #venues > 1 then
                local names = {}
                local current_idx = 1
                for i, item in ipairs(venues) do
                    table.insert(names, item.short)
                    if item.id == rec.home then
                        current_idx = i
                    end
                end
                choice((if which == "yacht" then "Anchorage" else "Home " .. string.lower(property_noun(which))), names, current_idx, function(next_idx)
                    queue(which, { op = "move_home", id = rec.id, home_index = next_idx })
                end)
            end
            action(if which == "yacht" then "Call the captain" else "Retrieve", venue_name, function()
                queue(which, { op = "retrieve", id = rec.id })
            end)
            action(if which == "yacht" then "Shipyard refit" else "Customize", if which == "yacht" then "Customs" else "Workshop", function()
                queue(which, { op = "open_customize", id = rec.id })
            end)
            local refund = math.floor((rec.price or 0) * 0.5)
            if refund > 0 then
                action(if which == "yacht" then "Broker buyback" else "Sell (50%)", price_short(refund), function()
                    queue(which, { op = "open_sell", id = rec.id })
                end)
            end
        end
        action("Back", "", function()
            queue(which, { op = "go_main" })
        end)
    elseif v.screen == "customize" then
        local rec = if v.nav ~= nil and v.nav.id ~= nil then find_owned_record(which, v.nav.id) else nil
        if rec == nil then
            go_screen(which, "main")
            return
        end
        if rec.destroyed then
            go_screen(which, "vehicle", { id = rec.id })
            return
        end
        CUSTOM.defaults(rec)
        local draft = if v.nav ~= nil then v.nav.draft else nil
        if draft == nil then
            draft = CUSTOM.draft_from(rec)
            v.nav.draft = draft
        end
        draft.primary = math.clamp(math.floor(tonumber(draft.primary) or rec.paint_primary), 1, #CUSTOM.palette)
        draft.secondary = math.clamp(math.floor(tonumber(draft.secondary) or rec.paint_secondary), 1, #CUSTOM.palette)
        draft.preset_hash = math.floor(tonumber(draft.preset_hash) or 0)
        draft.power = math.clamp(math.floor(tonumber(draft.power) or 0), 0, #CUSTOM.power - 1)
        draft.speed = math.clamp(math.floor(tonumber(draft.speed) or 0), 0, #CUSTOM.speed - 1)
        draft.nitro = if (tonumber(draft.nitro) or 0) > 0 then 1 else 0
        local specs = {
            rec.label,
            kind_label(rec.kind),
            REG.label(rec.kind) .. " " .. tostring(rec.reg or "-"),
            "Finish: " .. CUSTOM.paint_text(rec),
            "Style: " .. CUSTOM.style_text(rec),
            "Tuning: " .. CUSTOM.tuning_text(rec),
        }
        photo(vehicle_photo(rec.catalog_id, rec.kind), string.upper(kind_label(rec.kind)), specs, rec.label)
        if notices[which] ~= "" then
            note(fit(notices[which], 40))
        end
        header((if which == "yacht" then "Shipyard - " else "Customs - ") .. fit(rec.label, if which == "yacht" then 18 else 20))
        balance()
        info(if which == "yacht"
            then "Refit colours, shipyard body & livery kits and tuning."
            else "Respray, factory body & livery kits and performance tuning.")
        header("Respray")
        local palette_names = {}
        for i, p in ipairs(CUSTOM.palette) do
            palette_names[i] = p.name
        end
        choice("Primary", palette_names, draft.primary, function(next_idx)
            draft.primary = next_idx
        end)
        choice("Secondary", palette_names, draft.secondary, function(next_idx)
            draft.secondary = next_idx
        end)
        info("Respray fee " .. format_money(CUSTOM.price(CUSTOM.respray_price)) .. " when changed.")
        header("Body kit & livery")
        local live_handle = live_vehicles[rec.id]
        local live_ok = live_handle ~= nil and entity_exists(live_handle)
        local presets = if v.nav ~= nil and type(v.nav.presets) == "table" then v.nav.presets else {}
        if live_ok and #presets > 0 then
            local style_choices = { "Factory" }
            for i = 1, #presets do
                style_choices[i + 1] = "Style " .. tostring(i)
            end
            local style_idx = 1
            if draft.preset_hash ~= 0 then
                for i, ph in ipairs(presets) do
                    if ph == draft.preset_hash then
                        style_idx = i + 1
                        break
                    end
                end
                if style_idx == 1 then
                    table.insert(style_choices, "Saved style")
                    style_idx = #style_choices
                end
            end
            choice("Body & livery", style_choices, style_idx, function(next_idx)
                if next_idx == 1 then
                    draft.preset_hash = 0
                elseif next_idx <= #presets + 1 then
                    draft.preset_hash = presets[next_idx - 1]
                end
            end)
            info("Factory kits swap body parts, trim and liveries.")
            info("Style kit fee " .. format_money(CUSTOM.price(CUSTOM.style_price)) .. " when changed.")
        else
            if draft.preset_hash ~= 0 then
                info("Saved body & livery style (applies on next retrieval).")
            else
                info("Retrieve this " .. string.lower(kind_label(rec.kind)) .. " to choose a body kit & livery style.")
            end
        end
        local preview_detail = if live_ok then "Live vehicle" else "Retrieve first"
        action("Browse liveries", preview_detail, function()
            queue(which, {
                op = "open_livery",
                id = rec.id,
                back_draft = CUSTOM.copy_draft(draft),
                back_presets = presets,
            })
        end)
        action("Body parts", preview_detail, function()
            queue(which, {
                op = "open_parts",
                id = rec.id,
                back_draft = CUSTOM.copy_draft(draft),
                back_presets = presets,
            })
        end)
        if live_ok then
            info("Live 3D preview: refits your retrieved vehicle in the world.")
        else
            info("Live 3D only: retrieve the vehicle to see refits in the world.")
        end
        header("Performance")
        local power_choices = {}
        for i, t in ipairs(CUSTOM.power) do
            power_choices[i] = if i == 1 then t.label else ("S" .. tostring(i - 1) .. " " .. string.gsub(t.label, "^Stage %d+ ", ""))
        end
        local speed_choices = {}
        for i, t in ipairs(CUSTOM.speed) do
            speed_choices[i] = if i == 1 then t.label else ("S" .. tostring(i - 1) .. " " .. string.gsub(t.label, "^Stage %d+ ", ""))
        end
        choice("Engine power", power_choices, draft.power + 1, function(next_idx)
            draft.power = next_idx - 1
        end)
        info(
            "Power stages: "
                .. price_short(CUSTOM.price(CUSTOM.power[2].price))
                .. " / "
                .. price_short(CUSTOM.price(CUSTOM.power[3].price))
                .. " / "
                .. price_short(CUSTOM.price(CUSTOM.power[4].price))
        )
        choice("Top speed", speed_choices, draft.speed + 1, function(next_idx)
            draft.speed = next_idx - 1
        end)
        info(
            "Speed stages: "
                .. price_short(CUSTOM.price(CUSTOM.speed[2].price))
                .. " / "
                .. price_short(CUSTOM.price(CUSTOM.speed[3].price))
                .. " / "
                .. price_short(CUSTOM.price(CUSTOM.speed[4].price))
        )
        choice("Nitrous kit", { "OFF", "ON" }, draft.nitro + 1, function(next_idx)
            draft.nitro = next_idx - 1
        end)
        info("Nitrous kit " .. format_money(CUSTOM.price(CUSTOM.nitro_price)) .. ".")
        header("Order")
        local preview = {
            paint_primary = draft.primary,
            paint_secondary = draft.secondary,
            preset_hash = draft.preset_hash,
            power_lvl = draft.power,
            speed_lvl = draft.speed,
            nitro_lvl = draft.nitro,
        }
        info("Finish: " .. fit(CUSTOM.paint_text(preview), 30))
        info("Style: " .. fit(CUSTOM.preset_label(presets, draft.preset_hash), 30))
        info("Tuning: " .. fit(CUSTOM.tuning_text(preview), 30))
        local total = CUSTOM.total_cost(rec, draft)
        info("Refit total: " .. format_money(total))
        action("Apply refit", if total > 0 then price_short(total) else "No charge", function()
            queue(which, { op = "apply_customize", id = rec.id })
        end)
        action("Back", "", function()
            queue(which, { op = "open_vehicle", id = rec.id })
        end)
    elseif v.screen == "livery" then
        local nav = v.nav
        local rec = if nav ~= nil and nav.id ~= nil then find_owned_record(which, nav.id) else nil
        local items = if nav ~= nil and type(nav.items) == "table" then nav.items else {}
        if rec == nil or #items == 0 then
            go_screen(which, "vehicle", { id = if rec ~= nil then rec.id else (if nav ~= nil then nav.id else nil) })
            return
        end
        local idx = math.clamp(math.floor(tonumber(nav.index) or 1), 1, #items)
        nav.index = idx
        local page_size = CUSTOM.LIVERY_PAGE_SIZE
        local page = math.floor((idx - 1) / page_size) + 1
        local pages = math.max(1, math.ceil(#items / page_size))
        local start_i = (page - 1) * page_size + 1
        photo(vehicle_photo(rec.catalog_id, rec.kind), string.upper(kind_label(rec.kind)), {
            rec.label,
            kind_label(rec.kind),
            "Livery " .. tostring(idx) .. " of " .. tostring(#items),
        }, rec.label)
        if notices[which] ~= "" then
            note(fit(notices[which], 40))
        end
        header("Livery - " .. fit(rec.label, 20))
        info("Live 3D preview: left/right refits your real " .. string.lower(kind_label(rec.kind)) .. ".")
        info("Look behind the phone to see it; no preview images here.")
        info(("Livery %d of %d  |  Page %d/%d"):format(idx, #items, page, pages))
        local labels = {}
        local last_i = math.min(start_i + page_size - 1, #items)
        local fitted_hash = if rec.livery_hash ~= 0 then rec.livery_hash else (tonumber(nav.original_livery) or 0)
        for n = start_i, last_i do
            labels[#labels + 1] = "Livery #" .. tostring(n) .. (if items[n] == fitted_hash then " (saved)" else "")
        end
        choice("Livery", labels, idx - start_i + 1, function(next_idx)
            local prev_index = idx
            nav.index = start_i + next_idx - 1
            queue(which, { op = "preview_livery", id = rec.id, prev_index = prev_index })
        end)
        info("Fitting fee " .. format_money(CUSTOM.price(CUSTOM.livery_price)) .. " when saved.")
        action("Previous page", if page > 1 then "Page " .. tostring(page - 1) else "", function()
            queue(which, { op = "livery_page", id = rec.id, delta = -1, prev_index = idx })
        end)
        action("Next page", if page < pages then "Page " .. tostring(page + 1) else "", function()
            queue(which, { op = "livery_page", id = rec.id, delta = 1, prev_index = idx })
        end)
        if pages > 10 then
            action("Back 10 pages", if page > 10 then "Page " .. tostring(page - 10) else "", function()
                queue(which, { op = "livery_page", id = rec.id, delta = -10, prev_index = idx })
            end)
            action("Forward 10 pages", if page + 10 <= pages then "Page " .. tostring(page + 10) else "", function()
                queue(which, { op = "livery_page", id = rec.id, delta = 10, prev_index = idx })
            end)
        end
        action("Random livery", "Preview", function()
            queue(which, { op = "livery_random", id = rec.id, prev_index = idx })
        end)
        action("Save livery", price_short(CUSTOM.price(CUSTOM.livery_price)), function()
            queue(which, { op = "save_livery", id = rec.id })
        end)
        action("Cancel preview", "", function()
            queue(which, { op = "cancel_livery", id = rec.id })
        end)
    elseif v.screen == "parts" then
        local nav = v.nav
        local rec = if nav ~= nil and nav.id ~= nil then find_owned_record(which, nav.id) else nil
        local slots = if nav ~= nil and type(nav.slots) == "table" then nav.slots else {}
        if rec == nil or #slots == 0 then
            go_screen(which, "vehicle", { id = if rec ~= nil then rec.id else (if nav ~= nil then nav.id else nil) })
            return
        end
        local slot_idx = math.clamp(math.floor(tonumber(nav.slot_index) or 1), 1, #slots)
        nav.slot_index = slot_idx
        if type(nav.draft) ~= "table" then
            nav.draft = {}
        end
        local slot = slots[slot_idx]
        local items = slot.items
        local original = tonumber(slot.original) or 0
        local labels = {}
        for i, item in ipairs(items) do
            labels[i] = "Option #" .. tostring(i) .. (if item == original then " (fitted)" else "")
        end
        local chosen = nav.draft[slot.hash] or slot.chosen
        local chosen_idx = 1
        for i, item in ipairs(items) do
            if item == chosen then
                chosen_idx = i
                break
            end
        end
        photo(vehicle_photo(rec.catalog_id, rec.kind), string.upper(kind_label(rec.kind)), {
            rec.label,
            kind_label(rec.kind),
            "Part: " .. slot.name,
        }, rec.label)
        if notices[which] ~= "" then
            note(fit(notices[which], 40))
        end
        header("Body parts - " .. fit(rec.label, 20))
        info("Live 3D preview: left/right swaps the real part on your " .. string.lower(kind_label(rec.kind)) .. ".")
        info("Look behind the phone to see it; no preview images here.")
        local slot_names = {}
        for i, s in ipairs(slots) do
            slot_names[i] = fit(s.name, 22)
        end
        choice("Part slot", slot_names, slot_idx, function(next_idx)
            nav.slot_index = next_idx
        end)
        choice(fit(slot.name, 24), labels, chosen_idx, function(next_idx)
            local prev_draft = nav.draft[slot.hash]
            nav.draft[slot.hash] = slot.items[next_idx]
            queue(which, { op = "preview_part", id = rec.id, prev_draft = prev_draft })
        end)
        info(("%s  |  %d option(s)"):format(slot.name, #items))
        local changed_count = 0
        for _, s in ipairs(slots) do
            local d = nav.draft[s.hash]
            if d ~= nil and d ~= s.original then
                changed_count += 1
            end
        end
        local part_total = changed_count * CUSTOM.price(CUSTOM.part_price)
        info("Changed parts: " .. tostring(changed_count) .. "  |  " .. format_money(part_total))
        action("Save body parts", if part_total > 0 then price_short(part_total) else "No charge", function()
            queue(which, { op = "save_parts", id = rec.id })
        end)
        action("Reset preview", "Restore", function()
            queue(which, { op = "reset_parts", id = rec.id })
        end)
        action("Cancel preview", "", function()
            queue(which, { op = "cancel_parts", id = rec.id })
        end)
    elseif v.screen == "sell" then
        local rec = if v.nav ~= nil and v.nav.id ~= nil then find_owned_record(which, v.nav.id) else nil
        if rec == nil then
            go_screen(which, "main")
            return
        end
        local refund = math.floor((rec.price or 0) * 0.5)
        photo(vehicle_photo(rec.catalog_id, rec.kind), string.upper(kind_label(rec.kind)), {
            rec.label,
            REG.label(rec.kind) .. " " .. tostring(rec.reg or "-"),
            (if which == "yacht" then "Buyback " else "Refund ") .. format_money(refund),
            if which == "yacht" then "Leaves your fleet" else "Removed from registry",
        }, rec.label)
        if notices[which] ~= "" then
            note(fit(notices[which], 40))
        end
        header((if which == "yacht" then "Broker buyback - " else "Sell ") .. fit(rec.label, if which == "yacht" then 12 else 26))
        if rec.destroyed then
            info("Recover it before selling.")
            action("Back", "", function()
                queue(which, { op = "open_vehicle", id = rec.id })
            end)
        else
            info((if which == "yacht" then "Buyback " else "Refund ") .. format_money(refund))
            info(if which == "yacht" then "The broker takes 50%. Naturally." else "Removed from your registry.")
            action(if which == "yacht" then "Accept buyback" else "Confirm sale", price_short(refund), function()
                queue(which, { op = "sell_vehicle", id = rec.id })
            end)
            action("Cancel", "", function()
                queue(which, { op = "open_vehicle", id = rec.id })
            end)
        end
    elseif v.screen == "receipt" then
        local r = EXTRA.receipts[which]
        if r == nil then
            go_screen(which, "main")
            return
        end
        header(fit(r.tag .. " " .. r.title, 32))
        info("Ref " .. r.ref)
        info(fit(r.when, 36))
        for _, line in ipairs(r.lines) do
            info(fit(line, 40))
        end
        note(fit(r.footer, 40))
        action("Done", "", function()
            queue(which, { op = "go_main" })
        end)
    elseif v.screen == "property" then
        local venue = if v.nav ~= nil and v.nav.id ~= nil then venue_by_id(which, v.nav.id) else nil
        if venue == nil or not ledger.props[which][venue.id] then
            go_screen(which, "main")
            return
        end
        local used = venue_usage(which, venue.id)
        local modes = { "Closed", "Open" }
        local idx = door_mode_index(venue.id)
        local specs = {
            venue.name,
            property_noun(which),
            "Slots used: " .. tostring(used) .. "/" .. tostring(SLOTS_PER_PROPERTY),
        }
        if which == "aero" then
            table.insert(specs, "Hangar doors: " .. modes[idx])
        end
        photo(venue_photo(which, venue.id), string.upper(property_noun(which)), specs, venue.name)
        if notices[which] ~= "" then
            note(fit(notices[which], 40))
        end
        header(fit(venue.name, 30))
        if venue.building_name ~= nil then
            info(fit(venue.building_name, 40))
        end
        if which == "aero" then
            info("Hangar  |  " .. tostring(used) .. "/" .. tostring(SLOTS_PER_PROPERTY) .. " aircraft stored")
            info("Airport access active on this property.")
            choice("Hangar doors", modes, idx, function(next_idx)
                queue(which, { op = "set_door_mode", id = venue.id, index = next_idx })
            end)
            local mode_line = if idx == 2
                then "Open: doors held open"
                else "Closed: doors held shut"
            info(mode_line)
            info("Manual: use the app or the door prompt.")
        else
            info("Berth  |  " .. tostring(used) .. "/" .. tostring(SLOTS_PER_PROPERTY) .. " boats stored")
            info("Retrieve boats here from My boats.")
        end
        action("Set GPS waypoint", "", function()
            queue(which, { op = "property_waypoint", id = venue.id })
        end)
        action("Back", "", function()
            queue(which, { op = "go_main" })
        end)
    else
        go_screen(which, "main")
        return
    end

    v.rows = rows
    if app.visible and publish_view ~= nil then
        publish_view(which)
    end
end

-- Called after a new story save generation is loaded. Safe before UI init too.
refresh_views_after_external_load = function()
    if views == nil then
        return
    end
    for _, which in ipairs({ "aero", "marine", "yacht" }) do
        if views[which] ~= nil then
            views[which].screen = "main"
            views[which].nav = nil
            views[which].home_index = 1
            if apps[which] ~= nil and apps[which].visible then
                rebuild_rows(which)
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Vehicle spawning / retrieval
-- ---------------------------------------------------------------------------

local function spawn_target_for(which, rec, venue)
    -- One active vehicle per venue: use the venue's primary slot for the active spawn;
    -- stored blips for the other owned records keep their spaced storage slots.
    local slot = 0
    if rec.kind == "boat" or rec.kind == "yacht" then
        local pos = boat_slot_position(venue, slot)
        if pos ~= nil then
            return pos.x, pos.y, pos.z, venue.heading or 0.0
        end
        local x, y, z = find_water_near(venue)
        return x, y, z, venue.heading or 0.0
    end
    local apron = airport_slot_position(venue, slot, rec.kind)
    if apron ~= nil then
        return apron.x, apron.y, apron.z + 0.8, venue.heading or 0.0
    end
    return venue.x, venue.y, venue.z + 0.8, venue.heading or 0.0
end

local function finish_spawn_job(ok, message)
    if spawn_job == nil then
        return
    end
    local rec = spawn_job.rec
    local which = spawn_job.which
    local venue = spawn_job.venue
    if message ~= nil then
        set_notice(which, message)
    end
    if ok and rec ~= nil then
        local where = if venue ~= nil then venue.short else "your " .. string.lower(property_noun(which))
        local code = tostring(rec.reg or "")
        local extra = if code ~= "" then " (" .. code .. ")" else ""
        if which == "yacht" then
            EXTRA.notify(EXTRA.app_title(which), "Captain: " .. rec.label .. " is anchored at " .. where .. extra .. ".")
            EXTRA.try_phone_call(EXTRA.app_title(which), "Ready for boarding", 5)
        else
            EXTRA.notify(EXTRA.app_title(which), rec.label .. " ready at " .. where .. extra .. ".")
            EXTRA.try_phone_call(EXTRA.app_title(which), "Ready for pickup", 5)
        end
    end
    if apps[which] ~= nil and apps[which].visible then
        rebuild_rows(which)
    end
    if spawn_job.hash ~= nil then
        pcall(vise.native.call, "STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", spawn_job.hash)
    end
    local failed_job = spawn_job
    spawn_job = nil
    if not ok and rec ~= nil then
        vise.log(
            "leonida_registry: spawn failed for "
                .. tostring(rec.label)
                .. " at "
                .. string.format("%.1f, %.1f, %.1f", failed_job.x, failed_job.y, failed_job.z)
                .. ": "
                .. tostring(message)
        )
    end
end

local function next_live_order()
    live_order += 1
    return live_order
end

local function active_entries(which)
    local out = {}
    for _, rec in ipairs(ledger.vehicles) do
        local handle = live_vehicles[rec.id]
        if handle ~= nil and entity_exists(handle) and app_of_kind(rec.kind) == which then
            local meta = live_meta[rec.id]
            table.insert(out, { rec = rec, handle = handle, order = (if meta ~= nil then meta.order else 0) })
        end
    end
    table.sort(out, function(a, b) return a.order < b.order end)
    return out
end

local function retire_active_entry(entry, which, why)
    local rec = entry.rec
    local handle = entry.handle
    if handle == nil or not entity_exists(handle) then
        live_vehicles[rec.id] = nil
        live_meta[rec.id] = nil
        return true
    end
    local ped = get_player_ped()
    local current = get_player_vehicle(ped)
    if current ~= nil and current == handle then
        return false
    end
    delete_entity_handle(handle)
    live_vehicles[rec.id] = nil
    live_meta[rec.id] = nil
    vise.log("leonida_registry: returned active " .. tostring(rec.kind) .. " " .. tostring(rec.id) .. " to storage (" .. tostring(why) .. ")")
    return true
end

local function max_active_for(which)
    -- One flagship yacht at sea at a time; aircraft/boats keep their two-active cap.
    if which == "yacht" then
        return 1
    end
    return MAX_ACTIVE_PER_APP
end

local function prepare_active_slot(which, rec, venue)
    -- At most one active aircraft/boat/yacht per venue: retire the previous one so they never pile up.
    for _, entry in ipairs(active_entries(which)) do
        if entry.rec.id ~= rec.id and entry.rec.home == venue.id then
            if not retire_active_entry(entry, which, "one active per venue") then
                return false, "You're using the active " .. vehicle_noun(which) .. " at " .. venue.short .. ". Move it away first."
            end
        end
    end
    -- Overall cap per app (2 for aircraft/boats, 1 flagship yacht); retire the oldest non-occupied one.
    local limit = max_active_for(which)
    local active = {}
    for _, entry in ipairs(active_entries(which)) do
        if entry.rec.id ~= rec.id then
            table.insert(active, entry)
        end
    end
    while #active >= limit do
        local retired = false
        for idx = 1, #active do
            if retire_active_entry(active[idx], which, "active limit " .. tostring(limit)) then
                table.remove(active, idx)
                retired = true
                break
            end
        end
        if not retired then
            if limit == 1 then
                return false, "Only one yacht can be at sea at a time. You're aboard another."
            end
            return false, "Active limit is " .. tostring(limit) .. " " .. vehicle_noun(which) .. ". You're in the others."
        end
    end
    return true
end

local function start_retrieve(which, id)
    local rec = find_owned_record(which, id)
    if rec == nil then
        return
    end
    local venue = venue_by_id(which, rec.home)
    if venue == nil then
        set_notice(which, "Home base missing.")
        rebuild_rows(which)
        return
    end
    if spawn_job ~= nil then
        set_notice(which, "A retrieval is already in progress.")
        rebuild_rows(which)
        return
    end
    local can_retrieve, slot_err = prepare_active_slot(which, rec, venue)
    if not can_retrieve then
        set_notice(which, slot_err or "No free active slot.")
        rebuild_rows(which)
        return
    end
    local x, y, z, heading = spawn_target_for(which, rec, venue)
    local existing = live_vehicles[rec.id]
    if existing ~= nil and entity_exists(existing) then
        local ped = get_player_ped()
        local current = get_player_vehicle(ped)
        if current ~= nil and current == existing then
            set_notice(which, "You're already in it.")
            rebuild_rows(which)
            return
        end
        local meta = live_meta[rec.id]
        if which == "yacht" and meta ~= nil and meta.venue ~= venue.id then
            -- Far-away SET_ENTITY_COORDS can be dropped by streaming; relocate a yacht cleanly.
            delete_entity_handle(existing)
            live_vehicles[rec.id] = nil
            live_meta[rec.id] = nil
            existing = nil
        end
    end
    if existing ~= nil and entity_exists(existing) then
        pcall(
            vise.native.call,
            "ENTITY::SET_ENTITY_COORDS_NO_OFFSET",
            "h,v3,b,b,b,f32->",
            existing,
            x,
            y,
            z,
            false,
            false,
            false,
            0.0
        )
        pcall(vise.native.call, "ENTITY::SET_ENTITY_HEADING", "h,f32->", existing, heading)
        if rec.kind == "boat" or rec.kind == "yacht" then
            pcall(vise.native.call, "VEHICLE::SET_VEHICLE_FIXED", "h->", existing)
            pcall(vise.native.call, "VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", existing, true, true, false)
        else
            pcall(vise.native.call, "VEHICLE::SET_VEHICLE_FIXED", "h->", existing)
            pcall(vise.native.call, "VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", existing, true, 0, true)
        end
        live_meta[rec.id] = {
            order = next_live_order(),
            venue = venue.id,
            app = which,
            x = x,
            y = y,
            z = z,
        }
        CUSTOM.apply_live_paint_tuning(rec.id, existing, rec)
        set_waypoint(x, y, z)
        if which == "yacht" then
            set_notice(which, "Captain moved " .. fit(rec.label, 16) .. " to " .. venue.short .. ".")
            EXTRA.notify(EXTRA.app_title(which), rec.label .. " anchored at " .. venue.short .. " (" .. tostring(rec.reg or "") .. ").")
            EXTRA.try_phone_call(EXTRA.app_title(which), "Ready for boarding", 5)
        else
            set_notice(which, "Moved " .. fit(rec.label, 18) .. " to " .. venue.short .. ".")
            EXTRA.notify(EXTRA.app_title(which), rec.label .. " ready at " .. venue.short .. " (" .. tostring(rec.reg or "") .. ").")
            EXTRA.try_phone_call(EXTRA.app_title(which), "Ready for pickup", 5)
        end
        rebuild_rows(which)
        return
    end

    local hash = record_hash(rec)
    if hash == "" then
        set_notice(which, "Missing vehicle model.")
        rebuild_rows(which)
        return
    end
    pcall(vise.native.call, "STREAMING::REQUEST_MODEL", "u64->", hash)
    spawn_job = {
        which = which,
        rec = rec,
        hash = hash,
        venue = venue,
        x = x,
        y = y,
        z = z,
        heading = heading,
        phase = "load",
        waited = 0.0,
    }
    set_notice(which, if which == "yacht" then "Calling the captain..." else "Calling in " .. fit(rec.label, 18) .. "...")
    rebuild_rows(which)
end

local function hash_low32(hash_text)
    local s = string.upper(tostring(hash_text or ""))
    local n = tonumber(string.sub(s, -8), 16)
    return n
end

-- GTA VI spawned/bought vehicles carry a tracker part (like a stolen car tracker); the game
-- reports tracked vehicles to police, which raises a wanted level while flying/driving.
-- Remove every tracker item and the TRACKER slot itself with the game's remove-part native.
local TRACKER_SLOT = 0x8C570222
local TRACKER_ITEMS = {
    0x8BC8BE8D, -- basic_tracker
    0x3A402C7E, -- integrated_tracker
    0xBCD8A25F, -- advanced_tracker
    0x6CFDDD3E, -- military_tracker
    0x2147F71C, -- unnamed tracker
    TRACKER_SLOT,
}
local tracker_logged = {}
local tracker_cleared_logged = {}
local tracker_check_timer = 0.0

local function read_tracker_slot(veh)
    local ok, val = pcall(
        vise.native.call,
        "VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE",
        "h,u32->u32",
        veh,
        TRACKER_SLOT
    )
    if ok and type(val) == "number" then
        return val
    end
    return nil
end

local function slot_has_tracker(val)
    return val ~= nil and val ~= 0 and val ~= 4294967295 and val ~= -1
end

local function strip_vehicle_tracker(veh, label)
    if veh == nil or not entity_exists(veh) then
        return false
    end
    local key = tostring(veh)
    local before = read_tracker_slot(veh)
    if not tracker_logged[key] or slot_has_tracker(before) then
        for _, item in ipairs(TRACKER_ITEMS) do
            pcall(vise.native.call, "VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "h,u32->", veh, item)
        end
        local after = read_tracker_slot(veh)
        if not tracker_logged[key] then
            tracker_logged[key] = true
            vise.log(
                string.format(
                    "leonida_registry: tracker strip %s slot before=%s immediate_after=%s (removal applies next frames)",
                    tostring(label or "vehicle"),
                    tostring(before),
                    tostring(after)
                )
            )
        end
        return not slot_has_tracker(after)
    end
    if tracker_logged[key] and not tracker_cleared_logged[key] then
        tracker_cleared_logged[key] = true
        vise.log("leonida_registry: tracker cleared " .. tostring(label or "vehicle") .. " slot=0")
    end
    return true
end

-- Finds a vehicle that was just created by VISE::_CREATE_VEHICLE (which returns no handle).
-- Uses the ItemSet inventory route from VISE's vehicle cookbook and filters by model hash;
-- GET_CLOSEST_VEHICLE with a model filter is not reliable for non-car vehicles in 1.0.2.1.
local function find_vehicle_near(x, y, z, hash, radius)
    local target = hash_low32(hash)
    if target == nil then
        return nil
    end
    local okc, set = pcall(vise.native.call, "ITEMSETS::CREATE_ITEMSET", "b->i32", true)
    if not (okc and type(set) == "number" and set > 0) then
        return nil
    end
    local found = nil
    local okp, count = pcall(
        vise.native.call,
        "ENTITY::_GET_ENTITIES_NEAR_POINT",
        "v3,f32,i32,i32->i32",
        x,
        y,
        z,
        radius,
        set,
        2
    )
    if okp and type(count) == "number" and count > 0 then
        for i = 0, math.min(count - 1, 30) do
            local oki, item = pcall(
                vise.native.call,
                "ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET",
                "i32,i32->i32",
                i,
                set
            )
            if oki and type(item) == "number" then
                local okv, veh = pcall(vise.native.call, "MISC::_GET_VEHICLE_FROM_INDEXED_ITEM", "i32->h", item)
                if okv and veh ~= nil and veh ~= "" and veh ~= 0 and entity_exists(veh) then
                    local okm, model = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u32", veh)
                    if okm and tonumber(model) == target then
                        found = veh
                        break
                    end
                end
            end
        end
    end
    pcall(vise.native.call, "ITEMSETS::DESTROY_ITEMSET", "i32->", set)
    return found
end

-- ---------------------------------------------------------------------------
-- Workshop native helpers (safe-array enumeration + paint/tuning application)
-- ---------------------------------------------------------------------------

CUSTOM.PAINT1_SLOT = 0xFDB508CB
CUSTOM.PAINT2_SLOT = 0x96853611
CUSTOM.LIVERY_SLOT = 0x805D8F10
CUSTOM.LIVERY_PAGE_SIZE = 12
CUSTOM.PART_MIN_OPTIONS = 2
CUSTOM.PART_MAX_OPTIONS = 24
CUSTOM.PART_MAX_SLOTS = 64

function CUSTOM.read_u32_array(buf)
    local out = {}
    if buf == nil then
        return out
    end
    local addr = buffer.readu32(buf, 0) + buffer.readu32(buf, 4) * 4294967296.0
    if addr < 65536 then
        return out
    end
    local hdr = vise.memory.read(addr, 0x28)
    if hdr == nil then
        return out
    end
    local count = buffer.readu32(hdr, 8)
    local stride = buffer.readu32(hdr, 16)
    if count == nil or count < 1 or count > 8192 or stride == nil or stride < 4 or stride > 64 then
        return out
    end
    local per_chunk = math.max(1, math.floor(4096 / stride))
    local done = 0
    while done < count do
        local n = math.min(per_chunk, count - done)
        local data = vise.memory.read(addr + 0x28 + done * stride, n * stride)
        if data == nil then
            break
        end
        for i = 0, n - 1 do
            out[done + i + 1] = buffer.readu32(data, i * stride)
        end
        done += n
    end
    return out
end

function CUSTOM.list_presets(veh)
    local out = buffer.create(16)
    local ok = pcall(vise.native.call, "VEHICLE::_GET_POSSIBLE_PRESETS_FOR_VEHICLE", "h,buf->", veh, out)
    if not ok then
        return {}
    end
    return CUSTOM.read_u32_array(out)
end

function CUSTOM.list_slot_items(veh, slot)
    local out = buffer.create(16)
    local ok = pcall(vise.native.call, "VEHICLE::_GET_MOD_ITEMS_IN_SLOT_ON_VEHICLE", "h,u32,buf->", veh, slot, out)
    if not ok then
        return {}
    end
    return CUSTOM.read_u32_array(out)
end

function CUSTOM.rgb_of(item)
    local br, bg, bb = buffer.create(4), buffer.create(4), buffer.create(4)
    local ok, ret = pcall(
        vise.native.call,
        "VEHICLE::_GET_PURCHASABLE_PAINT_RGB",
        "u32,buf,buf,buf->b",
        item,
        br,
        bg,
        bb
    )
    if ok and ret then
        return buffer.readi32(br, 0), buffer.readi32(bg, 0), buffer.readi32(bb, 0)
    end
    return nil, nil, nil
end

function CUSTOM.find_paint_item(veh, model32, slot, color)
    if color == nil or color.r == nil then
        return nil
    end
    local key = string.format("%08X|%08X|%d|%d|%d", tonumber(model32) or 0, slot, color.r, color.g, color.b)
    local cached = CUSTOM.paint_cache[key]
    if cached ~= nil then
        return cached
    end
    local items = CUSTOM.list_slot_items(veh, slot)
    if #items == 0 then
        return nil
    end
    local best_item, best_dist = nil, nil
    for _, item in ipairs(items) do
        local r, g, b = CUSTOM.rgb_of(item)
        if r ~= nil then
            local dr, dg, db = r - color.r, g - color.g, b - color.b
            local dist = dr * dr + dg * dg + db * db
            if best_dist == nil or dist < best_dist then
                best_dist = dist
                best_item = item
            end
        end
    end
    if best_item ~= nil then
        CUSTOM.paint_cache[key] = best_item
    end
    return best_item
end

function CUSTOM.apply_paint(veh, rec)
    if rec == nil or not entity_exists(veh) then
        return 0
    end
    CUSTOM.defaults(rec)
    local okm, model32 = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u32", veh)
    local m32 = if okm then tonumber(model32) or 0 else 0
    local applied = 0
    local p1 = CUSTOM.palette[rec.paint_primary]
    if p1 ~= nil and p1.r ~= nil then
        local item = CUSTOM.find_paint_item(veh, m32, CUSTOM.PAINT1_SLOT, p1)
        if item ~= nil then
            local ok = pcall(vise.native.call, "VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32->", veh, item)
            if ok then
                applied += 1
            end
        end
    end
    local p2 = CUSTOM.palette[rec.paint_secondary]
    if p2 ~= nil and p2.r ~= nil then
        local item = CUSTOM.find_paint_item(veh, m32, CUSTOM.PAINT2_SLOT, p2)
        if item ~= nil then
            local ok = pcall(vise.native.call, "VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32->", veh, item)
            if ok then
                applied += 1
            end
        end
    end
    return applied
end

function CUSTOM.add_mod_item(veh, item_hash)
    if item_hash == nil or item_hash == 0 or not entity_exists(veh) then
        return false
    end
    -- 3-arg ABI: the trailing flag is the non-forced apply path (0).
    local ok = pcall(vise.native.call, "VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32,i32->", veh, item_hash, 0)
    return ok == true
end

function CUSTOM.remove_mod_item(veh, item_hash)
    if item_hash == nil or item_hash == 0 or not entity_exists(veh) then
        return false
    end
    local ok = pcall(vise.native.call, "VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "h,u32->", veh, item_hash)
    return ok == true
end

function CUSTOM.apply_livery(veh, rec)
    if rec == nil or not entity_exists(veh) then
        return false
    end
    CUSTOM.defaults(rec)
    if rec.livery_hash ~= 0 then
        return CUSTOM.add_mod_item(veh, rec.livery_hash)
    end
    return false
end

function CUSTOM.apply_parts(veh, rec)
    if rec == nil or not entity_exists(veh) then
        return 0
    end
    CUSTOM.defaults(rec)
    local applied = 0
    local keys = {}
    for slot_hash in pairs(rec.parts) do
        table.insert(keys, tonumber(slot_hash) or 0)
    end
    table.sort(keys)
    for _, slot_hash in ipairs(keys) do
        local item_hash = tonumber(rec.parts[slot_hash] or rec.parts[string.format("%08X", slot_hash)])
        if item_hash ~= nil and item_hash ~= 0 then
            if CUSTOM.add_mod_item(veh, item_hash) then
                applied += 1
            end
        end
    end
    return applied
end

function CUSTOM.apply_tuning(veh, rec)
    if rec == nil or not entity_exists(veh) then
        return
    end
    CUSTOM.defaults(rec)
    local pwr = CUSTOM.power[rec.power_lvl + 1]
    local spd = CUSTOM.speed[rec.speed_lvl + 1]
    pcall(
        vise.native.call,
        "VEHICLE::SET_VEHICLE_CHEAT_POWER_INCREASE",
        "h,f32->",
        veh,
        pwr ~= nil and pwr.mult or 1.0
    )
    pcall(vise.native.call, "VEHICLE::MODIFY_VEHICLE_TOP_SPEED", "h,f32->", veh, spd ~= nil and spd.pct or 0.0)
    local nitro_on = rec.nitro_lvl > 0
    local ok_has, had_nitro = pcall(vise.native.call, "VEHICLE::_HAS_NITROUS", "h->b", veh)
    local already_has = ok_has and had_nitro == true
    pcall(
        vise.native.call,
        "VEHICLE::_OVERRIDE_NITROUS_CAPACITY",
        "h,f32->",
        veh,
        if nitro_on then 100.0 else 0.0
    )
    if nitro_on and not already_has then
        pcall(vise.native.call, "VEHICLE::_SET_NITROUS_LEVEL", "h,f32->", veh, 1.0)
    elseif not nitro_on and already_has then
        pcall(vise.native.call, "VEHICLE::_SET_NITROUS_LEVEL", "h,f32->", veh, 0.0)
    end
end

function CUSTOM.apply_preset(veh, preset_hash)
    if preset_hash == nil or preset_hash == 0 or not entity_exists(veh) then
        return false
    end
    local ok = pcall(vise.native.call, "VEHICLE::_APPLY_VEHICLE_PRESET_BY_HASH", "h,u32->", veh, preset_hash)
    return ok == true
end

function CUSTOM.apply_on_spawn(rec_id, veh, rec)
    if rec == nil or not entity_exists(veh) then
        return
    end
    CUSTOM.defaults(rec)
    if rec.preset_hash ~= 0 then
        CUSTOM.apply_preset(veh, rec.preset_hash)
        CUSTOM.pending[rec_id] = { handle = veh, delay = 0.55 }
    else
        CUSTOM.apply_paint(veh, rec)
        CUSTOM.apply_livery(veh, rec)
        CUSTOM.apply_parts(veh, rec)
        CUSTOM.apply_tuning(veh, rec)
    end
end

function CUSTOM.apply_live_paint_tuning(rec_id, veh, rec)
    if rec == nil or not entity_exists(veh) then
        return
    end
    CUSTOM.apply_paint(veh, rec)
    CUSTOM.apply_livery(veh, rec)
    CUSTOM.apply_parts(veh, rec)
    CUSTOM.apply_tuning(veh, rec)
    CUSTOM.pending[rec_id] = nil
end

function CUSTOM.apply_live_changes(rec_id, veh, rec, preset_changed)
    if rec == nil or not entity_exists(veh) then
        return
    end
    if preset_changed and rec.preset_hash ~= 0 then
        CUSTOM.apply_preset(veh, rec.preset_hash)
        CUSTOM.pending[rec_id] = { handle = veh, delay = 0.55 }
    else
        CUSTOM.apply_live_paint_tuning(rec_id, veh, rec)
    end
end

function CUSTOM.update_pending(dt)
    if next(CUSTOM.pending) == nil then
        return
    end
    local done = {}
    for rec_id, job in pairs(CUSTOM.pending) do
        job.delay = (job.delay or 0.0) - dt
        if job.delay <= 0.0 then
            table.insert(done, rec_id)
        end
    end
    for _, rec_id in ipairs(done) do
        local job = CUSTOM.pending[rec_id]
        CUSTOM.pending[rec_id] = nil
        if job ~= nil and entity_exists(job.handle) and live_vehicles[rec_id] == job.handle then
            local rec = nil
            for _, item in ipairs(ledger.vehicles) do
                if item.id == rec_id then
                    rec = item
                    break
                end
            end
            if rec ~= nil then
                CUSTOM.apply_paint(job.handle, rec)
                CUSTOM.apply_livery(job.handle, rec)
                CUSTOM.apply_parts(job.handle, rec)
                CUSTOM.apply_tuning(job.handle, rec)
                strip_vehicle_tracker(job.handle, rec.label)
                vise.log("leonida_registry: workshop refit applied to " .. tostring(rec.id))
            end
        end
    end
end

CUSTOM.EXCLUDED_PART_SLOTS = DATA.excluded_part_slots
CUSTOM.EXCLUDED_PART_NAMES = DATA.excluded_part_names

function CUSTOM.cur_slot(veh, slot)
    if not entity_exists(veh) then
        return 0
    end
    local ok, val = pcall(
        vise.native.call,
        "VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE",
        "h,u32->u32",
        veh,
        slot
    )
    if ok and val then
        return tonumber(val) or 0
    end
    return 0
end

function CUSTOM.list_slots(veh)
    local out = buffer.create(16)
    local ok = pcall(vise.native.call, "VEHICLE::_GET_MOD_SLOTS_FOR_VEHICLE", "h,buf->", veh, out)
    if not ok then
        return {}
    end
    return CUSTOM.read_u32_array(out)
end

function CUSTOM.slot_label(slot)
    local known = CUSTOM.slot_names[slot]
    if type(known) ~= "string" or known == "" then
        return nil
    end
    return CUSTOM.slot_pretty[known] or known
end

function CUSTOM.build_part_slots(veh, rec)
    local out = {}
    if not entity_exists(veh) or rec == nil then
        return out
    end
    CUSTOM.defaults(rec)
    for _, slot in ipairs(CUSTOM.list_slots(veh)) do
        if not CUSTOM.EXCLUDED_PART_SLOTS[slot] then
            local raw_name = CUSTOM.slot_names[slot]
            local name = CUSTOM.slot_label(slot)
            if name ~= nil and not CUSTOM.EXCLUDED_PART_NAMES[raw_name] and not CUSTOM.EXCLUDED_PART_NAMES[name] then
                local items = CUSTOM.list_slot_items(veh, slot)
                if #items >= CUSTOM.PART_MIN_OPTIONS and #items <= CUSTOM.PART_MAX_OPTIONS then
                    local original = CUSTOM.cur_slot(veh, slot)
                    local function has_item(h)
                        for _, it in ipairs(items) do
                            if it == h then
                                return true
                            end
                        end
                        return false
                    end
                    local saved = tonumber(rec.parts[slot]) or 0
                    local chosen = if saved ~= 0 and has_item(saved) then saved
                        elseif original ~= 0 and has_item(original) then original
                        else items[1]
                    table.insert(out, {
                        hash = slot,
                        name = name,
                        items = items,
                        original = original,
                        chosen = chosen,
                    })
                    if #out >= CUSTOM.PART_MAX_SLOTS then
                        break
                    end
                end
            end
        end
    end
    return out
end

local function update_preview_checks(dt)
    if next(preview_checks) == nil then
        return
    end
    local done = {}
    for which, check in pairs(preview_checks) do
        check.timer = (check.timer or 0.0) - dt
        if check.timer <= 0.0 then
            table.insert(done, which)
        end
    end
    for _, which in ipairs(done) do
        local check = preview_checks[which]
        preview_checks[which] = nil
        if check ~= nil then
            local handle = live_vehicles[check.id]
            if handle ~= nil and entity_exists(handle) then
                local current = CUSTOM.cur_slot(handle, check.slot_hash)
                if current ~= check.item_hash then
                    local v = views[which]
                    if v ~= nil and v.nav ~= nil and v.nav.id == check.id then
                        if check.kind == "livery" and v.screen == "livery" then
                            if check.prev_index ~= nil then
                                v.nav.index = check.prev_index
                            end
                            notices[which] = "That livery isn't available for this model."
                            rebuild_rows(which)
                        elseif check.kind == "part" and v.screen == "parts" and type(v.nav.draft) == "table" then
                            local slot = nil
                            for _, s in ipairs(v.nav.slots or {}) do
                                if s.hash == check.slot_hash then
                                    slot = s
                                    break
                                end
                            end
                            if slot ~= nil then
                                for i, it in ipairs(slot.items) do
                                    if it == check.item_hash then
                                        table.remove(slot.items, i)
                                        break
                                    end
                                end
                                local fallback = nil
                                if type(check.prev_draft) == "number" then
                                    for _, it in ipairs(slot.items) do
                                        if it == check.prev_draft then
                                            fallback = it
                                            break
                                        end
                                    end
                                end
                                if fallback == nil and slot.original ~= 0 then
                                    for _, it in ipairs(slot.items) do
                                        if it == slot.original then
                                            fallback = it
                                            break
                                        end
                                    end
                                end
                                if fallback == nil and #slot.items > 0 then
                                    fallback = slot.items[1]
                                end
                                if fallback ~= nil and fallback ~= slot.original then
                                    v.nav.draft[slot.hash] = fallback
                                    if fallback ~= check.prev_draft then
                                        CUSTOM.add_mod_item(handle, fallback)
                                        preview_checks[which] = {
                                            kind = "part",
                                            id = check.id,
                                            slot_hash = slot.hash,
                                            item_hash = fallback,
                                            prev_draft = nil,
                                            timer = 0.22,
                                        }
                                    end
                                else
                                    v.nav.draft[slot.hash] = nil
                                    if type(check.prev_draft) == "number" and check.prev_draft ~= slot.original then
                                        if slot.original ~= 0 then
                                            CUSTOM.add_mod_item(handle, slot.original)
                                        else
                                            CUSTOM.remove_mod_item(handle, check.prev_draft)
                                        end
                                    end
                                end
                                slot.chosen = fallback or slot.chosen
                                notices[which] = "That part isn't available for this model."
                                rebuild_rows(which)
                            end
                        end
                    end
                end
            end
        end
    end
end

local function advance_spawn_job(dt)
    if spawn_job == nil then
        return
    end
    spawn_job.waited += dt
    if spawn_job.phase == "load" then
        local ok, loaded = pcall(vise.native.call, "STREAMING::HAS_MODEL_LOADED", "u64->b", spawn_job.hash)
        if ok and loaded == true then
            local ok_c, status = pcall(
                vise.native.call,
                "VISE::_CREATE_VEHICLE",
                "u64,v3,f32->i32",
                spawn_job.hash,
                spawn_job.x,
                spawn_job.y,
                spawn_job.z,
                spawn_job.heading
            )
            if ok_c and status == 1 then
                spawn_job.phase = "find"
                spawn_job.waited = 0.0
            elseif ok_c and status == 0 then
                -- Queue busy: retry next tick.
            else
                finish_spawn_job(false, "The game refused the vehicle spawn.")
            end
        elseif spawn_job.waited > 8.0 then
            finish_spawn_job(false, "The vehicle model did not load.")
        end
    elseif spawn_job.phase == "find" then
        spawn_job.find_timer = (spawn_job.find_timer or 0.0) - dt
        local veh = nil
        if spawn_job.find_timer <= 0.0 then
            spawn_job.find_timer = 0.2
            veh = find_vehicle_near(spawn_job.x, spawn_job.y, spawn_job.z, spawn_job.hash, 35.0)
        end
        if veh ~= nil and entity_exists(veh) then
            pcall(vise.native.call, "ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", veh, true, true)
            if spawn_job.rec.kind == "boat" or spawn_job.rec.kind == "yacht" then
                pcall(vise.native.call, "VEHICLE::SET_VEHICLE_FIXED", "h->", veh)
                pcall(vise.native.call, "VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", veh, true, true, false)
            else
                pcall(vise.native.call, "VEHICLE::SET_VEHICLE_FIXED", "h->", veh)
                pcall(vise.native.call, "VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", veh, true, 0, true)
            end
            local rec = spawn_job.rec
            live_vehicles[rec.id] = veh
            live_meta[rec.id] = {
                order = next_live_order(),
                venue = spawn_job.venue.id,
                app = spawn_job.which,
                x = spawn_job.x,
                y = spawn_job.y,
                z = spawn_job.z,
            }
            strip_vehicle_tracker(veh, rec.id)
            CUSTOM.apply_on_spawn(rec.id, veh, rec)
            set_waypoint(spawn_job.x, spawn_job.y, spawn_job.z)
            local ok_msg = if spawn_job.which == "yacht"
                then "Yacht anchored at " .. spawn_job.venue.short .. "."
                else "Retrieved " .. fit(rec.label, 18) .. " at " .. spawn_job.venue.short .. "."
            finish_spawn_job(true, ok_msg)
        elseif spawn_job.waited > 8.0 then
            finish_spawn_job(false, "Vehicle did not appear at the venue.")
        end
    else
        finish_spawn_job(false, "Spawn request lost.")
    end
end

-- ---------------------------------------------------------------------------
-- Owned active vehicle prompts (store) and destruction/recovery monitoring
-- ---------------------------------------------------------------------------

local VEHICLE_GUARD = {
    prompt = {
        handle = nil,
        rec_id = nil,
        text = nil,
        x = nil,
        y = nil,
        z = nil,
        timer = 0.0,
        clock = 0.0,
        failed_at = -100.0,
    },
    fate_timer = 0.0,
}

function VEHICLE_GUARD.remove_prompt()
    if VEHICLE_GUARD.prompt.handle ~= nil then
        pcall(VEHICLE_GUARD.prompt.handle.remove, VEHICLE_GUARD.prompt.handle)
    end
    VEHICLE_GUARD.prompt.handle = nil
    VEHICLE_GUARD.prompt.rec_id = nil
    VEHICLE_GUARD.prompt.text = nil
    VEHICLE_GUARD.prompt.x = nil
    VEHICLE_GUARD.prompt.y = nil
    VEHICLE_GUARD.prompt.z = nil
end

function VEHICLE_GUARD.store(rec_id)
    local rec = nil
    for _, item in ipairs(ledger.vehicles) do
        if item.id == rec_id then
            rec = item
            break
        end
    end
    local handle = live_vehicles[rec_id]
    if rec == nil or handle == nil or not entity_exists(handle) then
        VEHICLE_GUARD.remove_prompt()
        return
    end
    local ped = get_player_ped()
    if ped == nil then
        return
    end
    local current = get_player_vehicle(ped)
    if current ~= nil and current == handle then
        return
    end
    local which = app_of_kind(rec.kind)
    local venue = venue_by_id(which, rec.home)
    local where = if venue ~= nil then venue.short else "storage"
    delete_entity_handle(handle)
    live_vehicles[rec_id] = nil
    live_meta[rec_id] = nil
    if which == "yacht" then
        notices[which] = "Yacht returned to " .. where .. "."
        EXTRA.notify(EXTRA.app_title(which), "Captain returned " .. rec.label .. " to " .. where .. ".")
    else
        notices[which] = "Stored " .. fit(rec.label, 18) .. " at " .. where .. "."
        EXTRA.notify(EXTRA.app_title(which), rec.label .. " stored at " .. where .. ".")
    end
    if apps[which] ~= nil and apps[which].visible then
        rebuild_rows(which)
    end
    VEHICLE_GUARD.remove_prompt()
    vise.log("leonida_registry: stored active " .. rec.id .. " via prompt")
end

function VEHICLE_GUARD.update_prompts(dt)
    VEHICLE_GUARD.prompt.timer -= dt
    VEHICLE_GUARD.prompt.clock += dt
    if VEHICLE_GUARD.prompt.timer > 0.0 then
        return
    end
    VEHICLE_GUARD.prompt.timer = 0.5
    if GameUI == nil or type(GameUI.prompt) ~= "function" or not vise.native.available() then
        VEHICLE_GUARD.remove_prompt()
        return
    end
    local ped = get_player_ped()
    if ped == nil then
        VEHICLE_GUARD.remove_prompt()
        return
    end
    local okp, px, py, pz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if not okp or type(px) ~= "number" or type(py) ~= "number" then
        VEHICLE_GUARD.remove_prompt()
        return
    end
    local current = get_player_vehicle(ped)
    local best_id, best_rec, best_x, best_y, best_z, best_d2 = nil, nil, nil, nil, nil, nil
    for rec_id, handle in pairs(live_vehicles) do
        if handle ~= nil and entity_exists(handle) and not (current ~= nil and current == handle) then
            local okc, vx, vy, vz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", handle, true)
            if okc and type(vx) == "number" and type(vy) == "number" then
                local dx = vx - px
                local dy = vy - py
                local dz = (vz or pz) - pz
                local d2 = dx * dx + dy * dy + dz * dz
                if d2 <= 4.5 * 4.5 and (best_d2 == nil or d2 < best_d2) then
                    local rec = nil
                    for _, item in ipairs(ledger.vehicles) do
                        if item.id == rec_id then
                            rec = item
                            break
                        end
                    end
                    if rec ~= nil then
                        best_id, best_rec, best_x, best_y, best_z, best_d2 = rec_id, rec, vx, vy, vz, d2
                    end
                end
            end
        end
    end
    if best_id == nil or best_rec == nil then
        VEHICLE_GUARD.remove_prompt()
        return
    end
    local text = "STORE " .. string.upper(kind_label(best_rec.kind))
    local moved2 = 0.0
    if VEHICLE_GUARD.prompt.x ~= nil and VEHICLE_GUARD.prompt.y ~= nil then
        local dx = best_x - VEHICLE_GUARD.prompt.x
        local dy = best_y - VEHICLE_GUARD.prompt.y
        local dz = (best_z or 0.0) - (VEHICLE_GUARD.prompt.z or 0.0)
        moved2 = dx * dx + dy * dy + dz * dz
    end
    local need_recreate = VEHICLE_GUARD.prompt.handle == nil
        or VEHICLE_GUARD.prompt.rec_id ~= best_id
        or VEHICLE_GUARD.prompt.text ~= text
        or moved2 > 4.0
    if need_recreate then
        VEHICLE_GUARD.remove_prompt()
        if VEHICLE_GUARD.prompt.clock - VEHICLE_GUARD.prompt.failed_at < 3.0 then
            return
        end
        local target_id = best_id
        local handle = GameUI.prompt({
            text = text,
            at = { x = best_x, y = best_y, z = (best_z or pz) + 1.2 },
            on_press = function()
                VEHICLE_GUARD.store(target_id)
            end,
        })
        if handle ~= nil then
            VEHICLE_GUARD.prompt.handle = handle
            VEHICLE_GUARD.prompt.rec_id = best_id
            VEHICLE_GUARD.prompt.text = text
            VEHICLE_GUARD.prompt.x = best_x
            VEHICLE_GUARD.prompt.y = best_y
            VEHICLE_GUARD.prompt.z = best_z
        else
            VEHICLE_GUARD.prompt.failed_at = VEHICLE_GUARD.prompt.clock
        end
    end
end

function VEHICLE_GUARD.update_fate(dt)
    VEHICLE_GUARD.fate_timer -= dt
    if VEHICLE_GUARD.fate_timer > 0.0 then
        return
    end
    VEHICLE_GUARD.fate_timer = 1.0
    if not vise.native.available() then
        return
    end
    local ped = get_player_ped()
    if ped == nil then
        return
    end
    local okp, px, py, pz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if not okp or type(px) ~= "number" or type(py) ~= "number" then
        return
    end
    for rec_id, handle in pairs(live_vehicles) do
        local meta = live_meta[rec_id]
        if handle ~= nil and entity_exists(handle) then
            if meta ~= nil then
                local okc, vx, vy, vz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", handle, true)
                if okc and type(vx) == "number" and type(vy) == "number" then
                    meta.x = vx
                    meta.y = vy
                    meta.z = vz
                end
            end
        else
            live_vehicles[rec_id] = nil
            live_meta[rec_id] = nil
            if VEHICLE_GUARD.prompt.rec_id == rec_id then
                VEHICLE_GUARD.remove_prompt()
            end
            local rec = nil
            for _, item in ipairs(ledger.vehicles) do
                if item.id == rec_id then
                    rec = item
                    break
                end
            end
            if rec ~= nil then
                local which = app_of_kind(rec.kind)
                local near = true
                if meta ~= nil and type(meta.x) == "number" and type(meta.y) == "number" and type(px) == "number" then
                    local dx = px - meta.x
                    local dy = py - meta.y
                    local dz = (pz or 0.0) - (meta.z or 0.0)
                    near = (dx * dx + dy * dy + dz * dz) <= 300.0 * 300.0
                end
                if near then
                    if not rec.destroyed then
                        rec.destroyed = true
                        mark_dirty()
                        local venue = venue_by_id(which, rec.home)
                        local where = if venue ~= nil then venue.short else "your " .. string.lower(property_noun(which))
                        local fee = EXTRA.recovery_fee(rec)
                        notices[which] = fit(rec.label .. " destroyed - recover at " .. where .. ".", 40)
                        EXTRA.notify(
                            EXTRA.app_title(which),
                            rec.label .. " destroyed. Recover at " .. where .. " for " .. format_money(fee) .. "."
                        )
                        EXTRA.try_phone_call(EXTRA.app_title(which), "Vehicle recovery notice", 6)
                        if apps[which] ~= nil and apps[which].visible then
                            rebuild_rows(which)
                        end
                        vise.log("leonida_registry: active " .. rec.id .. " destroyed; marked recoverable at " .. tostring(rec.home))
                    end
                else
                    vise.log("leonida_registry: active " .. rec.id .. " returned to storage (entity gone while away)")
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Airport access (owned hangar = no airport trespass response)
-- ---------------------------------------------------------------------------

local law_clear_logged = false
local law_grace_timer = 0.0
local law_saved_max_wanted = nil
local airport_calm_peds = {}
local airport_calm_timer = 0.0
local airport_calm_logged = false
local airport_calm_count = 0

local function pcall_native(name, sig, ...)
    local ok = pcall(vise.native.call, name, sig, ...)
    return ok
end

local function apply_airport_law_suppression(ped, on)
    -- Combining the player ignore flag with the LAW per-ped suppression bits stops the
    -- airport trespass system from reporting crimes while inside an owned airport.
    pcall(vise.native.call, "PLAYER::SET_POLICE_IGNORE_PLAYER", "h,b->", ped, on)
    -- VISE Peacekeeper "Everyone Friendly": ambient peds/guards/airport workers ignore the
    -- player instead of turning hostile while the player is on their own airport grounds.
    pcall(vise.native.call, "PLAYER::SET_EVERYONE_IGNORE_PLAYER", "h,b->", ped, on)
    pcall(vise.native.call, "LAW::_SET_ALL_LAW_IGNORE_PED", "h,b->", ped, on)
    pcall(vise.native.call, "LAW::_SET_ALL_POLICE_IGNORE_PED", "h,b->", ped, on)
    pcall(vise.native.call, "LAW::_SUPPRESS_LAW_REACTIONS_TO_PED", "h,b->", ped, on)
    pcall(vise.native.call, "LAW::_SUPPRESS_LAW_DETECTION_FOR_PED", "h,b->", ped, on)
    pcall(vise.native.call, "LAW::_SUPPRESS_WITNESS_REPORTS_FOR_PED", "h,b->", ped, on)
    pcall(vise.native.call, "LAW::_SUPPRESS_WITNESSES_FOR_PED", "h,b->", ped, on)
    pcall(vise.native.call, "LAW::_SET_ALL_PEDS_IGNORE_PED_CRIMES", "h,b->", ped, on)
    pcall(vise.native.call, "LAW::_SET_WANTED_SUPPRESSED", "b->", on)
    if on then
        -- Prevent dispatchers/police/airport radio chatter from reporting the owner to
        -- dispatch, and pin the wanted cap to zero while on owned airport grounds (or
        -- while departing in an owned aircraft).
        if law_saved_max_wanted == nil then
            local okmax, maxw = pcall(vise.native.call, "PLAYER::GET_MAX_WANTED_LEVEL", "->i32")
            law_saved_max_wanted = if okmax and type(maxw) == "number" then math.floor(maxw) else 6
        end
        pcall(vise.native.call, "PLAYER::SET_MAX_WANTED_LEVEL", "i32->", 0)
        pcall(vise.native.call, "AUDIO::_SET_AMBIENT_POLICE_REPORTS_DISABLED", "->")
    elseif law_saved_max_wanted ~= nil then
        pcall(vise.native.call, "PLAYER::SET_MAX_WANTED_LEVEL", "i32->", law_saved_max_wanted)
        law_saved_max_wanted = nil
    end
end

local function player_in_owned_aircraft(ped)
    local veh = get_player_vehicle(ped)
    if veh == nil then
        return false
    end
    local okm, model32 = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u32", veh)
    if not okm then
        return false
    end
    local m32 = tonumber(model32)
    if m32 == nil then
        return false
    end
    for _, rec in ipairs(ledger.vehicles) do
        if (rec.kind == "plane" or rec.kind == "heli") and hash_low32(rec.hash) == m32 then
            return true
        end
    end
    return false
end

local function nearby_ped_handles(ped)
    local out = {}
    local buf = buffer.create(16)
    local ok = pcall(vise.native.call, "PED::GET_PED_NEARBY_PEDS", "h,buf,i32->", ped, buf, -1)
    if not ok then
        return out
    end
    local arr = buffer.readu32(buf, 0) + buffer.readu32(buf, 4) * 4294967296.0
    if arr < 0x10000 then
        return out
    end
    local hdr = vise.memory.read(arr, 0x18)
    if hdr == nil then
        return out
    end
    local count = buffer.readu32(hdr, 0x08)
    if count < 1 or count > 64 then
        return out
    end
    local data = vise.memory.read(arr + 0x28, count * 16)
    if data == nil then
        return out
    end
    for i = 0, count - 1 do
        local off = i * 16
        local h = string.char(
            buffer.readu8(data, off),
            buffer.readu8(data, off + 1),
            buffer.readu8(data, off + 2),
            buffer.readu8(data, off + 3),
            buffer.readu8(data, off + 4),
            buffer.readu8(data, off + 5),
            buffer.readu8(data, off + 6),
            buffer.readu8(data, off + 7),
            buffer.readu8(data, off + 8),
            buffer.readu8(data, off + 9),
            buffer.readu8(data, off + 10),
            buffer.readu8(data, off + 11),
            buffer.readu8(data, off + 12),
            buffer.readu8(data, off + 13),
            buffer.readu8(data, off + 14),
            buffer.readu8(data, off + 15)
        )
        if vise.native.handle_valid(h) then
            table.insert(out, h)
        end
    end
    return out
end

local function pacify_owned_airport_ped(other, player_ped)
    -- Keep the workers/guards visible and doing their own thing, but make them ignore the
    -- owner: friendly relationship, no combat/flee/arrest reactions, and no scripted combat
    -- targeting the player (clear only if already fighting the player).
    local okp, is_player = pcall(vise.native.call, "PED::IS_PED_A_PLAYER", "h->b", other)
    if okp and is_player == true then
        return
    end
    local okpg, player_group = pcall(vise.native.call, "PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", player_ped)
    local okhg, ped_group = pcall(vise.native.call, "PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", other)
    local pg = tonumber(player_group) or 0
    local hg = tonumber(ped_group) or 0
    if okpg and okhg and pg ~= 0 and hg ~= 0 and pg ~= hg and pg ~= 0x252FF97D and hg ~= 0x252FF97D then
        -- 1 = ACQUAINTANCE_TYPE_PED_RESPECT (VISE 1.0.2.1 re-indexed relationship enum).
        pcall_native("PED::SET_RELATIONSHIP_BETWEEN_GROUPS", "i32,u32,u32->", 1, hg, pg)
        pcall_native("PED::SET_RELATIONSHIP_BETWEEN_GROUPS", "i32,u32,u32->", 1, pg, hg)
    end
    pcall_native("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", other, true)
    -- 1.0.2.1 ePedScriptConfigFlags (NOT GTA V ids): don't react to explosions/fire, no
    -- melee, can't attack friendly players, law peds only attack if player is wanted.
    pcall_native("PED::SET_PED_CONFIG_FLAG", "h,i32,b->", other, 16, true)
    pcall_native("PED::SET_PED_CONFIG_FLAG", "h,i32,b->", other, 17, true)
    pcall_native("PED::SET_PED_CONFIG_FLAG", "h,i32,b->", other, 25, true)
    pcall_native("PED::SET_PED_CONFIG_FLAG", "h,i32,b->", other, 33, false)
    pcall_native("PED::SET_PED_CONFIG_FLAG", "h,i32,b->", other, 45, true)
    pcall_native("PED::SET_PED_CONFIG_FLAG", "h,i32,b->", other, 50, true)
    -- 1.0.2.1 eCombatAttributes: no always-fight/flee, arrest, charge, execute or armed brawl.
    pcall_native("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", other, 7, false)
    pcall_native("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", other, 8, false)
    pcall_native("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", other, 13, false)
    pcall_native("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", other, 16, false)
    pcall_native("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", other, 22, false)
    pcall_native("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", other, 23, false)
    local okc, in_combat = pcall(vise.native.call, "PED::IS_PED_IN_COMBAT", "h,h->b", other, player_ped)
    if okc and in_combat == true then
        pcall_native("TASK::CLEAR_PED_TASKS", "h,b->", other, false)
    end
end

local function update_owned_airport_peds(venue, player_ped, dt)
    airport_calm_timer -= dt
    if airport_calm_timer > 0.0 then
        return
    end
    airport_calm_timer = 0.5
    for _, other in ipairs(nearby_ped_handles(player_ped)) do
        if other ~= player_ped then
            if airport_calm_peds[other] then
                local okc, in_combat = pcall(vise.native.call, "PED::IS_PED_IN_COMBAT", "h,h->b", other, player_ped)
                if okc and in_combat == true then
                    pcall_native("TASK::CLEAR_PED_TASKS", "h,b->", other, false)
                end
            else
                pacify_owned_airport_ped(other, player_ped)
                airport_calm_peds[other] = true
                airport_calm_count += 1
            end
        end
    end
    if not airport_calm_logged and airport_calm_count > 0 then
        airport_calm_logged = true
        vise.log(
            "leonida_registry: owned airport staff/security set non-hostile ("
                .. tostring(airport_calm_count)
                .. " peds near "
                .. venue.short
                .. ")"
        )
    end
end

local function owned_airport_at(x, y)
    for _, venue in ipairs(AIRPORTS) do
        if ledger.props.aero[venue.id] then
            local dx = x - venue.x
            local dy = y - venue.y
            local r = tonumber(venue.access_radius) or ((tonumber(venue.radius) or 240.0) * 2.2)
            if dx * dx + dy * dy <= r * r then
                return venue
            end
        end
    end
    return nil
end

local function owned_airport_near_trespass(ped, x, y)
    -- Airport grounds can extend past the venue's access radius; if the game itself says
    -- the ped is trespassing and an owned airport is nearby, treat it as inside.
    local ok, tres = pcall(vise.native.call, "LAW::_IS_TRESPASSING_IN_ANY_AREA", "h,i32->b", ped, 0)
    if not (ok and tres == true) then
        return nil
    end
    local best, best_d2 = nil, nil
    for _, venue in ipairs(AIRPORTS) do
        if ledger.props.aero[venue.id] then
            local dx = x - venue.x
            local dy = y - venue.y
            local d2 = dx * dx + dy * dy
            local r = (tonumber(venue.access_radius) or 480.0) + 900.0
            if d2 <= r * r and (best_d2 == nil or d2 < best_d2) then
                best, best_d2 = venue, d2
            end
        end
    end
    return best
end

local function update_airport_access(dt)
    if not vise.native.available() then
        return
    end
    law_check_timer -= dt
    if law_check_timer > 0.0 then
        return
    end
    law_check_timer = 0.2
    local ped = get_player_ped()
    if ped == nil then
        return
    end
    local ok_c, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if not ok_c then
        return
    end
    local venue = owned_airport_at(x, y)
    if venue == nil then
        venue = owned_airport_near_trespass(ped, x, y)
    end
    local inside = venue ~= nil
    local in_owned_aircraft = player_in_owned_aircraft(ped)
    if inside then
        -- Keep a short departure grace after crossing the perimeter so a plane taking off
        -- does not lose suppression for the few seconds before it is clear of the airport.
        law_grace_timer = 10.0
    elseif in_owned_aircraft then
        law_grace_timer = math.max(law_grace_timer, 15.0)
    else
        law_grace_timer = math.max(0.0, law_grace_timer - 0.2)
    end
    local protected = inside or law_grace_timer > 0.0
    if protected and not law_override_active then
        law_override_active = true
        law_clear_logged = false
        apply_airport_law_suppression(ped, true)
        local where = if venue ~= nil then venue.id else "owned aircraft"
        vise.log("leonida_registry: entered owned airport perimeter (" .. tostring(where) .. "); airport staff/security non-hostile")
    elseif not protected and law_override_active then
        pcall(vise.native.call, "PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "h->", ped)
        law_override_active = false
        apply_airport_law_suppression(ped, false)
    end
    if inside and venue ~= nil then
        update_owned_airport_peds(venue, ped, 0.2)
    else
        if next(airport_calm_peds) ~= nil then
            airport_calm_peds = {}
        end
        airport_calm_timer = 0.0
        airport_calm_logged = false
        airport_calm_count = 0
    end
    if protected then
        -- The airport trespass script can already have raised stars as the zone is crossed;
        -- clear any wanted level while protected and reinforce the ignore flags.
        local okw, wanted = pcall(vise.native.call, "PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped)
        if okw and type(wanted) == "number" and wanted > 0 then
            pcall(vise.native.call, "PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "h->", ped)
            apply_airport_law_suppression(ped, true)
            if not law_clear_logged then
                law_clear_logged = true
                local where = if venue ~= nil then venue.id else "owned aircraft"
                vise.log("leonida_registry: cleared trespass wanted level inside owned airport (" .. tostring(where) .. ")")
            end
        end
    else
        law_clear_logged = false
    end
end

-- ---------------------------------------------------------------------------
-- Action processing
-- ---------------------------------------------------------------------------

local function process_pending_action()
    local action = pending_action
    pending_action = nil
    if action == nil then
        return
    end
    local which = action.which
    if which == nil or apps[which] == nil or not save_loaded then
        return
    end
    local op = action.op
    if op == "go_main" then
        notices[which] = ""
        go_screen(which, "main")
        return
    elseif op == "open_buy" then
        if action.id ~= nil and find_catalog_entry(action.id) ~= nil then
            notices[which] = ""
            go_screen(which, "buy", { id = action.id })
        end
        return
    elseif op == "open_buy_property" then
        if action.id ~= nil and venue_by_id(which, action.id) ~= nil then
            notices[which] = ""
            go_screen(which, "buy_property", { id = action.id })
        end
        return
    elseif op == "open_property" then
        if action.id ~= nil and venue_by_id(which, action.id) ~= nil and ledger.props[which][action.id] then
            notices[which] = ""
            go_screen(which, "property", { id = action.id })
        end
        return
    elseif op == "set_door_mode" then
        if which == "aero" and action.id ~= nil and ledger.props.aero[action.id] then
            set_door_mode_index(action.id, math.clamp(math.floor(tonumber(action.index) or 1), 1, 3))
            if apps[which] ~= nil and apps[which].visible then
                rebuild_rows(which)
            end
        end
        return
    elseif op == "property_waypoint" then
        local venue = if action.id ~= nil then venue_by_id(which, action.id) else nil
        if venue ~= nil then
            set_waypoint(venue.x, venue.y, venue.z)
            set_notice(which, "GPS set to " .. venue.short .. ".")
            if apps[which] ~= nil and apps[which].visible then
                rebuild_rows(which)
            end
        end
        return
    elseif op == "open_register" then
        notices[which] = ""
        go_screen(which, "register", {})
        return
    elseif op == "open_vehicle" then
        if action.id ~= nil and find_owned_record(which, action.id) ~= nil then
            notices[which] = ""
            go_screen(which, "vehicle", { id = action.id })
        end
        return
    elseif op == "open_sell" then
        if action.id ~= nil and find_owned_record(which, action.id) ~= nil then
            notices[which] = ""
            go_screen(which, "sell", { id = action.id })
        end
        return
    elseif op == "yacht_waypoint" then
        local rec = if action.id ~= nil then find_owned_record(which, action.id) else nil
        local venue = if rec ~= nil then venue_by_id(which, rec.home) else nil
        if venue ~= nil then
            set_waypoint(venue.x, venue.y, venue.z)
            set_notice(which, "GPS set to " .. venue.short .. ".")
            EXTRA.notify(EXTRA.app_title(which), rec.label .. " moored at " .. venue.short .. ".")
        end
        rebuild_rows(which)
        return
    elseif op == "open_customize" then
        local rec = if action.id ~= nil then find_owned_record(which, action.id) else nil
        if rec ~= nil and not rec.destroyed and which ~= "yacht" then
            CUSTOM.defaults(rec)
            local presets = {}
            local handle = live_vehicles[rec.id]
            if handle ~= nil and entity_exists(handle) then
                presets = CUSTOM.list_presets(handle)
            end
            notices[which] = ""
            go_screen(which, "customize", { id = rec.id, draft = CUSTOM.draft_from(rec), presets = presets })
        end
        return
    elseif op == "open_livery" then
        local rec = if action.id ~= nil then find_owned_record(which, action.id) else nil
        local handle = if rec ~= nil then live_vehicles[rec.id] else nil
        if rec == nil or rec.destroyed or handle == nil or not entity_exists(handle) then
            notices[which] = "Retrieve it first to preview liveries."
            rebuild_rows(which)
            return
        end
        CUSTOM.defaults(rec)
        local items = CUSTOM.list_slot_items(handle, CUSTOM.LIVERY_SLOT)
        if #items == 0 then
            notices[which] = "No liveries available for this vehicle."
            rebuild_rows(which)
            return
        end
        local original = CUSTOM.cur_slot(handle, CUSTOM.LIVERY_SLOT)
        local idx = 0
        if rec.livery_hash ~= 0 then
            for i, item in ipairs(items) do
                if item == rec.livery_hash then
                    idx = i
                    break
                end
            end
        end
        if idx == 0 and original ~= 0 then
            for i, item in ipairs(items) do
                if item == original then
                    idx = i
                    break
                end
            end
        end
        if idx == 0 then
            idx = 1
        end
        preview_checks[which] = nil
        notices[which] = ""
        go_screen(which, "livery", {
            id = rec.id,
            items = items,
            index = idx,
            original_livery = original,
            back_draft = action.back_draft,
            back_presets = action.back_presets,
        })
        return
    elseif op == "preview_livery" or op == "livery_page" or op == "livery_random" then
        local v = views[which]
        local nav = v.nav
        local rec = if nav ~= nil and nav.id ~= nil then find_owned_record(which, nav.id) else nil
        local handle = if rec ~= nil then live_vehicles[rec.id] else nil
        if rec == nil or nav == nil or type(nav.items) ~= "table" or #nav.items == 0 then
            return
        end
        if op == "livery_page" then
            local page_size = CUSTOM.LIVERY_PAGE_SIZE
            local pages = math.max(1, math.ceil(#nav.items / page_size))
            local page = math.floor(((tonumber(nav.index) or 1) - 1) / page_size) + 1
            local next_page = math.clamp(page + (math.floor(tonumber(action.delta) or 0)), 1, pages)
            nav.index = (next_page - 1) * page_size + 1
        elseif op == "livery_random" then
            nav.index = math.random(1, #nav.items)
        else
            nav.index = math.clamp(math.floor(tonumber(nav.index) or 1), 1, #nav.items)
        end
        local item = nav.items[nav.index]
        notices[which] = ""
        if item ~= nil and handle ~= nil and entity_exists(handle) then
            CUSTOM.add_mod_item(handle, item)
            nav.preview_livery = item
            preview_checks[which] = {
                kind = "livery",
                id = rec.id,
                slot_hash = CUSTOM.LIVERY_SLOT,
                item_hash = item,
                prev_index = tonumber(action.prev_index),
                timer = 0.22,
            }
        end
        rebuild_rows(which)
        return
    elseif op == "save_livery" then
        local v = views[which]
        local nav = v.nav
        local rec = if nav ~= nil and nav.id ~= nil then find_owned_record(which, nav.id) else nil
        local handle = if rec ~= nil then live_vehicles[rec.id] else nil
        preview_checks[which] = nil
        if rec == nil or rec.destroyed or nav == nil or type(nav.items) ~= "table" or #nav.items == 0 then
            go_screen(which, "main")
            return
        end
        CUSTOM.defaults(rec)
        local idx = math.clamp(math.floor(tonumber(nav.index) or 1), 1, #nav.items)
        local item = nav.items[idx]
        if handle == nil or not entity_exists(handle) then
            notices[which] = "Retrieve it again to fit a livery."
            go_screen(which, "vehicle", { id = rec.id })
            return
        end
        if CUSTOM.cur_slot(handle, CUSTOM.LIVERY_SLOT) ~= item then
            notices[which] = "That livery isn't available for this model."
            rebuild_rows(which)
            return
        end
        if item == rec.livery_hash then
            notices[which] = "Livery already fitted."
            go_screen(which, "customize", {
                id = rec.id,
                draft = nav.back_draft or CUSTOM.draft_from(rec),
                presets = nav.back_presets or {},
            })
            return
        end
        local price = CUSTOM.price(CUSTOM.livery_price)
        if price > 0 then
            local paid, err = charge_money(price)
            refresh_balances()
            if not paid then
                notices[which] = tostring(err or "Not enough money.")
                rebuild_rows(which)
                return
            end
        end
        rec.livery_hash = item
        mark_dirty()
        notices[which] = ""
        EXTRA.build_receipt(which, {
            title = "Customs receipt",
            lines = {
                "Item: " .. rec.label,
                "Type: " .. kind_label(rec.kind),
                REG.label(rec.kind) .. ": " .. tostring(rec.reg or "-"),
                ("Livery: #%d of %d"):format(idx, #nav.items),
                "Paid: " .. format_money(price),
            },
            footer = "Livery fitted.",
        })
        EXTRA.notify(
            EXTRA.app_title(which),
            "Customs livery fitted: " .. rec.label .. " (" .. tostring(rec.reg or "") .. ")."
        )
        EXTRA.try_phone_call(EXTRA.app_title(which), "Customs livery fitted", 6)
        vise.log("leonida_registry: livery fitted " .. rec.id .. " item " .. string.format("%08X", item))
        go_screen(which, "receipt", {})
        return
    elseif op == "cancel_livery" then
        local v = views[which]
        local nav = v.nav
        local rec = if nav ~= nil and nav.id ~= nil then find_owned_record(which, nav.id) else nil
        local handle = if rec ~= nil then live_vehicles[rec.id] else nil
        preview_checks[which] = nil
        if rec ~= nil and handle ~= nil and entity_exists(handle) and nav ~= nil then
            local original = tonumber(nav.original_livery) or 0
            local preview = tonumber(nav.preview_livery) or 0
            if original ~= 0 then
                CUSTOM.add_mod_item(handle, original)
            elseif preview ~= 0 then
                CUSTOM.remove_mod_item(handle, preview)
            end
        end
        if rec ~= nil then
            notices[which] = ""
            go_screen(which, "customize", {
                id = rec.id,
                draft = nav ~= nil and nav.back_draft or CUSTOM.draft_from(rec),
                presets = nav ~= nil and nav.back_presets or {},
            })
        else
            go_screen(which, "main")
        end
        return
    elseif op == "open_parts" then
        local rec = if action.id ~= nil then find_owned_record(which, action.id) else nil
        local handle = if rec ~= nil then live_vehicles[rec.id] else nil
        if rec == nil or rec.destroyed or handle == nil or not entity_exists(handle) then
            notices[which] = "Retrieve it first to preview body parts."
            rebuild_rows(which)
            return
        end
        CUSTOM.defaults(rec)
        local slots = CUSTOM.build_part_slots(handle, rec)
        if #slots == 0 then
            notices[which] = "No body-part slots available for this vehicle."
            rebuild_rows(which)
            return
        end
        preview_checks[which] = nil
        notices[which] = ""
        go_screen(which, "parts", {
            id = rec.id,
            slots = slots,
            slot_index = 1,
            draft = {},
            back_draft = action.back_draft,
            back_presets = action.back_presets,
        })
        return
    elseif op == "preview_part" then
        local v = views[which]
        local nav = v.nav
        local rec = if nav ~= nil and nav.id ~= nil then find_owned_record(which, nav.id) else nil
        local handle = if rec ~= nil then live_vehicles[rec.id] else nil
        if rec == nil or nav == nil or type(nav.slots) ~= "table" or #nav.slots == 0 then
            return
        end
        local slot = nav.slots[math.clamp(math.floor(tonumber(nav.slot_index) or 1), 1, #nav.slots)]
        notices[which] = ""
        if slot ~= nil and type(nav.draft) == "table" then
            local item = nav.draft[slot.hash]
            if item ~= nil and handle ~= nil and entity_exists(handle) then
                CUSTOM.add_mod_item(handle, item)
                preview_checks[which] = {
                    kind = "part",
                    id = rec.id,
                    slot_hash = slot.hash,
                    item_hash = item,
                    prev_draft = action.prev_draft,
                    timer = 0.22,
                }
            end
        end
        rebuild_rows(which)
        return
    elseif op == "reset_parts" then
        local v = views[which]
        local nav = v.nav
        local rec = if nav ~= nil and nav.id ~= nil then find_owned_record(which, nav.id) else nil
        local handle = if rec ~= nil then live_vehicles[rec.id] else nil
        preview_checks[which] = nil
        if rec ~= nil and nav ~= nil and type(nav.slots) == "table" and type(nav.draft) == "table" then
            if handle ~= nil and entity_exists(handle) then
                for _, s in ipairs(nav.slots) do
                    local d = nav.draft[s.hash]
                    if d ~= nil and d ~= s.original then
                        if s.original ~= 0 then
                            CUSTOM.add_mod_item(handle, s.original)
                        else
                            CUSTOM.remove_mod_item(handle, d)
                        end
                    end
                end
            end
            nav.draft = {}
            notices[which] = ""
            rebuild_rows(which)
        end
        return
    elseif op == "cancel_parts" then
        local v = views[which]
        local nav = v.nav
        local rec = if nav ~= nil and nav.id ~= nil then find_owned_record(which, nav.id) else nil
        local handle = if rec ~= nil then live_vehicles[rec.id] else nil
        preview_checks[which] = nil
        if rec ~= nil and nav ~= nil and type(nav.slots) == "table" and type(nav.draft) == "table" then
            if handle ~= nil and entity_exists(handle) then
                for _, s in ipairs(nav.slots) do
                    local d = nav.draft[s.hash]
                    if d ~= nil and d ~= s.original then
                        if s.original ~= 0 then
                            CUSTOM.add_mod_item(handle, s.original)
                        else
                            CUSTOM.remove_mod_item(handle, d)
                        end
                    end
                end
            end
        end
        if rec ~= nil then
            notices[which] = ""
            go_screen(which, "customize", {
                id = rec.id,
                draft = nav ~= nil and nav.back_draft or CUSTOM.draft_from(rec),
                presets = nav ~= nil and nav.back_presets or {},
            })
        else
            go_screen(which, "main")
        end
        return
    elseif op == "save_parts" then
        local v = views[which]
        local nav = v.nav
        local rec = if nav ~= nil and nav.id ~= nil then find_owned_record(which, nav.id) else nil
        local handle = if rec ~= nil then live_vehicles[rec.id] else nil
        if rec == nil or rec.destroyed or nav == nil or type(nav.slots) ~= "table" or #nav.slots == 0 then
            go_screen(which, "main")
            return
        end
        CUSTOM.defaults(rec)
        preview_checks[which] = nil
        if type(nav.draft) ~= "table" then
            nav.draft = {}
        end
        if handle == nil or not entity_exists(handle) then
            notices[which] = "Retrieve it again to fit body parts."
            go_screen(which, "vehicle", { id = rec.id })
            return
        end
        local updates = {}
        local changed_count = 0
        local skipped_invalid = 0
        for _, s in ipairs(nav.slots) do
            local d = nav.draft[s.hash]
            if d ~= nil and d ~= s.original then
                if CUSTOM.cur_slot(handle, s.hash) == d then
                    updates[s.hash] = d
                    changed_count += 1
                else
                    nav.draft[s.hash] = nil
                    skipped_invalid += 1
                end
            end
        end
        if changed_count == 0 then
            notices[which] = if skipped_invalid > 0
                then "That part isn't available for this model."
                else "No body-part changes to save."
            rebuild_rows(which)
            return
        end
        local total = changed_count * CUSTOM.price(CUSTOM.part_price)
        if total > 0 then
            local paid, err = charge_money(total)
            refresh_balances()
            if not paid then
                notices[which] = tostring(err or "Not enough money.")
                rebuild_rows(which)
                return
            end
        end
        for slot_hash, item_hash in pairs(updates) do
            rec.parts[slot_hash] = item_hash
        end
        mark_dirty()
        notices[which] = ""
        EXTRA.build_receipt(which, {
            title = "Customs receipt",
            lines = {
                "Item: " .. rec.label,
                "Type: " .. kind_label(rec.kind),
                REG.label(rec.kind) .. ": " .. tostring(rec.reg or "-"),
                "Body parts fitted: " .. tostring(changed_count),
                "Paid: " .. format_money(total),
            },
            footer = "Body parts saved.",
        })
        EXTRA.notify(
            EXTRA.app_title(which),
            "Customs body parts fitted: " .. rec.label .. " (" .. tostring(rec.reg or "") .. ")."
        )
        EXTRA.try_phone_call(EXTRA.app_title(which), "Customs body parts fitted", 6)
        vise.log("leonida_registry: body parts saved " .. rec.id .. " changed " .. tostring(changed_count))
        go_screen(which, "receipt", {})
        return
    end

    if op == "buy_property" then
        local venue = if action.id ~= nil then venue_by_id(which, action.id) else nil
        if venue == nil or ledger.props[which][venue.id] then
            notices[which] = "Already owned."
            rebuild_rows(which)
            return
        end
        local paid, err = charge_money(venue.price)
        refresh_balances()
        if not paid then
            notices[which] = tostring(err or "Purchase failed.")
            rebuild_rows(which)
            return
        end
        ledger.props[which][venue.id] = true
        mark_dirty()
        notices[which] = ""
        EXTRA.build_receipt(which, {
            title = "Purchase receipt",
            lines = {
                "Property: " .. venue.name,
                (if which == "aero" then "Type: Airport hangar" else "Type: Marina berth"),
                "Paid: " .. format_money(venue.price),
                "Slots: " .. tostring(SLOTS_PER_PROPERTY) .. " " .. vehicle_noun(which),
            },
            footer = if which == "aero" then "Airport access unlocked." else "Berth is ready for boats.",
        })
        EXTRA.notify(EXTRA.app_title(which), "Purchase approved: " .. venue.name .. ".")
        EXTRA.try_phone_call(EXTRA.app_title(which), "Purchase approved", 6)
        vise.log("leonida_registry: bought property " .. venue.id .. " for " .. which)
        go_screen(which, "receipt", {})
        return
    elseif op == "buy_vehicle" then
        local entry = if action.id ~= nil then find_catalog_entry(action.id) else nil
        if entry == nil or entry.app ~= which then
            go_screen(which, "main")
            return
        end
        if find_record_by_catalog(which, entry.id) ~= nil then
            notices[which] = if which == "yacht" then "Already in your fleet." else "Already registered."
            go_screen(which, "main")
            return
        end
        local venues = owned_venues(which)
        local idx = math.clamp(math.floor(tonumber(action.home_index) or 1), 1, math.max(1, #venues))
        local venue = if which == "yacht"
            then (if entry.home ~= nil then venue_by_id(which, entry.home) else nil)
            else venues[idx]
        if venue == nil then
            notices[which] = if which == "yacht"
                then "Mooring missing."
                else "Buy a " .. string.lower(property_noun(which)) .. " first."
            rebuild_rows(which)
            return
        end
        if which ~= "yacht" and venue_usage(which, venue.id) >= SLOTS_PER_PROPERTY then
            notices[which] = venue.short .. " is full."
            rebuild_rows(which)
            return
        end
        local paid, err = charge_money(entry.price)
        refresh_balances()
        if not paid then
            notices[which] = tostring(err or (if which == "yacht" then "The wire did not clear." else "Purchase failed."))
            rebuild_rows(which)
            return
        end
        local rec = make_record(entry, venue.id)
        table.insert(ledger.vehicles, rec)
        REG.assign(rec)
        mark_dirty()
        notices[which] = ""
        if which == "yacht" then
            mega_ipl_state.timer = 0.0
            EXTRA.build_receipt(which, {
                title = "Superyacht acquisition",
                lines = {
                    "Vessel: " .. entry.label,
                    "Type: " .. (entry.yacht_class or "Superyacht"),
                    REG.label(entry.kind) .. ": " .. tostring(rec.reg),
                    "Mooring: " .. venue.name,
                    "Paid: " .. format_money(entry.price),
                },
                footer = "Mooring live. Champagne chilled.",
            })
            EXTRA.notify(EXTRA.app_title(which), "Acquired " .. entry.label .. " (" .. tostring(rec.reg) .. "). Try to act normal.")
            EXTRA.try_phone_call(EXTRA.app_title(which), "Wire received", 6)
            vise.log("leonida_registry: bought superyacht " .. entry.id .. " at " .. venue.id .. " hull " .. tostring(rec.reg))
        else
            EXTRA.build_receipt(which, {
                title = "Order receipt",
                lines = {
                    "Item: " .. entry.label,
                    "Type: " .. kind_label(entry.kind),
                    REG.label(entry.kind) .. ": " .. tostring(rec.reg),
                    "Home: " .. venue.name,
                    "Paid: " .. format_money(entry.price),
                },
                footer = "Stored at " .. venue.short .. ". Retrieve it in the app.",
            })
            EXTRA.notify(EXTRA.app_title(which), "Registration approved: " .. entry.label .. " (" .. tostring(rec.reg) .. ").")
            EXTRA.try_phone_call(EXTRA.app_title(which), "Registration approved", 6)
            vise.log("leonida_registry: bought vehicle " .. entry.id .. " at " .. venue.id .. " reg " .. tostring(rec.reg))
        end
        go_screen(which, "receipt", {})
        return
    elseif op == "register_vehicle" then
        local fresh = read_current_vehicle_info()
        if fresh ~= nil and fresh.yacht_model then
            notices[which] = "Buy yachts in Yachts Baby!."
            rebuild_rows(which)
            return
        end
        if fresh == nil or fresh.app ~= which or current_info == nil or fresh.hash ~= current_info.hash then
            notices[which] = "Get back in that " .. string.lower(kind_label(if current_info ~= nil then current_info.kind else "plane")) .. " first."
            rebuild_rows(which)
            return
        end
        current_info = fresh
        local existing = find_record_by_hash(fresh.hash)
        if existing ~= nil then
            notices[which] = "Already registered: " .. fit(existing.label, 18)
            go_screen(which, "main")
            return
        end
        local venues = owned_venues(which)
        local idx = math.clamp(math.floor(tonumber(action.home_index) or 1), 1, math.max(1, #venues))
        local venue = venues[idx]
        if venue == nil then
            notices[which] = "Buy a " .. string.lower(property_noun(which)) .. " first."
            rebuild_rows(which)
            return
        end
        if venue_usage(which, venue.id) >= SLOTS_PER_PROPERTY then
            notices[which] = venue.short .. " is full."
            rebuild_rows(which)
            return
        end
        local paid, err = charge_money(fresh.fee)
        refresh_balances()
        if not paid then
            notices[which] = tostring(err or "Registration failed.")
            rebuild_rows(which)
            return
        end
        local record_id
        local rec
        if fresh.catalog_id ~= nil then
            local entry = find_catalog_entry(fresh.catalog_id)
            if entry ~= nil then
                rec = make_record(entry, venue.id)
            end
        end
        if rec == nil then
            record_id = "x:" .. string.lower(fresh.hash)
            rec = {
                id = record_id,
                catalog_id = nil,
                kind = fresh.kind,
                hash = fresh.hash,
                label = sanitize_label(fresh.label),
                price = 0,
                home = venue.id,
            }
            CUSTOM.defaults(rec)
        end
        table.insert(ledger.vehicles, rec)
        REG.assign(rec)
        if action.keep_handle == nil and fresh.handle ~= nil then
            live_vehicles[rec.id] = fresh.handle
            local vx, vy, vz = nil, nil, nil
            local okc, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", fresh.handle, true)
            if okc then
                vx, vy, vz = x, y, z
            end
            live_meta[rec.id] = {
                order = next_live_order(),
                venue = venue.id,
                app = which,
                x = vx,
                y = vy,
                z = vz,
            }
            strip_vehicle_tracker(fresh.handle, rec.id)
        end
        mark_dirty()
        notices[which] = ""
        EXTRA.build_receipt(which, {
            title = "Registration receipt",
            lines = {
                "Item: " .. rec.label,
                "Type: " .. kind_label(rec.kind),
                REG.label(rec.kind) .. ": " .. tostring(rec.reg),
                "Home: " .. venue.name,
                "Fee paid: " .. format_money(fresh.fee),
            },
            footer = "Registered at " .. venue.short .. ".",
        })
        EXTRA.notify(EXTRA.app_title(which), "Registered " .. rec.label .. " (" .. tostring(rec.reg) .. ").")
        EXTRA.try_phone_call(EXTRA.app_title(which), "Registration approved", 6)
        vise.log("leonida_registry: registered " .. rec.kind .. " " .. rec.hash .. " at " .. venue.id .. " reg " .. tostring(rec.reg))
        go_screen(which, "receipt", {})
        return
    elseif op == "apply_customize" then
        local rec = if action.id ~= nil then find_owned_record(which, action.id) else nil
        local v = views[which]
        local draft = if v.screen == "customize" and v.nav ~= nil and v.nav.id == action.id then v.nav.draft else nil
        if rec == nil or rec.destroyed or draft == nil then
            go_screen(which, "main")
            return
        end
        CUSTOM.defaults(rec)
        draft.primary = math.clamp(math.floor(tonumber(draft.primary) or rec.paint_primary), 1, #CUSTOM.palette)
        draft.secondary = math.clamp(math.floor(tonumber(draft.secondary) or rec.paint_secondary), 1, #CUSTOM.palette)
        draft.preset_hash = math.floor(tonumber(draft.preset_hash) or 0)
        draft.power = math.clamp(math.floor(tonumber(draft.power) or 0), 0, #CUSTOM.power - 1)
        draft.speed = math.clamp(math.floor(tonumber(draft.speed) or 0), 0, #CUSTOM.speed - 1)
        draft.nitro = if (tonumber(draft.nitro) or 0) > 0 then 1 else 0
        if not CUSTOM.has_changes(rec, draft) then
            notices[which] = "No changes selected."
            rebuild_rows(which)
            return
        end
        local total = CUSTOM.total_cost(rec, draft)
        if total > 0 then
            local paid, err = charge_money(total)
            refresh_balances()
            if not paid then
                notices[which] = tostring(err or "Not enough money.")
                rebuild_rows(which)
                return
            end
        end
        local old = CUSTOM.draft_from(rec)
        local old_preset = rec.preset_hash
        rec.paint_primary = draft.primary
        rec.paint_secondary = draft.secondary
        rec.preset_hash = draft.preset_hash
        rec.power_lvl = draft.power
        rec.speed_lvl = draft.speed
        rec.nitro_lvl = draft.nitro
        mark_dirty()
        local preset_changed = rec.preset_hash ~= old_preset
        local handle = live_vehicles[rec.id]
        local live_ok = handle ~= nil and entity_exists(handle)
        if live_ok then
            CUSTOM.apply_live_changes(rec.id, handle, rec, preset_changed)
        else
            CUSTOM.pending[rec.id] = nil
        end
        local lines = {
            "Item: " .. rec.label,
            "Type: " .. kind_label(rec.kind),
            REG.label(rec.kind) .. ": " .. tostring(rec.reg or "-"),
        }
        if draft.primary ~= old.primary or draft.secondary ~= old.secondary then
            table.insert(
                lines,
                "Respray: "
                    .. CUSTOM.paint_text({ paint_primary = draft.primary, paint_secondary = draft.secondary })
            )
        end
        if preset_changed then
            local presets = if v.nav ~= nil and type(v.nav.presets) == "table" then v.nav.presets else {}
            table.insert(lines, "Body & livery: " .. CUSTOM.preset_label(presets, rec.preset_hash))
        end
        if draft.power ~= old.power then
            table.insert(lines, "Engine power: " .. CUSTOM.power[draft.power + 1].label)
        end
        if draft.speed ~= old.speed then
            table.insert(lines, "Top speed: " .. CUSTOM.speed[draft.speed + 1].label)
        end
        if draft.nitro ~= old.nitro then
            table.insert(lines, "Nitrous kit: " .. (if draft.nitro > 0 then "Installed" else "Removed"))
        end
        table.insert(lines, "Paid: " .. format_money(total))
        local footer = if live_ok then "Refit applied to your vehicle." else "Refit saved; it will be fitted on retrieval."
        if live_ok and preset_changed and rec.preset_hash == 0 then
            footer = "Factory body restored on next retrieval; paint and tuning applied now."
        end
        notices[which] = ""
        EXTRA.build_receipt(which, { title = "Customs receipt", lines = lines, footer = footer })
        EXTRA.notify(
            EXTRA.app_title(which),
            "Customs refit complete: " .. rec.label .. " (" .. tostring(rec.reg or "") .. ")."
        )
        EXTRA.try_phone_call(EXTRA.app_title(which), "Customs refit complete", 6)
        vise.log("leonida_registry: workshop refit " .. rec.id .. " paid " .. format_money(total))
        go_screen(which, "receipt", {})
        return
    elseif op == "move_home" then
        local rec = if action.id ~= nil then find_owned_record(which, action.id) else nil
        if rec == nil then
            go_screen(which, "main")
            return
        end
        if which == "yacht" then
            rebuild_rows(which)
            return
        end
        local venues = owned_venues(which)
        local idx = math.clamp(math.floor(tonumber(action.home_index) or 1), 1, math.max(1, #venues))
        local venue = venues[idx]
        if venue == nil then
            notices[which] = "No owned venue."
            rebuild_rows(which)
            return
        end
        if venue.id == rec.home then
            rebuild_rows(which)
            return
        end
        if which ~= "yacht" then
            local used = 0
            for _, item in ipairs(ledger.vehicles) do
                if item.id ~= rec.id and app_of_kind(item.kind) == which and item.home == venue.id then
                    used += 1
                end
            end
            if used >= SLOTS_PER_PROPERTY then
                notices[which] = venue.short .. " is full."
                rebuild_rows(which)
                return
            end
        end
        rec.home = venue.id
        mark_dirty()
        notices[which] = if which == "yacht"
            then "Anchorage: " .. venue.short .. "."
            else "Home base: " .. venue.short .. "."
        rebuild_rows(which)
        return
    elseif op == "retrieve" then
        if action.id ~= nil and which ~= "yacht" then
            start_retrieve(which, action.id)
        end
        return
    elseif op == "recover_vehicle" then
        local rec = if action.id ~= nil then find_owned_record(which, action.id) else nil
        if rec == nil or not rec.destroyed then
            go_screen(which, "main")
            return
        end
        local venue = venue_by_id(which, rec.home)
        local fee = EXTRA.recovery_fee(rec)
        local paid, err = charge_money(fee)
        refresh_balances()
        if not paid then
            notices[which] = tostring(err or "Recovery failed.")
            rebuild_rows(which)
            return
        end
        rec.destroyed = false
        mark_dirty()
        notices[which] = ""
        EXTRA.build_receipt(which, {
            title = "Recovery receipt",
            lines = {
                "Item: " .. rec.label,
                REG.label(rec.kind) .. ": " .. tostring(rec.reg),
                "Home: " .. (if venue ~= nil then venue.name else "Unknown"),
                "Recovery fee: " .. format_money(fee),
            },
            footer = "Recovered and returned to storage.",
        })
        EXTRA.notify(EXTRA.app_title(which), "Recovered " .. rec.label .. " (" .. tostring(rec.reg) .. ").")
        EXTRA.try_phone_call(EXTRA.app_title(which), "Recovery complete", 6)
        vise.log("leonida_registry: recovered " .. rec.id .. " for " .. format_money(fee))
        go_screen(which, "receipt", {})
        return
    elseif op == "sell_vehicle" then
        local rec = if action.id ~= nil then find_owned_record(which, action.id) else nil
        if rec == nil then
            go_screen(which, "main")
            return
        end
        if rec.destroyed then
            notices[which] = "Recover it before selling."
            rebuild_rows(which)
            return
        end
        local live = live_vehicles[rec.id]
        if live ~= nil and entity_exists(live) then
            local ped = get_player_ped()
            local current = get_player_vehicle(ped)
            if current ~= nil and current == live then
                notices[which] = "Exit the vehicle before selling."
                rebuild_rows(which)
                return
            end
        end
        local refund = math.floor((rec.price or 0) * 0.5)
        if live ~= nil and entity_exists(live) then
            delete_entity_handle(live)
            live_vehicles[rec.id] = nil
        end
        live_meta[rec.id] = nil
        local label = rec.label
        local reg = tostring(rec.reg or "-")
        local kind = rec.kind
        local home_venue = venue_by_id(which, rec.home)
        remove_record(rec.id)
        refund_money(refund)
        refresh_balances()
        mark_dirty()
        notices[which] = ""
        if which == "yacht" then
            mega_ipl_state.timer = 0.0
            EXTRA.build_receipt(which, {
                title = "Broker buyback",
                lines = {
                    "Vessel: " .. label,
                    "Type: " .. kind_label(kind),
                    REG.label(kind) .. ": " .. reg,
                    "Buyback: " .. format_money(refund),
                    "Mooring freed: " .. (if home_venue ~= nil then home_venue.short else "the fleet"),
                },
                footer = "The broker resold it before you left.",
            })
            EXTRA.notify(EXTRA.app_title(which), "Broker bought back " .. label .. " for " .. format_money(refund) .. ".")
            EXTRA.try_phone_call(EXTRA.app_title(which), "Buyback complete", 6)
        else
            EXTRA.build_receipt(which, {
                title = "Sale receipt",
                lines = {
                    "Item: " .. label,
                    "Type: " .. kind_label(kind),
                    REG.label(kind) .. ": " .. reg,
                    "Refund: " .. format_money(refund),
                    "Removed from: " .. (if home_venue ~= nil then home_venue.short else "registry"),
                },
                footer = "Sold for 50% of the purchase price.",
            })
            EXTRA.notify(EXTRA.app_title(which), "Sold " .. label .. " for " .. format_money(refund) .. ".")
            EXTRA.try_phone_call(EXTRA.app_title(which), "Sale completed", 6)
        end
        vise.log("leonida_registry: sold " .. rec.id)
        go_screen(which, "receipt", {})
        return
    end
end

-- ---------------------------------------------------------------------------
-- phone-kit bridge: pages call registry.* and get the current screen rows back
-- ---------------------------------------------------------------------------

local APP_BY_ID = {
    ["wing-it"] = "aero",
    ["berth-control"] = "marine",
    ["yachts-baby"] = "yacht",
}

local function detail_style(row, detail)
    if row.kind == "choice" or row.kind == "toggle" then
        return "accent"
    end
    if type(detail) == "string" and string.sub(detail, 1, 1) == "$" then
        return "price"
    end
    if detail == "Owned" or detail == "ON" or detail == "OFF" or detail == "Full" then
        return "accent"
    end
    return "plain"
end

local function web_url(path)
    if type(path) ~= "string" or path == "" then
        return nil
    end
    if string.sub(path, 1, 1) == "/" then
        return path
    end
    return "/" .. path
end

local function footer_keys()
    if pad_kind == "dualsense" or pad_kind == "dualshock" then
        return "X", "O"
    elseif pad_kind == "xbox" or pad_kind == "nintendo" or pad_kind == "generic" then
        return "A", "B"
    end
    return "ENTER", "BKSP"
end

serialize_view = function(which)
    local app = apps[which]
    local v = views[which]
    local rows_out = {}
    for _, row in ipairs(v.rows or {}) do
        local kind = row.kind
        if kind == "header" then
            table.insert(rows_out, { kind = "header", label = tostring(row.label or "") })
        elseif kind == "info" then
            local style = row.style or "info"
            if style == "balance" then
                local has = balances.bank ~= nil or balances.wallet ~= nil
                table.insert(rows_out, {
                    kind = "balance",
                    has_balance = has,
                    bank_text = format_money(balances.bank or 0),
                    wallet_text = format_money(balances.wallet or 0),
                })
            elseif style == "photo" then
                local specs_out = {}
                if type(row.specs) == "table" then
                    for _, line in ipairs(row.specs) do
                        table.insert(specs_out, tostring(line))
                    end
                end
                table.insert(rows_out, {
                    kind = "photo",
                    image = web_url(row.image),
                    tag = tostring(row.tag or ""),
                    spec_title = tostring(row.spec_title or ""),
                    specs = specs_out,
                })
            elseif style == "note" then
                table.insert(rows_out, { kind = "note", label = tostring(row.label or "") })
            else
                table.insert(rows_out, { kind = "info", label = tostring(row.label or "") })
            end
        elseif kind == "action" then
            local detail = tostring(row.detail or "")
            table.insert(rows_out, {
                kind = "action",
                label = tostring(row.label or ""),
                detail = detail,
                style = detail_style(row, detail),
                image = web_url(row.image),
            })
        elseif kind == "choice" then
            local choices = {}
            for _, c in ipairs(row.choices or {}) do
                table.insert(choices, tostring(c))
            end
            local idx = math.clamp(math.floor(tonumber(row.value) or 1), 1, math.max(1, #choices))
            table.insert(rows_out, {
                kind = "choice",
                label = tostring(row.label or ""),
                choices = choices,
                value = idx,
            })
        elseif kind == "toggle" then
            table.insert(rows_out, {
                kind = "action",
                label = tostring(row.label or ""),
                detail = if row.value == true then "ON" else "OFF",
                style = "accent",
            })
        end
    end
    local sel_key, back_key = footer_keys()
    return {
        app = app.id,
        which = which,
        screen = v.screen,
        rows = rows_out,
        select_key = sel_key,
        back_key = back_key,
    }
end

publish_view = function(which)
    local app = apps[which]
    if app == nil or not app.visible then
        return
    end
    if type(vise.events) == "table" and type(vise.events.emit) == "function" then
        pcall(vise.events.emit, "phone_kit.to_page", { name = "view", v = serialize_view(which) })
    end
end

local function current_rows(which)
    local v = views[which]
    if v.rows == nil or #v.rows == 0 then
        rebuild_rows(which)
    end
    return v.rows or {}
end

local function bridge_open(which)
    open_app(which)
    return { view = serialize_view(which), close = false }
end

local function bridge_state(which)
    if save_loaded then
        refresh_balances()
    end
    return { view = serialize_view(which), close = false }
end

local function bridge_activate(which, index)
    local rows = current_rows(which)
    local idx = math.floor(tonumber(index) or 0)
    local row = rows[idx]
    if row ~= nil then
        if row.kind == "choice" then
            local choices = row.choices or {}
            if #choices > 0 then
                local cur = math.clamp(math.floor(tonumber(row.value) or 1), 1, #choices)
                local next_idx = (cur % #choices) + 1
                row.value = next_idx
                if row.on_change ~= nil then
                    row.on_change(next_idx, row)
                end
            end
        elseif row.kind == "toggle" then
            row.value = not (row.value == true)
            if row.on_change ~= nil then
                row.on_change(row.value, row)
            end
        elseif row.on_select ~= nil then
            row.on_select(row)
        end
        process_pending_action()
    end
    if apps[which] ~= nil and apps[which].visible then
        rebuild_rows(which)
    end
    return { view = serialize_view(which), close = false }
end

local function bridge_change(which, index, step)
    local rows = current_rows(which)
    local idx = math.floor(tonumber(index) or 0)
    local row = rows[idx]
    if row ~= nil and row.kind == "choice" then
        local choices = row.choices or {}
        local n = #choices
        local delta = math.floor(tonumber(step) or 0)
        if n > 0 and delta ~= 0 then
            local cur = math.clamp(math.floor(tonumber(row.value) or 1), 1, n)
            local next_idx = ((cur - 1 + delta) % n) + 1
            if next_idx ~= cur then
                row.value = next_idx
                if row.on_change ~= nil then
                    row.on_change(next_idx, row)
                end
                process_pending_action()
            end
        end
    end
    if apps[which] ~= nil and apps[which].visible then
        rebuild_rows(which)
    end
    return { view = serialize_view(which), close = false }
end

local function bridge_back(which)
    handle_back(which)
    process_pending_action()
    if apps[which] == nil or not apps[which].visible then
        return { close = true }
    end
    return { view = serialize_view(which), close = false }
end

local pending_calls = {}

local function dispatch_call(c)
    local which = APP_BY_ID[c.app]
    if which == nil then
        return nil
    end
    local fn = c.fn
    local args = c.args or {}
    if fn == "registry.open" then
        return bridge_open(which)
    elseif fn == "registry.state" then
        if apps[which] ~= nil and not apps[which].visible then
            return bridge_open(which)
        end
        if save_loaded and views[which].dirty then
            views[which].dirty = false
            rebuild_rows(which)
        end
        return bridge_state(which)
    elseif fn == "registry.activate" then
        return bridge_activate(which, args[1])
    elseif fn == "registry.change" then
        return bridge_change(which, args[1], args[2])
    elseif fn == "registry.back" then
        return bridge_back(which)
    end
    return nil
end

local function drain_phone_calls()
    if #pending_calls == 0 then
        return
    end
    local batch = pending_calls
    pending_calls = {}
    for _, c in ipairs(batch) do
        local ok, res = pcall(dispatch_call, c)
        if res ~= nil then
            if not ok then
                res = tostring(res)
            end
            pcall(vise.events.emit, "phone_kit.reply", { id = c.id, ok = ok, v = res })
        end
    end
end

if type(vise.events) == "table" and type(vise.events.on) == "function" then
    vise.events.on("phone_kit.call", function(msg)
        if type(msg) ~= "table" or type(msg.fn) ~= "string" then
            return
        end
        if APP_BY_ID[msg.app] == nil then
            return
        end
        if string.sub(msg.fn, 1, 9) ~= "registry." then
            return
        end
        table.insert(pending_calls, {
            id = msg.id,
            app = msg.app,
            fn = msg.fn,
            args = if type(msg.args) == "table" then msg.args else {},
        })
    end)
end

-- Loads/unloads the real GTA VI superyacht map layers (IPLs) for owned yachts. Calypso and
-- Otaria are mission-held world layers that appear at their true moorings only while requested;
-- the Undaunted's mooring has no IPL (her yacht already floats at Bobcat Deep in free roam).
local function sync_yacht_map_layers(dt)
    local st = mega_ipl_state
    st.timer -= dt
    if st.timer > 0.0 then
        return
    end
    st.timer = 0.5
    if not vise.native.available() then
        return
    end
    local desired = {}
    if save_loaded then
        for _, rec in ipairs(ledger.vehicles) do
            if rec.kind == "yacht" then
                local venue = venue_by_id("yacht", rec.home)
                if venue ~= nil and venue.ipls ~= nil then
                    for _, name in ipairs(venue.ipls) do
                        desired[name] = true
                    end
                end
            end
        end
    end
    for name in pairs(st.requested) do
        if not desired[name] then
            pcall(vise.native.call, "STREAMING::REMOVE_IPL_HASH", "u64->", vise.mm3_64(name))
            st.requested[name] = nil
            vise.log("leonida_registry: unloaded yacht map layer " .. name)
        end
    end
    for name in pairs(desired) do
        if not st.requested[name] then
            local ok = pcall(vise.native.call, "STREAMING::REQUEST_IPL_HASH", "u64->", vise.mm3_64(name))
            if ok then
                st.requested[name] = true
                vise.log("leonida_registry: requested yacht map layer " .. name)
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Tick & HUD callbacks
-- ---------------------------------------------------------------------------

vise.on_tick(function(dt)
    local step = if type(dt) == "number" and dt > 0.0 and dt < 0.5 then dt else (1.0 / 60.0)

    if vise.native.available() then
        sync_timer -= step
        if sync_timer <= 0.0 then
            sync_timer = 0.5
            sync_save_state()
        end
        advance_spawn_job(step)
        CUSTOM.update_pending(step)
        update_preview_checks(step)
        update_airport_access(step)
        update_hangar_doors(step)
        VEHICLE_GUARD.update_prompts(step)
        VEHICLE_GUARD.update_fate(step)
        EXTRA.update_phone_call(step)
        sync_map_layer(step)
        sync_yacht_map_layers(step)

        current_vehicle_timer -= step
        if current_vehicle_timer <= 0.0 then
            current_vehicle_timer = 0.25
            current_info = read_current_vehicle_info()
        end
        tracker_check_timer -= step
        if tracker_check_timer <= 0.0 then
            tracker_check_timer = 1.0
            for rec_id, handle in pairs(live_vehicles) do
                if handle ~= nil and entity_exists(handle) then
                    local rec = nil
                    for _, item in ipairs(ledger.vehicles) do
                        if item.id == rec_id then
                            rec = item
                            break
                        end
                    end
                    strip_vehicle_tracker(handle, (if rec ~= nil then rec.label else tostring(rec_id)))
                    if rec ~= nil then
                        CUSTOM.apply_tuning(handle, rec)
                    end
                end
            end
            local ped_now = get_player_ped()
            local current_veh = get_player_vehicle(ped_now)
            if current_veh ~= nil and entity_exists(current_veh) then
                local okm, model32 = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u32", current_veh)
                if okm and type(model32) == "number" then
                    local m32 = tonumber(model32)
                    for _, rec in ipairs(ledger.vehicles) do
                        if hash_low32(rec.hash) == m32 then
                            strip_vehicle_tracker(current_veh, rec.label)
                            break
                        end
                    end
                end
            end
        end
        input_timer -= step
        if input_timer <= 0.0 then
            input_timer = 1.0
            if type(vise.input) == "table" and type(vise.input.pad_type) == "function" then
                local ok_pad, kind = pcall(vise.input.pad_type)
                if ok_pad and type(kind) == "string" then
                    pad_kind = kind
                end
            end
        end
        balance_timer -= step
        if balance_timer <= 0.0 then
            balance_timer = 2.0
            if refresh_balances() and active_app ~= nil and apps[active_app] ~= nil and apps[active_app].visible then
                local screen = views[active_app].screen
                if screen == "main" then
                    rebuild_rows(active_app)
                end
            end
        end
    end

    drain_phone_calls()
    flush_pending_save(step)
end)


vise.on_unload(function(reason)
    if active_app ~= nil and apps[active_app] ~= nil then
        apps[active_app].visible = false
    end
    active_app = nil
    if door_runtime.prompt ~= nil then
        pcall(door_runtime.prompt.remove, door_runtime.prompt)
        door_runtime.prompt = nil
        door_runtime.prompt_text = nil
    end
    VEHICLE_GUARD.remove_prompt()
    if EXTRA.call.id ~= nil and GameUI ~= nil and type(GameUI.phone) == "table" and type(GameUI.phone.call_end) == "function" then
        pcall(GameUI.phone.call_end, EXTRA.call.id)
        EXTRA.call.id = nil
    end
    if reason ~= "shutdown" then
        pcall(cleanup_map_layer)
    end
    for name in pairs(mega_ipl_state.requested) do
        if vise.native.available() then
            pcall(vise.native.call, "STREAMING::REMOVE_IPL_HASH", "u64->", vise.mm3_64(name))
        end
        mega_ipl_state.requested[name] = nil
    end
    if law_override_active and vise.native.available() then
        local ped = get_player_ped()
        if ped ~= nil then
            apply_airport_law_suppression(ped, false)
        end
    end
    law_override_active = false
    if spawn_job ~= nil and spawn_job.hash ~= nil then
        pcall(vise.native.call, "STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", spawn_job.hash)
    end
    spawn_job = nil
    if pending_save then
        local payload = encode_ledger()
        if save_mode == "save" and save_generation ~= nil and type(vise.gameui) == "table" and type(vise.gameui.save_set) == "function" then
            pcall(vise.gameui.save_set, SAVE_NAME, save_generation, payload)
        elseif save_mode == "storage" then
            pcall(vise.storage.set, "ledger", payload)
        end
    end
    if type(reason) == "string" then
        vise.log("leonida_registry: unloaded (" .. reason .. ")")
    end
end)

vise.log("leonida_registry: ready (Wing It + Berth Control via phone-kit)")
