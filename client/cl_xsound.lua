-- ===========================================================================
-- nexdev_djsystem | xsound playback backend
-- ===========================================================================
-- Alternative playback layer that hands the actual audio to the `xsound`
-- resource instead of the interface's own media elements.
--
-- Nothing about authority changes. The server still owns the queue, the track,
-- the play position, the volume ceiling and the DJ claim; `cl_audio.lua` still
-- solves the gain. This module only answers the `audio:*` actions that would
-- otherwise be posted to the interface, and turns them into xsound exports.
--
-- Two spatial modes, chosen by `Config.XSound.spatial`:
--
--   true   xsound owns the world position and the distance falloff. Real stereo
--          positioning, but the curve is xsound's rather than the one set in
--          `Config.Audio.defaultFalloff`. The gain we hand it is everything
--          except distance -- master volume, the location ceiling, vehicle
--          muffle, interior boost and the listener's own slider.
--
--   false  The sound is played flat and we push the fully solved gain, so every
--          documented audio behaviour matches the built-in engine exactly.
--          No stereo panning.
--
-- Every export call is wrapped: xsound is another resource, so a call into it
-- can fail at any time (restarted mid-session, renamed, an older build without
-- a given export) and that must never take the DJ system down with it.
-- ===========================================================================

XSound = XSound or {}

local MUSIC_PREFIX  = 'nexdev_dj_'
local SFX_PREFIX    = 'nexdev_djsfx_'
local MAX_SFX       = 24
local POLL_INTERVAL = 500

local engaged   = false
local resolved  = false
local resName   = 'xsound'

local tracks    = {}   -- locationId -> handle
local sfxNames  = {}   -- ring buffer of one-shot names
local seq       = 0    -- names one-shots and stamps track generations
local lastPoll  = 0

local mabs, mmax = math.abs, math.max

-- ---------------------------------------------------------------------------
-- plumbing
-- ---------------------------------------------------------------------------

local function cfg()
    return type(Config) == 'table' and type(Config.XSound) == 'table' and Config.XSound or nil
end

local function resourceName()
    local c = cfg()
    local name = c and c.resource
    if type(name) == 'string' and #name > 0 then return name end
    return 'xsound'
end

local function resourceUp(name)
    local ok, state = pcall(GetResourceState, name)
    if not ok or type(state) ~= 'string' then return false end
    return state == 'started' or state == 'starting'
end

--- Call an xsound export. Returns nil on any failure rather than propagating.
local function xs(fn, ...)
    if not engaged then return nil end

    local handle = exports[resName]
    if not handle then return nil end

    local target = handle[fn]
    if target == nil then return nil end

    local ok, res = pcall(target, handle, ...)
    if not ok then
        Utils.Debug('xsound export failed', fn, tostring(res))
        return nil
    end

    return res
end

local function musicName(locationId)
    return MUSIC_PREFIX .. tostring(locationId)
end

local function spatial()
    local c = cfg()
    if not c then return true end
    return c.spatial ~= false
end

local function num(value, fallback)
    if type(value) == 'number' and value == value and value ~= math.huge and value ~= -math.huge then
        return value
    end
    return fallback
end

local function toVec(value)
    if type(value) == 'vector3' then return value end
    if type(value) == 'vector4' then return vec3(value.x, value.y, value.z) end
    if type(value) ~= 'table' then return nil end

    local x = num(value.x, nil) or num(value[1], nil)
    local y = num(value.y, nil) or num(value[2], nil)
    local z = num(value.z, nil) or num(value[3], nil)
    if x and y and z then return vec3(x, y, z) end

    return nil
end

-- ---------------------------------------------------------------------------
-- lifecycle
-- ---------------------------------------------------------------------------

--- Decide once whether this backend is driving playback.
function XSound.Resolve()
    if resolved then return engaged end
    resolved = true

    resName = resourceName()

    local mode = type(Config) == 'table' and Config.AudioBackend or 'auto'
    if type(mode) ~= 'string' then mode = 'auto' end
    mode = mode:lower()

    local up = resourceUp(resName)

    if mode == 'nui' then
        engaged = false
    elseif mode == 'xsound' then
        engaged = up
        if not up then
            print(('[nexdev_djsystem] ^3warn^7 Config.AudioBackend is "xsound" but the "%s" resource is not started -- falling back to the built-in engine.')
                :format(resName))
        end
    else
        engaged = up
    end

    if engaged then
        Utils.Debug('audio backend: xsound', resName, spatial() and 'spatial' or 'flat')
    else
        Utils.Debug('audio backend: nui')
    end

    return engaged
end

function XSound.Enabled()
    if not resolved then return XSound.Resolve() end
    return engaged
end

-- ---------------------------------------------------------------------------
-- track handles
-- ---------------------------------------------------------------------------

local function forget(locationId)
    local handle = tracks[locationId]
    if not handle then return end

    tracks[locationId] = nil
    xs('Destroy', handle.name)
end

--- Seek a freshly loaded track to where the server says it should be.
-- PlayUrlPos returns before the stream is actually playing, and a setTimeStamp
-- issued too early is dropped, so this waits for the sound to come up. The
-- generation guard stops a slow load from seeking a track that has since been
-- replaced.
local function seekWhenReady(locationId, generation, position)
    if position <= 0.05 then return end

    CreateThread(function()
        local c = cfg()
        local budget = num(c and c.startTimeout, 10000)
        if budget < 500 then budget = 500 end

        local deadline = GetGameTimer() + budget

        while GetGameTimer() < deadline do
            local handle = tracks[locationId]
            if not handle or handle.generation ~= generation then return end

            if xs('soundExists', handle.name) and xs('isPlaying', handle.name) then
                local drift = position + ((GetGameTimer() - handle.stamp) / 1000.0)
                xs('setTimeStamp', handle.name, drift)
                handle.seeded = true
                return
            end

            Wait(100)
        end

        Utils.Debug('xsound start timeout', locationId)
    end)
end

-- ---------------------------------------------------------------------------
-- audio:* handlers
-- ---------------------------------------------------------------------------

local handlers = {}

handlers['audio:load'] = function(payload)
    local locationId = payload.locationId
    if type(locationId) ~= 'string' then return end

    local url = type(payload.url) == 'string' and payload.url or nil
    if not url and type(payload.id) == 'string' then
        url = 'https://www.youtube.com/watch?v=' .. payload.id
    end
    if not url then return end

    forget(locationId)

    local name = musicName(locationId)
    local volume = math.max(num(payload.volume, 0.0), 0.0)
    local origin, radius
    if type(Audio) == 'table' and type(Audio.Emitter) == 'function' then
        local ok, point, size = pcall(Audio.Emitter, locationId)
        if ok then origin, radius = point, size end
    end

    local coords = toVec(origin) or GetEntityCoords(cache and cache.ped or PlayerPedId())

    seq = seq + 1
    local generation = seq

    local handle = {
        name       = name,
        locationId = locationId,
        uid        = payload.uid,
        url        = url,
        generation = generation,
        stamp      = GetGameTimer(),
        seeded     = false,
        reported   = false,
        ended      = false,
        volume     = -1.0,
        distance   = -1.0,
    }

    tracks[locationId] = handle

    -- Start silent, then let the solver's first volume push set the real level.
    -- Loading at full gain makes a booth bark before the distance solve lands.
    xs('PlayUrlPos', name, url, 0.0, coords, false)
    xs('setSoundDynamic', name, spatial() and true or false)
    xs('destroyOnFinish', name, false)
    xs('setSoundLoop', name, false)

    if spatial() then
        xs('setVolumeMax', name, volume)
        local size = num(radius, nil)
        if size and size > 0.0 then
            handle.distance = size
            xs('Distance', name, size)
        end
    else
        xs('setVolume', name, volume)
    end

    handle.volume = volume

    if payload.paused then xs('Pause', name) end

    seekWhenReady(locationId, generation, num(payload.startAt, 0.0))

    Utils.Debug('xsound load', locationId, payload.uid, num(payload.startAt, 0.0))
end

handlers['audio:stop'] = function(payload)
    if payload.all then
        for locationId in pairs(tracks) do forget(locationId) end
        XSound.ClearSfx()
        return
    end

    if type(payload.locationId) == 'string' then forget(payload.locationId) end
end

handlers['audio:pause'] = function(payload)
    local handle = tracks[payload.locationId]
    if not handle then return end
    xs('Pause', handle.name)
end

handlers['audio:resume'] = function(payload)
    local handle = tracks[payload.locationId]
    if not handle then return end

    xs('Resume', handle.name)

    local position = num(payload.position, nil)
    if position then xs('setTimeStamp', handle.name, position) end
end

handlers['audio:seek'] = function(payload)
    local handle = tracks[payload.locationId]
    if not handle then return end

    local position = num(payload.position, nil)
    if not position then return end

    xs('setTimeStamp', handle.name, position)
    handle.seeded = true
end

handlers['audio:volume'] = function(payload)
    local handle = tracks[payload.locationId]
    if not handle then return end

    local volume = math.max(num(payload.volume, 0.0), 0.0)
    if volume > 1.0 then volume = 1.0 end

    if mabs(volume - handle.volume) < 0.0005 then return end
    handle.volume = volume

    if spatial() then
        xs('setVolumeMax', handle.name, volume)
    else
        xs('setVolume', handle.name, volume)
    end
end

handlers['audio:sfx'] = function(payload)
    local url = type(payload.url) == 'string' and payload.url or nil
    if not url then return end

    local volume = math.max(num(payload.volume, 0.0), 0.0)
    if volume <= 0.002 then return end
    if volume > 1.0 then volume = 1.0 end

    seq = seq + 1
    local name = SFX_PREFIX .. tostring(seq)

    local coords = toVec(payload.coords)

    if coords then
        xs('PlayUrlPos', name, url, volume, coords, false)
        xs('setSoundDynamic', name, true)
        xs('Distance', name, mmax(num(payload.distance, 30.0), 1.0))
        xs('setVolumeMax', name, volume)
    else
        xs('PlayUrl', name, url, volume, false)
    end

    xs('destroyOnFinish', name, true)

    -- destroyOnFinish covers the normal case; this bounds the leak if a clip
    -- never fires its finish event (a dead URL, a stream that stalls).
    sfxNames[#sfxNames + 1] = name
    while #sfxNames > MAX_SFX do
        local stale = table.remove(sfxNames, 1)
        xs('Destroy', stale)
    end
end

--- Answer an audio:* action. Returns true when this backend consumed it.
function XSound.Handle(action, payload)
    if not engaged then return false end
    if type(payload) ~= 'table' then return false end

    local handler = handlers[action]
    if not handler then return false end

    local ok, err = pcall(handler, payload)
    if not ok then Utils.Debug('xsound handler failed', action, tostring(err)) end

    return true
end

-- ---------------------------------------------------------------------------
-- feedback into the solver
-- ---------------------------------------------------------------------------

--- Real playback position, or nil when xsound cannot answer.
function XSound.Position(locationId)
    local handle = tracks[locationId]
    if not handle then return nil end

    local value = xs('getTimeStamp', handle.name)
    return num(value, nil)
end

--- Place a spatial track and size its audible radius.
function XSound.Move(locationId, coords, distance)
    if not engaged or not spatial() then return end

    local handle = tracks[locationId]
    if not handle then return end

    local vec = toVec(coords)
    if vec then xs('Position', handle.name, vec) end

    local radius = num(distance, nil)
    if radius and radius > 0.0 and mabs(radius - handle.distance) > 0.5 then
        handle.distance = radius
        xs('Distance', handle.name, radius)
    end
end

--- Report a duration the way the interface would have. Both of these make a
--- blocking server round trip, so they never run on the solver's tick.
local function reportMeta(locationId, uid, duration)
    CreateThread(function()
        if type(Audio) == 'table' and type(Audio.OnReady) == 'function' then
            pcall(Audio.OnReady, locationId, uid, duration, nil)
        end

        -- The server refuses this from a listener who is not entitled to make it,
        -- and refuses a token it has already burned. Both are silent by design.
        if type(DJ) == 'table' and type(DJ.ReportMeta) == 'function' then
            pcall(DJ.ReportMeta, uid, duration, nil)
        end
    end)
end

local function reportEnded(uid)
    CreateThread(function()
        if type(Audio) == 'table' and type(Audio.OnEnded) == 'function' then
            pcall(Audio.OnEnded, uid)
        end

        -- Subject to the server's end-of-track quorum: the DJ is trusted alone,
        -- anyone else needs a second listener to agree.
        if type(DJ) == 'table' and type(DJ.ReportEnded) == 'function' then
            pcall(DJ.ReportEnded, uid, 'ended')
        end
    end)
end

--- Poll xsound for the things the interface would otherwise have reported:
--- a track's real duration, and the moment it ends.
function XSound.Poll()
    if not engaged then return end

    local now = GetGameTimer()
    if (now - lastPoll) < POLL_INTERVAL then return end
    lastPoll = now

    for locationId, handle in pairs(tracks) do
        if not handle.reported then
            local duration = num(xs('getMaxDuration', handle.name), nil)

            -- A stream still buffering reports 0, and a live stream never reports
            -- a usable length at all. Both are answered by simply not reporting.
            if duration and duration >= 1.0 then
                handle.reported = true
                handle.duration = duration
                reportMeta(locationId, handle.uid, duration)
            end
        end

        if not handle.ended then
            local position = num(xs('getTimeStamp', handle.name), nil)
            local finished = false

            if position and handle.duration and handle.duration > 0.0 then
                finished = position >= (handle.duration - 0.35)
            end

            -- A track that had started, is not paused, and is no longer playing
            -- has run out. This is the only signal a stream with no readable
            -- duration ever gives.
            if not finished and handle.started then
                local playing = xs('isPlaying', handle.name)
                if playing == false and xs('isPaused', handle.name) ~= true then
                    finished = true
                end
            end

            if finished then
                handle.ended = true
                reportEnded(handle.uid)
            elseif not handle.started and xs('isPlaying', handle.name) == true then
                handle.started = true
            end
        end
    end
end

--- Synthesised beat energy. xsound gives no analyser signal, so the lighting rig
--- is driven from a fixed tempo while something is actually playing.
function XSound.Energy(now)
    if not engaged then return nil end

    local c = cfg()
    local bpm = num(c and c.beatBpm, 120)
    if bpm <= 0 then return nil end

    local live = false
    for _, handle in pairs(tracks) do
        if not handle.ended then live = true break end
    end

    if not live then return nil end

    local period = 60000.0 / bpm
    local phase = (now % period) / period

    -- Sharp attack, exponential tail -- reads as a kick rather than a sine sweep.
    return 0.25 + 0.75 * math.exp(-3.2 * phase)
end

function XSound.ClearSfx()
    for i = 1, #sfxNames do xs('Destroy', sfxNames[i]) end
    sfxNames = {}
end

function XSound.StopAll()
    for locationId in pairs(tracks) do forget(locationId) end
    tracks = {}
    XSound.ClearSfx()
end

function XSound.Debug()
    local out = { engaged = engaged, resource = resName, spatial = spatial(), tracks = {} }

    for locationId, handle in pairs(tracks) do
        out.tracks[locationId] = {
            uid      = handle.uid,
            volume   = handle.volume,
            distance = handle.distance,
            duration = handle.duration,
            position = num(xs('getTimeStamp', handle.name), nil),
            playing  = xs('isPlaying', handle.name),
            seeded   = handle.seeded,
            ended    = handle.ended,
        }
    end

    return out
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    XSound.StopAll()
end)

-- xsound restarting underneath us leaves stale handles pointing at sounds that
-- no longer exist. Drop them so the solver reloads cleanly.
AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= resName then return end
    tracks = {}
    sfxNames = {}
end)

-- If xsound starts after we did, the first resolve saw it as missing and pinned
-- the backend to the interface. Re-decide, and drop any sounds the old answer
-- left behind so the solver reloads them on the new backend.
AddEventHandler('onClientResourceStart', function(resource)
    if resource ~= resourceName() then return end
    if engaged then return end

    -- Order matters. Stop whatever the interface is currently playing while that
    -- is still the active backend, otherwise the switch strands those sounds with
    -- nothing left tracking them and two engines play at once.
    if type(Audio) == 'table' and type(Audio.StopAll) == 'function' then
        pcall(Audio.StopAll, true)
    end

    resolved = false
    XSound.Resolve()
end)

CreateThread(function()
    -- Resource start order is not guaranteed. Give xsound a moment to come up
    -- before deciding, so a same-tick start does not resolve to the wrong engine.
    Wait(1500)
    XSound.Resolve()
end)
