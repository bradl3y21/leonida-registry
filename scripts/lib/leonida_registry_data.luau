-- Static data for Leonida Registry (kept in scripts/lib to stay under the VISE Luau 256 KiB per-file limit).
return {
    airports = {
    {
        id = "wild_hog",
        name = "Wild Hog Airfield",
        short = "Wild Hog",
        price = 180000,
        x = -7241.5, y = 3421.1, z = 7.5, heading = 0.0, radius = 240.0, access_radius = 700.0,
    },
    {
        id = "seaplane_base",
        name = "J. F. Seaplane Base",
        short = "J.F. Seaplane",
        price = 220000,
        x = -1514.5, y = 4477.4, z = 22.0, heading = 0.0, radius = 220.0, access_radius = 600.0,
    },
    {
        id = "hj_edwards",
        name = "H J Edwards Airport",
        short = "H J Edwards",
        price = 300000,
        x = -5918.5, y = -2384.3, z = 2.7, heading = 0.0, radius = 280.0, access_radius = 800.0,
    },
    {
        id = "hangar_vice",
        name = "Hangar Services Vice",
        short = "Hangar Services",
        price = 400000,
        x = -1929.0, y = -348.5, z = 3.4, heading = 0.0, radius = 190.0, access_radius = 1000.0,
    },
    {
        id = "vcia",
        name = "Vice City International (VCIA)",
        short = "VCIA",
        price = 650000,
        -- Owned hangar = Autograph Aviation Hangar 2, the large green-door hangar on the
        -- west ramp (door leaves face the southwest apron; yellow helipad ring out front).
        x = -2493.35, y = -106.85, z = 4.5, heading = 2.866, radius = 120.0, access_radius = 1800.0,
        door_radius = 65.0,
        -- VCIA perimeter boom gates (the 5.15 m boom-arm world-door leaves model 0x42F0ADC2C85035DA,
        -- plus the north-hangar variant 0x3807750FB8B315AD; NOT the fence/pedestrian gates).
        -- They auto-open when the owner approaches.
        gates = {
            {
                name = "Hangar / Customs",
                x = -2394.0, y = -125.0,
                ids = { "0xE6E2F0A81B8EC6B7", "0x47A65C1A0FEEA420" }, -- vise-validate: ignore (world gate door ids)
            },
            {
                name = "North Hangar",
                x = -2776.0, y = -103.0,
                ids = { "0xC8A1D5EBE4D002AA", "0x4CE563EC72C8E4A4", "0xE89FD4358035BE1B" }, -- vise-validate: ignore (world gate door ids)
            },
            {
                name = "West",
                x = -3623.0, y = -104.0,
                ids = { "0x954CAB2CB74F5221", "0xFB08571AAB491484", "0x51B5AA7B50A1F700" }, -- vise-validate: ignore (world gate door ids)
            },
            {
                name = "Southwest",
                x = -3295.0, y = -1033.0,
                ids = { "0x248D52BA7D426F7F", "0x4EF638854082B003", "0xB40B577CB24BFCE2" }, -- vise-validate: ignore (world gate door ids)
            },
            {
                name = "South",
                x = -2665.0, y = -1351.0,
                ids = { "0x54616AA8337D4F33", "0x07D4540875AD1B3C", "0x0DD444811B7E7FBD" }, -- vise-validate: ignore (world gate door ids)
            },
            {
                name = "East",
                x = -1898.0, y = -1554.0,
                ids = { "0x70A0FC1E4C9A10B0", "0x1D1AC251D89ADF59", "0x7BD67B68C5F664F9", "0x86E42540870D276A" }, -- vise-validate: ignore (world gate door ids)
            },
        },
        helipad = true,
        building_blip = true,
        building_name = "Autograph Aviation Hangar 2",
        -- Stable 1.0.2.1 world-door ids for Hangar 2's two leaves. Using these avoids the
        -- expensive full door-registry walk (which stalls a frame for over a second in Luau)
        -- every time the player is near the hangar.
        known_doors = {
            {
                id = "0xF6DA479C8B82E752", -- vise-validate: ignore (world door id, not a native)
                model = "prop_am_door_hangar_04a_l",
                x = -2512.6,
                y = -101.4,
                z = 3.3,
                locked = true,
            },
            {
                id = "0x22E263DD3051D112", -- vise-validate: ignore (world door id, not a native)
                model = "prop_am_door_hangar_04a_r",
                x = -2474.1,
                y = -112.3,
                z = 3.3,
                locked = true,
            },
        },
    },
}
,
    marinas = {
    {
        id = "brians",
        name = "Brian's Marina",
        short = "Brian's",
        price = 120000,
        x = -2519.2, y = -5888.1, z = 3.7, heading = 0.0, radius = 200.0,
    },
    {
        id = "brooks",
        name = "Brooks Boatworks",
        short = "Brooks",
        price = 180000,
        x = -6561.4, y = 4276.1, z = 3.6, heading = 0.0, radius = 200.0,
    },
    {
        id = "cpt_omalley",
        name = "Cpt. O'Malley Marina",
        short = "Cpt. O'Malley",
        price = 220000,
        x = -2390.4, y = 3957.0, z = 23.5, heading = 0.0, radius = 220.0,
    },
    {
        id = "overkeel",
        name = "Overkeel Boatyard",
        short = "Overkeel",
        price = 220000,
        x = -1166.2, y = 7614.0, z = 4.0, heading = 0.0, radius = 200.0,
    },
    {
        id = "royal_bay",
        name = "Royal Bay Marina",
        short = "Royal Bay",
        price = 260000,
        x = -4582.9, y = -3290.2, z = 2.7, heading = 0.0, radius = 220.0,
    },
    {
        id = "marina_building",
        name = "Marina Building",
        short = "Marina Building",
        price = 280000,
        x = -4946.1, y = -3182.2, z = 3.7, heading = 0.0, radius = 220.0,
    },
    {
        id = "harrison",
        name = "Harrison Harbor",
        short = "Harrison Harbor",
        price = 320000,
        x = 1322.3, y = 301.0, z = 3.9, heading = 0.0, radius = 240.0,
    },
    {
        id = "vc_boat_storage",
        name = "V. C. Boat Storage",
        short = "V.C. Boat Storage",
        price = 350000,
        x = -1359.4, y = -193.9, z = 4.6, heading = 0.0, radius = 200.0,
    },
}
,
    -- Real static GTA VI superyachts: each keeps its authentic in-game mooring. Buying one
    -- activates its map layer (IPLs) so the actual game yacht is permanently present.
    yacht_anchorages = {
    {
        id = "starfish_roads",
        name = "Starfish Island Roads",
        short = "Starfish Roads",
        x = 1276.0, y = -15.0, z = 1.0, heading = 19.9, radius = 90.0,
        blurb = "Skyline views. Zero privacy.",
        ipls = { "raulshouseboat_02", "raulshouseboat_02_int" },
    },
    {
        id = "rialto_roads",
        name = "Rialto Roads",
        short = "Rialto Roads",
        x = 358.0, y = 1704.0, z = 1.0, heading = 0.0, radius = 90.0,
        blurb = "Party season never ends.",
        ipls = { "billionare_fun_calypso_yacht" },
    },
    {
        id = "bobcat_deep",
        name = "Bobcat Deep",
        short = "Bobcat Deep",
        x = -7506.1, y = -2416.3, z = 0.1, heading = 1.3, radius = 90.0,
        blurb = "Two kilometres west of nowhere.",
        ipls = {},
    },
}
,
    yacht_catalog = {
    {
        id = "m_calypso",
        label = "Calypso",
        kind = "yacht",
        hash = "0x42F3D2ADA8FDF7AC", -- sb_30_yacht_ambush_hd (Calypso-class 59 m superyacht) -- vise-validate: model-hash
        price = 120000000,
        photo = "calypso",
        home = "starfish_roads",
        yacht_class = "Calypso-class mega-yacht",
        length = "59 m",
        decks = "3 decks",
        crew = "Crew of 20",
        tagline = "The 59-metre answer to a question nobody asked.",
        blurb = "Three decks, a hired crowd and a mooring off Starfish Island.",
        amenity = "Sun deck, hottub, champagne cellar, discreet crew.",
    },
    {
        id = "m_otaria",
        label = "Otaria",
        kind = "yacht",
        hash = "0xEA4587E656726E27", -- vi_12b_am_e_boat_calypso_hd_cln (the OTARIA party superyacht) -- vise-validate: model-hash
        price = 165000000,
        photo = "otaria",
        home = "rialto_roads",
        yacht_class = "Rialto party mega-yacht",
        length = "59 m",
        decks = "3 decks",
        crew = "Crew of 24",
        tagline = "The party starts when you say so.",
        blurb = "Hired for one night. You bought the whole yacht instead.",
        amenity = "Nightclub deck, hottub, radar mast, guest list of 200.",
    },
    {
        id = "m_undaunted",
        label = "Undaunted",
        kind = "yacht",
        hash = "0x253F459366E7DC59", -- dibnah (the black-and-white cartel flybridge yacht) -- vise-validate: model-hash
        price = 48000000,
        photo = "undaunted",
        home = "bobcat_deep",
        yacht_class = "Abandoned cartel flybridge yacht",
        length = "25 m",
        decks = "2 decks",
        crew = "Crew of 0",
        tagline = "Salvage title. No questions asked.",
        blurb = "A black-and-white cartel yacht adrift off Bobcat Key.",
        amenity = "Flybridge, teak aft deck, three decks of bad decisions.",
    },
}
,
    slot_names = {
    [0x2c719ad] = "Alarm",
    [0x3bc4fb4] = "Transmission",
    [0x1324c9da] = "Engine",
    [0x13a1a102] = "CALIPER_REAR_ANGLE",
    [0x15c4ca9b] = "Wing_l",
    [0x18824e6b] = "Dirt",
    [0x1c9dd6fe] = "Truckbed",
    [0x216993ea] = "Interior",
    [0x22c10b34] = "Sticker",
    [0x278dd8a3] = "Fuel_tank",
    [0x32418394] = "Wing_r",
    [0x32b9a4e1] = "Doorcard",
    [0x3a25339a] = "Brakes",
    [0x3ba81545] = "Flag",
    [0x3be4d2cc] = "Rental",
    [0x3e34681f] = "Horn",
    [0x3f7f3587] = "Badges",
    [0x411ed897] = "Sfx",
    [0x473253ea] = "Drive",
    [0x473ddc0c] = "Splitter",
    [0x4f76bd87] = "Headlights",
    [0x5247aae2] = "TYRES_TREAD_STICKER",
    [0x5fbd8e4d] = "Rims",
    [0x659da09b] = "Bonnet",
    [0x661831ad] = "Snorkel",
    [0x6a3db192] = "Curbfeelers",
    [0x6ddf749b] = "Kits",
    [0x6e24e5b7] = "Radio",
    [0x7057084c] = "Bullbars",
    [0x731d1927] = "Skidplate",
    [0x74d5e091] = "Steering",
    [0x7570e9f7] = "Bodyshell",
    [0x75939b79] = "Wear",
    [0x80116e55] = "Exhaust",
    [0x805d8f10] = "Livery",
    [0x814a6407] = "BRAKEDISCS",
    [0x85be39be] = "Tyres",
    [0x87c4912b] = "Doors",
    [0x8c570222] = "Tracker",
    [0x8cb81681] = "Spoiler",
    [0x8d48fd33] = "Bumper_r",
    [0x8d608ff1] = "Towing",
    [0x93f5716c] = "Towhook",
    [0x971da1a1] = "Neons",
    [0x975ac445] = "Wheels",
    [0x9c0e774c] = "Weight",
    [0xa0e3ab7f] = "Skirts",
    [0xa49e0f7d] = "Plaques",
    [0xb55e9119] = "Boot",
    [0xba5dedee] = "Intakes",
    [0xbc96a7e5] = "Roof",
    [0xbf7dcc43] = "Windows",
    [0xd418625e] = "Chassis",
    [0xd9f8c9bf] = "Glass",
    [0xda2aa669] = "Induction",
    [0xdaf5042e] = "Utility",
    [0xe2f7859b] = "CALIPERS",
    [0xe646752c] = "Diffuser",
    [0xe6de018f] = "Suspension",
    [0xe7a4b1f5] = "Bumper_f",
    [0xe91087d1] = "Turret1",
    [0xec1ec086] = "CALIPER_FRONT_ANGLE",
    [0xee6777a4] = "Aerials",
    [0xef9f3dc2] = "Wings",
    [0xf225a922] = "Cargo",
    [0xf6a0ea1c] = "Aero",
    [0xf77d2a3e] = "Turret",
    [0xf7df3bd4] = "Grill",
    [0xf977af0d] = "Seats",
    [0xf9cd9857] = "Sprocket",
    [0xfb1f80ff] = "Handling",
}
,
    slot_pretty = {
    ["Wing_l"] = "Left wing",
    ["Wing_r"] = "Right wing",
    ["Bumper_f"] = "Front bumper",
    ["Bumper_r"] = "Rear bumper",
    ["CALIPER_REAR_ANGLE"] = "Rear caliper angle",
    ["CALIPER_FRONT_ANGLE"] = "Front caliper angle",
    ["BRAKEDISCS"] = "Brake discs",
    ["CALIPERS"] = "Calipers",
    ["TYRES_TREAD_STICKER"] = "Tyre tread sticker",
    ["Curbfeelers"] = "Curb feelers",
    ["Skidplate"] = "Skid plate",
    ["Towhook"] = "Tow hook",
    ["Bullbars"] = "Bull bars",
    ["Doorcard"] = "Door card",
    ["Grill"] = "Grille",
}
,
    calibrated_slots = {
    -- Marinas: deep-water berth slots (z = water height + 0.4), resolved automatically by the in-game scan.
    brians = {
        { x = -2616.2, y = -5847.9, z = 0.70 },
        { x = -2616.2, y = -5837.9, z = 0.70 },
        { x = -2626.2, y = -5847.9, z = 0.70 },
        { x = -2616.2, y = -5857.9, z = 0.70 },
    },
    brooks = {
        { x = -6561.4, y = 4276.1, z = 0.70 },
        { x = -6551.4, y = 4276.1, z = 0.70 },
        { x = -6561.4, y = 4286.1, z = 0.70 },
        { x = -6571.4, y = 4276.1, z = 0.70 },
    },
    cpt_omalley = {
        { x = -2390.4, y = 3957.0, z = 20.40 },
        { x = -2380.4, y = 3957.0, z = 20.40 },
        { x = -2390.4, y = 3967.0, z = 20.40 },
        { x = -2400.4, y = 3957.0, z = 20.40 },
    },
    overkeel = {
        { x = -1166.2, y = 7614.0, z = 0.70 },
        { x = -1156.2, y = 7614.0, z = 0.70 },
        { x = -1166.2, y = 7624.0, z = 0.70 },
        { x = -1176.2, y = 7614.0, z = 0.70 },
    },
    royal_bay = {
        { x = -4582.9, y = -3290.2, z = 0.70 },
        { x = -4572.9, y = -3290.2, z = 0.70 },
        { x = -4582.9, y = -3280.2, z = 0.70 },
        { x = -4592.9, y = -3290.2, z = 0.70 },
    },
    marina_building = {
        { x = -4946.1, y = -3182.2, z = 0.70 },
        { x = -4936.1, y = -3182.2, z = 0.70 },
        { x = -4946.1, y = -3172.2, z = 0.70 },
        { x = -4956.1, y = -3182.2, z = 0.70 },
    },
    harrison = {
        { x = 1322.3, y = 256.0, z = 0.70 },
        { x = 1312.3, y = 256.0, z = 0.70 },
        { x = 1322.3, y = 246.0, z = 0.70 },
        { x = 1332.3, y = 246.0, z = 0.70 },
    },
    vc_boat_storage = {
        { x = -1359.4, y = -193.9, z = 0.70 },
        { x = -1349.4, y = -193.9, z = 0.70 },
        { x = -1359.4, y = -183.9, z = 0.70 },
        { x = -1369.4, y = -193.9, z = 0.70 },
    },
    -- Airports: flat dry apron/runway slots (z = ground height), resolved automatically by the same scan.
    wild_hog = {
        { x = -7175.0, y = 3448.7, z = 6.27 },
        { x = -7150.0, y = 3448.7, z = 6.19 },
        { x = -7175.0, y = 3473.7, z = 6.03 },
        { x = -7200.0, y = 3448.7, z = 5.51 },
    },
    seaplane_base = {
        { x = -1514.5, y = 4345.4, z = 25.81 },
        { x = -1489.5, y = 4345.4, z = 25.97 },
        { x = -1514.5, y = 4370.4, z = 25.13 },
        { x = -1539.5, y = 4345.4, z = 25.23 },
    },
    hj_edwards = {
        { x = -5834.5, y = -2384.3, z = 1.18 },
        { x = -5809.5, y = -2384.3, z = 1.04 },
        { x = -5834.5, y = -2359.3, z = 1.05 },
        { x = -5859.5, y = -2384.3, z = 1.43 },
    },
    hangar_vice = {
        { x = -1952.0, y = -403.9, z = 2.44 },
        { x = -1927.0, y = -403.9, z = 2.44 },
        { x = -1952.0, y = -378.9, z = 2.44 },
        { x = -1977.0, y = -403.9, z = 2.28 },
    },
    -- VCIA = Autograph Aviation Hangar 2. Slot 1 is the yellow helipad ring directly
    -- in front of the doors; the remaining slots are open apron parking for fixed-wing aircraft.
    vcia = {
        { x = -2501.6, y = -136.2, z = 4.5 },
        { x = -2524.7, y = -129.7, z = 4.5 },
        { x = -2478.5, y = -142.7, z = 4.5 },
        { x = -2507.0, y = -155.4, z = 4.5 },
    },
}
,
    excluded_part_slots = {
    [0xFDB508CB] = true, -- PAINT1_COLOUR
    [0x96853611] = true, -- PAINT2_COLOUR
    [0x5A3D8325] = true, -- PAINT3_COLOUR
    [0x32A87BF6] = true, -- secondary/accent paint
    [0x805D8F10] = true, -- LIVERY (has its own browser)
    [0x8C570222] = true, -- TRACKER
}
,
    excluded_part_names = {
    ["Alarm"] = true,
    ["Aero"] = true,
    ["Bodyshell"] = true,
    ["Brakes"] = true,
    ["Cargo"] = true,
    ["Chassis"] = true,
    ["Dirt"] = true,
    ["Drive"] = true,
    ["Engine"] = true,
    ["Flag"] = true,
    ["Fuel_tank"] = true,
    ["Glass"] = true,
    ["Handling"] = true,
    ["Induction"] = true,
    ["Livery"] = true,
    ["Radio"] = true,
    ["Rental"] = true,
    ["Sfx"] = true,
    ["Sprocket"] = true,
    ["Suspension"] = true,
    ["Towing"] = true,
    ["Tracker"] = true,
    ["Transmission"] = true,
    ["Truckbed"] = true,
    ["Turret"] = true,
    ["Turret1"] = true,
    ["Utility"] = true,
    ["Wear"] = true,
    ["Weight"] = true,
}
,
}
