Effects = {}

local type, pairs, pcall, tostring = type, pairs, pcall, tostring
local msin, mcos, mfloor, mhuge = math.sin, math.cos, math.floor, math.huge

local SCAN_INTERVAL     = 300
local IDLE_WAIT         = 500
local FADE_BAND         = 0.75

local LIGHT_BUDGET      = 72
local LASER_BUDGET      = 64
local SHADOW_BUDGET     = 2
local SHADOW_DISTANCE   = 26.0

local LIGHT_PITCH       = -0.62
local LIGHT_PITCH_SWING = 0.24
local LIGHT_YAW_SWING   = 0.80
local LIGHT_FAN         = 1.92
local LASER_PITCH       = -0.20
local LASER_PITCH_SWING = 0.36
local LASER_YAW_SWING   = 1.20
local LASER_FAN         = 2.62

local LIGHT_HARDNESS    = 0.0
local LIGHT_RADIUS      = 11.0
local LIGHT_FALLOFF     = 8.0
local LASER_HARDNESS    = 0.0
local LASER_RADIUS      = 1.5
local LASER_FALLOFF     = 22.0
local LASER_CORE_OFFSET = 0.035

local LIGHT_STROBE_SLOW = 620
local LIGHT_STROBE_FAST = 60
local LIGHT_STROBE_DUTY = 0.45
local GLOBAL_STROBE_SLOW = 1200
local GLOBAL_STROBE_FAST = 90
local GLOBAL_STROBE_FLASH = 70

local ENERGY_HOLD       = 400
local ENERGY_DECAY      = 0.55
local ENERGY_STEP       = 120
local BEAT_FLOOR        = 0.35
local IDLE_PULSE_BASE   = 0.28
local IDLE_PULSE_SWING  = 0.22

local SMOKE_DISTANCE    = 45.0
local SPARK_DISTANCE    = 45.0
local SPARK_THRESHOLD   = 0.52
local SPARK_GAP_SLOW    = 260
local SPARK_GAP_FAST    = 110
local PTFX_TIMEOUT      = 10000
local PTFX_RETRY        = 20000

local ANCHOR_HEIGHT     = 2.6

local DEBUG_DISTANCE    = 30.0

local EFFECT_TYPES = { light = true, laser = true, smoke = true, spark = true, any = true }

local rigs = {}
local activeRigs = {}
local activeCount = 0

local liveEffects = {}
local suppressed = {}

local ptfxState = {}

local cachedLocations = nil
local moduleEnabled = true

local energyValue = 0.0
local energyStamp = 0
local energyDecayAt = 0

local lightFanCache = {}
local laserFanCache = {}
local SINGLE_FAN = { 0.0 }

local function finite(value)
    return type(value) == 'number' and value == value and value ~= mhuge and value ~= -mhuge
end

local function num(value, fallback)
    if finite(value) then return value end
    local coerced = tonumber(value)
    if finite(coerced) then return coerced end
    return fallback
end

local function clamp(value, lo, hi)
    if value < lo then return lo end
    if value > hi then return hi end
    return value
end

local function configEffect(key, fallback, lo, hi)
    local holder = Config and Config.Effects
    local value = num(holder and holder[key], fallback)
    if lo and value < lo then value = lo end
    if hi and value > hi then value = hi end
    return value
end

local function drawDistance()
    return configEffect('drawDistance', 60.0, 5.0, 250.0)
end

local function beatReactive()
    local holder = Config and Config.Effects
    if holder and holder.beatReactive == false then return false end
    return true
end

local function smokeDict()
    local holder = Config and Config.Effects
    local value = holder and holder.ptfxDict
    if type(value) == 'string' and #value > 0 and #value <= 64 then return value end
    return 'core'
end

local function smokeName()
    local holder = Config and Config.Effects
    local value = holder and holder.ptfxSmoke
    if type(value) == 'string' and #value > 0 and #value <= 64 then return value end
    return 'exp_grd_bzgas_smoke'
end

local function sparkDict()
    local holder = Config and Config.Effects
    local value = holder and holder.ptfxSparksDict
    if type(value) == 'string' and #value > 0 and #value <= 64 then return value end
    return 'scr_indep_fireworks'
end

local function sparkName()
    local holder = Config and Config.Effects
    local value = holder and holder.ptfxSparks
    if type(value) == 'string' and #value > 0 and #value <= 64 then return value end
    return 'scr_indep_firework_sparkle'
end

local function hueRgb(hue)
    hue = hue % 360
    if hue < 0 then hue = hue + 360 end

    local sector = hue * 0.0166666667
    local index = mfloor(sector)
    local f = sector - index
    local rising = mfloor(f * 255 + 0.5)
    local falling = 255 - rising

    if index == 0 then return 255, rising, 0 end
    if index == 1 then return falling, 255, 0 end
    if index == 2 then return 0, 255, rising end
    if index == 3 then return 0, falling, 255 end
    if index == 4 then return rising, 0, 255 end
    return 255, 0, falling
end

local function fanOffsets(cache, count, spread)
    local existing = cache[count]
    if existing then return existing end

    local out = {}
    if count <= 1 then
        out[1] = 0.0
    else
        local step = spread / (count - 1)
        local start = -spread * 0.5
        for i = 1, count do
            out[i] = start + step * (i - 1)
        end
    end

    cache[count] = out
    return out
end

local function ensurePtfx(dict)
    if type(dict) ~= 'string' or #dict == 0 then return false end

    if HasNamedPtfxAssetLoaded(dict) then
        local state = ptfxState[dict]
        if state then
            state.ready = true
            state.pending = false
        else
            ptfxState[dict] = { ready = true, pending = false, nextTry = 0 }
        end
        return true
    end

    local state = ptfxState[dict]
    if not state then
        state = { ready = false, pending = false, nextTry = 0 }
        ptfxState[dict] = state
    end

    state.ready = false
    if state.pending then return false end

    local now = GetGameTimer()
    if state.nextTry > now then return false end

    state.pending = true
    CreateThread(function()
        local ok = pcall(lib.requestNamedPtfxAsset, dict, PTFX_TIMEOUT)
        state.pending = false

        if ok and HasNamedPtfxAssetLoaded(dict) then
            state.ready = true
            state.nextTry = 0
        else
            state.ready = false
            state.nextTry = GetGameTimer() + PTFX_RETRY
            Utils.Debug('ptfx dictionary unavailable:', dict)
        end
    end)

    return false
end

local function releasePtfxAssets()
    for dict, state in pairs(ptfxState) do
        if state.ready and HasNamedPtfxAssetLoaded(dict) then
            RemoveNamedPtfxAsset(dict)
        end
        state.ready = false
        state.pending = false
        state.nextTry = 0
    end
end

local useParticleAsset = UseParticleFxAsset or UseParticleFxAssetNextCall

local function phaseFor(x, y, z, index)
    local seed = (x * 12.9898 + y * 78.233 + z * 37.719 + index * 4.517)
    return (seed % 6.2831853)
end

local function newPoint(x, y, z, heading, index)
    return {
        x = x,
        y = y,
        z = z,
        yaw = heading * 0.0174532925,
        yawDeg = heading,
        phase = phaseFor(x, y, z, index),
    }
end

local function buildPoints(rig, location)
    local lights, lasers, smoke, sparks, all = {}, {}, {}, {}, {}
    local lightCount, laserCount, smokeCount, sparkCount, allCount = 0, 0, 0, 0, 0

    local source = type(location) == 'table' and location.effectPoints or nil

    if type(source) == 'table' then
        local total = #source
        if total > 64 then total = 64 end

        for i = 1, total do
            local entry = source[i]
            if type(entry) == 'table' then
                local x = num(entry.x, nil)
                local y = num(entry.y, nil)
                local z = num(entry.z, nil)

                if x and y and z then
                    local kind = entry.type
                    if type(kind) ~= 'string' or not EFFECT_TYPES[kind] then kind = 'light' end

                    local point = newPoint(x, y, z, num(entry.heading, 0.0), i)

                    allCount = allCount + 1
                    all[allCount] = point

                    if kind == 'light' or kind == 'any' then
                        lightCount = lightCount + 1
                        lights[lightCount] = point
                    end
                    if kind == 'laser' or kind == 'any' then
                        laserCount = laserCount + 1
                        lasers[laserCount] = point
                    end
                    if kind == 'smoke' or kind == 'any' then
                        smokeCount = smokeCount + 1
                        smoke[smokeCount] = point
                    end
                    if kind == 'spark' or kind == 'any' then
                        sparkCount = sparkCount + 1
                        sparks[sparkCount] = point
                    end
                end
            end
        end
    end

    if allCount == 0 and type(location) == 'table' and type(location.coords) == 'table' then
        local x = num(location.coords.x, nil)
        local y = num(location.coords.y, nil)
        local z = num(location.coords.z, nil)

        if x and y and z then
            local heading = num(location.heading, 0.0)
            local overhead = newPoint(x, y, z + ANCHOR_HEIGHT, heading, 1)
            local ground = newPoint(x, y, z, heading, 2)

            lights[1], lightCount = overhead, 1
            lasers[1], laserCount = overhead, 1
            smoke[1], smokeCount = ground, 1
            sparks[1], sparkCount = overhead, 1
            all[1], all[2], allCount = overhead, ground, 2
        end
    end

    rig.lightPts, rig.lightN = lights, lightCount
    rig.laserPts, rig.laserN = lasers, laserCount
    rig.smokePts, rig.smokeN = smoke, smokeCount
    rig.sparkPts, rig.sparkN = sparks, sparkCount
    rig.allPts, rig.allN = all, allCount
end

local function applyEffects(rig, effects)
    rig.effects = effects
    rig.on = effects.enabled == true

    local lights = effects.lights
    rig.lOn = lights.enabled == true
    rig.lMode = lights.mode
    rig.lR, rig.lG, rig.lB = lights.color.r, lights.color.g, lights.color.b
    rig.lInt = lights.intensity
    rig.lRange = lights.range
    rig.lMove = lights.move == true
    rig.lBeat = lights.beat == true
    rig.lCount = lights.count
    rig.lSweep = 0.35 + lights.speed * 2.55
    rig.lHue = 12.0 + lights.speed * 168.0
    rig.lFan = fanOffsets(lightFanCache, lights.count, LIGHT_FAN)
    rig.lPeriod = mfloor(LIGHT_STROBE_SLOW - (LIGHT_STROBE_SLOW - LIGHT_STROBE_FAST) * lights.speed)
    if rig.lPeriod < LIGHT_STROBE_FAST then rig.lPeriod = LIGHT_STROBE_FAST end
    rig.lOnMs = rig.lPeriod * LIGHT_STROBE_DUTY

    local lasers = effects.lasers
    rig.zOn = lasers.enabled == true
    rig.zMode = lasers.mode
    rig.zR, rig.zG, rig.zB = lasers.color.r, lasers.color.g, lasers.color.b
    rig.zInt = lasers.intensity
    rig.zLen = lasers.length
    rig.zSweep = lasers.sweep == true
    rig.zBeat = lasers.beat == true
    rig.zCount = lasers.count
    rig.zSpeed = 0.30 + lasers.speed * 2.20
    rig.zHue = 18.0 + lasers.speed * 202.0
    rig.zFan = fanOffsets(laserFanCache, lasers.count, LASER_FAN)

    local smoke = effects.smoke
    rig.smOn = smoke.enabled == true
    rig.smDensity = smoke.density
    rig.smR, rig.smG, rig.smB = smoke.color.r, smoke.color.g, smoke.color.b

    local sparks = effects.sparks
    rig.spOn = sparks.enabled == true
    rig.spInt = sparks.intensity
    rig.spGap = mfloor(SPARK_GAP_SLOW - (SPARK_GAP_SLOW - SPARK_GAP_FAST) * sparks.intensity)

    local strobe = effects.strobe
    rig.stOn = strobe.enabled == true
    rig.stRate = strobe.rate
    rig.stPeriod = mfloor(GLOBAL_STROBE_SLOW - (GLOBAL_STROBE_SLOW - GLOBAL_STROBE_FAST) * strobe.rate)
    if rig.stPeriod < GLOBAL_STROBE_FAST then rig.stPeriod = GLOBAL_STROBE_FAST end
    rig.stFlash = rig.stPeriod * 0.35
    if rig.stFlash > GLOBAL_STROBE_FLASH then rig.stFlash = GLOBAL_STROBE_FLASH end
end

local function resolveEffects(locationId, location)
    local live = liveEffects[locationId]
    if live then return live end

    local source = type(location) == 'table' and location.effects or nil
    local ok, clean = Validation.effects(source)
    if ok then return clean end

    local fallbackOk, fallback = Validation.effects(Config and Config.EffectDefaults or {})
    if fallbackOk then return fallback end

    return nil
end

local function stopSmoke(rig)
    local handles = rig.smokeHandles
    if not handles then return end

    for i = 1, rig.smokeHandleCount do
        local handle = handles[i]
        if handle and handle ~= 0 then
            if DoesParticleFxLoopedExist(handle) then
                StopParticleFxLooped(handle, false)
                if DoesParticleFxLoopedExist(handle) then
                    RemoveParticleFx(handle, false)
                end
            end
        end
        handles[i] = nil
    end

    rig.smokeHandleCount = 0
    rig.smokeLive = false
end

local function startSmoke(rig)
    local dict, name = smokeDict(), smokeName()
    if not ensurePtfx(dict) then return end
    if type(useParticleAsset) ~= 'function' then return end

    local handles = rig.smokeHandles
    if not handles then
        handles = {}
        rig.smokeHandles = handles
    end

    local scale = 0.7 + rig.smDensity * 2.3
    local alpha = 0.25 + rig.smDensity * 0.55
    local r, g, b = rig.smR / 255.0, rig.smG / 255.0, rig.smB / 255.0
    local count = 0

    for i = 1, rig.smokeN do
        local point = rig.smokePts[i]
        useParticleAsset(dict)
        local handle = StartParticleFxLoopedAtCoord(name, point.x, point.y, point.z,
            0.0, 0.0, point.yawDeg, scale, false, false, false, false)

        if handle and handle ~= 0 then
            count = count + 1
            handles[count] = handle
            SetParticleFxLoopedColour(handle, r, g, b, false)
            SetParticleFxLoopedAlpha(handle, alpha)
        end
    end

    rig.smokeHandleCount = count
    rig.smokeLive = count > 0
    rig.smokeAppliedDensity = rig.smDensity
    rig.smokeAppliedR, rig.smokeAppliedG, rig.smokeAppliedB = rig.smR, rig.smG, rig.smB
end

local function retintSmoke(rig)
    if not rig.smokeLive then return end
    if rig.smokeAppliedDensity == rig.smDensity
        and rig.smokeAppliedR == rig.smR
        and rig.smokeAppliedG == rig.smG
        and rig.smokeAppliedB == rig.smB then
        return
    end

    local scale = 0.7 + rig.smDensity * 2.3
    local alpha = 0.25 + rig.smDensity * 0.55
    local r, g, b = rig.smR / 255.0, rig.smG / 255.0, rig.smB / 255.0

    for i = 1, rig.smokeHandleCount do
        local handle = rig.smokeHandles[i]
        if handle and handle ~= 0 and DoesParticleFxLoopedExist(handle) then
            SetParticleFxLoopedColour(handle, r, g, b, false)
            SetParticleFxLoopedAlpha(handle, alpha)
            SetParticleFxLoopedScale(handle, scale)
        end
    end

    rig.smokeAppliedDensity = rig.smDensity
    rig.smokeAppliedR, rig.smokeAppliedG, rig.smokeAppliedB = rig.smR, rig.smG, rig.smB
end

local function reconcileSmoke(rig)
    local want = moduleEnabled
        and rig.on and rig.smOn and rig.smokeN > 0
        and rig.distance <= SMOKE_DISTANCE
        and not suppressed[rig.id]

    if want then
        if rig.smokeLive then
            retintSmoke(rig)
        else
            startSmoke(rig)
        end
    elseif rig.smokeLive then
        stopSmoke(rig)
    end
end

local function destroyRig(rig)
    if not rig then return end
    stopSmoke(rig)
    rigs[rig.id] = nil
end

local function syncLocations(locations)
    local seen = {}

    if type(locations) == 'table' then
        local total = #locations
        if total > 512 then total = 512 end

        for i = 1, total do
            local location = locations[i]
            if type(location) == 'table' and type(location.id) == 'string' then
                local id = location.id
                seen[id] = true

                local rig = rigs[id]
                if not rig then
                    rig = {
                        id = id,
                        distance = mhuge,
                        fade = 0.0,
                        playing = false,
                        smokeHandles = {},
                        smokeHandleCount = 0,
                        smokeLive = false,
                        sparkIndex = 0,
                        lastSpark = 0,
                    }
                    rigs[id] = rig
                end

                rig.location = location
                buildPoints(rig, location)

                local effects = resolveEffects(id, location)
                if effects then applyEffects(rig, effects) end
            end
        end
    end

    for id, rig in pairs(rigs) do
        if not seen[id] then destroyRig(rig) end
    end
end

function Effects.SetEnergy(value)
    local ok, clean = Validation.number(value, 0.0, 1.0)
    if not ok then return end

    energyValue = clean
    energyStamp = GetGameTimer()
end

function Effects.GetEnergy()
    return energyValue
end

local function decayEnergy(now)
    if energyValue <= 0.0 then return end
    if now < energyDecayAt then return end

    energyDecayAt = now + ENERGY_STEP

    if energyStamp ~= 0 and (now - energyStamp) <= ENERGY_HOLD then return end

    energyValue = energyValue * ENERGY_DECAY
    if energyValue < 0.01 then energyValue = 0.0 end
end

local function playerPosition()
    local ped = (cache and cache.ped) or PlayerPedId()
    if not ped or ped == 0 or not DoesEntityExist(ped) then
        ped = PlayerPedId()
        if not ped or ped == 0 or not DoesEntityExist(ped) then return nil end
    end
    return GetEntityCoords(ped)
end

local function isPlaying(locationId)
    if type(DJ) ~= 'table' or type(DJ.IsPlaying) ~= 'function' then return false end
    local ok, result = pcall(DJ.IsPlaying, locationId)
    return ok and result == true
end

local function reconcile(now)
    local locations = (type(DJ) == 'table' and DJ.locations) or nil
    if locations ~= cachedLocations then
        cachedLocations = locations
        syncLocations(locations)
    end

    activeCount = 0

    local coords = playerPosition()
    if not coords then
        for _, rig in pairs(rigs) do
            rig.distance = mhuge
            rig.fade = 0.0
            if rig.smokeLive then stopSmoke(rig) end
        end
        return
    end

    local px, py, pz = coords.x, coords.y, coords.z
    local maxDistance = drawDistance()
    local fadeStart = maxDistance * FADE_BAND
    local fadeSpan = maxDistance - fadeStart
    if fadeSpan < 0.01 then fadeSpan = 0.01 end

    for _, rig in pairs(rigs) do
        local best = mhuge

        for i = 1, rig.allN do
            local point = rig.allPts[i]
            local dx = point.x - px
            local dy = point.y - py
            local dz = point.z - pz
            local squared = dx * dx + dy * dy + dz * dz
            if squared < best then best = squared end
        end

        rig.distance = best < mhuge and (best ^ 0.5) or mhuge

        if rig.distance <= fadeStart then
            rig.fade = 1.0
        elseif rig.distance >= maxDistance then
            rig.fade = 0.0
        else
            rig.fade = 1.0 - (rig.distance - fadeStart) / fadeSpan
        end

        rig.playing = rig.fade > 0.0 and isPlaying(rig.id) or false

        reconcileSmoke(rig)

        local drawable = moduleEnabled
            and rig.on
            and rig.fade > 0.0
            and not suppressed[rig.id]
            and ((rig.lOn and rig.lightN > 0)
                or (rig.zOn and rig.laserN > 0)
                or (rig.stOn and rig.lightN > 0)
                or (rig.spOn and rig.sparkN > 0))

        if drawable then
            activeCount = activeCount + 1
            activeRigs[activeCount] = rig
        end
    end

    for i = activeCount + 1, #activeRigs do
        activeRigs[i] = nil
    end
end

local function debugText(x, y, z, text)
    local onScreen, sx, sy = World3dToScreen2d(x, y, z)
    if not onScreen then return end

    SetTextScale(0.28, 0.28)
    SetTextFont(4)
    SetTextColour(240, 240, 255, 190)
    SetTextCentre(true)
    SetTextEntry('STRING')
    AddTextComponentSubstringPlayerName(text)
    DrawText(sx, sy)
end

local function drawDebug(rig)
    if rig.distance > DEBUG_DISTANCE then return end

    for i = 1, rig.allN do
        local point = rig.allPts[i]
        DrawMarker(28, point.x, point.y, point.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
            0.14, 0.14, 0.14, 120, 220, 255, 90, false, false, 2, false, nil, nil, false)
        debugText(point.x, point.y, point.z + 0.28, rig.id)
    end
end

local function throwSpark(rig, now, energy)
    if rig.sparkN == 0 then return end
    if rig.distance > SPARK_DISTANCE then return end
    if energy < SPARK_THRESHOLD then return end
    if (now - rig.lastSpark) < rig.spGap then return end

    local dict, name = sparkDict(), sparkName()
    if not ensurePtfx(dict) then return end
    if type(useParticleAsset) ~= 'function' then return end

    rig.lastSpark = now
    rig.sparkIndex = (rig.sparkIndex % rig.sparkN) + 1

    local point = rig.sparkPts[rig.sparkIndex]
    local scale = 0.4 + rig.spInt * 1.4

    useParticleAsset(dict)
    SetParticleFxNonLoopedColour(rig.lR / 255.0, rig.lG / 255.0, rig.lB / 255.0)
    SetParticleFxNonLoopedAlpha(0.55 + rig.spInt * 0.45)
    StartParticleFxNonLoopedAtCoord(name, point.x, point.y, point.z,
        0.0, 0.0, point.yawDeg, scale, false, false, false)
end

local function drawRig(rig, now, t, lightBudget, laserBudget, shadowBudget)
    local fade = rig.fade

    local energy
    if rig.playing and beatReactive() then
        energy = energyValue
    else
        energy = IDLE_PULSE_BASE + IDLE_PULSE_SWING * (0.5 + 0.5 * msin(t * 1.35))
    end

    local flash = false
    if rig.stOn and rig.lightN > 0 then
        flash = (now % rig.stPeriod) < rig.stFlash
    end

    local drawLights = rig.lOn and rig.lightN > 0
    local strobeGate = true

    if drawLights and rig.lMode == 'strobe' then
        strobeGate = (now % rig.lPeriod) < rig.lOnMs
    end

    if (drawLights and strobeGate) or flash then
        local beat = rig.lBeat and (BEAT_FLOOR + (1.0 - BEAT_FLOOR) * energy) or 1.0
        local intensity = drawLights and rig.lInt or 0.9
        local brightness = (1.0 + 9.0 * intensity) * beat * fade
        if flash then brightness = (6.0 + 8.0 * intensity) * fade end

        local range = drawLights and rig.lRange or 16.0
        local rgbMode = drawLights and rig.lMode == 'rgb'
        local hueBase = t * rig.lHue
        local move = drawLights and rig.lMove
        local sweep = rig.lSweep
        local count = drawLights and rig.lCount or 1
        local fan = drawLights and rig.lFan or SINGLE_FAN
        local shadowNear = rig.distance <= SHADOW_DISTANCE

        for p = 1, rig.lightN do
            if lightBudget <= 0 then break end

            local point = rig.lightPts[p]
            local px, py, pz = point.x, point.y, point.z
            local base = point.yaw
            local phase = point.phase

            for i = 1, count do
                if lightBudget <= 0 then break end
                lightBudget = lightBudget - 1

                local yaw = base + fan[i]
                local pitch = LIGHT_PITCH

                if move then
                    yaw = yaw + msin(t * sweep + phase + i * 0.9) * LIGHT_YAW_SWING
                    pitch = pitch + mcos(t * sweep * 0.63 + phase + i * 0.5) * LIGHT_PITCH_SWING
                end

                local cp = mcos(pitch)
                local dx = -msin(yaw) * cp
                local dy = mcos(yaw) * cp
                local dz = msin(pitch)

                local r, g, b
                if flash then
                    r, g, b = 255, 255, 255
                elseif rgbMode then
                    r, g, b = hueRgb(hueBase + i * 23.0 + p * 47.0)
                else
                    r, g, b = rig.lR, rig.lG, rig.lB
                end

                if shadowBudget > 0 and shadowNear then
                    shadowBudget = shadowBudget - 1
                    DrawSpotLightWithShadow(px, py, pz, dx, dy, dz, r, g, b,
                        range, brightness, LIGHT_HARDNESS, LIGHT_RADIUS, LIGHT_FALLOFF, 0)
                else
                    DrawSpotLight(px, py, pz, dx, dy, dz, r, g, b,
                        range, brightness, LIGHT_HARDNESS, LIGHT_RADIUS, LIGHT_FALLOFF)
                end
            end
        end
    end

    if rig.zOn and rig.laserN > 0 then
        local beat = rig.zBeat and (BEAT_FLOOR + (1.0 - BEAT_FLOOR) * energy) or 1.0
        local brightness = (3.0 + 14.0 * rig.zInt) * beat * fade
        local length = rig.zLen
        local rgbMode = rig.zMode == 'rgb'
        local hueBase = t * rig.zHue
        local sweep = rig.zSpeed
        local sweeping = rig.zSweep
        local count = rig.zCount
        local fan = rig.zFan
        local alpha = mfloor(70.0 + 165.0 * rig.zInt * beat * fade)
        if alpha > 255 then alpha = 255 elseif alpha < 0 then alpha = 0 end
        local coreAlpha = mfloor(alpha * 0.45)

        for p = 1, rig.laserN do
            if laserBudget <= 0 then break end

            local point = rig.laserPts[p]
            local px, py, pz = point.x, point.y, point.z
            local base = point.yaw
            local phase = point.phase

            for i = 1, count do
                if laserBudget <= 0 then break end
                laserBudget = laserBudget - 1

                local yaw = base + fan[i]
                local pitch = LASER_PITCH

                if sweeping then
                    yaw = yaw + msin(t * sweep + phase + i * 0.55) * LASER_YAW_SWING
                    pitch = pitch + msin(t * sweep * 0.47 + phase * 1.7 + i * 0.31) * LASER_PITCH_SWING
                end

                local cp = mcos(pitch)
                local dx = -msin(yaw) * cp
                local dy = mcos(yaw) * cp
                local dz = msin(pitch)

                local r, g, b
                if rgbMode then
                    r, g, b = hueRgb(hueBase + i * 29.0 + p * 61.0)
                else
                    r, g, b = rig.zR, rig.zG, rig.zB
                end

                DrawSpotLight(px, py, pz, dx, dy, dz, r, g, b,
                    length, brightness, LASER_HARDNESS, LASER_RADIUS, LASER_FALLOFF)

                local ex = px + dx * length
                local ey = py + dy * length
                local ez = pz + dz * length

                local ox = -dy * LASER_CORE_OFFSET
                local oy = dx * LASER_CORE_OFFSET

                DrawLine(px + ox, py + oy, pz, ex + ox, ey + oy, ez, r, g, b, alpha)
                DrawLine(px - ox, py - oy, pz, ex - ox, ey - oy, ez, r, g, b, alpha)
                DrawLine(px, py, pz, ex, ey, ez, 255, 255, 255, coreAlpha)
            end
        end
    end

    if rig.spOn then
        throwSpark(rig, now, energy)
    end

    if Config and Config.Debug then
        drawDebug(rig)
    end

    return lightBudget, laserBudget, shadowBudget
end

local function drawFrame(now)
    local t = now * 0.001
    local lightBudget, laserBudget, shadowBudget = LIGHT_BUDGET, LASER_BUDGET, SHADOW_BUDGET

    for i = 1, activeCount do
        local rig = activeRigs[i]
        if rig then
            lightBudget, laserBudget, shadowBudget =
                drawRig(rig, now, t, lightBudget, laserBudget, shadowBudget)
        end
    end
end

function Effects.OnEffects(locationId, effects)
    local ok, id = Validation.locationId(locationId)
    if not ok then return false end

    if effects == nil then
        liveEffects[id] = nil
    else
        local effectsOk, clean = Validation.effects(effects)
        if not effectsOk then return false end
        liveEffects[id] = clean
    end

    suppressed[id] = nil

    local rig = rigs[id]
    if rig then
        local resolved = resolveEffects(id, rig.location)
        if resolved then
            applyEffects(rig, resolved)
            reconcileSmoke(rig)
        end
    end

    return true
end

function Effects.Clear(locationId)
    if locationId == nil then
        Effects.ClearAll()
        return
    end

    local ok, id = Validation.locationId(locationId)
    if not ok then return end

    suppressed[id] = true
    liveEffects[id] = nil

    local rig = rigs[id]
    if rig then
        stopSmoke(rig)
        rig.fade = 0.0
    end

    activeCount = 0
    for i = 1, #activeRigs do activeRigs[i] = nil end
end

function Effects.Resume(locationId)
    local ok, id = Validation.locationId(locationId)
    if not ok then return end
    suppressed[id] = nil
end

function Effects.ClearAll()
    for _, rig in pairs(rigs) do
        stopSmoke(rig)
    end

    rigs = {}
    liveEffects = {}
    suppressed = {}
    cachedLocations = nil

    activeCount = 0
    for i = 1, #activeRigs do activeRigs[i] = nil end

    releasePtfxAssets()

    energyValue = 0.0
    energyStamp = 0
end

function Effects.SetEnabled(enabled)
    local wanted = enabled ~= false
    if wanted == moduleEnabled then return end

    moduleEnabled = wanted

    if not moduleEnabled then
        for _, rig in pairs(rigs) do
            stopSmoke(rig)
        end
        activeCount = 0
        for i = 1, #activeRigs do activeRigs[i] = nil end
    end
end

function Effects.IsEnabled()
    return moduleEnabled
end

function Effects.IsActive(locationId)
    if type(locationId) ~= 'string' then return false end
    for i = 1, activeCount do
        if activeRigs[i].id == locationId then return true end
    end
    return false
end

function Effects.Count()
    return activeCount
end

function Effects.Rebuild()
    cachedLocations = nil
end

CreateThread(function()
    Wait(1500)

    local nextScan = 0

    while true do
        local now = GetGameTimer()
        local wait = IDLE_WAIT

        decayEnergy(now)

        if now >= nextScan then
            nextScan = now + SCAN_INTERVAL
            local ok, err = pcall(reconcile, now)
            if not ok then
                activeCount = 0
                Utils.Debug('effects reconcile failed:', tostring(err))
            end
        end

        if activeCount > 0 then
            local ok, err = pcall(drawFrame, now)
            if not ok then
                Utils.Debug('effects draw failed:', tostring(err))
            end
            wait = 0
        end

        Wait(wait)
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    Effects.ClearAll()
end)
