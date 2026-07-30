State = {}

local type, tonumber, tostring, pcall, select = type, tonumber, tostring, pcall, select
local pairs, next = pairs, next
local mfloor, msqrt, mhuge, mrandom = math.floor, math.sqrt, math.huge, math.random
local tremove, tinsert = table.remove, table.insert
local sformat = string.format

local BROADCAST_PADDING   = 50.0
local RECIPIENT_CACHE_MS  = 250
local HISTORY_MAX         = 25
local END_MIN_ELAPSED     = 5.0
local END_QUORUM          = 2
local END_DURATION_SLACK  = 10.0
local ENGINE_TICK_MS      = 1000
local SESSION_SWEEP_MS    = 5000
local SKIP_DEFAULT        = 10.0
local SKIP_MAX            = 600.0
local MAX_PLAYER_SCAN     = 512
local MAX_POINT_SCAN      = 32
local DJ_IDLE_FALLBACK    = 300
local RESYNC_FALLBACK     = 30000

State.locations = {}
State.states = {}
State.sessions = {}

local runtime = {}

local publicCache = nil

local function isFinite(value)
    return type(value) == 'number' and value == value and value ~= mhuge and value ~= -mhuge
end

function State.Now()
    local ok, value = pcall(GetGameTimer)
    if ok and type(value) == 'number' then return value end
    return 0
end

local function now()
    return State.Now()
end

local function isConnected(src)
    if type(src) ~= 'number' or src <= 0 or src ~= mfloor(src) then return false end
    local ok, name = pcall(GetPlayerName, src)
    return ok and type(name) == 'string' and #name > 0
end

local function playerName(src)
    if src == 0 then return 'Server' end
    if Framework and type(Framework.GetName) == 'function' then
        local ok, name = pcall(Framework.GetName, src)
        if ok and type(name) == 'string' and #name > 0 then return name end
    end
    return 'Unknown'
end

local function isAdmin(src)
    if src == 0 then return true end
    if not (Perm and type(Perm.IsAdmin) == 'function') then return false end
    local ok, result = pcall(Perm.IsAdmin, src)
    return ok and result == true
end

local function tr(key, fallback, ...)
    if lib and type(lib.locale) == 'function' then
        local ok, text = pcall(lib.locale, key, ...)
        if ok and type(text) == 'string' and #text > 0 and text ~= key then return text end
    end
    if select('#', ...) > 0 then
        local ok, formatted = pcall(sformat, fallback, ...)
        if ok then return formatted end
    end
    return fallback
end

local function notify(src, kind, key, fallback, ...)
    if type(src) ~= 'number' or src <= 0 then return end
    if not (Framework and type(Framework.Notify) == 'function') then return end
    pcall(Framework.Notify, src, kind, tr(key, fallback, ...))
end

local function log(src, action, detail, level)
    if Sec and type(Sec.Log) == 'function' then
        pcall(Sec.Log, src, action, detail, level or 'info')
    end
end

local function sendSessionClosed(src, locationId, reason)
    if type(locationId) ~= 'string' or #locationId == 0 then return end
    if not isConnected(src) then return end

    TriggerClientEvent('nexdev_djsystem:cl:sessionClosed', src, {
        locationId = locationId,
        reason = (type(reason) == 'string' and #reason > 0) and reason or 'closed',
    })
end

local function securityCap(key, fallback)
    local value = tonumber(Config and Config.Security and Config.Security[key])
    if not isFinite(value) or value < 1 then return fallback end
    return mfloor(value)
end

local function audioNumber(key, fallback)
    local value = tonumber(Config and Config.Audio and Config.Audio[key])
    if not isFinite(value) then return fallback end
    return value
end

local function effectCap(key, fallback)
    local value = tonumber(Config and Config.Effects and Config.Effects[key])
    if not isFinite(value) or value < 1 then return fallback end
    return mfloor(value)
end

local function djIdleMs()
    local seconds = tonumber(Config and Config.DJIdleTimeout)
    if not isFinite(seconds) or seconds < 5 then seconds = DJ_IDLE_FALLBACK end
    if seconds > 86400 then seconds = 86400 end
    return mfloor(seconds * 1000)
end

local function resyncMs()
    local value = tonumber(Config and Config.ResyncInterval)
    if not isFinite(value) or value < 2000 then value = RESYNC_FALLBACK end
    if value > 300000 then value = 300000 end
    return mfloor(value)
end

local function readXYZ(value)
    local kind = type(value)
    local x, y, z

    if kind == 'vector3' or kind == 'vector4' then
        x, y, z = value.x, value.y, value.z
    elseif kind == 'table' then
        x, y, z = value.x, value.y, value.z
        if type(x) ~= 'number' or type(y) ~= 'number' or type(z) ~= 'number' then
            x, y, z = value[1], value[2], value[3]
        end
    else
        return nil
    end

    if not isFinite(x) or not isFinite(y) or not isFinite(z) then return nil end
    return x, y, z
end

local function playerCoords(src)
    if type(src) ~= 'number' or src <= 0 then return nil end

    local okPed, ped = pcall(GetPlayerPed, src)
    if not okPed or type(ped) ~= 'number' or ped <= 0 then return nil end

    local okCoords, coords = pcall(GetEntityCoords, ped)
    if not okCoords or coords == nil then return nil end

    return readXYZ(coords)
end

local function playerAlive(src)
    local okPed, ped = pcall(GetPlayerPed, src)
    if not okPed or type(ped) ~= 'number' or ped <= 0 then return false end

    local okHealth, health = pcall(GetEntityHealth, ped)
    if not okHealth or type(health) ~= 'number' then return true end

    return health > 0
end

local function distance3(ax, ay, az, bx, by, bz)
    local dx, dy, dz = ax - bx, ay - by, az - bz
    return msqrt(dx * dx + dy * dy + dz * dz)
end

local function audibleReach(location)
    local largest = 0.0
    local points = location and location.soundPoints

    if type(points) == 'table' then
        local count = #points
        if count > MAX_POINT_SCAN then count = MAX_POINT_SCAN end
        for i = 1, count do
            local point = points[i]
            if type(point) == 'table' then
                local reach = tonumber(point.distance)
                if isFinite(reach) and reach > largest then largest = reach end
            end
        end
    end

    if largest <= 0 then
        largest = tonumber(location and location.audio and location.audio.distance)
            or audioNumber('defaultDistance', 30.0)
    end

    return largest
end

local function ensureRuntime(locationId)
    local entry = runtime[locationId]
    if entry then return entry end

    entry = {
        lastControl = now(),
        lastTick = now(),
        history = {},
        endUid = nil,
        endVotes = {},
        endCount = 0,
        sfxPlayer = {},
        sfxKey = {},
        recipients = nil,
        recipientStamp = 0,
        listeners = 0,
        owner = nil,
    }

    runtime[locationId] = entry
    return entry
end

local function invalidateRecipients(locationId)
    local entry = runtime[locationId]
    if entry then entry.recipients = nil end
end

function State.NormalizeLocation(raw)
    return Validation.location(raw)
end

local function publicLocation(location)
    local copy = Validation.SerializeLocation(location)

    local permissions = type(location.permissions) == 'table' and location.permissions or {}
    local actions = type(permissions.actions) == 'table' and permissions.actions or {}

    copy.permissions = nil
    copy.access = {
        mode = type(permissions.mode) == 'string' and permissions.mode or 'open',
        actions = {
            control = actions.control or 'dj',
            queue = actions.queue or 'dj',
            effects = actions.effects or 'dj',
            soundboard = actions.soundboard or 'dj',
            playlists = actions.playlists or 'dj',
        },
    }

    return copy
end

function State.GetLocation(locationId)
    if type(locationId) ~= 'string' then return nil end
    return State.locations[locationId]
end

function State.GetPublicLocation(locationId)
    local location = State.GetLocation(locationId)
    if not location then return nil end
    return publicLocation(location)
end

function State.GetLocations()
    if publicCache then return publicCache end

    local ids, count = {}, 0
    for id in pairs(State.locations) do
        count = count + 1
        ids[count] = id
    end
    table.sort(ids)

    local out = {}
    for i = 1, count do
        out[i] = publicLocation(State.locations[ids[i]])
    end

    publicCache = out
    return out
end

function State.PersistentCount()
    local count = 0
    for _, location in pairs(State.locations) do
        if location.persistent == true then count = count + 1 end
    end
    return count
end

local function reconcileState(locationId, location)
    local state = State.states[locationId]
    if not state then return end

    local audio = type(location.audio) == 'table' and location.audio or {}

    local maxVolume = tonumber(audio.maxVolume) or 1.0
    if not isFinite(maxVolume) then maxVolume = 1.0 end
    if state.volume > maxVolume then state.volume = maxVolume end

    if not Validation.FALLOFFS[state.falloff] then
        state.falloff = Validation.FALLOFFS[audio.falloff] and audio.falloff
            or ((Config and Config.Audio and Config.Audio.defaultFalloff) or 'linear')
    end

    local minDistance = audioNumber('minDistance', 2.0)
    local maxDistance = audioNumber('maxDistance', 120.0)
    if state.distance < minDistance then state.distance = minDistance end
    if state.distance > maxDistance then state.distance = maxDistance end
end

function State.AddLocation(raw)
    local ok, location = Validation.location(raw)
    if not ok then return false, tostring(location) end

    State.locations[location.id] = location
    publicCache = nil
    ensureRuntime(location.id)
    invalidateRecipients(location.id)
    reconcileState(location.id, location)

    return true, location
end

local function configEntryFor(locationId)
    local defaults = Config and Config.DefaultLocations
    if type(defaults) ~= 'table' then return nil end

    for i = 1, #defaults do
        local entry = defaults[i]
        if type(entry) == 'table' and entry.id == locationId then return entry end
    end

    return nil
end

function State.RemoveLocation(locationId)
    if type(locationId) ~= 'string' or not State.locations[locationId] then return false, false end

    local replacement = configEntryFor(locationId)
    local sessions = State.sessions[locationId]

    State.locations[locationId] = nil
    publicCache = nil

    State.states[locationId] = nil
    runtime[locationId] = nil

    if replacement and State.AddLocation(replacement) then
        if sessions then
            for src in pairs(sessions) do
                State.SendState(src, locationId)
                State.SendPermissions(src, locationId)
            end
        end

        return true, true
    end

    if sessions then
        for src in pairs(sessions) do
            sendSessionClosed(src, locationId, 'location_removed')
        end
    end

    State.sessions[locationId] = nil

    return true, false
end

function State.Persist(locationId, createdBy)
    local location = State.GetLocation(locationId)
    if not location then return false, 'unknown_location' end
    if location.persistent ~= true then return false, 'not_persistent' end
    if not (DB and type(DB.Available) == 'function' and DB.Available()) then
        return false, 'database_unavailable'
    end

    local entry = ensureRuntime(locationId)
    if type(createdBy) == 'string' and #createdBy > 0 then entry.owner = createdBy end

    local ok, reason = DB.SaveLocation(location.id, location.label, location, entry.owner or 'console')
    if not ok then return false, tostring(reason or 'query_failed') end

    return true
end

function State.Nearest(src)
    local px, py, pz = playerCoords(src)
    if not px then return nil, mhuge end

    local bestId, bestDistance = nil, mhuge

    for id, location in pairs(State.locations) do
        local ax, ay, az = readXYZ(location.coords)
        if ax then
            local d = distance3(px, py, pz, ax, ay, az)
            if d < bestDistance then bestId, bestDistance = id, d end
        end

        local points = location.soundPoints
        if type(points) == 'table' then
            local count = #points
            if count > MAX_POINT_SCAN then count = MAX_POINT_SCAN end
            for i = 1, count do
                local point = points[i]
                local sx, sy, sz = readXYZ(point and (point.coords or point))
                if sx then
                    local d = distance3(px, py, pz, sx, sy, sz)
                    if d < bestDistance then bestId, bestDistance = id, d end
                end
            end
        end
    end

    return bestId, bestDistance
end

function State.LoadConfigLocations()
    local defaults = Config and Config.DefaultLocations
    if type(defaults) ~= 'table' then return 0 end

    local loaded = 0
    local limit = #defaults
    if limit > 256 then limit = 256 end

    for i = 1, limit do
        local entry = defaults[i]
        if type(entry) == 'table' then
            local existing = type(entry.id) == 'string' and State.locations[entry.id] or nil
            if not (existing and existing.persistent == true) then
                local ok, result = State.AddLocation(entry)
                if ok then
                    loaded = loaded + 1
                else
                    log(0, 'location:config_invalid',
                        sformat('config location #%d rejected: %s', i, tostring(result)), 'warn')
                end
            end
        end
    end

    return loaded
end

function State.LoadDatabaseLocations()
    if not (DB and type(DB.Available) == 'function' and DB.Available()) then return 0 end

    local rows = DB.LoadLocations()
    if type(rows) ~= 'table' then return 0 end

    local loaded = 0
    for i = 1, #rows do
        local ok = State.AddLocation(rows[i])
        if ok then loaded = loaded + 1 end
    end

    return loaded
end

function State.Reload()
    local keep = {}

    State.LoadConfigLocations()

    if DB and type(DB.Available) == 'function' and DB.Available() then
        local rows = DB.LoadLocations()
        if type(rows) == 'table' then
            for i = 1, #rows do
                local ok, location = State.AddLocation(rows[i])
                if ok then keep[location.id] = true end
            end
        end

        local stale = {}
        for id, location in pairs(State.locations) do
            if location.persistent == true and not keep[id] then stale[#stale + 1] = id end
        end
        for i = 1, #stale do
            State.RemoveLocation(stale[i])
        end
    end

    publicCache = nil
    State.SendLocations()

    local total = 0
    for _ in pairs(State.locations) do total = total + 1 end
    return total
end

local function defaultState(locationId, location)
    local audio = type(location.audio) == 'table' and location.audio or {}
    local effectsOk, effects = Validation.effects(location.effects)
    if not effectsOk then effects = Utils.DeepClone(Config.EffectDefaults) end

    return {
        locationId = locationId,
        playing = false,
        paused = false,
        track = nil,
        position = 0.0,
        stamp = now(),
        volume = tonumber(audio.volume) or audioNumber('defaultVolume', 0.5),
        distance = tonumber(audio.distance) or audioNumber('defaultDistance', 30.0),
        falloff = Validation.FALLOFFS[audio.falloff] and audio.falloff
            or ((Config and Config.Audio and Config.Audio.defaultFalloff) or 'linear'),
        loop = 'off',
        shuffle = false,
        queue = {},
        dj = nil,
        effects = effects,
        listeners = 0,
    }
end

function State.Get(locationId)
    if type(locationId) ~= 'string' then return nil end

    local existing = State.states[locationId]
    if existing then return existing end

    local location = State.locations[locationId]
    if not location then return nil end

    local state = defaultState(locationId, location)
    State.states[locationId] = state
    ensureRuntime(locationId)

    return state
end

function State.Peek(locationId)
    if type(locationId) ~= 'string' then return nil end
    return State.states[locationId]
end

function State.LivePosition(state, nowMs)
    if type(state) ~= 'table' then return 0.0 end

    local position = tonumber(state.position) or 0.0
    if not isFinite(position) then position = 0.0 end

    if state.playing == true and state.paused ~= true then
        local stamp = tonumber(state.stamp) or 0
        local delta = ((nowMs or now()) - stamp) / 1000.0
        if delta > 0 then position = position + delta end
    end

    if position < 0 then position = 0.0 end

    local duration = state.track and tonumber(state.track.duration) or 0
    if duration and duration > 0 and position > duration then position = duration end

    return position
end

local function livePosition(state, nowMs)
    return State.LivePosition(state, nowMs)
end

function State.Stamp(state)
    if type(state) ~= 'table' then return 0.0 end

    local stamp = now()
    state.position = livePosition(state, stamp)
    state.stamp = stamp

    return state.position
end

function State.Recipients(locationId)
    local entry = ensureRuntime(locationId)
    local stamp = now()

    if entry.recipients and (stamp - entry.recipientStamp) < RECIPIENT_CACHE_MS then
        return entry.recipients, entry.listeners
    end

    local out, count, listeners = {}, 0, 0
    local seen = {}

    local sessions = State.sessions[locationId]
    if sessions then
        for src in pairs(sessions) do
            if isConnected(src) and not seen[src] then
                seen[src] = true
                count = count + 1
                out[count] = src
            end
        end
    end

    local location = State.locations[locationId]
    if location then
        local reach = audibleReach(location)
        local okPlayers, players = pcall(GetPlayers)

        if okPlayers and type(players) == 'table' then
            local total = #players
            if total > MAX_PLAYER_SCAN then total = MAX_PLAYER_SCAN end

            local points = location.soundPoints
            local pointCount = type(points) == 'table' and #points or 0
            if pointCount > MAX_POINT_SCAN then pointCount = MAX_POINT_SCAN end

            local ax, ay, az = readXYZ(location.coords)

            for i = 1, total do
                local src = tonumber(players[i])
                if src then
                    local px, py, pz = playerCoords(src)
                    if px then
                        local audible, near = false, false

                        if ax then
                            local d = distance3(px, py, pz, ax, ay, az)
                            if d <= reach + BROADCAST_PADDING then near = true end
                        end

                        for p = 1, pointCount do
                            local point = points[p]
                            local sx, sy, sz = readXYZ(point and (point.coords or point))
                            if sx then
                                local d = distance3(px, py, pz, sx, sy, sz)
                                local pointReach = tonumber(point.distance)
                                if not isFinite(pointReach) or pointReach <= 0 then pointReach = reach end
                                if d <= pointReach then audible = true end
                                if d <= pointReach + BROADCAST_PADDING then near = true end
                            end
                        end

                        if audible then listeners = listeners + 1 end
                        if (audible or near) and not seen[src] then
                            seen[src] = true
                            count = count + 1
                            out[count] = src
                        end
                    end
                end
            end
        end
    end

    entry.recipients = out
    entry.recipientStamp = stamp
    entry.listeners = listeners

    return out, listeners
end

local PRIVATE_TRACK_FIELDS = { _addedById = true }

function State.PublicTrack(track)
    if type(track) ~= 'table' then return track end

    local private = false
    for key in pairs(PRIVATE_TRACK_FIELDS) do
        if track[key] ~= nil then private = true; break end
    end
    if not private then return track end

    local copy = {}
    for key, value in pairs(track) do
        if not PRIVATE_TRACK_FIELDS[key] then copy[key] = value end
    end

    return copy
end

function State.PublicState(state)
    if type(state) ~= 'table' then return state end

    local copy = {}
    for key, value in pairs(state) do copy[key] = value end

    copy.track = State.PublicTrack(state.track)

    local queue = state.queue
    if type(queue) == 'table' then
        local out = {}
        for i = 1, #queue do out[i] = State.PublicTrack(queue[i]) end
        copy.queue = out
    end

    return copy
end

function State.Broadcast(locationId, trackChanged)
    local state = State.states[locationId]
    if not state then return end

    local recipients, listeners = State.Recipients(locationId)
    state.listeners = listeners

    local total = #recipients
    if total == 0 then return end

    local serverNow = now()
    local uid = trackChanged and state.track and state.track.uid or nil

    local public = State.PublicState(state)

    if uid and Sec and type(Sec.IssueToken) == 'function' then
        for i = 1, total do
            local src = recipients[i]
            local token = Sec.IssueToken(src, uid)
            TriggerClientEvent('nexdev_djsystem:cl:state', src, {
                locationId = locationId,
                state = public,
                serverNow = serverNow,
                token = token,
            })
        end
        return
    end

    local payload = { locationId = locationId, state = public, serverNow = serverNow }
    for i = 1, total do
        TriggerClientEvent('nexdev_djsystem:cl:state', recipients[i], payload)
    end
end

function State.Tick(locationId)
    local state = State.states[locationId]
    if not state then return end

    local recipients = State.Recipients(locationId)
    local total = #recipients
    if total == 0 then return end

    local serverNow = now()
    local payload = {
        locationId = locationId,
        position = livePosition(state, serverNow),
        serverNow = serverNow,
        playing = state.playing == true and state.paused ~= true,
    }

    for i = 1, total do
        TriggerClientEvent('nexdev_djsystem:cl:tick', recipients[i], payload)
    end
end

function State.SendState(src, locationId)
    if not isConnected(src) then return end

    local state = State.Get(locationId)
    if not state then return end

    local serverNow = now()
    local payload = { locationId = locationId, state = State.PublicState(state), serverNow = serverNow }

    if state.track and Sec and type(Sec.IssueToken) == 'function' then
        payload.token = Sec.IssueToken(src, state.track.uid)
    end

    TriggerClientEvent('nexdev_djsystem:cl:state', src, payload)
end

function State.SendLocations(target)
    local payload = { locations = State.GetLocations() }

    if type(target) == 'number' and target > 0 then
        if isConnected(target) then
            TriggerClientEvent('nexdev_djsystem:cl:locations', target, payload)
        end
        return
    end

    TriggerClientEvent('nexdev_djsystem:cl:locations', -1, payload)
end

function State.SendPermissions(src, locationId)
    if not isConnected(src) then return end
    if not (Perm and type(Perm.Resolve) == 'function') then return end

    local ok, permissions = pcall(Perm.Resolve, src, locationId)
    if not ok or type(permissions) ~= 'table' then return end

    TriggerClientEvent('nexdev_djsystem:cl:permissions', src, {
        locationId = locationId,
        permissions = permissions,
    })
end

function State.HasSession(src, locationId)
    local bucket = State.sessions[locationId]
    return (bucket and bucket[src]) ~= nil
end

function State.SessionCount(locationId)
    local bucket = State.sessions[locationId]
    if not bucket then return 0 end

    local count = 0
    for _ in pairs(bucket) do count = count + 1 end
    return count
end

function State.OpenSession(src, locationId)
    if not isConnected(src) then return false end
    if not State.locations[locationId] then return false end
    if not State.Get(locationId) then return false end

    local bucket = State.sessions[locationId]
    if not bucket then
        bucket = {}
        State.sessions[locationId] = bucket
    end

    local stamp = now()
    local existing = bucket[src]

    if existing then
        existing.lastSeen = stamp
        return true
    end

    bucket[src] = { openedAt = stamp, lastSeen = stamp }
    invalidateRecipients(locationId)
    State.Broadcast(locationId)

    return true
end

local function releaseDJ(locationId, reason, silent)
    local state = State.states[locationId]
    if not state or not state.dj then return false end

    local holder = state.dj.serverId
    state.dj = nil

    local entry = ensureRuntime(locationId)
    entry.lastControl = now()

    if not silent and isConnected(holder) then
        if reason == 'timeout' then
            notify(holder, 'inform', 'notify.dj_timeout',
                'The booth was released after a period of inactivity.')
        else
            notify(holder, 'inform', 'notify.dj_released', 'You are no longer the DJ.')
        end
    end

    log(holder, 'dj:release', sformat('%s (%s)', locationId, tostring(reason or 'released')))
    return true
end

function State.CloseSession(src, locationId, reason)
    local bucket = State.sessions[locationId]
    if not bucket or not bucket[src] then return false end

    bucket[src] = nil
    if next(bucket) == nil then State.sessions[locationId] = nil end

    invalidateRecipients(locationId)

    local state = State.states[locationId]
    if state and state.dj and state.dj.serverId == src then
        releaseDJ(locationId, 'session_closed')
    end

    sendSessionClosed(src, locationId, reason)

    State.Broadcast(locationId)
    return true
end

function State.CloseAllSessions(src, reason)
    local closed = 0

    for locationId, bucket in pairs(State.sessions) do
        if bucket[src] then
            bucket[src] = nil
            if next(bucket) == nil then State.sessions[locationId] = nil end
            invalidateRecipients(locationId)

            local state = State.states[locationId]
            if state and state.dj and state.dj.serverId == src then
                releaseDJ(locationId, 'dropped', true)
            end

            sendSessionClosed(src, locationId, reason)

            State.Broadcast(locationId)
            closed = closed + 1
        end
    end

    return closed
end

function State.PlayerDropped(src)
    if type(src) ~= 'number' or src <= 0 then return end

    State.CloseAllSessions(src)

    for locationId, state in pairs(State.states) do
        if state.dj and state.dj.serverId == src then
            releaseDJ(locationId, 'dropped', true)
            State.Broadcast(locationId)
        end

        local entry = runtime[locationId]
        if entry then
            if entry.endVotes[src] then
                entry.endVotes[src] = nil
                entry.endCount = entry.endCount > 0 and (entry.endCount - 1) or 0
            end
            entry.sfxPlayer[src] = nil
            entry.recipients = nil
        end
    end
end

function State.IsDJ(src, locationId)
    local state = State.states[locationId]
    return (state and state.dj and state.dj.serverId == src) == true
end

local function holderStale(locationId, holder, stamp)
    local entry = ensureRuntime(locationId)
    return not isConnected(holder.serverId)
        or not State.HasSession(holder.serverId, locationId)
        or (stamp - (entry.lastControl or 0)) >= djIdleMs()
end

local function claimDJ(src, locationId, force)
    local state = State.Get(locationId)
    if not state then return false, false end

    local entry = ensureRuntime(locationId)
    local stamp = now()
    local holder = state.dj

    if holder and holder.serverId == src then
        entry.lastControl = stamp
        return true, false
    end

    if holder then
        local stale = holderStale(locationId, holder, stamp)

        if not stale and force ~= true and not isAdmin(src) then
            return false, false
        end

        releaseDJ(locationId, stale and 'timeout' or 'takeover')
    end

    if src == 0 then
        entry.lastControl = stamp
        return true, holder ~= nil
    end

    if not isConnected(src) then return false, holder ~= nil end

    state.dj = { serverId = src, name = playerName(src) }
    entry.lastControl = stamp

    local location = State.locations[locationId]
    notify(src, 'success', 'notify.dj_claimed', 'You are now the DJ at %s.',
        (location and location.label) or locationId)
    log(src, 'dj:claim', locationId)

    return true, true
end

function State.ClaimDJ(src, locationId, force)
    local ok, changed = claimDJ(src, locationId, force)
    if changed then State.Broadcast(locationId) end
    return ok
end

function State.ReleaseDJ(locationId, reason)
    if releaseDJ(locationId, reason or 'released') then
        State.Broadcast(locationId)
        return true
    end
    return false
end

local function ensureControl(src, locationId, opts)
    if src == 0 then
        local ok = claimDJ(0, locationId, true)
        return ok
    end

    if not State.HasSession(src, locationId) then return false end

    local options = type(opts) == 'table' and opts or nil
    local tier = (options and type(options.tier) == 'string' and #options.tier > 0)
        and options.tier or 'control'

    if Perm and type(Perm.Can) == 'function' then
        local permOk, allowed = pcall(Perm.Can, src, locationId, tier)
        if not permOk or allowed ~= true then
            notify(src, 'error', 'notify.no_control', 'You are not allowed to drive playback here.')
            return false
        end
    end

    if options and options.claim == false then
        local state = State.states[locationId]
        local holder = state and state.dj

        if holder and holder.serverId == src then
            ensureRuntime(locationId).lastControl = now()
            return true
        end

        if holder and not isAdmin(src) and not holderStale(locationId, holder, now()) then
            notify(src, 'error', 'notify.dj_taken', '%s is currently DJing here.', holder.name or 'Someone')
            return false
        end

        return true
    end

    local ok, changed = claimDJ(src, locationId, false)
    if not ok then
        local state = State.states[locationId]
        local holder = state and state.dj
        if holder then
            notify(src, 'error', 'notify.dj_taken', '%s is currently DJing here.', holder.name or 'Someone')
        else
            notify(src, 'error', 'notify.booth_busy', 'Someone else is already on the decks.')
        end
        return false
    end

    if changed then invalidateRecipients(locationId) end
    return true
end

local function maxQueue()
    return securityCap('maxQueue', 100)
end

local function queueIndex(value, length)
    local ok, index = Validation.integer(value, -2147483648, 2147483647)
    if not ok then return nil end
    if index < 1 or index > length then return nil end
    return index
end

local function pushHistory(entry, track)
    if type(track) ~= 'table' then return end

    local history = entry.history
    history[#history + 1] = track

    while #history > HISTORY_MAX do
        tremove(history, 1)
    end
end

local function popHistory(entry)
    local history = entry.history
    local count = #history
    if count == 0 then return nil end
    return tremove(history, count)
end

local function revokeTokens(track)
    if type(track) ~= 'table' or type(track.uid) ~= 'string' then return end
    if not (Sec and type(Sec.RevokeTokens) == 'function') then return end
    pcall(Sec.RevokeTokens, track.uid)
end

local function startTrack(state, track)
    local outgoing = state.track
    if outgoing and outgoing ~= track then revokeTokens(outgoing) end

    state.track = track
    state.playing = true
    state.paused = false
    state.position = 0.0
    state.stamp = now()
end

local function clearTrack(state)
    revokeTokens(state.track)

    state.track = nil
    state.playing = false
    state.paused = false
    state.position = 0.0
    state.stamp = now()
end

local function pickNextIndex(state)
    local count = #state.queue
    if count == 0 then return nil end
    if state.shuffle == true and count > 1 then return mrandom(1, count) end
    return 1
end

local function advance(locationId, force)
    local state = State.states[locationId]
    if not state then return false, false end

    local entry = ensureRuntime(locationId)
    entry.endUid = nil
    entry.endVotes = {}
    entry.endCount = 0

    local current = state.track

    if force ~= true and state.loop == 'one' and current then
        state.position = 0.0
        state.stamp = now()
        state.playing = true
        state.paused = false
        return true, true
    end

    if current then
        pushHistory(entry, current)
        if state.loop == 'all' and #state.queue < maxQueue() then
            state.queue[#state.queue + 1] = current
        end
    end

    local index = pickNextIndex(state)
    if not index then
        if not current then return false, false end
        clearTrack(state)
        return true, true
    end

    startTrack(state, tremove(state.queue, index))
    return true, true
end

function State.FindTrack(locationId, uid)
    local state = State.states[locationId]
    if not state or type(uid) ~= 'string' then return nil end

    if state.track and state.track.uid == uid then return state.track, 'current' end

    local queue = state.queue
    for i = 1, #queue do
        if queue[i].uid == uid then return queue[i], 'queue' end
    end

    return nil
end

function State.Play(src, locationId, track)
    local state = State.Get(locationId)
    if not state then return false end
    if not ensureControl(src, locationId) then return false end

    local trackChanged = false

    if type(track) == 'table' then
        if state.track then pushHistory(ensureRuntime(locationId), state.track) end
        startTrack(state, track)
        trackChanged = true
    elseif state.track then
        if state.paused or not state.playing then
            state.paused = false
            state.playing = true
            state.stamp = now()
        else
            return true
        end
    else
        local index = pickNextIndex(state)
        if not index then
            notify(src, 'inform', 'error.queue_empty', 'The queue is empty.')
            return false
        end
        startTrack(state, tremove(state.queue, index))
        trackChanged = true
    end

    State.Broadcast(locationId, trackChanged)
    return true
end

function State.Pause(src, locationId)
    local state = State.Get(locationId)
    if not state then return false end
    if not ensureControl(src, locationId) then return false end
    if not state.track or state.paused then return false end

    State.Stamp(state)
    state.paused = true

    State.Broadcast(locationId)
    return true
end

function State.Resume(src, locationId)
    local state = State.Get(locationId)
    if not state then return false end
    if not ensureControl(src, locationId) then return false end
    if not state.track then return false end
    if not state.paused and state.playing then return false end

    state.paused = false
    state.playing = true
    state.stamp = now()

    State.Broadcast(locationId)
    return true
end

function State.Stop(src, locationId)
    local state = State.Get(locationId)
    if not state then return false end
    if not ensureControl(src, locationId) then return false end
    if not state.track and not state.playing then return false end

    local entry = ensureRuntime(locationId)
    if state.track then pushHistory(entry, state.track) end

    clearTrack(state)
    entry.endUid = nil
    entry.endVotes = {}
    entry.endCount = 0

    State.Broadcast(locationId, true)
    return true
end

function State.Seek(src, locationId, position)
    local state = State.Get(locationId)
    if not state then return false end
    if not ensureControl(src, locationId) then return false end
    if not state.track then return false end

    local ceiling = tonumber(state.track.duration) or 0
    if not isFinite(ceiling) or ceiling <= 0 then ceiling = securityCap('maxTrackDuration', 10800) end

    local ok, clean = Validation.number(position, 0.0, ceiling)
    if not ok then return false end

    state.position = clean
    state.stamp = now()

    State.Broadcast(locationId)
    return true
end

function State.SkipBy(src, locationId, delta)
    local state = State.Get(locationId)
    if not state then return false end
    if not state.track then return false end

    local ok, seconds = Validation.number(delta, -SKIP_MAX, SKIP_MAX)
    if not ok or seconds == 0 then return false end

    local current = livePosition(state, now())
    return State.Seek(src, locationId, current + seconds)
end

function State.Next(src, locationId)
    local state = State.Get(locationId)
    if not state then return false end
    if not ensureControl(src, locationId) then return false end
    if not state.track and #state.queue == 0 then return false end

    local changed, trackChanged = advance(locationId, true)
    if not changed then return false end

    State.Broadcast(locationId, trackChanged)
    return true
end

function State.Prev(src, locationId)
    local state = State.Get(locationId)
    if not state then return false end
    if not ensureControl(src, locationId) then return false end

    local entry = ensureRuntime(locationId)

    if state.track and livePosition(state, now()) > 5.0 then
        state.position = 0.0
        state.stamp = now()
        state.playing = true
        state.paused = false
        State.Broadcast(locationId, true)
        return true
    end

    local previous = popHistory(entry)
    if not previous then
        if not state.track then return false end
        state.position = 0.0
        state.stamp = now()
        State.Broadcast(locationId, true)
        return true
    end

    if state.track and #state.queue < maxQueue() then
        tinsert(state.queue, 1, state.track)
    end

    startTrack(state, previous)
    State.Broadcast(locationId, true)
    return true
end

function State.SetVolume(src, locationId, value)
    local state = State.Get(locationId)
    if not state then return false end
    if not ensureControl(src, locationId) then return false end

    local location = State.locations[locationId]
    local ceiling = tonumber(location and location.audio and location.audio.maxVolume) or 1.0
    if not isFinite(ceiling) or ceiling <= 0 or ceiling > 1.0 then ceiling = 1.0 end

    local ok, clean = Validation.number(value, 0.0, ceiling)
    if not ok then return false end

    state.volume = clean
    State.Broadcast(locationId)
    return true
end

function State.SetDistance(src, locationId, value)
    local state = State.Get(locationId)
    if not state then return false end
    if not ensureControl(src, locationId) then return false end

    local ok, clean = Validation.number(value,
        audioNumber('minDistance', 2.0), audioNumber('maxDistance', 120.0))
    if not ok then return false end

    state.distance = clean
    State.Broadcast(locationId)
    return true
end

function State.SetFalloff(src, locationId, value)
    local state = State.Get(locationId)
    if not state then return false end
    if not ensureControl(src, locationId) then return false end

    local ok, clean = Validation.enum(value, Validation.FALLOFFS)
    if not ok then return false end

    state.falloff = clean
    State.Broadcast(locationId)
    return true
end

function State.SetLoop(src, locationId, value)
    local state = State.Get(locationId)
    if not state then return false end
    if not ensureControl(src, locationId) then return false end

    local ok, clean = Validation.enum(value, Validation.LOOP_MODES)
    if not ok then
        clean = state.loop == 'off' and 'all' or (state.loop == 'all' and 'one' or 'off')
    end

    state.loop = clean
    State.Broadcast(locationId)
    return true
end

function State.SetShuffle(src, locationId, value)
    local state = State.Get(locationId)
    if not state then return false end
    if not ensureControl(src, locationId) then return false end

    local ok, clean = Validation.boolean(value)
    if not ok then clean = not state.shuffle end

    state.shuffle = clean
    State.Broadcast(locationId)
    return true
end

function State.Control(src, locationId, action, value)
    if type(action) ~= 'string' then return false end
    if not Validation.CONTROL_ACTIONS[action] then return false end
    if not State.Get(locationId) then return false end

    if action == 'play' then return State.Play(src, locationId, nil) end
    if action == 'pause' then return State.Pause(src, locationId) end
    if action == 'resume' then return State.Resume(src, locationId) end
    if action == 'stop' then return State.Stop(src, locationId) end
    if action == 'next' then return State.Next(src, locationId) end
    if action == 'prev' then return State.Prev(src, locationId) end
    if action == 'seek' then return State.Seek(src, locationId, value) end
    if action == 'volume' then return State.SetVolume(src, locationId, value) end
    if action == 'distance' then return State.SetDistance(src, locationId, value) end
    if action == 'falloff' then return State.SetFalloff(src, locationId, value) end
    if action == 'loop' then return State.SetLoop(src, locationId, value) end
    if action == 'shuffle' then return State.SetShuffle(src, locationId, value) end

    if action == 'skipfwd' then
        local ok, seconds = Validation.number(value, 1.0, SKIP_MAX)
        return State.SkipBy(src, locationId, ok and seconds or SKIP_DEFAULT)
    end

    if action == 'skipback' then
        local ok, seconds = Validation.number(value, 1.0, SKIP_MAX)
        return State.SkipBy(src, locationId, -(ok and seconds or SKIP_DEFAULT))
    end

    return false
end

function State.QueueAdd(src, locationId, track)
    local state = State.Get(locationId)
    if not state then return false, 'unknown_location' end
    if type(track) ~= 'table' or type(track.uid) ~= 'string' then return false, 'bad_track' end

    local cap = maxQueue()
    if #state.queue >= cap then return false, 'queue_full' end

    if not state.track and not state.playing then
        startTrack(state, track)
        State.Broadcast(locationId, true)
        return true, 'playing'
    end

    state.queue[#state.queue + 1] = track
    State.Broadcast(locationId)
    return true, 'queued'
end

function State.QueueRemove(src, locationId, index)
    local state = State.Get(locationId)
    if not state then return false end

    local position = queueIndex(index, #state.queue)
    if not position then return false end

    if not ensureControl(src, locationId, { tier = 'queue', claim = false }) then return false end

    Utils.ArrayRemove(state.queue, position)
    State.Broadcast(locationId)
    return true
end

function State.QueueMove(src, locationId, from, to)
    local state = State.Get(locationId)
    if not state then return false end

    local length = #state.queue
    local source = queueIndex(from, length)
    local target = queueIndex(to, length)
    if not source or not target or source == target then return false end

    if not ensureControl(src, locationId, { tier = 'queue', claim = false }) then return false end

    if not Utils.ArrayMove(state.queue, source, target) then return false end

    State.Broadcast(locationId)
    return true
end

function State.QueueClear(src, locationId)
    local state = State.Get(locationId)
    if not state then return false end
    if #state.queue == 0 then return false end

    if not ensureControl(src, locationId) then return false end

    state.queue = {}
    State.Broadcast(locationId)
    return true
end

function State.QueuePlayNow(src, locationId, index)
    local state = State.Get(locationId)
    if not state then return false end

    local position = queueIndex(index, #state.queue)
    if not position then return false end

    if not ensureControl(src, locationId) then return false end

    local entry = ensureRuntime(locationId)
    if state.track then pushHistory(entry, state.track) end

    startTrack(state, tremove(state.queue, position))
    entry.endUid = nil
    entry.endVotes = {}
    entry.endCount = 0

    State.Broadcast(locationId, true)
    return true
end

function State.QueueSet(src, locationId, tracks, mode)
    local state = State.Get(locationId)
    if not state then return false, 0 end
    if type(tracks) ~= 'table' then return false, 0 end

    local modeOk, cleanMode = Validation.enum(mode, Validation.PLAYLIST_MODES)
    if not modeOk then cleanMode = 'replace' end

    local cap = maxQueue()
    local incoming = #tracks
    if incoming == 0 then return false, 0 end

    if cleanMode == 'replace' then
        if not ensureControl(src, locationId, { tier = 'control', claim = false }) then return false, 0 end
        if state.track then pushHistory(ensureRuntime(locationId), state.track) end
        state.queue = {}
    end

    local added = 0
    for i = 1, incoming do
        if #state.queue >= cap then break end
        local track = tracks[i]
        if type(track) == 'table' and type(track.uid) == 'string' then
            state.queue[#state.queue + 1] = track
            added = added + 1
        end
    end

    if added == 0 then
        State.Broadcast(locationId)
        return false, 0
    end

    local trackChanged = false
    if cleanMode == 'replace' or (not state.track and not state.playing) then
        if not state.track or cleanMode == 'replace' then
            local index = pickNextIndex(state)
            if index then
                startTrack(state, tremove(state.queue, index))
                trackChanged = true
            end
        end
    end

    State.Broadcast(locationId, trackChanged)
    return true, added
end

function State.QueueOp(src, locationId, op, index, toIndex)
    if type(op) ~= 'string' or not Validation.QUEUE_OPS[op] then return false end

    if op == 'remove' then return State.QueueRemove(src, locationId, index) end
    if op == 'move' then return State.QueueMove(src, locationId, index, toIndex) end
    if op == 'clear' then return State.QueueClear(src, locationId) end
    if op == 'playnow' then return State.QueuePlayNow(src, locationId, index) end

    return false
end

function State.SetTrackMeta(src, locationId, uid, duration, title)
    local state = State.Peek(locationId)
    if not state then return false, false end

    local track, where = State.FindTrack(locationId, uid)
    if not track then return false, false end

    local ok, seconds = Validation.integer(duration, -2147483648, 2147483647)
    if not ok then return false, false end
    if seconds < 1 or seconds > securityCap('maxTrackDuration', 10800) then return false, false end

    local changed = false

    local known = tonumber(track.duration) or 0
    if (where ~= 'current' or known <= 0) and track.duration ~= seconds then
        track.duration = seconds
        changed = true
    end

    if track.titleFromApi ~= true and title ~= nil then
        local titleOk, cleanTitle = Validation.title(title)
        if titleOk and #cleanTitle > 0 and cleanTitle ~= track.title then
            track.title = cleanTitle
            changed = true
        end
    end

    if not changed then return true, false end

    if where == 'current' and state.playing then
        State.Stamp(state)
    end

    State.Broadcast(locationId)
    return true, true
end

local function isListener(src, locationId)
    if State.HasSession(src, locationId) then return true end

    local location = State.locations[locationId]
    if not location then return false end

    local px, py, pz = playerCoords(src)
    if not px then return false end

    local points = location.soundPoints
    local count = type(points) == 'table' and #points or 0
    if count > MAX_POINT_SCAN then count = MAX_POINT_SCAN end

    local reach = audibleReach(location)

    for i = 1, count do
        local point = points[i]
        local sx, sy, sz = readXYZ(point and (point.coords or point))
        if sx then
            local pointReach = tonumber(point.distance)
            if not isFinite(pointReach) or pointReach <= 0 then pointReach = reach end
            if distance3(px, py, pz, sx, sy, sz) <= pointReach + BROADCAST_PADDING then return true end
        end
    end

    local ax, ay, az = readXYZ(location.coords)
    if ax and distance3(px, py, pz, ax, ay, az) <= reach + BROADCAST_PADDING then return true end

    return false
end

function State.ReportEnded(src, locationId, uid)
    local state = State.Peek(locationId)
    if not state then return false end
    if not state.track or state.track.uid ~= uid then return false end
    if not state.playing or state.paused then return false end

    local elapsed = livePosition(state, now())
    if elapsed < END_MIN_ELAPSED then return false end

    local duration = tonumber(state.track.duration) or 0
    if duration > 0 and elapsed < (duration - END_DURATION_SLACK) then return false end

    local entry = ensureRuntime(locationId)
    if entry.endUid ~= uid then
        entry.endUid = uid
        entry.endVotes = {}
        entry.endCount = 0
    end

    local accepted = false

    if src == 0 or State.IsDJ(src, locationId) then
        accepted = true
    else
        if not isListener(src, locationId) then return false end

        if not entry.endVotes[src] then entry.endVotes[src] = now() end

        local votes = 0
        for voter in pairs(entry.endVotes) do
            if isConnected(voter) then
                votes = votes + 1
            else
                entry.endVotes[voter] = nil
            end
        end

        entry.endCount = votes
        accepted = votes >= END_QUORUM
    end

    if not accepted then return false end

    local changed, trackChanged = advance(locationId, false)
    if changed then State.Broadcast(locationId, trackChanged) end

    return true
end

State.EFFECTS_SCHEMA = {
    enabled = { type = 'boolean', optional = true },

    lights = { type = 'table', optional = true, schema = {
        enabled   = { type = 'boolean', optional = true },
        mode      = { type = 'enum', values = Validation.LIGHT_MODES, optional = true },
        color     = { type = 'color', optional = true },
        intensity = { type = 'number', min = 0.0, max = 1.0, optional = true },
        range     = { type = 'number', min = 0.0, max = 50.0, optional = true },
        speed     = { type = 'number', min = 0.0, max = 1.0, optional = true },
        move      = { type = 'boolean', optional = true },
        beat      = { type = 'boolean', optional = true },
        count     = { type = 'integer', min = 1, max = effectCap('maxLights', 12), optional = true },
    } },

    lasers = { type = 'table', optional = true, schema = {
        enabled   = { type = 'boolean', optional = true },
        mode      = { type = 'enum', values = Validation.LASER_MODES, optional = true },
        color     = { type = 'color', optional = true },
        intensity = { type = 'number', min = 0.0, max = 1.0, optional = true },
        length    = { type = 'number', min = 0.0, max = 60.0, optional = true },
        speed     = { type = 'number', min = 0.0, max = 1.0, optional = true },
        sweep     = { type = 'boolean', optional = true },
        beat      = { type = 'boolean', optional = true },
        count     = { type = 'integer', min = 1, max = effectCap('maxLasers', 16), optional = true },
    } },

    smoke = { type = 'table', optional = true, schema = {
        enabled = { type = 'boolean', optional = true },
        density = { type = 'number', min = 0.0, max = 1.0, optional = true },
        color   = { type = 'color', optional = true },
    } },

    sparks = { type = 'table', optional = true, schema = {
        enabled   = { type = 'boolean', optional = true },
        intensity = { type = 'number', min = 0.0, max = 1.0, optional = true },
    } },

    strobe = { type = 'table', optional = true, schema = {
        enabled = { type = 'boolean', optional = true },
        rate    = { type = 'number', min = 0.0, max = 1.0, optional = true },
    } },
}

function State.SetEffects(src, locationId, effects)
    local state = State.Get(locationId)
    if not state then return false end

    if not ensureControl(src, locationId, { tier = 'effects', claim = false }) then return false end

    local schemaOk, filtered = Validation.schema(effects, State.EFFECTS_SCHEMA)
    if not schemaOk then return false end

    local ok, clean = Validation.effects(filtered)
    if not ok then return false end

    state.effects = clean

    local recipients = State.Recipients(locationId)
    local payload = { locationId = locationId, effects = clean }

    for i = 1, #recipients do
        TriggerClientEvent('nexdev_djsystem:cl:effects', recipients[i], payload)
    end

    State.Broadcast(locationId)
    return true
end

local function soundboardCooldown()
    local value = tonumber(Config and Config.SoundboardCooldown)
    if not isFinite(value) or value < 0 then value = 1500 end
    if value > 60000 then value = 60000 end
    return mfloor(value)
end

function State.Soundboard(src, locationId, soundKey)
    local location = State.locations[locationId]
    if not location then return false, 'unknown_location' end
    if location.soundboard == false then return false, 'soundboard_disabled' end

    local entry = Config.GetSoundboardEntry(soundKey)
    if not entry then return false, 'unknown_sound' end

    local runtimeEntry = ensureRuntime(locationId)
    local stamp = now()
    local cooldown = soundboardCooldown()

    local lastPlayer = src > 0 and runtimeEntry.sfxPlayer[src] or nil
    if lastPlayer and (stamp - lastPlayer) < cooldown then return false, 'cooldown' end

    local lastKey = runtimeEntry.sfxKey[soundKey]
    if lastKey and (stamp - lastKey) < cooldown then return false, 'cooldown' end

    if src > 0 then runtimeEntry.sfxPlayer[src] = stamp end
    runtimeEntry.sfxKey[soundKey] = stamp

    local x, y, z = readXYZ(location.coords)
    local payload = {
        locationId = locationId,
        soundKey = soundKey,
        coords = x and { x = x, y = y, z = z } or nil,
    }

    local recipients = State.Recipients(locationId)
    for i = 1, #recipients do
        TriggerClientEvent('nexdev_djsystem:cl:soundboard', recipients[i], payload)
    end

    return true
end

CreateThread(function()
    while true do
        Wait(ENGINE_TICK_MS)

        local stamp = now()
        local idleLimit = djIdleMs()
        local resyncLimit = resyncMs()

        for locationId, state in pairs(State.states) do
            local entry = ensureRuntime(locationId)
            local dirty = false
            local trackChanged = false

            if state.dj then
                local holder = state.dj.serverId
                if not isConnected(holder) then
                    releaseDJ(locationId, 'dropped', true)
                    dirty = true
                elseif not State.HasSession(holder, locationId) then
                    releaseDJ(locationId, 'session_closed')
                    dirty = true
                elseif (stamp - (entry.lastControl or 0)) >= idleLimit then
                    releaseDJ(locationId, 'timeout')
                    dirty = true
                end
            end

            local track = state.track
            if state.playing and not state.paused and track then
                local duration = tonumber(track.duration) or 0
                if duration > 0 and livePosition(state, stamp) >= duration then
                    local changed, advanced = advance(locationId, false)
                    if changed then
                        dirty = true
                        trackChanged = trackChanged or advanced
                    end
                end
            end

            if dirty then
                State.Broadcast(locationId, trackChanged)
                entry.lastTick = stamp
            elseif state.playing and (stamp - (entry.lastTick or 0)) >= resyncLimit then
                entry.lastTick = stamp
                State.Tick(locationId)
            end
        end
    end
end)

CreateThread(function()
    while true do
        Wait(SESSION_SWEEP_MS)

        local requirePresence = not (Config and Config.RequirePresence == false)

        for locationId, bucket in pairs(State.sessions) do
            local doomed, count = {}, 0

            for src in pairs(bucket) do
                local reason

                if not isConnected(src) then
                    reason = 'dropped'
                elseif not State.locations[locationId] then
                    reason = 'location_removed'
                elseif requirePresence and not playerAlive(src) then
                    reason = 'died'
                elseif not Sec.ProximityCheck(src, locationId) then
                    reason = 'out_of_range'
                end

                if reason then
                    count = count + 1
                    doomed[count] = { src = src, reason = reason }
                end
            end

            for i = 1, count do
                local victim = doomed[i]
                State.CloseSession(victim.src, locationId, victim.reason)

                if victim.reason ~= 'dropped' then
                    log(victim.src, 'session:close', sformat('%s (%s)', locationId, victim.reason))
                end
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    State.PlayerDropped(source)
end)

CreateThread(function()
    local configured = State.LoadConfigLocations()
    State.SendLocations()

    Utils.Debug(('loaded %d config location(s)'):format(configured))

    if DB and type(DB.OnReady) == 'function' then
        DB.OnReady(function()
            local persisted = State.LoadDatabaseLocations()
            State.SendLocations()

            local total = 0
            for _ in pairs(State.locations) do total = total + 1 end

            log(0, 'boot', tr('resource.loaded', 'DJ system loaded with %s locations.', tostring(total)))
            Utils.Debug(('loaded %d database location(s)'):format(persisted))
        end)
    end
end)

CreateThread(function()
    while true do
        Wait(30000)

        for locationId, bucket in pairs(State.sessions) do
            for src in pairs(bucket) do
                State.SendPermissions(src, locationId)
            end
        end
    end
end)
