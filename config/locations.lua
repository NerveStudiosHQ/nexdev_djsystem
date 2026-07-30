--[[
    nexdev_djsystem — config/locations.lua

    Locations that ship with the resource. These are read-only at runtime (persistent = false):
    the in-game creator writes to the database instead, and DB locations with the same id
    override the config entry. Delete or comment out anything you do not want.

    ---------------------------------------------------------------------------------------
    LOCATION SHAPE
    ---------------------------------------------------------------------------------------
    id           ^[a-z0-9_-]{3,48}$ — unique, used as the sync key everywhere
    label        display name, <= 64 characters
    coords       vec3 interaction anchor, recorded at player-standing height
    heading      float, facing used by the booth prop and the creator preview
    booth        { model, offset (vec3 added to coords), heading (added to `heading`), spawn }
                 spawn = false keeps the interaction point but spawns no prop, for MLOs that
                 already contain a booth.
    soundPoints  1..Config.Security.maxSoundPoints entries of { coords, distance }.
                 A listener hears the loudest point they are inside. Empty falls back to
                 `coords` at `audio.distance`.
    audio        falloff  'linear' | 'quadratic' | 'exponential'
                 distance default audible radius in metres (per-point distance wins)
                 volume   0..1 starting master volume
                 maxVolume 0..1 ceiling a DJ can push the master to
                 vehicleMuffle 0..1 gain while the listener sits in a closed vehicle
                 indoorBoost   gain multiplier when listener and emitter share an interior
    permissions  mode 'open'       anyone may DJ
                      'job'        job (and optional minimum grade) from `jobs`
                      'gang'       gang (and optional minimum grade) from `gangs` (qb/qbx only)
                      'identifier' identifier present in `identifiers`
                      'ace'        ACE principal `ace`
                      'any'        any of the above that are populated; with none of them
                                   populated the booth is open to everybody
                      'mixed'      alias of 'any', identical behaviour
                 jobs        { ['jobname'] = minimumGrade }
                 gangs       { ['gangname'] = minimumGrade }  (qb/qbx only)
                 identifiers { 'license:abc...', 'discord:123...' }
                 ace         ACE object string
                 actions     required tier per action:
                                'open'  anyone in range
                                'dj'    passes the mode check above
                                'admin' Config.Permissions.adminAce / adminGroups only
                             keys: control, queue, effects, soundboard, playlists
    effects      full effects table — see config/effects.lua for the field documentation
    effectPoints 0..Config.Security.maxEffectPoints entries of
                 { x, y, z, heading, type } where type is
                 'light' | 'laser' | 'smoke' | 'spark' | 'any'
    soundboard   boolean, allow one-shot soundboard SFX at this location
    blip         { enabled, sprite, color, scale } — sprite/colour references:
                 https://docs.fivem.net/docs/game-references/blips/
    persistent   always false for config entries; true means the row came from the database
    ---------------------------------------------------------------------------------------
]]

Config.DefaultLocations = {

    -- =========================================================================================
    -- Vanilla Unicorn — Strawberry. Staff-only booth, tight linear falloff so the music stays
    -- inside the club.
    -- =========================================================================================
    {
        id = 'club_vanilla',
        label = 'Vanilla Unicorn',
        coords = vec3(113.98, -1288.36, 29.27),
        heading = 210.0,
        booth = {
            model = 'ex_prop_ex_dj_01',
            offset = vec3(0.0, 0.0, 0.0),
            heading = 0.0,
            spawn = true,
        },
        soundPoints = {
            { coords = vec3(113.98, -1288.36, 29.27), distance = 22.0 }, -- main stage
            { coords = vec3(127.24, -1284.35, 29.27), distance = 16.0 }, -- bar
            { coords = vec3(101.02, -1293.55, 29.27), distance = 14.0 }, -- side lounge
        },
        audio = {
            falloff = 'linear',
            distance = 22.0,
            volume = 0.45,
            maxVolume = 0.9,
            vehicleMuffle = 0.25,
            indoorBoost = 1.15,
        },
        permissions = {
            mode = 'job',
            jobs = { ['unicorn'] = 0, ['vanillaunicorn'] = 0 },
            gangs = {},
            identifiers = {},
            ace = 'nexdev_djsystem.club_vanilla',
            actions = {
                control = 'dj',
                queue = 'dj',
                effects = 'dj',
                soundboard = 'dj',
                playlists = 'dj',
            },
        },
        effects = {
            enabled = true,
            lights = {
                enabled = true, mode = 'rgb', color = { r = 255, g = 60, b = 140 },
                intensity = 0.7, range = 14.0, speed = 0.4, move = true, beat = true, count = 6,
            },
            lasers = {
                enabled = true, mode = 'rgb', color = { r = 255, g = 120, b = 200 },
                intensity = 0.5, length = 18.0, speed = 0.35, sweep = true, beat = false, count = 6,
            },
            smoke = { enabled = false, density = 0.25, color = { r = 235, g = 215, b = 230 } },
            sparks = { enabled = false, intensity = 0.25 },
            strobe = { enabled = false, rate = 0.2 },
        },
        effectPoints = {
            { x = 114.02, y = -1290.98, z = 31.60, heading = 210.0, type = 'light' },
            { x = 110.44, y = -1286.12, z = 31.60, heading = 250.0, type = 'light' },
            { x = 118.31, y = -1291.44, z = 31.60, heading = 170.0, type = 'light' },
            { x = 113.60, y = -1284.72, z = 31.90, heading = 30.0,  type = 'laser' },
            { x = 121.85, y = -1288.05, z = 31.90, heading = 300.0, type = 'laser' },
            { x = 113.98, y = -1288.36, z = 29.27, heading = 0.0,   type = 'smoke' },
        },
        soundboard = true,
        blip = { enabled = true, sprite = 136, color = 27, scale = 0.7 },
        persistent = false,
    },

    -- =========================================================================================
    -- Bahama Mamas West — Vespucci. Open to any player who can pass one of the populated
    -- permission checks; quadratic falloff gives a punchy dance floor that dies quickly at
    -- the doors.
    -- =========================================================================================
    {
        id = 'club_bahama',
        label = 'Bahama Mamas West',
        coords = vec3(-1388.42, -588.21, 30.32),
        heading = 125.0,
        booth = {
            model = 'ba_prop_battle_dj_deck_01a',
            offset = vec3(0.0, 0.0, 0.0),
            heading = 0.0,
            spawn = true,
        },
        soundPoints = {
            { coords = vec3(-1388.42, -588.21, 30.32), distance = 24.0 }, -- booth / floor
            { coords = vec3(-1394.86, -600.24, 30.32), distance = 15.0 }, -- lower bar
            { coords = vec3(-1379.94, -585.03, 30.32), distance = 13.0 }, -- upper deck
            { coords = vec3(-1400.11, -589.74, 30.32), distance = 12.0 }, -- back booths
        },
        audio = {
            falloff = 'quadratic',
            distance = 24.0,
            volume = 0.55,
            maxVolume = 1.0,
            vehicleMuffle = 0.3,
            indoorBoost = 1.2,
        },
        permissions = {
            mode = 'any',
            jobs = { ['bahama'] = 0, ['bartender'] = 2 },
            gangs = {},
            identifiers = {},
            ace = 'nexdev_djsystem.club_bahama',
            actions = {
                control = 'dj',
                queue = 'open',        -- anyone in the club may request a track
                effects = 'dj',
                soundboard = 'dj',
                playlists = 'dj',
            },
        },
        effects = {
            enabled = true,
            lights = {
                enabled = true, mode = 'rgb', color = { r = 90, g = 180, b = 255 },
                intensity = 0.85, range = 20.0, speed = 0.6, move = true, beat = true, count = 8,
            },
            lasers = {
                enabled = true, mode = 'rgb', color = { r = 0, g = 255, b = 190 },
                intensity = 0.75, length = 26.0, speed = 0.55, sweep = true, beat = true, count = 10,
            },
            smoke = { enabled = true, density = 0.4, color = { r = 215, g = 230, b = 245 } },
            sparks = { enabled = false, intensity = 0.3 },
            strobe = { enabled = true, rate = 0.35 },
        },
        effectPoints = {
            { x = -1388.42, y = -588.21, z = 33.10, heading = 125.0, type = 'light' },
            { x = -1392.77, y = -594.06, z = 33.10, heading = 145.0, type = 'light' },
            { x = -1383.05, y = -583.44, z = 33.10, heading = 100.0, type = 'light' },
            { x = -1396.20, y = -586.30, z = 33.10, heading = 215.0, type = 'light' },
            { x = -1390.61, y = -597.88, z = 33.40, heading = 40.0,  type = 'laser' },
            { x = -1381.72, y = -590.17, z = 33.40, heading = 220.0, type = 'laser' },
            { x = -1388.42, y = -588.21, z = 30.32, heading = 0.0,   type = 'smoke' },
        },
        soundboard = true,
        blip = { enabled = true, sprite = 136, color = 48, scale = 0.7 },
        persistent = false,
    },

    -- =========================================================================================
    -- The Nightclub — After Hours interior (Elysian Island / West Vinewood share one MLO).
    -- Locked behind an ACE principal so only trusted event staff can run it:
    --     add_ace group.eventteam nexdev_djsystem.club_nightclub allow
    -- Exponential falloff carries a long soft tail through the big room.
    -- =========================================================================================
    {
        id = 'club_nightclub',
        label = 'The Nightclub',
        coords = vec3(-1611.31, -3013.75, -78.01),
        heading = 88.0,
        booth = {
            model = 'ex_prop_ex_dj_01',
            offset = vec3(0.0, 0.0, 0.0),
            heading = 0.0,
            spawn = false, -- the MLO already contains a DJ booth; keep the interaction only
        },
        soundPoints = {
            { coords = vec3(-1607.42, -3015.06, -78.01), distance = 30.0 }, -- dance floor
            { coords = vec3(-1596.53, -3011.72, -78.01), distance = 18.0 }, -- main bar
            { coords = vec3(-1620.14, -3016.42, -78.01), distance = 16.0 }, -- vip booths
            { coords = vec3(-1591.24, -3021.53, -75.01), distance = 14.0 }, -- entrance ramp
        },
        audio = {
            falloff = 'exponential',
            distance = 30.0,
            volume = 0.6,
            maxVolume = 1.0,
            vehicleMuffle = 0.2,
            indoorBoost = 1.25,
        },
        permissions = {
            mode = 'ace',
            jobs = {},
            gangs = {},
            identifiers = {},
            ace = 'nexdev_djsystem.club_nightclub',
            actions = {
                control = 'dj',
                queue = 'dj',
                effects = 'dj',
                soundboard = 'dj',
                playlists = 'dj',
            },
        },
        effects = {
            enabled = true,
            lights = {
                enabled = true, mode = 'rgb', color = { r = 124, g = 92, b = 255 },
                intensity = 1.0, range = 28.0, speed = 0.7, move = true, beat = true, count = 12,
            },
            lasers = {
                enabled = true, mode = 'rgb', color = { r = 255, g = 255, b = 255 },
                intensity = 0.9, length = 40.0, speed = 0.65, sweep = true, beat = true, count = 16,
            },
            smoke = { enabled = true, density = 0.55, color = { r = 225, g = 225, b = 240 } },
            sparks = { enabled = true, intensity = 0.5 },
            strobe = { enabled = true, rate = 0.5 },
        },
        effectPoints = {
            { x = -1607.42, y = -3015.06, z = -74.20, heading = 88.0,  type = 'light' },
            { x = -1601.88, y = -3010.44, z = -74.20, heading = 120.0, type = 'light' },
            { x = -1613.06, y = -3019.81, z = -74.20, heading = 60.0,  type = 'light' },
            { x = -1600.35, y = -3020.62, z = -74.20, heading = 20.0,  type = 'light' },
            { x = -1614.77, y = -3009.18, z = -74.20, heading = 200.0, type = 'light' },
            { x = -1605.10, y = -3005.94, z = -73.60, heading = 180.0, type = 'laser' },
            { x = -1596.53, y = -3011.72, z = -73.60, heading = 250.0, type = 'laser' },
            { x = -1620.14, y = -3016.42, z = -73.60, heading = 340.0, type = 'laser' },
            { x = -1607.42, y = -3015.06, z = -78.01, heading = 0.0,   type = 'smoke' },
            { x = -1611.31, y = -3013.75, z = -76.40, heading = 88.0,  type = 'spark' },
        },
        soundboard = true,
        blip = { enabled = true, sprite = 136, color = 50, scale = 0.8 },
        persistent = false,
    },

    -- =========================================================================================
    -- Vespucci Beach festival stage — outdoors and open to everyone. Very large radius with a
    -- linear curve so the sound spreads evenly across the sand instead of dropping off a cliff.
    -- =========================================================================================
    {
        id = 'beach_festival',
        label = 'Vespucci Beach stage',
        coords = vec3(-1204.72, -1548.83, 4.38),
        heading = 305.0,
        booth = {
            model = 'ba_prop_battle_dj_desk_01a',
            offset = vec3(0.0, 0.0, 0.0),
            heading = 0.0,
            spawn = true,
        },
        soundPoints = {
            { coords = vec3(-1204.72, -1548.83, 4.38), distance = 55.0 }, -- stage
            { coords = vec3(-1231.44, -1532.07, 4.32), distance = 40.0 }, -- north sand
            { coords = vec3(-1180.16, -1567.95, 4.31), distance = 40.0 }, -- south sand
        },
        audio = {
            falloff = 'linear',
            distance = 55.0,
            volume = 0.5,
            maxVolume = 1.0,
            vehicleMuffle = 0.5,
            indoorBoost = 1.0,
        },
        permissions = {
            mode = 'open',
            jobs = {},
            gangs = {},
            identifiers = {},
            ace = 'nexdev_djsystem.beach_festival',
            actions = {
                control = 'dj',
                queue = 'open',
                effects = 'dj',
                soundboard = 'open',
                playlists = 'dj',
            },
        },
        effects = {
            enabled = true,
            lights = {
                enabled = true, mode = 'rgb', color = { r = 90, g = 140, b = 255 },
                intensity = 0.95, range = 45.0, speed = 0.5, move = true, beat = true, count = 10,
            },
            lasers = {
                enabled = true, mode = 'rgb', color = { r = 255, g = 255, b = 255 },
                intensity = 0.8, length = 60.0, speed = 0.4, sweep = true, beat = true, count = 14,
            },
            smoke = { enabled = true, density = 0.35, color = { r = 240, g = 240, b = 250 } },
            sparks = { enabled = true, intensity = 0.65 },
            strobe = { enabled = false, rate = 0.3 },
        },
        effectPoints = {
            { x = -1207.94, y = -1552.61, z = 9.20,  heading = 305.0, type = 'light' },
            { x = -1200.18, y = -1544.72, z = 9.20,  heading = 305.0, type = 'light' },
            { x = -1213.55, y = -1543.10, z = 9.20,  heading = 340.0, type = 'light' },
            { x = -1195.06, y = -1554.37, z = 9.20,  heading = 270.0, type = 'light' },
            { x = -1204.72, y = -1548.83, z = 11.40, heading = 305.0, type = 'laser' },
            { x = -1220.83, y = -1538.44, z = 10.10, heading = 320.0, type = 'laser' },
            { x = -1188.90, y = -1560.72, z = 10.10, heading = 290.0, type = 'laser' },
            { x = -1204.72, y = -1548.83, z = 4.38,  heading = 0.0,   type = 'smoke' },
            { x = -1209.61, y = -1551.02, z = 6.90,  heading = 305.0, type = 'spark' },
            { x = -1199.44, y = -1546.31, z = 6.90,  heading = 305.0, type = 'spark' },
        },
        soundboard = true,
        blip = { enabled = true, sprite = 306, color = 5, scale = 0.75 },
        persistent = false,
    },
}
