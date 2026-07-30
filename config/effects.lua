--[[
    nexdev_djsystem — config/effects.lua

    Lighting rig presets offered in the UI, plus the fallback rig used when a location does
    not define one of its own.

    Shape of an effects table (every field is validated and clamped server-side by
    Validation.effects, so a bad value here degrades gracefully instead of breaking):

        enabled  boolean            master switch for the whole rig
        lights   moving beam heads mounted at each effect point
          enabled    boolean
          mode       'rgb' cycles hue over time | 'static' holds `color` | 'strobe' hard on/off
          color      { r, g, b } 0-255, used by 'static' and as the strobe colour
          intensity  0..1  brightness multiplier
          range      0..50 metres of light throw
          speed      0..1  hue cycle / movement speed
          move       boolean  pan the beam
          beat       boolean  pulse with the audio energy analyser
          count      1..Config.Effects.maxLights  beams per emitter
        lasers   thin sweeping beams
          enabled, mode ('rgb'|'static'), color, intensity 0..1,
          length 0..60 metres, speed 0..1, sweep boolean, beat boolean,
          count 1..Config.Effects.maxLasers
        smoke    ground haze particles
          enabled, density 0..1, color { r, g, b }
        sparks   overhead sparkle bursts
          enabled, intensity 0..1
        strobe   full-screen white flash on the beat
          enabled, rate 0..1  (0 = slow pulse, 1 = seizure-fast; keep below 0.8 in public)

    Placement comes from the location, not from here: location.effectPoints holds
    { x, y, z, heading, type } entries and every enabled sub-system renders at the points
    whose `type` matches ('light', 'laser', 'smoke', 'spark', 'any').
]]

-- Fallback rig. Used when a location omits `effects` entirely, and as the base that
-- Validation.effects merges partial client updates onto.
Config.EffectDefaults = {
    enabled = true,
    lights = {
        enabled = true,
        mode = 'rgb',
        color = { r = 124, g = 92, b = 255 },
        intensity = 0.75,
        range = 18.0,
        speed = 0.45,
        move = true,
        beat = true,
        count = 6,
    },
    lasers = {
        enabled = true,
        mode = 'rgb',
        color = { r = 0, g = 255, b = 180 },
        intensity = 0.6,
        length = 24.0,
        speed = 0.5,
        sweep = true,
        beat = true,
        count = 8,
    },
    smoke = {
        enabled = false,
        density = 0.35,
        color = { r = 220, g = 220, b = 235 },
    },
    sparks = {
        enabled = false,
        intensity = 0.4,
    },
    strobe = {
        enabled = false,
        rate = 0.35,
    },
}

-- Ordered list shown in the effects tab. `key` must be unique and match
-- ^[a-z0-9_]+$ so it survives the schema validator.
Config.EffectPresets = {
    {
        key = 'classic_club',
        label = 'Classic club',
        description = 'Warm moving heads and a slow laser sweep. Safe default for any venue.',
        effects = {
            enabled = true,
            lights = {
                enabled = true, mode = 'rgb', color = { r = 180, g = 120, b = 255 },
                intensity = 0.7, range = 16.0, speed = 0.35, move = true, beat = true, count = 6,
            },
            lasers = {
                enabled = true, mode = 'rgb', color = { r = 90, g = 200, b = 255 },
                intensity = 0.5, length = 20.0, speed = 0.35, sweep = true, beat = false, count = 6,
            },
            smoke = { enabled = false, density = 0.25, color = { r = 225, g = 225, b = 235 } },
            sparks = { enabled = false, intensity = 0.3 },
            strobe = { enabled = false, rate = 0.25 },
        },
    },
    {
        key = 'rave',
        label = 'Rave',
        description = 'Everything on, fast hue cycling, hard beat reaction. Loud and bright.',
        effects = {
            enabled = true,
            lights = {
                enabled = true, mode = 'rgb', color = { r = 255, g = 40, b = 160 },
                intensity = 1.0, range = 24.0, speed = 0.9, move = true, beat = true, count = 10,
            },
            lasers = {
                enabled = true, mode = 'rgb', color = { r = 40, g = 255, b = 120 },
                intensity = 0.9, length = 40.0, speed = 0.85, sweep = true, beat = true, count = 14,
            },
            smoke = { enabled = true, density = 0.6, color = { r = 200, g = 210, b = 255 } },
            sparks = { enabled = true, intensity = 0.55 },
            strobe = { enabled = true, rate = 0.6 },
        },
    },
    {
        key = 'chill_lounge',
        label = 'Chill lounge',
        description = 'Static amber wash, no movement, no strobe. Good for bars and restaurants.',
        effects = {
            enabled = true,
            lights = {
                enabled = true, mode = 'static', color = { r = 255, g = 176, b = 96 },
                intensity = 0.4, range = 12.0, speed = 0.1, move = false, beat = false, count = 4,
            },
            lasers = {
                enabled = false, mode = 'static', color = { r = 255, g = 200, b = 140 },
                intensity = 0.25, length = 10.0, speed = 0.1, sweep = false, beat = false, count = 2,
            },
            smoke = { enabled = false, density = 0.15, color = { r = 235, g = 220, b = 200 } },
            sparks = { enabled = false, intensity = 0.15 },
            strobe = { enabled = false, rate = 0.1 },
        },
    },
    {
        key = 'festival',
        label = 'Festival',
        description = 'Wide throw and long lasers for outdoor stages. Heavy on draw distance.',
        effects = {
            enabled = true,
            lights = {
                enabled = true, mode = 'rgb', color = { r = 90, g = 140, b = 255 },
                intensity = 0.95, range = 45.0, speed = 0.55, move = true, beat = true, count = 12,
            },
            lasers = {
                enabled = true, mode = 'rgb', color = { r = 255, g = 255, b = 255 },
                intensity = 0.8, length = 60.0, speed = 0.45, sweep = true, beat = true, count = 16,
            },
            smoke = { enabled = true, density = 0.45, color = { r = 240, g = 240, b = 250 } },
            sparks = { enabled = true, intensity = 0.7 },
            strobe = { enabled = false, rate = 0.4 },
        },
    },
    {
        key = 'strobe_storm',
        label = 'Strobe storm',
        description = 'White strobe with hard beat sync and nothing else. Photosensitivity warning.',
        effects = {
            enabled = true,
            lights = {
                enabled = true, mode = 'strobe', color = { r = 255, g = 255, b = 255 },
                intensity = 1.0, range = 20.0, speed = 0.8, move = false, beat = true, count = 8,
            },
            lasers = {
                enabled = false, mode = 'static', color = { r = 255, g = 255, b = 255 },
                intensity = 0.5, length = 20.0, speed = 0.5, sweep = false, beat = true, count = 4,
            },
            smoke = { enabled = true, density = 0.7, color = { r = 255, g = 255, b = 255 } },
            sparks = { enabled = false, intensity = 0.2 },
            strobe = { enabled = true, rate = 0.75 },
        },
    },
    {
        key = 'smoke_and_lasers',
        label = 'Smoke and lasers',
        description = 'Dense haze so the beams read, with the wash lights pulled right back.',
        effects = {
            enabled = true,
            lights = {
                enabled = true, mode = 'static', color = { r = 40, g = 60, b = 120 },
                intensity = 0.25, range = 10.0, speed = 0.2, move = false, beat = false, count = 3,
            },
            lasers = {
                enabled = true, mode = 'rgb', color = { r = 0, g = 255, b = 200 },
                intensity = 1.0, length = 45.0, speed = 0.6, sweep = true, beat = true, count = 16,
            },
            smoke = { enabled = true, density = 0.85, color = { r = 210, g = 220, b = 235 } },
            sparks = { enabled = false, intensity = 0.2 },
            strobe = { enabled = false, rate = 0.2 },
        },
    },
    {
        key = 'blackout',
        label = 'Blackout',
        description = 'Rig fully off. Audio only — useful for talk sets and open-mic nights.',
        effects = {
            enabled = false,
            lights = {
                enabled = false, mode = 'static', color = { r = 255, g = 255, b = 255 },
                intensity = 0.0, range = 6.0, speed = 0.0, move = false, beat = false, count = 1,
            },
            lasers = {
                enabled = false, mode = 'static', color = { r = 255, g = 255, b = 255 },
                intensity = 0.0, length = 6.0, speed = 0.0, sweep = false, beat = false, count = 1,
            },
            smoke = { enabled = false, density = 0.0, color = { r = 255, g = 255, b = 255 } },
            sparks = { enabled = false, intensity = 0.0 },
            strobe = { enabled = false, rate = 0.0 },
        },
    },
    {
        key = 'neon_synth',
        label = 'Neon synth',
        description = 'Magenta and cyan hold with slow lazy movement. Retro synthwave look.',
        effects = {
            enabled = true,
            lights = {
                enabled = true, mode = 'static', color = { r = 255, g = 60, b = 200 },
                intensity = 0.65, range = 15.0, speed = 0.2, move = true, beat = false, count = 6,
            },
            lasers = {
                enabled = true, mode = 'static', color = { r = 60, g = 230, b = 255 },
                intensity = 0.7, length = 28.0, speed = 0.25, sweep = true, beat = false, count = 8,
            },
            smoke = { enabled = true, density = 0.4, color = { r = 255, g = 200, b = 245 } },
            sparks = { enabled = false, intensity = 0.25 },
            strobe = { enabled = false, rate = 0.15 },
        },
    },
}

-- Returns the preset entry for `key`, or nil. Used by the UI bridge and the creator.
function Config.GetEffectPreset(key)
    if type(key) ~= 'string' then return nil end
    for i = 1, #Config.EffectPresets do
        local preset = Config.EffectPresets[i]
        if preset.key == key then return preset end
    end
    return nil
end
