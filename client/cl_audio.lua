Audio = {}

Audio.energy = 0.0

local EXP_K = 4.5
local EXP_TAIL = math.exp(-EXP_K)
local EXP_SPAN = 1.0 - EXP_TAIL

local PRELOAD_MARGIN = 20.0
local SCAN_INTERVAL = 2000
local SIGNATURE_INTERVAL = 2000
local SEEK_COOLDOWN = 2000
local FAIL_COOLDOWN = 15000
local VOLUME_EPSILON = 0.005
local SILENCE_EPSILON = 0.0006
local ENERGY_HOLD = 400
local MAX_LOCATIONS = 256
local NUI_GRACE_MS = 3000
local MAX_RUNTIME = 64

local mabs, mexp, mhuge, mmin, mmax = math.abs, math.exp, math.huge, math.min, math.max

local snapshots = {}
local runtimes = {}
local hinted = {}
local scanned = {}
local uidOwner = {}

local locationMap = nil
local locationCount = 0
local normalized = {}
local revision = 0
local cachedRevision = -1

local clockDelta = 0
local clockReady = false

local streamerMode = false
local masterVolume = 1.0
local muted = false

local energyStamp = 0
local lastSolve = 0
local lastScan = 0
local lastSignature = ''
local signatureStamp = 0
local bootStamp = 0
local nuiReady = false
local nuiConfirmed = false
local nuiLost = false

local EMPTY = {}

local function finite(value)
    return type(value) == 'number' and value == value and value ~= mhuge and value ~= -mhuge
end

local function num(value, fallback)
    if finite(value) then return value end
    local coerced = tonumber(value)
    if finite(coerced) then return coerced end
    return fallback
end

local function toVec3(value)
    if value == nil then return nil end

    local kind = type(value)
    if kind == 'vector3' then return value end
    if kind == 'vector4' then return vec3(value.x, value.y, value.z) end
    if kind ~= 'table' then return nil end

    local x = num(value.x, nil) or num(value[1], nil)
    local y = num(value.y, nil) or num(value[2], nil)
    local z = num(value.z, nil) or num(value[3], nil)
    if x and y and z then return vec3(x, y, z) end

    return nil
end

local function audioCfg(key, fallback)
    local cfg = Config and Config.Audio
    return num(cfg and cfg[key], fallback)
end

local function minRadius() return mmax(audioCfg('minDistance', 2.0), 0.5) end
local function maxRadius() return mmax(audioCfg('maxDistance', 120.0), minRadius()) end

local function listenerPed()
    local ped = cache and cache.ped
    if type(ped) == 'number' and ped ~= 0 and DoesEntityExist(ped) then return ped end
    return PlayerPedId()
end

local function listenerCoords()
    local ped = listenerPed()
    if ped and ped ~= 0 and DoesEntityExist(ped) then
        return GetEntityCoords(ped)
    end

    local cached = toVec3(cache and cache.coords)
    if cached then return cached end

    return vec3(0.0, 0.0, 0.0)
end

local function xsoundOn()
    return type(XSound) == 'table' and type(XSound.Enabled) == 'function' and XSound.Enabled()
end

local function push(action, payload)
    -- The xsound backend answers the audio:* actions in place of the interface.
    -- Anything it does not claim falls through to the NUI exactly as before.
    if type(XSound) == 'table' and type(XSound.Handle) == 'function' then
        local ok, consumed = pcall(XSound.Handle, action, payload)
        if ok and consumed then return end
    end

    if type(NUI) == 'table' and type(NUI.Send) == 'function' then
        NUI.Send(action, payload)
        return
    end

    payload.action = action
    pcall(SendNUIMessage, payload)
end

local nuiAlive

-- True when *something* can play audio. The xsound backend does not need the
-- interface to have booted, so gating playback on NUI readiness would keep a
-- booth silent until the player first opened the panel.
local function engineReady()
    if xsoundOn() then return true end
    return nuiAlive()
end

function nuiAlive()
    if nuiReady then return true end
    if bootStamp ~= 0 and (GetGameTimer() - bootStamp) >= NUI_GRACE_MS then
        nuiReady = true
        return true
    end
    return false
end

function Audio.SetNuiReady(ready)
    if ready == false then
        nuiLost = nuiConfirmed
        return
    end

    nuiReady = true

    if not nuiConfirmed then
        nuiConfirmed = true
        return
    end

    if not nuiLost then return end

    nuiLost = false
    Audio.Resync()
end

local function locationSource()
    if type(DJ) == 'table' then
        if type(DJ.GetLocations) == 'function' then
            local ok, result = pcall(DJ.GetLocations)
            if ok and type(result) == 'table' then return result end
        end
        if type(DJ.locations) == 'table' then return DJ.locations end
    end
    if Config and type(Config.DefaultLocations) == 'table' then return Config.DefaultLocations end
    return EMPTY
end

local function buildLocationMap()
    local source = locationSource()
    local out, count = {}, 0

    for key, value in pairs(source) do
        if count >= MAX_LOCATIONS then break end
        if type(value) == 'table' then
            local id = type(value.id) == 'string' and value.id
                or (type(key) == 'string' and key or nil)
            if id and #id > 0 and out[id] == nil then
                out[id] = value
                count = count + 1
            end
        end
    end

    return out, count
end

local function buildNormalized(location)
    local points, count = {}, 0
    local maxPoint = 0.0

    local defaultDistance = num(type(location.audio) == 'table' and location.audio.distance or nil,
        audioCfg('defaultDistance', 30.0))

    local list = type(location.soundPoints) == 'table' and location.soundPoints or EMPTY
    for i = 1, #list do
        local entry = list[i]
        if type(entry) == 'table' then
            local coords = toVec3(entry.coords) or toVec3(entry)
            if coords then
                local distance = num(entry.distance, defaultDistance)
                if distance < minRadius() then distance = minRadius() end
                if distance > maxRadius() then distance = maxRadius() end
                count = count + 1
                points[count] = { coords = coords, distance = distance }
                if distance > maxPoint then maxPoint = distance end
            end
        end
    end

    if count == 0 then
        local anchor = toVec3(location.coords)
        if anchor then
            local distance = Utils.Clamp(defaultDistance, minRadius(), maxRadius())
            points[1] = { coords = anchor, distance = distance }
            count = 1
            maxPoint = distance
        end
    end

    return { points = points, count = count, radius = maxPoint }
end

local function refreshLocations()
    if cachedRevision == revision and locationMap ~= nil then return end

    locationMap, locationCount = buildLocationMap()
    normalized = {}
    for id, location in pairs(locationMap) do
        normalized[id] = buildNormalized(location)
    end

    cachedRevision = revision
end

local function locationSignature()
    local map = buildLocationMap()

    local ids, n = {}, 0
    for id in pairs(map) do
        n = n + 1
        ids[n] = id
    end
    table.sort(ids)

    local parts = {}

    for i = 1, n do
        local location = map[ids[i]]
        local anchor = toVec3(location.coords)
        local points = type(location.soundPoints) == 'table' and location.soundPoints or EMPTY

        local sum = 0.0
        for p = 1, #points do
            local entry = points[p]
            if type(entry) == 'table' then
                sum = sum + num(entry.distance, 0.0)
                local coords = toVec3(entry.coords)
                if coords then sum = sum + coords.x + coords.y + coords.z end
            end
        end

        local booth = type(location.booth) == 'table' and location.booth or EMPTY
        local blip = type(location.blip) == 'table' and location.blip or EMPTY

        parts[i] = string.format('%s:%.1f:%.1f:%.1f:%.1f:%d:%.1f:%s:%s:%s:%s:%s',
            ids[i],
            anchor and anchor.x or 0.0, anchor and anchor.y or 0.0, anchor and anchor.z or 0.0,
            num(location.heading, 0.0), #points, sum,
            tostring(booth.model), tostring(booth.spawn),
            tostring(blip.enabled), tostring(blip.sprite), tostring(location.label))
    end

    return table.concat(parts, '|')
end

function Audio.OnLocations()
    revision = revision + 1
    lastSignature = locationSignature()
    signatureStamp = GetGameTimer()
    refreshLocations()

    for locationId in pairs(runtimes) do
        if locationMap[locationId] == nil then Audio.Remove(locationId) end
    end
    for locationId in pairs(snapshots) do
        if locationMap[locationId] == nil then snapshots[locationId] = nil end
    end
end

function Audio.GetLocation(locationId)
    if type(locationId) ~= 'string' then return nil end

    if type(DJ) == 'table' and type(DJ.GetLocation) == 'function' then
        local ok, result = pcall(DJ.GetLocation, locationId)
        if ok and type(result) == 'table' then return result end
    end

    refreshLocations()
    return locationMap[locationId]
end

function Audio.EachLocation()
    refreshLocations()
    return locationMap, locationCount
end

function Audio.SoundPoints(locationId)
    refreshLocations()
    return normalized[locationId] or { points = EMPTY, count = 0, radius = 0.0 }
end

--- Where a location's sound should be emitted from right now: the point the
--- listener hears loudest, falling back to the first configured point before the
--- solver has run. Used by the xsound backend to place a track on load.
function Audio.Emitter(locationId)
    local runtime = runtimes[locationId]
    if runtime and runtime.emitter then return runtime.emitter, runtime.emitterRadius end

    local norm = normalized[locationId]
    if norm and norm.count > 0 then
        local point = norm.points[1]
        return point.coords, point.distance
    end

    local location = locationMap[locationId]
    if location and location.coords then return location.coords, nil end

    return nil, nil
end

function Audio.Revision()
    return revision
end

function Audio.Falloff(distance, radius, curve)
    if not finite(distance) or not finite(radius) or radius <= 0.0 then return 0.0 end
    if distance <= 0.0 then return 1.0 end
    if distance >= radius then return 0.0 end

    local ratio = distance / radius

    if curve == 'quadratic' then
        local base = 1.0 - ratio
        return base * base
    end

    if curve == 'exponential' then
        local value = (mexp(-EXP_K * ratio) - EXP_TAIL) / EXP_SPAN
        if value < 0.0 then return 0.0 end
        if value > 1.0 then return 1.0 end
        return value
    end

    return 1.0 - ratio
end

local function radiusScale(location, snapshot)
    local audio = type(location.audio) == 'table' and location.audio or EMPTY
    local designed = num(audio.distance, nil)
    local wanted = snapshot and num(snapshot.distance, nil) or nil

    if not designed or designed <= 0.0 or not wanted or wanted <= 0.0 then return 1.0 end
    return Utils.Clamp(wanted / designed, 0.1, 6.0)
end

local function curveFor(location, snapshot)
    if snapshot and Validation.FALLOFFS[snapshot.falloff] then return snapshot.falloff end

    local audio = type(location.audio) == 'table' and location.audio or EMPTY
    if Validation.FALLOFFS[audio.falloff] then return audio.falloff end

    local fallback = Config and Config.Audio and Config.Audio.defaultFalloff
    if Validation.FALLOFFS[fallback] then return fallback end

    return 'linear'
end

function Audio.AudibleRadius(locationId)
    local location = Audio.GetLocation(locationId)
    if not location then return 0.0 end

    local norm = Audio.SoundPoints(locationId)
    local scale = radiusScale(location, snapshots[locationId])
    return Utils.Clamp(norm.radius * scale, minRadius(), maxRadius())
end

local function vehicleIsSealed()
    local vehicle = cache and cache.vehicle
    if type(vehicle) ~= 'number' or vehicle == 0 then
        local ped = listenerPed()
        if not IsPedInAnyVehicle(ped, false) then return false end
        vehicle = GetVehiclePedIsIn(ped, false)
    end

    if type(vehicle) ~= 'number' or vehicle == 0 or not DoesEntityExist(vehicle) then return false end

    local class = GetVehicleClass(vehicle)
    if class == 8 or class == 13 then return false end

    local roof = GetConvertibleRoofState(vehicle)
    if roof == 1 or roof == 2 or roof == 3 then return false end

    for door = 0, 3 do
        if GetVehicleDoorAngleRatio(vehicle, door) > 0.1 then return false end
    end

    local intact = 0
    for window = 0, 3 do
        if IsVehicleWindowIntact(vehicle, window) then intact = intact + 1 end
    end
    if intact < 2 then return false end

    return true
end

local function muffleFor(location)
    local audio = type(location.audio) == 'table' and location.audio or EMPTY
    local value = num(audio.vehicleMuffle, nil)
    if value == nil then value = audioCfg('vehicleMuffle', 0.4) end
    return Utils.Clamp(value, 0.0, 1.0)
end

local function interiorBoostFor(location)
    local audio = type(location.audio) == 'table' and location.audio or EMPTY
    local value = num(audio.indoorBoost, nil)
    if value == nil then value = audioCfg('interiorBoost', 1.15) end
    return Utils.Clamp(value, 0.5, 2.0)
end

local function streamerActive()
    if type(DJ) == 'table' and type(DJ.settings) == 'table'
        and type(DJ.settings.streamerMode) == 'boolean' then
        return DJ.settings.streamerMode
    end
    return streamerMode
end

local function gameMuted()
    if IsPauseMenuActive() then return true end
    if IsPlayerSwitchInProgress() then return true end
    if not NetworkIsSessionStarted() then return true end
    return false
end

local function updateClock(serverNow)
    if not finite(serverNow) then return end

    local sample = serverNow - GetGameTimer()

    if not clockReady then
        clockDelta = sample
        clockReady = true
        return
    end

    if mabs(sample - clockDelta) > 5000 then
        clockDelta = sample
        return
    end

    clockDelta = clockDelta + (sample - clockDelta) * 0.25
end

function Audio.ClockDelta()
    return clockDelta
end

local function internalPosition(locationId)
    local snapshot = snapshots[locationId]
    if not snapshot then return 0.0 end

    local position = num(snapshot.position, 0.0)

    if snapshot.playing and not snapshot.paused then
        local elapsed = (GetGameTimer() + clockDelta - num(snapshot.stamp, 0)) / 1000.0
        if elapsed > 0 then position = position + elapsed end
    end

    if position < 0.0 then position = 0.0 end

    local duration = snapshot.track and num(snapshot.track.duration, 0) or 0
    if duration > 0 and position > duration then position = duration end

    return position
end

function Audio.Position(locationId)
    if type(locationId) ~= 'string' then return 0.0 end

    if type(DJ) == 'table' and type(DJ.Position) == 'function' then
        local ok, value = pcall(DJ.Position, locationId)
        if ok and finite(value) and value >= 0 then return value end
    end

    return internalPosition(locationId)
end

local function elementPosition(runtime)
    if not runtime.uid then return 0.0 end

    -- xsound can be asked where it actually is, which beats extrapolating from
    -- the last stamp -- a buffering stream drifts from the model, and correcting
    -- against the model would never notice.
    if xsoundOn() and type(XSound.Position) == 'function' then
        local ok, live = pcall(XSound.Position, runtime.locationId)
        if ok and finite(live) and live >= 0.0 then return live end
    end

    if runtime.paused then return runtime.base end

    local position = runtime.base + (GetGameTimer() - runtime.baseStamp) / 1000.0
    if position < 0.0 then position = 0.0 end
    if runtime.duration and runtime.duration > 0 and position > runtime.duration then
        position = runtime.duration
    end

    return position
end

function Audio.OnPosition(locationId, uid, position)
    if type(locationId) ~= 'string' then return end

    local runtime = runtimes[locationId]
    if not runtime or runtime.uid == nil then return end
    if type(uid) == 'string' and uid ~= runtime.uid then return end
    if not finite(position) or position < 0 then return end

    runtime.base = position
    runtime.baseStamp = GetGameTimer()
end

local function runtimeCount()
    local n = 0
    for _ in pairs(runtimes) do n = n + 1 end
    return n
end

local function ensureRuntime(locationId)
    local runtime = runtimes[locationId]
    if runtime then return runtime end
    if runtimeCount() >= MAX_RUNTIME then return nil end

    runtime = {
        locationId = locationId,
        uid = nil,
        duration = 0,
        paused = false,
        ended = false,
        failedUid = nil,
        failedStamp = 0,
        active = false,
        distance = mhuge,
        target = 0.0,
        smoothed = 0.0,
        flat = 0.0,
        flatSmoothed = 0.0,
        emitter = nil,
        emitterRadius = nil,
        sent = -1.0,
        base = 0.0,
        baseStamp = 0,
        lastSeek = 0,
    }

    runtimes[locationId] = runtime
    return runtime
end

local function unload(runtime)
    if runtime.uid then
        if uidOwner[runtime.uid] == runtime.locationId then uidOwner[runtime.uid] = nil end
        push('audio:stop', { locationId = runtime.locationId })
    end

    runtime.uid = nil
    runtime.duration = 0
    runtime.paused = false
    runtime.ended = false
    runtime.base = 0.0
    runtime.baseStamp = 0
    runtime.sent = -1.0
end

local function load(runtime, track, position, paused)
    local uid = type(track.uid) == 'string' and #track.uid > 0 and track.uid or nil
    if not uid then uid = type(track.url) == 'string' and track.url or nil end
    if not uid then return end

    if runtime.uid and uidOwner[runtime.uid] == runtime.locationId then
        uidOwner[runtime.uid] = nil
    end

    local kind = track.kind == 'direct' and 'direct' or 'youtube'
    local url = type(track.url) == 'string' and track.url or nil
    local videoId = type(track.id) == 'string' and track.id or nil
    if not url and not videoId then return end

    local now = GetGameTimer()
    local volume = Utils.Round(runtime.smoothed, 4)

    push('audio:load', {
        locationId = runtime.locationId,
        uid = uid,
        kind = kind,
        id = videoId,
        url = url,
        startAt = Utils.Round(position, 3),
        volume = volume,
        paused = paused and true or false,
    })

    runtime.uid = uid
    runtime.duration = num(track.duration, 0)
    runtime.paused = paused and true or false
    runtime.ended = false
    runtime.base = position
    runtime.baseStamp = now
    runtime.lastSeek = now
    runtime.sent = volume

    uidOwner[uid] = runtime.locationId

    Utils.Debug('audio load', runtime.locationId, uid, kind, Utils.Round(position, 2))
end

local function reconcile(locationId)
    local runtime = runtimes[locationId]
    if not runtime then return end
    if not engineReady() then return end

    runtime.active = Audio.IsActive(locationId)

    local snapshot = snapshots[locationId]

    local track = nil
    if snapshot and type(snapshot.track) == 'table' and snapshot.playing then
        track = snapshot.track
    end

    if not runtime.active or not track then
        if runtime.uid then unload(runtime) end
        return
    end

    local uid = type(track.uid) == 'string' and #track.uid > 0 and track.uid
        or (type(track.url) == 'string' and track.url or nil)
    if not uid then
        if runtime.uid then unload(runtime) end
        return
    end

    local paused = snapshot.paused == true
    local position = Audio.Position(locationId)
    local now = GetGameTimer()

    if runtime.uid ~= uid then
        if runtime.failedUid == uid and (now - runtime.failedStamp) < FAIL_COOLDOWN then return end
        load(runtime, track, position, paused)
        return
    end

    local duration = num(track.duration, 0)
    if duration > 0 then runtime.duration = duration end

    if runtime.ended then
        local rewound = position <= 1.0
            or (runtime.duration > 0 and position < runtime.duration - 1.5)

        if rewound then
            runtime.ended = false
            runtime.base = position
            runtime.baseStamp = now
            runtime.lastSeek = now
            runtime.paused = paused
            push('audio:seek', { locationId = locationId, position = Utils.Round(position, 3) })
            if paused then push('audio:pause', { locationId = locationId }) end
        end

        return
    end

    if runtime.paused ~= paused then
        if paused then
            runtime.base = elementPosition(runtime)
            runtime.baseStamp = now
            runtime.paused = true
            push('audio:pause', { locationId = locationId })
        else
            runtime.base = position
            runtime.baseStamp = now
            runtime.paused = false
            runtime.lastSeek = now
            push('audio:resume', { locationId = locationId, position = Utils.Round(position, 3) })
        end
        return
    end

    if paused then return end

    local drift = mabs(elementPosition(runtime) - position)
    local threshold = num(Config and Config.MaxDriftSeconds, 1.5)
    if threshold < 0.25 then threshold = 0.25 end

    if drift > threshold and (now - runtime.lastSeek) >= SEEK_COOLDOWN then
        runtime.base = position
        runtime.baseStamp = now
        runtime.lastSeek = now
        push('audio:seek', { locationId = locationId, position = Utils.Round(position, 3) })
        Utils.Debug('audio seek', locationId, Utils.Round(drift, 2))
    end
end

function Audio.OnState(locationId, state, serverNow, token)
    if type(locationId) ~= 'string' or #locationId == 0 then return end
    if type(state) ~= 'table' then return end

    updateClock(serverNow)

    local track = nil
    if type(state.track) == 'table' then
        track = {
            uid = type(state.track.uid) == 'string' and state.track.uid or nil,
            kind = state.track.kind == 'direct' and 'direct' or 'youtube',
            id = type(state.track.id) == 'string' and state.track.id or nil,
            url = type(state.track.url) == 'string' and state.track.url or nil,
            duration = num(state.track.duration, 0),
        }
        if not track.url and not track.id then track = nil end
    end

    snapshots[locationId] = {
        playing = state.playing == true,
        paused = state.paused == true,
        track = track,
        position = num(state.position, 0.0),
        stamp = num(state.stamp, GetGameTimer() + clockDelta),
        volume = Utils.Clamp(num(state.volume, audioCfg('defaultVolume', 0.5)), 0.0, 1.0),
        distance = num(state.distance, nil),
        falloff = Validation.FALLOFFS[state.falloff] and state.falloff or nil,
        token = type(token) == 'string' and token or nil,
    }

    ensureRuntime(locationId)
    reconcile(locationId)
end

function Audio.OnTick(locationId, payload)
    if type(locationId) ~= 'string' then return end
    if type(payload) ~= 'table' then return end

    local snapshot = snapshots[locationId]
    if not snapshot then return end

    updateClock(payload.serverNow)

    local position = num(payload.position, nil)
    if position == nil or position < 0 then return end

    snapshot.position = position
    snapshot.stamp = num(payload.serverNow, GetGameTimer() + clockDelta)

    if payload.playing == true then
        snapshot.playing = true
        snapshot.paused = false
    end

    reconcile(locationId)
end

function Audio.MetaToken(locationId)
    local snapshot = type(locationId) == 'string' and snapshots[locationId] or nil
    if not snapshot then return nil, nil end

    local token = snapshot.token
    snapshot.token = nil

    return token, snapshot.track and snapshot.track.uid or nil
end

function Audio.LocationForUid(uid)
    if type(uid) ~= 'string' then return nil end
    return uidOwner[uid]
end

function Audio.OnReady(locationId, uid, duration, title)
    local resolved = Audio.LocationForUid(uid)
    if not resolved and type(locationId) == 'string' and #locationId > 0 then
        resolved = locationId
    end
    if not resolved then return nil end

    local runtime = runtimes[resolved]
    if not runtime or runtime.uid ~= uid then return resolved end

    local seconds = num(duration, 0)
    if seconds > 0 then
        runtime.duration = seconds

        local snapshot = snapshots[resolved]
        local track = snapshot and snapshot.track
        if type(track) == 'table' and num(track.duration, 0) <= 0 then
            local trackUid = type(track.uid) == 'string' and #track.uid > 0 and track.uid
                or (type(track.url) == 'string' and track.url or nil)
            if trackUid == uid then track.duration = seconds end
        end
    end

    runtime.ended = false

    return resolved
end

function Audio.OnEnded(uid)
    local locationId = Audio.LocationForUid(uid)
    if not locationId then return nil end

    local runtime = runtimes[locationId]
    if runtime and runtime.uid == uid then
        runtime.ended = true
        runtime.base = runtime.duration > 0 and runtime.duration or elementPosition(runtime)
        runtime.baseStamp = GetGameTimer()
    end

    return locationId
end

function Audio.OnError(uid)
    local locationId = Audio.LocationForUid(uid)
    if not locationId then return nil end

    local runtime = runtimes[locationId]
    if runtime and runtime.uid == uid then
        runtime.failedUid = uid
        runtime.failedStamp = GetGameTimer()
        unload(runtime)
    end

    return locationId
end

function Audio.SetActive(locationId, active)
    if type(locationId) ~= 'string' then return end

    if active then
        hinted[locationId] = true
        ensureRuntime(locationId)
    else
        hinted[locationId] = nil
    end
end

function Audio.IsActive(locationId)
    if type(locationId) ~= 'string' then return false end
    return hinted[locationId] == true or scanned[locationId] == true
end

local function rescan(coords)
    refreshLocations()

    local found = {}

    for locationId, location in pairs(locationMap) do
        local norm = normalized[locationId]
        if norm and norm.count > 0 then
            local scale = radiusScale(location, snapshots[locationId])
            local best = mhuge

            for i = 1, norm.count do
                local point = norm.points[i]
                local radius = Utils.Clamp(point.distance * scale, minRadius(), maxRadius())
                    + PRELOAD_MARGIN
                local slack = #(coords - point.coords) - radius
                if slack < best then best = slack end
            end

            if best <= 0.0 then
                found[locationId] = true
                ensureRuntime(locationId)
            end
        end
    end

    scanned = found
end

function Audio.ActiveLocations()
    local out, n = {}, 0
    for locationId, runtime in pairs(runtimes) do
        if runtime.active then
            n = n + 1
            out[n] = locationId
        end
    end
    return out
end

function Audio.NearestLocation(maxDistance)
    refreshLocations()

    local coords = listenerCoords()
    local limit = num(maxDistance, mhuge)
    local bestId, bestDistance = nil, mhuge

    for locationId in pairs(locationMap) do
        local norm = normalized[locationId]
        local anchor = toVec3(locationMap[locationId].coords)

        if anchor then
            local distance = #(coords - anchor)
            if distance < bestDistance then bestId, bestDistance = locationId, distance end
        end

        if norm then
            for i = 1, norm.count do
                local distance = #(coords - norm.points[i].coords)
                if distance < bestDistance then bestId, bestDistance = locationId, distance end
            end
        end
    end

    if bestId == nil or bestDistance > limit then return nil, mhuge end
    return bestId, bestDistance
end

function Audio.SetStreamerMode(enabled)
    streamerMode = enabled == true
end

function Audio.SetMasterVolume(value)
    masterVolume = Utils.Clamp(num(value, 1.0), 0.0, 1.0)
end

function Audio.MasterVolume()
    return masterVolume
end

function Audio.SetMuted(value)
    muted = value == true
end

function Audio.IsMuted()
    return muted
end

function Audio.SetEnergy(value)
    if not finite(value) then
        local coerced = tonumber(value)
        if not finite(coerced) then return end
        value = coerced
    end

    Audio.energy = Utils.Clamp(value, 0.0, 1.0)
    energyStamp = GetGameTimer()
end

function Audio.GetEnergy()
    return Audio.energy
end

function Audio.Gain(locationId)
    local runtime = type(locationId) == 'string' and runtimes[locationId] or nil
    return runtime and runtime.smoothed or 0.0
end

function Audio.Distance(locationId)
    local runtime = type(locationId) == 'string' and runtimes[locationId] or nil
    if not runtime or runtime.distance == mhuge then return nil end
    return runtime.distance
end

local function sfxGain(volume, coords, locationId)
    local gain = Utils.Clamp(num(volume, 0.7), 0.0, 1.0)

    local origin = toVec3(coords)
    if origin then
        local location = locationId and Audio.GetLocation(locationId) or nil
        local radius = locationId and Audio.AudibleRadius(locationId) or 0.0
        if radius <= 0.0 then radius = Utils.Clamp(audioCfg('defaultDistance', 30.0), minRadius(), maxRadius()) end

        local curve = location and curveFor(location, snapshots[locationId]) or
            ((Config and Config.Audio and Config.Audio.defaultFalloff) or 'linear')

        gain = gain * Audio.Falloff(#(listenerCoords() - origin), radius, curve)

        if location then
            local audio = type(location.audio) == 'table' and location.audio or EMPTY
            gain = gain * Utils.Clamp(num(audio.maxVolume, 1.0), 0.0, 1.0)
        end
    end

    if vehicleIsSealed() then
        local location = locationId and Audio.GetLocation(locationId) or nil
        gain = gain * (location and muffleFor(location) or Utils.Clamp(audioCfg('vehicleMuffle', 0.4), 0.0, 1.0))
    end

    gain = gain * masterVolume

    if muted or streamerActive() or gameMuted() then return 0.0 end

    return Utils.Clamp(gain, 0.0, 1.0)
end

local function emitSfx(url, gain, locationId)
    if gain <= 0.002 then return false end

    push('audio:sfx', {
        locationId = locationId,
        url = url,
        volume = Utils.Round(gain, 4),
    })

    return true
end

function Audio.PlaySfx(url, volume, coords, locationId)
    if type(url) ~= 'string' then return false end
    if not engineReady() then return false end

    local ok, descriptor = Validation.url(url)
    if not ok or type(descriptor) ~= 'table' or descriptor.kind ~= 'direct' then return false end

    return emitSfx(descriptor.url, sfxGain(volume, coords, locationId), locationId)
end

function Audio.OnSoundboard(locationId, soundKey, coords)
    if type(soundKey) ~= 'string' then return false end
    if not engineReady() then return false end
    if not (Config and type(Config.GetSoundboardEntry) == 'function') then return false end

    local ok, entry = pcall(Config.GetSoundboardEntry, soundKey)
    if not ok or type(entry) ~= 'table' or type(entry.url) ~= 'string' then return false end

    local urlOk, descriptor = Validation.url(entry.url)
    local url

    if urlOk and type(descriptor) == 'table' and descriptor.kind == 'direct' then
        url = descriptor.url
    elseif descriptor == 'direct_links_disabled' and Utils.StartsWith(entry.url, 'https://') then
        url = entry.url
    else
        Utils.Debug('soundboard url rejected', soundKey, tostring(descriptor))
        return false
    end

    local origin = toVec3(coords)
    if not origin and type(locationId) == 'string' then
        local location = Audio.GetLocation(locationId)
        origin = location and toVec3(location.coords) or nil
    end

    return emitSfx(url, sfxGain(entry.volume, origin, locationId), locationId)
end

function Audio.Stop(locationId)
    local snapshot = type(locationId) == 'string' and snapshots[locationId] or nil
    if snapshot then
        snapshot.playing = false
        snapshot.paused = false
    end

    local runtime = type(locationId) == 'string' and runtimes[locationId] or nil
    if not runtime then return end

    unload(runtime)
    runtime.target = 0.0
    runtime.smoothed = 0.0
end

function Audio.Remove(locationId)
    if type(locationId) ~= 'string' then return end

    local runtime = runtimes[locationId]
    if runtime then unload(runtime) end

    runtimes[locationId] = nil
    snapshots[locationId] = nil
    hinted[locationId] = nil
    scanned[locationId] = nil
end

function Audio.StopAll(hard)
    for locationId in pairs(runtimes) do
        Audio.Stop(locationId)
    end

    if hard then
        push('audio:stop', { locationId = false, all = true })
    end
end

function Audio.Resync()
    for locationId, runtime in pairs(runtimes) do
        if runtime.uid and uidOwner[runtime.uid] == locationId then
            uidOwner[runtime.uid] = nil
        end

        runtime.uid = nil
        runtime.sent = -1.0
        runtime.paused = false
        runtime.ended = false
        runtime.failedUid = nil
        runtime.failedStamp = 0
        runtime.base = 0.0
        runtime.baseStamp = 0
    end

    for locationId in pairs(runtimes) do
        reconcile(locationId)
    end
end

local function decayEnergy(now)
    if Audio.energy <= 0.0 then return end
    if energyStamp ~= 0 and (now - energyStamp) <= ENERGY_HOLD then return end

    Audio.energy = Audio.energy * 0.55
    if Audio.energy < 0.01 then Audio.energy = 0.0 end
end

local function solveGain(runtime, location, snapshot, coords, sealed, inInterior, silent)
    local norm = normalized[runtime.locationId]

    if not norm or norm.count == 0 then
        runtime.distance = mhuge
        return 0.0
    end

    local scale = radiusScale(location, snapshot)
    local curve = curveFor(location, snapshot)

    local best, nearest = 0.0, mhuge
    local bestPoint, bestRadius = nil, nil
    local closestPoint, closestRadius = nil, nil

    for i = 1, norm.count do
        local point = norm.points[i]
        local distance = #(coords - point.coords)
        local radius = Utils.Clamp(point.distance * scale, minRadius(), maxRadius())

        if distance < nearest then
            nearest = distance
            closestPoint, closestRadius = point.coords, radius
        end

        local gain = Audio.Falloff(distance, radius, curve)
        if gain > best then
            best = gain
            bestPoint, bestRadius = point.coords, radius
        end
    end

    runtime.distance = nearest

    -- Where xsound should place this booth's sound. Outside every radius the
    -- falloff is zero everywhere, so fall back to the nearest point rather than
    -- leaving the emitter wherever it last happened to be.
    runtime.emitter = bestPoint or closestPoint
    runtime.emitterRadius = bestRadius or closestRadius

    if silent or best <= 0.0 then
        runtime.flat = 0.0
        return 0.0
    end

    local audio = type(location.audio) == 'table' and location.audio or EMPTY

    local gain = best
    gain = gain * Utils.Clamp(num(snapshot and snapshot.volume, audioCfg('defaultVolume', 0.5)), 0.0, 1.0)
    gain = gain * Utils.Clamp(num(audio.maxVolume, 1.0), 0.0, 1.0)

    if sealed then gain = gain * muffleFor(location) end
    if inInterior then gain = gain * interiorBoostFor(location) end

    gain = gain * masterVolume

    -- Everything except the distance term. In spatial mode xsound applies its own
    -- falloff, so this is the level it should reach at the emitter.
    runtime.flat = Utils.Clamp(gain / (best > 0.0 and best or 1.0), 0.0, 1.0)

    return Utils.Clamp(gain, 0.0, 1.0)
end

function Audio.Solve()
    local now = GetGameTimer()

    local interval = Utils.Clamp(audioCfg('updateInterval', 150), 50, 1000)
    local delta = lastSolve == 0 and (interval / 1000.0) or ((now - lastSolve) / 1000.0)
    lastSolve = now
    if delta <= 0.0 then delta = interval / 1000.0 end
    if delta > 1.0 then delta = 1.0 end

    decayEnergy(now)
    refreshLocations()

    local coords = listenerCoords()

    if (now - lastScan) >= SCAN_INTERVAL then
        lastScan = now
        rescan(coords)
    end

    if (now - signatureStamp) >= SIGNATURE_INTERVAL then
        signatureStamp = now
        local signature = locationSignature()
        if signature ~= lastSignature then
            lastSignature = signature
            Audio.OnLocations()
        end
    end

    local tau = Utils.Clamp(audioCfg('fadeMs', 250), 20, 4000) / 1000.0
    local alpha = 1.0 - mexp(-delta / tau)

    local sealed = vehicleIsSealed()
    local inInterior = GetInteriorFromEntity(listenerPed()) ~= 0
    local silent = muted or streamerActive() or gameMuted()
    local alive = engineReady()

    local onXSound = xsoundOn()
    local xsoundSpatial = onXSound
        and type(Config) == 'table' and type(Config.XSound) == 'table'
        and Config.XSound.spatial ~= false

    if onXSound then
        if type(XSound.Poll) == 'function' then pcall(XSound.Poll) end

        if type(XSound.Energy) == 'function' then
            local ok, energy = pcall(XSound.Energy, now)
            if ok and finite(energy) then Audio.SetEnergy(energy) end
        end
    end

    for locationId, runtime in pairs(runtimes) do
        local location = locationMap[locationId]

        if not location then
            unload(runtime)
            runtimes[locationId] = nil
        else
            runtime.active = Audio.IsActive(locationId)

            local snapshot = snapshots[locationId]
            local target = 0.0

            if runtime.active and snapshot and snapshot.track and snapshot.playing then
                target = solveGain(runtime, location, snapshot, coords, sealed, inInterior, silent)
            elseif runtime.active then
                solveGain(runtime, location, snapshot, coords, sealed, inInterior, true)
            end

            runtime.target = target
            runtime.smoothed = runtime.smoothed + (target - runtime.smoothed) * alpha

            if runtime.smoothed < SILENCE_EPSILON then runtime.smoothed = 0.0 end
            if runtime.smoothed > 1.0 then runtime.smoothed = 1.0 end

            -- Spatial mode hands xsound the level at the emitter and lets it apply
            -- the distance term, so that level needs its own ramp -- otherwise
            -- muting, streamer mode or stepping into a car would cut rather than fade.
            if xsoundSpatial then
                local flatTarget = target > 0.0 and num(runtime.flat, 0.0) or 0.0
                local current = num(runtime.flatSmoothed, 0.0)

                current = current + (flatTarget - current) * alpha
                if current < SILENCE_EPSILON then current = 0.0 end
                if current > 1.0 then current = 1.0 end

                runtime.flatSmoothed = current
            end

            if alive then
                reconcile(locationId)

                if runtime.uid then
                    -- In spatial mode xsound owns the distance term, so it wants the
                    -- level at the emitter rather than the level at the listener.
                    local level = xsoundSpatial and num(runtime.flatSmoothed, 0.0) or runtime.smoothed
                    local rounded = Utils.Round(level, 4)
                    if runtime.sent < 0.0 or mabs(rounded - runtime.sent) > VOLUME_EPSILON
                        or (rounded == 0.0 and runtime.sent ~= 0.0)
                        or (rounded == 1.0 and runtime.sent ~= 1.0) then
                        push('audio:volume', {
                            locationId = locationId,
                            volume = rounded,
                        })
                        runtime.sent = rounded
                    end

                    if xsoundSpatial and type(XSound.Move) == 'function' then
                        pcall(XSound.Move, locationId, runtime.emitter, runtime.emitterRadius)
                    end
                end
            end

            if not runtime.active and runtime.smoothed <= 0.0 then
                if runtime.uid then unload(runtime) end
                runtimes[locationId] = nil
            end
        end
    end
end

function Audio.Debug()
    local backend = 'nui'
    local xsoundState = nil

    if xsoundOn() then
        backend = 'xsound'
        if type(XSound.Debug) == 'function' then
            local ok, info = pcall(XSound.Debug)
            if ok then xsoundState = info end
        end
    end

    local out = {
        backend = backend,
        xsound = xsoundState,
        clockDelta = clockDelta,
        energy = Audio.energy,
        masterVolume = masterVolume,
        muted = muted,
        streamerMode = streamerActive(),
        nuiReady = nuiReady,
        nuiConfirmed = nuiConfirmed,
        revision = revision,
        locations = locationCount,
        players = {},
    }

    for locationId, runtime in pairs(runtimes) do
        out.players[locationId] = {
            active = runtime.active,
            uid = runtime.uid,
            paused = runtime.paused,
            distance = runtime.distance == mhuge and -1 or Utils.Round(runtime.distance, 1),
            target = Utils.Round(runtime.target, 4),
            gain = Utils.Round(runtime.smoothed, 4),
            position = Utils.Round(Audio.Position(locationId), 2),
            element = Utils.Round(elementPosition(runtime), 2),
        }
    end

    return out
end

CreateThread(function()
    bootStamp = GetGameTimer()
    lastSignature = locationSignature()
    signatureStamp = bootStamp
    refreshLocations()

    while true do
        local interval = Utils.Clamp(audioCfg('updateInterval', 150), 50, 1000)

        local ok, err = pcall(Audio.Solve)
        if not ok then
            if lib and lib.print and lib.print.error then
                lib.print.error(('audio solver failed: %s'):format(tostring(err)))
            end
            Wait(1000)
        end

        Wait(math.floor(interval))
    end
end)

if Config and Config.Debug then
    RegisterCommand('djaudiodebug', function()
        local message = Utils.SafeJsonEncode(Audio.Debug(), '<no snapshot>')
        if lib and lib.print and lib.print.info then
            lib.print.info(message)
        else
            print('[nexdev_djsystem] ' .. message)
        end
    end, false)

    pcall(TriggerEvent, 'chat:addSuggestion', '/djaudiodebug',
        'Print the positional audio solver state to the console')
end

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    Audio.StopAll(true)
end)
