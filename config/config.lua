Config = {}

-- -------------------------------------------------------------------------------------------
-- General
-- -------------------------------------------------------------------------------------------

-- Verbose console output (lib.print debug level) plus in-world debug draw for sound points
-- and effect emitters. Leave false on a live server.
Config.Debug = false

-- Language for every string this resource displays. Must match a file in locales/ --
-- 'fr' loads locales/fr.json. Only locales/en.json ships.
--
-- English is always loaded as the base and your file is merged over the top, so a partial
-- translation only falls back for the keys it does not define. Copy locales/en.json, rename
-- it, and translate as much as you want.
--
-- A missing or malformed file logs one warning at startup and falls back to 'en' rather
-- than breaking a feature.
--
-- Set to 'auto' to use ox_lib's own language instead: the `ox:locale` convar on the server,
-- and each player's ox_lib language setting on the client.
Config.Locale = 'en'

-- Framework detection.
--   'auto'       -> probe for qbx_core / ox_core / es_extended / qb-core, in that order
--   'esx'        -> force ESX (es_extended)
--   'qb'         -> force QBCore (qb-core)
--   'qbx'        -> force Qbox (qbx_core)
--   'ox'         -> force ox_core
--   'standalone' -> no framework; jobs/gangs always resolve empty, permissions fall back to
--                   ACE principals and identifier lists only
Config.Framework = 'auto'

-- -------------------------------------------------------------------------------------------
-- Access / input
-- -------------------------------------------------------------------------------------------

-- Keybind registered through lib.addKeybind. Players can rebind it in the FiveM key mapping
-- menu. Set to false to register no keybind at all (the command still works).
-- Valid names are FiveM key strings: 'F7', 'F6', 'INSERT', 'HOME', ...
Config.OpenKey = 'F7'

-- Chat command that opens the panel at the nearest location: /dj
-- Set to false to register no command.
Config.Command = 'dj'

-- When true every player must physically stand within Config.SessionRange of the location
-- anchor (or one of its sound points) to open and keep a session.
--
-- When false the presence requirement is lifted FOR ADMINISTRATORS AND CREATORS ONLY — anyone
-- matching Config.Permissions.adminAce / adminGroups / adminJobs or creatorAce — so they can
-- drive a booth from anywhere. Every other player is still measured against the booth, both when
-- they open a session and on every later request, because lifting it for everybody would put
-- every booth on the map under the remote control of every connected player.
--
-- Permissions are enforced either way; this setting only ever relaxes the distance test.
Config.RequirePresence = true

-- Metres. Server-side session watchdog closes a session when the player walks further than
-- this from the location. Also used by the client to auto-close the panel.
Config.SessionRange = 12.0

-- Seconds of no control input before the current DJ claim is released so someone else can
-- take over the booth. The session itself stays open; only the `state.dj` claim is dropped.
Config.DJIdleTimeout = 300

-- Milliseconds between authoritative `nexdev_djsystem:cl:tick` resync broadcasts per active
-- location. Lower = tighter sync, more network traffic. 30s is plenty because clients
-- extrapolate position locally from the last stamp.
Config.ResyncInterval = 30000

-- Seconds of drift between the locally extrapolated position and the authoritative position
-- before the client hard-seeks the audio element. Below this the client just lets it ride —
-- micro-seeking every tick is audible.
Config.MaxDriftSeconds = 1.5

-- -------------------------------------------------------------------------------------------
-- Interaction
-- -------------------------------------------------------------------------------------------

-- Use ox_target for booth interaction. When false (or when ox_target is not started) the
-- resource falls back to ox_lib points + lib.showTextUI prompts.
Config.UseTarget = true

-- ox_target icon (Font Awesome 6 free solid, without the `fa-` prefix, as ox_target expects).
Config.TargetIcon = 'fa-solid fa-compact-disc'

-- Metres. ox_target interaction distance for the booth entity / fallback box zone.
Config.TargetDistance = 2.0

-- -------------------------------------------------------------------------------------------
-- ox_inventory item integration (optional)
-- -------------------------------------------------------------------------------------------
Config.Item = {
    -- Master switch. When false no item is required and nothing is registered with
    -- ox_inventory, so the resource works on servers without it.
    enabled = false,

    -- Usable item that opens the panel for the nearest location.
    name = 'dj_controller',

    -- Consume the booth item when a portable booth is placed.
    consumeOnPlace = false,

    -- Item required to place a portable booth prop via the creator.
    boothItem = 'dj_booth',
}

-- -------------------------------------------------------------------------------------------
-- Presentation defaults
-- -------------------------------------------------------------------------------------------

-- Streamer mode hides track titles, thumbnails and URLs in the UI (DMCA-safe screenshots).
-- This is a per-player local preference; this value is only the initial default.
Config.StreamerModeDefault = false

-- -------------------------------------------------------------------------------------------
-- Audio
-- -------------------------------------------------------------------------------------------
-- Which engine actually plays the audio.
--
--   'auto'   -> use xsound when the resource is running, otherwise the built-in engine
--   'xsound' -> always use xsound (logs a warning and falls back if it is not running)
--   'nui'    -> always use the built-in engine
--
-- Both engines are driven by the same authoritative server state. Only the playback layer
-- changes; the queue, permissions, sync clock and every config value below behave identically.
Config.AudioBackend = 'auto'

Config.XSound = {
    -- Resource name to talk to. Change only if you renamed the resource.
    resource = 'xsound',

    -- true  -> xsound places the sound in the world and applies its own distance falloff.
    --          Real stereo positioning; the curve is xsound's, not Config.Audio.defaultFalloff.
    -- false -> the sound is played flat and this resource applies its own gain, so the three
    --          falloff curves, multi-sound-point "loudest wins" and per-location tuning behave
    --          exactly as they do on the built-in engine. No stereo panning.
    spatial = true,

    -- Milliseconds to wait for a track to actually start before giving up on seeking it to the
    -- server's play position. Streams that need buffering can take a moment.
    startTimeout = 10000,

    -- Beat-reactive lighting needs an energy signal. xsound does not expose one, so it is
    -- synthesised at this tempo while a track is playing. Set to 0 to leave the lights static.
    beatBpm = 120,
}

Config.Audio = {
    -- Distance attenuation curve used when a location does not specify one.
    --   'linear'      -> gain = 1 - d/range              (even, predictable)
    --   'quadratic'   -> gain = (1 - d/range)^2          (tight, club-like)
    --   'exponential' -> gain = e^(-4.5 * d/range)       (long soft tail, good outdoors)
    defaultFalloff = 'linear',

    -- Metres. Default audible radius for a sound point.
    defaultDistance = 30.0,

    -- 0..1. Default master volume for a location.
    defaultVolume = 0.5,

    -- Hard ceiling on any per-location distance. Guards against a compromised client or a
    -- careless admin turning a club into a server-wide broadcast.
    maxDistance = 120.0,

    -- Distances below this are treated as this value (avoids divide-by-zero maths).
    minDistance = 2.0,

    -- Gain multiplier applied while the listener is inside a vehicle with the windows up.
    vehicleMuffle = 0.4,

    -- Gain multiplier applied while listener and emitter share an interior.
    interiorBoost = 1.15,

    -- Milliseconds between positional volume recalculations on the client. 150ms is
    -- inaudible as stepping while staying cheap.
    updateInterval = 150,

    -- Milliseconds of gain ramp applied by the NUI audio engine on every volume change,
    -- so walking past a speaker fades instead of stepping.
    fadeMs = 250,
}

-- -------------------------------------------------------------------------------------------
-- Props
--
-- Model names below are stock GTA V / DLC props. Anything you add here must exist on the
-- client or lib.requestModel will time out and the booth simply will not spawn.
-- Blip sprite ids: https://docs.fivem.net/docs/game-references/blips/
-- -------------------------------------------------------------------------------------------

-- Selectable booth props offered by the in-game creator.
Config.BoothModels = {
    { model = 'ex_prop_ex_dj_01',            label = 'Nightclub DJ booth' },
    { model = 'ba_prop_battle_dj_deck_01a',  label = 'Battle deck (white)' },
    { model = 'ba_prop_battle_dj_deck_02a',  label = 'Battle deck (dark)' },
    { model = 'ba_prop_battle_dj_desk_01a',  label = 'Battle DJ desk' },
    { model = 'ba_prop_battle_club_screen_01a', label = 'Club LED screen' },
    { model = 'prop_dj_deck_01',             label = 'Classic turntable deck' },
    { model = 'ex_prop_ex_hifi_01',          label = 'Hi-fi stack' },
    { model = 'ex_prop_crate_closed_bc',     label = 'Shipping crate (improvised)' },
}

-- Selectable speaker props for sound points placed by the creator.
Config.SpeakerModels = {
    { model = 'prop_speaker_01',             label = 'PA speaker (small)' },
    { model = 'prop_speaker_05',             label = 'PA speaker (tall)' },
    { model = 'prop_speaker_07',             label = 'Monitor wedge' },
    { model = 'ba_prop_battle_speaker_01a',  label = 'Club speaker stack' },
    { model = 'ba_prop_battle_speaker_02a',  label = 'Club subwoofer' },
    { model = 'sf_prop_sf_speaker_l_01a',    label = 'Studio monitor (large)' },
    { model = 'ex_prop_ex_hifi_01',          label = 'Hi-fi stack' },
    { model = 'prop_boombox_01',             label = 'Boombox' },
}

-- -------------------------------------------------------------------------------------------
-- Effects engine limits
-- -------------------------------------------------------------------------------------------
Config.Effects = {
    -- Hard caps enforced by Validation.effects — a client asking for more is clamped, never
    -- rejected. Raising these costs client FPS, not server CPU.
    maxLights = 12,
    maxLasers = 16,

    -- Metres. Beyond this the client stops rendering a location's effects entirely.
    drawDistance = 60.0,

    -- Particle assets. `ptfxDict` is requested with lib.requestNamedPtfxAsset.
    ptfxDict = 'core',
    ptfxSmoke = 'exp_grd_bzgas_smoke',

    -- Sparks live in their own dictionary; the renderer requests both.
    ptfxSparksDict = 'scr_indep_fireworks',
    ptfxSparks = 'scr_indep_firework_sparkle',

    -- Allow lights/lasers to pulse with the audio energy value reported by the NUI analyser.
    -- Disable if you would rather effects run on a fixed clock (cheaper, fully deterministic).
    beatReactive = true,
}

-- -------------------------------------------------------------------------------------------
-- Permissions
--
-- These are the *global* permissions. Per-location permissions live on the location itself
-- (see config/locations.lua) and are additive: a global admin can always operate any booth.
-- -------------------------------------------------------------------------------------------
Config.Permissions = {
    -- ACE principal granting full control everywhere, including deleting locations.
    --   add_ace group.admin nexdev_djsystem.admin allow
    adminAce = 'nexdev_djsystem.admin',

    -- ACE principal granting access to the in-game location creator.
    --   add_ace group.admin nexdev_djsystem.creator allow
    creatorAce = 'nexdev_djsystem.creator',

    -- Framework groups treated as admin (ESX group / QB permission level).
    adminGroups = { 'admin', 'superadmin' },

    -- Framework jobs treated as admin, e.g. { 'police' }. Empty by default.
    adminJobs = {},
}

-- -------------------------------------------------------------------------------------------
-- Security
--
-- Everything here is enforced server-side. The client copy exists only so the UI can show
-- the same limits; it is never trusted.
-- -------------------------------------------------------------------------------------------
Config.Security = {
    -- Absolute cap on a submitted URL string, in bytes. 512 is far beyond any legitimate
    -- YouTube watch URL and keeps the hand-written parser cheap.
    maxUrlLength = 512,

    -- Maximum tracks held in one location's queue.
    maxQueue = 100,

    -- Maximum saved playlists per player.
    maxPlaylists = 25,

    -- Maximum tracks inside one playlist.
    maxPlaylistTracks = 100,

    -- Maximum DB-backed locations (config locations do not count toward this).
    maxLocations = 100,

    -- Maximum sound points on a single location.
    maxSoundPoints = 12,

    -- Maximum effect emitters on a single location.
    maxEffectPoints = 24,

    -- Character caps after sanitisation.
    maxTitle = 120,
    maxName = 48,

    -- Seconds. Tracks reporting a longer duration are rejected (3 hours). Stops someone
    -- parking an 11-hour stream on a booth and walking away.
    maxTrackDuration = 10800,

    -- Allow https direct media links (.mp3/.ogg/...). Set false to permit YouTube only.
    allowDirectLinks = true,

    -- Optional strict allowlist for *direct media* hosts. Leave empty to accept any public
    -- https host that passes the private/loopback/metadata checks in shared/sh_validation.lua.
    -- Populate it to lock playback down to your own CDN, e.g.
    --   allowedHosts = { 'cdn.myserver.com', 'files.myserver.com' },
    -- Entries match the host exactly or as a parent domain ('myserver.com' matches
    -- 'cdn.myserver.com'). YouTube hosts are always allowed and are not affected by this list.
    allowedHosts = {},

    -- Extra denylist applied on top of the built-in private/loopback/metadata rules. Same
    -- exact-or-parent-domain matching as allowedHosts. Applies to YouTube hosts too.
    blockedHosts = {
        'metadata.google.internal',
        'metadata.goog',
        'instance-data',
        '169.254.169.254',
    },

    -- Automatically ban at Config.Security.strikes.ban. Requires a ban adapter (txAdmin or a
    -- framework ban table) — sv_security.lua caps the escalation at a kick when none exists.
    autoBan = false,

    -- Print security events to the server console.
    logToConsole = true,

    -- Discord webhook for security + audit events. Set server-side only, in server.cfg:
    --   set nexdev_djsystem_webhook "https://discord.com/api/webhooks/..."
    -- `set` (not `setr`) is never replicated to clients. Empty disables webhook logging.

    -- Strike escalation.
    --
    -- The refusal is the security control; the strike is only for evidence of forgery. Refusing
    -- a request already stops it dead, so a strike — which escalates to a kick and then a ban —
    -- is reserved for traffic the shipped client CANNOT produce, whatever the player does and
    -- whatever the server does to them. There is exactly ONE such condition in this resource:
    --
    --   * a payload that does not fit its schema (weight 2), including the few structural
    --     checks in server/sv_main.lua a whitelist schema cannot express (a playlist id below
    --     1, a control value longer than any enum member, a location id that changed shape
    --     between validators).
    --
    -- Everything else is refused in SILENCE and costs the player nothing, because an honest
    -- client reaches all of it during ordinary play:
    --   * every rate limit, on every bucket — the buckets are shared with the player's own hands;
    --   * every permission refusal, including on the admin-only creator callbacks — permissions
    --     resolve through the LIVE job and group, so a demotion mid-wizard is the server changing
    --     its mind, not the player attacking it;
    --   * every proximity failure — client and server measure from two different copies of the
    --     ped position, half a second apart, so they disagree at the boundary under normal lag;
    --   * a request against a session the server tore down on its own;
    --   * a replayed or expired metadata token, and a metadata report from a listener who is not
    --     entitled to make one.
    --
    -- The interesting refusals still leave a warn-level line in the console, the webhook and
    -- nexdev_djsystem_logs, throttled to one per player per ten seconds, so an operator can see a
    -- pattern without anybody being punished for it.
    --
    -- If you ever see a normal player collecting strikes, treat it as a bug in this resource
    -- rather than tuning the numbers below.
    strikes = {
        warn = 3,           -- notify the player and log
        kick = 8,           -- drop the player
        ban = 15,           -- ban (only when autoBan and an adapter exist)
        decaySeconds = 60,  -- one strike is forgiven every N seconds of good behaviour
    },

    -- Token-bucket rate limits, per player per bucket.
    --   rate  = tokens refilled per second (sustained requests/second)
    --   burst = bucket size (how many can be spent back to back)
    --
    -- A request that cannot pay a token is dropped, and that is the whole of the consequence:
    -- no bucket charges a strike. Every one of them is driven by a hand on the interface or by
    -- the audio engine itself, so its ceiling has to sit above what an impatient but honest
    -- player produces, and reaching it is not evidence of an attack. `location` is the one
    -- bucket whose overflow is written to the log as well, because an operator wants to see a
    -- burst of creator saves — see RATE_LIMIT_TRACE in server/sv_security.lua.
    --
    -- Rule of thumb when tuning these: work out the busiest thing the interface does on its own
    -- (a slider drag, a mutation followed by a list refresh, a listener reporting metadata on
    -- every track change) and leave headroom above it. A limit a real player can hit is a bug
    -- report, not protection.
    rateLimits = {
        control    = { rate = 6,   burst = 12 }, -- play/pause/seek/volume/... incl. slider drags
        queueAdd   = { rate = 1,   burst = 5 },  -- adding a track (does URL parsing + an oembed fetch)
        queueOp    = { rate = 6,   burst = 12 }, -- remove/move/clear/playnow; a drag-reorder is one each
        effects    = { rate = 6,   burst = 12 }, -- lighting rig updates, also slider driven
        soundboard = { rate = 2,   burst = 4 },  -- one-shot SFX (Config.SoundboardCooldown binds first)
        playlist   = { rate = 2,   burst = 8 },  -- playlist CRUD (hits the database)
        session    = { rate = 2,   burst = 6 },  -- open/close session, incl. walking in and out of range
        meta       = { rate = 4,   burst = 10 }, -- the audio engine reporting duration/title per track
        location   = { rate = 1,   burst = 4 },  -- creator save/delete (admin only; the one that is traced)
        bootstrap  = { rate = 0.5, burst = 3 },  -- location list fetch, once per panel open
    },
}

-- -------------------------------------------------------------------------------------------
-- Interface
--
-- There is deliberately no in-game settings panel. Players cannot restyle, rescale, reposition
-- or recolour the interface — the look of your server is your decision, not theirs, and every
-- support ticket that starts "my menu is tiny and in the corner" comes from a scale slider.
--
-- The accent below is the ONE thing an owner sets, and it is the only knob here.
--
-- Everything the settings panel used to cover is now automatic:
--   scale      resolution-proportional. The page is zoomed by min(w/1920, h/1080), so the
--              interface is identical on 720p, 1440p, 4K and ultrawide with crisp text.
--   position   always centred.
--   blur       gone. Surfaces are solid, which looks better over a moving 3D scene and is
--              dramatically cheaper than blurring it every frame.
--   motion     one consistent animation vocabulary.
--
-- Streamer mode is NOT interface customisation and survives as a per-player toggle in the
-- console header: it blurs track names and links so a copyright-flagged title does not end up
-- on a stream.
-- -------------------------------------------------------------------------------------------
Config.UI = {
    -- Accent colour as a `#rrggbb` hex string.
    --
    -- Drives every accent surface in the interface: fills, actives, the equaliser, sliders,
    -- indicators and focus rings. The readable foreground on top of an accent fill (button
    -- text and icons) is computed from luminance at runtime, so a light accent gets black
    -- text and a dark one gets white — any colour stays legible.
    --
    -- Invalid values fall back to the built-in default rather than breaking the interface.
    accent = '#7c5cff',
}
