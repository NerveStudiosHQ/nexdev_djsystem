DJ = {}

local type, pairs, ipairs, pcall, tonumber, tostring = type, pairs, ipairs, pcall, tonumber, tostring
local mfloor, mmin, mmax, mhuge = math.floor, math.min, math.max, math.huge

local KVP_KEY            = 'nexdev_djsystem:settings'
local KEYBIND_NAME       = 'nexdev_djsystem_panel'
local RADIAL_MENU_ID     = 'nexdev_djsystem_radial'
local RADIAL_ITEM_ID     = 'nexdev_djsystem'
local STREAMER_COMMAND   = 'djstreamer'

local BOOTSTRAP_STEP_MS  = 2500
local BOOTSTRAP_MAX_MS   = 30000
local SESSION_TICK_MS    = 500
local RADIAL_TICK_MS     = 1000
local CONTROL_COALESCE_MS = 150
local CONTROL_MIN_GAP_MS = 90
local PROXIMITY_MAX      = 250.0
local MAX_TRACK_INDEX    = 192
local TRACK_INDEX_TTL_MS = 600000
local PLAYLIST_LOAD_TTL_MS = 15000

local ANCHORS = {
    ['top-left'] = true,    ['top'] = true,    ['top-right'] = true,
    ['left'] = true,        ['center'] = true, ['right'] = true,
    ['bottom-left'] = true, ['bottom'] = true, ['bottom-right'] = true,
}

local EMPTY_PERMISSIONS = {
    canControl = false, canManageQueue = false, canEffects = false,
    canPlaylists = false, canSoundboard = false, isAdmin = false, isDJ = false,
}

DJ.locations = {}
DJ.locationById = {}
DJ.states = {}
DJ.session = nil
DJ.permissions = Utils.DeepClone(EMPTY_PERMISSIONS)
DJ.permissionsById = {}
DJ.settings = {}
DJ.serverSettings = {}
DJ.clockDelta = 0
DJ.clockSynced = false
DJ.ready = false

DJ.trackIndex = {}

local locationPoints = {}
local locationRadius = {}
local localClocks = {}
local pendingPlaylistLoads = {}
local sessionOpeningAt = 0
local sessionClosing = {}
local controlQueue = {}
local controlPending = false
local controlLastSent = {}
local radialAdded = false
local radialRegistered = false
local flushControls

function DJ.Locale(key, fallback, ...)
    if type(locale) == 'function' then
        local ok, text = pcall(locale, key, ...)
        if ok and type(text) == 'string' and #text > 0 and text ~= key then return text end
    end
    if select('#', ...) > 0 then
        local ok, formatted = pcall(string.format, fallback, ...)
        if ok then return formatted end
    end
    return fallback
end

local tr = DJ.Locale

function DJ.Notify(notifyType, key, fallback, ...)
    local message = tr(key, fallback, ...)
    if Framework and type(Framework.Notify) == 'function' then
        pcall(Framework.Notify, notifyType, message)
        return
    end
    if lib and type(lib.notify) == 'function' then
        pcall(lib.notify, { title = 'DJ system', description = message, type = notifyType })
    end
end

local function moduleHas(moduleName, fnName)
    local module = _G[moduleName]
    return type(module) == 'table' and type(module[fnName]) == 'function'
end

local function moduleCall(moduleName, fnName, ...)
    local module = _G[moduleName]
    if type(module) ~= 'table' then return nil end

    local fn = module[fnName]
    if type(fn) ~= 'function' then return nil end

    local results = table.pack(pcall(fn, ...))
    if not results[1] then
        Utils.Debug(('%s.%s failed: %s'):format(moduleName, fnName, tostring(results[2])))
        return nil
    end

    return table.unpack(results, 2, results.n)
end

DJ.ModuleCall = moduleCall
DJ.ModuleHas = moduleHas

local function playerCoords()
    local ped = (cache and cache.ped) or PlayerPedId()
    if not ped or ped == 0 or not DoesEntityExist(ped) then
        ped = PlayerPedId()
        if not ped or ped == 0 or not DoesEntityExist(ped) then return nil end
    end
    return GetEntityCoords(ped), ped
end

local function localServerId()
    local id = cache and cache.serverId
    if type(id) == 'number' and id > 0 then return id end
    return GetPlayerServerId(PlayerId())
end

local function finite(value, fallback)
    value = tonumber(value)
    if not value or value ~= value or value == mhuge or value == -mhuge then return fallback end
    return value
end

local function configNumber(path, key, fallback)
    local holder = Config and Config[path]
    if type(holder) ~= 'table' then return fallback end
    return finite(holder[key], fallback)
end

local function sessionRange()
    return finite(Config and Config.SessionRange, 12.0)
end

local function defaultSettings()
    local ui = (Config and Config.UI) or {}
    local accent = type(ui.accent) == 'string' and ui.accent or '#7c5cff'
    local r, g, b = Utils.HexToRgb(accent)

    local blur = 18.0
    if ui.blur == false then
        blur = 0.0
    elseif type(ui.blur) == 'number' then
        blur = Utils.Clamp(finite(ui.blur, 18.0), 0.0, 40.0)
    end

    return {
        accent = r and Utils.RgbToHex(r, g, b) or '#7c5cff',
        scale = Utils.Clamp(finite(ui.scale, 1.0), 0.7, 1.4),
        anchor = ANCHORS[ui.anchor] and ui.anchor or 'center',
        pos = { x = 0, y = 0 },
        blur = blur,
        compact = ui.compact == true,
        streamerMode = (Config and Config.StreamerModeDefault) == true,
        reduceMotion = ui.reduceMotion == true,
        visualizer = ui.visualizer ~= false,
        localVolume = 1.0,
    }
end

function DJ.NormalizeSettings(raw)
    local out = defaultSettings()
    if type(raw) ~= 'table' then return out end

    local r, g, b = Utils.HexToRgb(raw.accent)
    if r then out.accent = Utils.RgbToHex(r, g, b) end

    local okScale, scale = Validation.number(raw.scale, 0.7, 1.4)
    if okScale then out.scale = Utils.Round(scale, 2) end

    local okAnchor, anchor = Validation.enum(raw.anchor, ANCHORS)
    if okAnchor then out.anchor = anchor end

    if type(raw.pos) == 'table' then
        local okX, px = Validation.number(raw.pos.x, -2000.0, 2000.0)
        local okY, py = Validation.number(raw.pos.y, -2000.0, 2000.0)
        if okX and okY then
            out.pos = { x = mfloor(px + 0.5), y = mfloor(py + 0.5) }
        end
    end

    local okBlur, blur = Validation.number(raw.blur, 0.0, 40.0)
    if okBlur then
        out.blur = Utils.Round(blur, 0)
    elseif type(raw.blur) == 'boolean' then
        out.blur = raw.blur and 18.0 or 0.0
    end

    local okCompact, compact = Validation.boolean(raw.compact)
    if okCompact then out.compact = compact end

    local okStreamer, streamer = Validation.boolean(raw.streamerMode)
    if okStreamer then out.streamerMode = streamer end

    local okMotion, motion = Validation.boolean(raw.reduceMotion)
    if okMotion then out.reduceMotion = motion end

    local okVisualizer, visualizer = Validation.boolean(raw.visualizer)
    if okVisualizer then out.visualizer = visualizer end

    local okVolume, volume = Validation.number(raw.localVolume, 0.0, 1.0)
    if okVolume then out.localVolume = Utils.Round(volume, 3) end

    return out
end

DJ.settings = DJ.NormalizeSettings(nil)

local function persistSettings()
    local encoded = Utils.SafeJsonEncode(DJ.settings, '')
    if #encoded == 0 then return false end

    local ok = pcall(function()
        SetResourceKvp(KVP_KEY, encoded)
    end)

    return ok
end

local function loadSettings()
    local stored
    local ok, raw = pcall(GetResourceKvpString, KVP_KEY)
    if ok and type(raw) == 'string' and #raw > 0 then
        stored = Utils.SafeJsonDecode(raw, nil)
    end

    DJ.settings = DJ.NormalizeSettings(stored)
    return DJ.settings
end

local function applyLocalVolume()
    if moduleHas('Audio', 'SetMasterVolume') then
        moduleCall('Audio', 'SetMasterVolume', DJ.settings.localVolume)
        return
    end
    moduleCall('Audio', 'SetLocalVolume', DJ.settings.localVolume)
end

function DJ.ApplySettings(raw, skipPersist)
    local previous = DJ.settings
    DJ.settings = DJ.NormalizeSettings(raw)

    if not skipPersist then persistSettings() end

    moduleCall('Audio', 'SetStreamerMode', DJ.settings.streamerMode)
    applyLocalVolume()

    if previous and previous.streamerMode ~= DJ.settings.streamerMode then
        Utils.Debug('streamer mode ->', tostring(DJ.settings.streamerMode))
    end

    moduleCall('NUI', 'SetLocalSettings', DJ.settings)
    moduleCall('NUI', 'Push', true)

    return DJ.settings
end

function DJ.SetStreamerMode(enabled)
    local ok, clean = Validation.boolean(enabled)
    if not ok then clean = not DJ.settings.streamerMode end

    local updated = Utils.DeepClone(DJ.settings)
    updated.streamerMode = clean
    DJ.ApplySettings(updated)

    if clean then
        DJ.Notify('inform', 'notify.streamer_mode_on',
            'Streamer mode is on. Track titles and artwork are hidden.')
    else
        DJ.Notify('inform', 'notify.streamer_mode_off', 'Streamer mode is off.')
    end
end

function DJ.IsStreamerMode()
    return DJ.settings.streamerMode == true
end

local function readPoint(value)
    if type(value) ~= 'table' then return nil end
    local x = finite(value.x, nil)
    local y = finite(value.y, nil)
    local z = finite(value.z, nil)
    if not x or not y or not z then return nil end
    return vec3(x, y, z)
end

local function indexLocation(location)
    local points, count = {}, 0

    local anchor = readPoint(location.coords)
    if anchor then
        count = count + 1
        points[count] = anchor
    end

    local largest = 0.0
    local soundPoints = location.soundPoints

    if type(soundPoints) == 'table' then
        local total = #soundPoints
        if total > 32 then total = 32 end

        for i = 1, total do
            local entry = soundPoints[i]
            if type(entry) == 'table' then
                local point = readPoint(entry.coords or entry)
                if point then
                    count = count + 1
                    points[count] = point
                end

                local reach = finite(entry.distance, 0.0)
                if reach > largest then largest = reach end
            end
        end
    end

    local radius = largest + 5.0
    local base = sessionRange()
    if base > radius then radius = base end
    if radius > PROXIMITY_MAX then radius = PROXIMITY_MAX end

    locationPoints[location.id] = points
    locationRadius[location.id] = radius
end

function DJ.SetLocations(list)
    local locations, byId = {}, {}
    local count = 0

    if type(list) == 'table' then
        local total = #list
        if total > 512 then total = 512 end

        for i = 1, total do
            local location = list[i]
            if type(location) == 'table' then
                local ok, id = Validation.locationId(location.id)
                if ok and not byId[id] then
                    location.id = id
                    count = count + 1
                    locations[count] = location
                    byId[id] = location
                end
            end
        end
    end

    DJ.locations = locations
    DJ.locationById = byId

    locationPoints = {}
    locationRadius = {}
    for i = 1, count do
        indexLocation(locations[i])
    end

    for id in pairs(DJ.states) do
        if not byId[id] then
            DJ.states[id] = nil
            localClocks[id] = nil
            pendingPlaylistLoads[id] = nil
            moduleCall('Audio', 'Stop', id)
        end
    end
    for id in pairs(DJ.permissionsById) do
        if not byId[id] then DJ.permissionsById[id] = nil end
    end

    moduleCall('Audio', 'OnLocations')
    moduleCall('SoundPoints', 'Rebuild')
    moduleCall('Booth', 'Rebuild')
    moduleCall('NUI', 'SetLocations', locations)

    if DJ.session and not byId[DJ.session] then
        DJ.Notify('inform', 'notify.location_unknown', 'That location no longer exists.')
        DJ.Close('removed')
    end

    Utils.Debug('locations ->', count)
    return count
end

function DJ.GetLocation(locationId)
    if type(locationId) ~= 'string' then return nil end
    return DJ.locationById[locationId]
end

function DJ.GetLocations()
    return DJ.locations
end

function DJ.GetPermissions(locationId)
    if type(locationId) ~= 'string' then return nil end
    return DJ.permissionsById[locationId]
end

function DJ.Radius(locationId)
    return locationRadius[locationId] or sessionRange()
end

function DJ.DistanceTo(locationId, coords)
    local points = locationPoints[locationId]
    if not points or #points == 0 then return nil end

    coords = coords or playerCoords()
    if not coords then return nil end

    local best
    for i = 1, #points do
        local distance = #(coords - points[i])
        if not best or distance < best then best = distance end
    end

    return best
end

function DJ.Nearest(maxDistance)
    local coords = playerCoords()
    if not coords then return nil end

    local bestId, bestDistance

    for i = 1, #DJ.locations do
        local location = DJ.locations[i]
        local limit = maxDistance or DJ.Radius(location.id)
        local distance = DJ.DistanceTo(location.id, coords)

        if distance and distance <= limit and (not bestDistance or distance < bestDistance) then
            bestId, bestDistance = location.id, distance
        end
    end

    return bestId, bestDistance
end

function DJ.CanLikelyUse(locationId)
    if not DJ.locationById[locationId] then return false end

    local permissions = DJ.permissionsById[locationId]
    if permissions then
        return permissions.canControl or permissions.canManageQueue or permissions.canEffects
            or permissions.canPlaylists or permissions.canSoundboard or permissions.isAdmin
    end

    return true
end

local function presenceExempt(locationId)
    if Config.RequirePresence ~= false then return false end

    local server = DJ.serverSettings
    if type(server) == 'table' and (server.isCreator == true or server.isAdmin == true) then
        return true
    end

    local permissions = DJ.permissionsById[locationId]
    return (permissions and permissions.isAdmin) == true
end

local function withinRange(locationId, coords)
    if presenceExempt(locationId) then return true end

    local distance = DJ.DistanceTo(locationId, coords)
    return distance ~= nil and distance <= DJ.Radius(locationId)
end

local function pruneTrackIndex()
    local count = 0
    for _ in pairs(DJ.trackIndex) do count = count + 1 end
    if count <= MAX_TRACK_INDEX then return end

    local cutoff = GetGameTimer() - TRACK_INDEX_TTL_MS
    for uid, entry in pairs(DJ.trackIndex) do
        if entry.stamp < cutoff then DJ.trackIndex[uid] = nil end
    end

    local remaining, order = 0, {}
    for uid, entry in pairs(DJ.trackIndex) do
        remaining = remaining + 1
        order[remaining] = { uid = uid, stamp = entry.stamp }
    end
    if remaining <= MAX_TRACK_INDEX then return end

    table.sort(order, function(a, b) return a.stamp < b.stamp end)
    for i = 1, remaining - MAX_TRACK_INDEX do
        DJ.trackIndex[order[i].uid] = nil
    end
end

local function rememberTrack(uid, locationId, token)
    if type(uid) ~= 'string' or #uid == 0 then return end

    local entry = DJ.trackIndex[uid]
    if not entry then
        entry = { stamp = GetGameTimer() }
        DJ.trackIndex[uid] = entry
        pruneTrackIndex()
    end

    entry.locationId = locationId
    entry.stamp = GetGameTimer()

    if type(token) == 'string' and #token >= 8 then
        entry.token = token
        entry.spent = nil
    end
end

function DJ.ConsumeToken(uid)
    local entry = type(uid) == 'string' and DJ.trackIndex[uid] or nil
    if not entry then return nil, nil end

    local token = entry.token
    entry.token = nil
    if token then entry.spent = true end

    return token, entry.locationId
end

function DJ.TrackLocation(uid)
    local entry = type(uid) == 'string' and DJ.trackIndex[uid] or nil
    return entry and entry.locationId or nil
end

local function armPlaylistLoad(locationId)
    local known = {}

    local state = DJ.states[locationId]
    if state then
        if state.track then known[state.track.uid] = true end
        for i = 1, #state.queue do known[state.queue[i].uid] = true end
    end

    pendingPlaylistLoads[locationId] = { known = known, stamp = GetGameTimer() }
end

local function consumePlaylistLoad(locationId, state)
    local pending = pendingPlaylistLoads[locationId]
    if not pending then return end

    pendingPlaylistLoads[locationId] = nil
    if (GetGameTimer() - pending.stamp) > PLAYLIST_LOAD_TTL_MS then return end

    local function mark(track)
        if not track or pending.known[track.uid] then return end

        rememberTrack(track.uid, locationId)

        local entry = DJ.trackIndex[track.uid]
        if entry then entry.queued = true end
    end

    mark(state.track)
    for i = 1, #state.queue do mark(state.queue[i]) end
end

local function sanitizeTrack(raw)
    if type(raw) ~= 'table' then return nil end
    if type(raw.uid) ~= 'string' or #raw.uid == 0 then return nil end

    return {
        uid = raw.uid,
        kind = raw.kind == 'youtube' and 'youtube' or 'direct',
        id = type(raw.id) == 'string' and raw.id or nil,
        url = type(raw.url) == 'string' and raw.url or '',
        title = type(raw.title) == 'string' and raw.title or '',
        thumbnail = type(raw.thumbnail) == 'string' and raw.thumbnail or nil,
        duration = mmax(0, finite(raw.duration, 0)),
        addedBy = type(raw.addedBy) == 'string' and raw.addedBy or '',
    }
end

local function sanitizeState(raw, locationId)
    if type(raw) ~= 'table' then return nil end

    local maxQueue = mfloor(configNumber('Security', 'maxQueue', 100))
    if maxQueue < 1 then maxQueue = 1 elseif maxQueue > 500 then maxQueue = 500 end

    local queue = {}
    if type(raw.queue) == 'table' then
        local total = #raw.queue
        if total > maxQueue then total = maxQueue end
        local count = 0
        for i = 1, total do
            local track = sanitizeTrack(raw.queue[i])
            if track then
                count = count + 1
                queue[count] = track
            end
        end
    end

    local dj
    if type(raw.dj) == 'table' then
        local serverId = mfloor(finite(raw.dj.serverId, 0))
        if serverId > 0 then
            dj = { serverId = serverId, name = type(raw.dj.name) == 'string' and raw.dj.name or '' }
        end
    end

    local effects = raw.effects
    if type(effects) ~= 'table' then
        local ok, fallback = Validation.effects({})
        effects = ok and fallback or {}
    end

    return {
        locationId = locationId,
        playing = raw.playing == true,
        paused = raw.paused == true,
        track = sanitizeTrack(raw.track),
        position = mmax(0.0, finite(raw.position, 0.0)),
        stamp = finite(raw.stamp, 0),
        volume = Utils.Clamp(finite(raw.volume, 0.5), 0.0, 1.0),
        distance = Utils.Clamp(finite(raw.distance, 30.0),
            configNumber('Audio', 'minDistance', 2.0), configNumber('Audio', 'maxDistance', 120.0)),
        falloff = Validation.FALLOFFS[raw.falloff] and raw.falloff or 'linear',
        loop = Validation.LOOP_MODES[raw.loop] and raw.loop or 'off',
        shuffle = raw.shuffle == true,
        queue = queue,
        dj = dj,
        effects = effects,
        listeners = mmax(0, mfloor(finite(raw.listeners, 0))),
    }
end

local function normalizePermissions(raw)
    local out = Utils.DeepClone(EMPTY_PERMISSIONS)
    if type(raw) ~= 'table' then return out end

    for key in pairs(EMPTY_PERMISSIONS) do
        out[key] = raw[key] == true
    end

    return out
end

local function applyState(locationId, rawState, serverNow, token)
    local state = sanitizeState(rawState, locationId)
    if not state then return nil end

    local clientNow = GetGameTimer()

    if type(serverNow) == 'number' and serverNow == serverNow and serverNow > 0 then
        DJ.clockDelta = serverNow - clientNow
        DJ.clockSynced = true
    end

    local previous = DJ.states[locationId]
    local previousUid = previous and previous.track and previous.track.uid or nil

    DJ.states[locationId] = state

    local base = state.position
    if serverNow and state.playing and not state.paused then
        local elapsed = (serverNow - state.stamp) / 1000.0
        if elapsed > 0 then base = base + elapsed end
    end
    localClocks[locationId] = { stamp = clientNow, base = base }

    if state.track then
        rememberTrack(state.track.uid, locationId, token)
    end

    consumePlaylistLoad(locationId, state)

    moduleCall('Audio', 'OnState', locationId, state, serverNow, token)
    moduleCall('Effects', 'OnEffects', locationId, state.effects)

    local currentUid = state.track and state.track.uid or nil
    if currentUid ~= previousUid then
        Utils.Debug('track changed at', locationId, tostring(currentUid))
    end

    if DJ.session == locationId then
        moduleCall('NUI', 'Push', true)
    end

    return state
end

DJ.ApplyState = applyState

function DJ.GetState(locationId)
    if type(locationId) ~= 'string' then return nil end
    return DJ.states[locationId]
end

function DJ.Position(locationId)
    local state = type(locationId) == 'string' and DJ.states[locationId] or nil
    if not state then return 0.0 end

    local position

    if DJ.clockSynced then
        position = state.position
        if state.playing and not state.paused then
            local elapsed = (GetGameTimer() + DJ.clockDelta - state.stamp) / 1000.0
            if elapsed > 0 then position = position + elapsed end
        end
    else
        local clock = localClocks[locationId]
        position = clock and clock.base or state.position
        if clock and state.playing and not state.paused then
            local elapsed = (GetGameTimer() - clock.stamp) / 1000.0
            if elapsed > 0 then position = position + elapsed end
        end
    end

    if position < 0 then position = 0.0 end

    local duration = state.track and state.track.duration or 0
    if duration > 0 and position > duration then position = duration end

    return position
end

function DJ.IsPlaying(locationId)
    local state = type(locationId) == 'string' and DJ.states[locationId] or nil
    return (state and state.playing and not state.paused) == true
end

function DJ.IsOpen()
    return moduleCall('NUI', 'IsOpen') == true
end

function DJ.Open(locationId, silent)
    if type(locationId) ~= 'string' then return false end

    if sessionOpeningAt > 0 and (GetGameTimer() - sessionOpeningAt) < 15000 then return false end

    if moduleCall('Creator', 'IsActive') == true then return false end

    local location = DJ.locationById[locationId]
    if not location then
        DJ.Notify('error', 'notify.location_unknown', 'That location no longer exists.')
        return false
    end

    if not withinRange(locationId) then
        DJ.Notify('error', 'notify.not_in_range', 'You are too far from the booth.')
        return false
    end

    sessionOpeningAt = GetGameTimer()
    local ok, response = pcall(lib.callback.await, 'nexdev_djsystem:sv:openSession', false, {
        locationId = locationId,
    })
    sessionOpeningAt = 0

    if not ok then
        Utils.Debug('openSession callback failed:', tostring(response))
        DJ.Notify('error', 'error.generic', 'Something went wrong.')
        return false
    end

    if type(response) ~= 'table' or type(response.state) ~= 'table' then
        DJ.Notify('error', 'notify.no_permission', 'You are not allowed to do that here.')
        return false
    end

    local previous = DJ.session
    if previous and previous ~= locationId and not sessionClosing[previous] then
        sessionClosing[previous] = true
        CreateThread(function()
            pcall(lib.callback.await, 'nexdev_djsystem:sv:closeSession', false, { locationId = previous })
            sessionClosing[previous] = nil
        end)
    end

    DJ.session = locationId
    DJ.permissions = normalizePermissions(response.permissions)
    DJ.permissionsById[locationId] = DJ.permissions

    applyState(locationId, response.state)

    if not silent then
        moduleCall('NUI', 'SetVisible', true)
    end
    moduleCall('NUI', 'Push', true)

    Utils.Debug('session opened at', locationId)
    return true
end

function DJ.OpenNearest()
    if not DJ.ready then
        DJ.Notify('inform', 'error.generic', 'Something went wrong.')
        return false
    end

    local locationId = DJ.Nearest()
    if not locationId then
        DJ.Notify('error', 'notify.no_location_nearby', 'There is no DJ booth nearby.')
        return false
    end

    return DJ.Open(locationId)
end

function DJ.Close(reason)
    local locationId = DJ.session

    DJ.session = nil
    DJ.permissions = Utils.DeepClone(EMPTY_PERMISSIONS)

    moduleCall('NUI', 'SetVisible', false)

    if not locationId then return false end
    if sessionClosing[locationId] then return true end

    sessionClosing[locationId] = true
    CreateThread(function()
        pcall(lib.callback.await, 'nexdev_djsystem:sv:closeSession', false, { locationId = locationId })
        sessionClosing[locationId] = nil
    end)

    Utils.Debug('session closed at', locationId, tostring(reason or 'user'))
    return true
end

function DJ.Toggle()
    if DJ.IsOpen() then
        DJ.Close('toggle')
        return
    end
    DJ.OpenNearest()
end

local function request(name, payload, fallback)
    local ok, result = pcall(lib.callback.await, name, false, payload)
    if not ok then
        Utils.Debug('callback failed:', name, tostring(result))
        return fallback
    end
    return result
end

DJ.Request = request

local function sendControl(action, value)
    local locationId = DJ.session
    if not locationId then return false end

    local payload = { locationId = locationId, action = action }
    if value ~= nil then payload.value = value end

    return request('nexdev_djsystem:sv:control', payload, false) == true
end

flushControls = function()
    controlPending = false

    local queue = controlQueue
    controlQueue = {}

    for action, entry in pairs(queue) do
        sendControl(action, entry.value)
    end
end

local COALESCED_CONTROLS = { volume = true, distance = true, seek = true }

function DJ.Control(action, value)
    if not DJ.session then return false end
    if type(action) ~= 'string' or not Validation.CONTROL_ACTIONS[action] then return false end

    if COALESCED_CONTROLS[action] then
        controlQueue[action] = { value = value }
        if not controlPending then
            controlPending = true
            SetTimeout(CONTROL_COALESCE_MS, flushControls)
        end
        return true
    end

    local now = GetGameTimer()
    local last = controlLastSent[action]
    if last and (now - last) < CONTROL_MIN_GAP_MS then return false end
    controlLastSent[action] = now

    return sendControl(action, value)
end

function DJ.QuickControl(action)
    if not DJ.session then
        local locationId = DJ.Nearest()
        if not locationId then
            DJ.Notify('error', 'notify.no_location_nearby', 'There is no DJ booth nearby.')
            return false
        end
        if not DJ.Open(locationId, true) then return false end
    end

    return DJ.Control(action)
end

function DJ.QueueAdd(url)
    if not DJ.session then return nil, 'no_session' end
    if type(url) ~= 'string' then return nil, 'not_a_string' end

    local urlOk, descriptor = Validation.url(url)
    if not urlOk then return nil, tostring(descriptor) end

    local response = request('nexdev_djsystem:sv:queueAdd', { locationId = DJ.session, url = url }, false)
    if type(response) ~= 'table' or type(response.track) ~= 'table' then return nil, 'rejected' end

    local track = sanitizeTrack(response.track)
    if track then
        rememberTrack(track.uid, DJ.session, response.token)

        local entry = DJ.trackIndex[track.uid]
        if entry then entry.queued = true end
    end

    return track
end

function DJ.QueueOp(op, index, toIndex)
    if not DJ.session then return false end
    if type(op) ~= 'string' or not Validation.QUEUE_OPS[op] then return false end

    return request('nexdev_djsystem:sv:queueOp', {
        locationId = DJ.session,
        op = op,
        index = index or 0,
        toIndex = toIndex or 0,
    }, false) == true
end

function DJ.SetEffects(effects)
    if not DJ.session then return false end
    if type(effects) ~= 'table' then return false end

    return request('nexdev_djsystem:sv:effects', { locationId = DJ.session, effects = effects }, false) == true
end

function DJ.Soundboard(soundKey)
    if not DJ.session then return false end
    if type(soundKey) ~= 'string' then return false end

    return request('nexdev_djsystem:sv:soundboard', { locationId = DJ.session, soundKey = soundKey }, false) == true
end

function DJ.PlaylistList()
    if not DJ.session then return false end

    local result = request('nexdev_djsystem:sv:playlistList', { locationId = DJ.session }, false)
    if type(result) ~= 'table' then return false end

    return result
end

function DJ.PlaylistSave(payload)
    if not DJ.session then return nil end
    if type(payload) ~= 'table' then return nil end
    if type(payload.name) ~= 'string' or #payload.name == 0 then return nil end
    if type(payload.tracks) ~= 'table' or #payload.tracks == 0 then return nil end

    payload.locationId = DJ.session

    local result = request('nexdev_djsystem:sv:playlistSave', payload, false)
    if type(result) ~= 'table' then return nil end

    return result
end

local function rowId(value)
    if type(value) ~= 'number' or value ~= value then return nil end
    if value < 1 or value > 4294967295 or mfloor(value) ~= value then return nil end
    return mfloor(value)
end

function DJ.PlaylistDelete(id)
    id = rowId(id)
    if not id then return false end

    local result = request('nexdev_djsystem:sv:playlistDelete', { id = id, locationId = DJ.session }, false)
    if type(result) ~= 'table' or result.ok ~= true then return false end

    return result
end

function DJ.PlaylistRename(id, name)
    id = rowId(id)
    if not id then return false end
    if type(name) ~= 'string' or #name == 0 then return false end

    local result = request('nexdev_djsystem:sv:playlistRename',
        { id = id, name = name, locationId = DJ.session }, false)
    if type(result) ~= 'table' or result.ok ~= true then return false end

    return result
end

function DJ.PlaylistLoad(id, mode)
    local locationId = DJ.session
    if not locationId then return false end

    id = rowId(id)
    if not id then return false end

    if not Validation.PLAYLIST_MODES[mode] then mode = 'replace' end

    armPlaylistLoad(locationId)

    local accepted = request('nexdev_djsystem:sv:playlistLoad', {
        locationId = locationId,
        id = id,
        mode = mode,
    }, false) == true

    if not accepted then pendingPlaylistLoads[locationId] = nil end

    return accepted
end

local function mayReportMeta(locationId, uid)
    if type(locationId) ~= 'string' then return false end

    local permissions = DJ.permissionsById[locationId]
    if permissions and permissions.canControl then return true end

    local state = DJ.states[locationId]
    local dj = state and state.dj or nil
    if dj and dj.serverId == localServerId() then return true end

    local entry = DJ.trackIndex[uid]
    return (entry and entry.queued) == true
end

function DJ.ReportMeta(uid, duration, title)
    if type(uid) ~= 'string' or #uid == 0 then return false end

    if not mayReportMeta(DJ.TrackLocation(uid) or DJ.session, uid) then return false end

    local token, locationId = DJ.ConsumeToken(uid)

    local known = DJ.trackIndex[uid]
    if not token and not (known and known.spent) then
        local candidate = locationId or DJ.session
        if type(candidate) == 'string' and moduleHas('Audio', 'MetaToken') then
            local audioToken, audioUid = moduleCall('Audio', 'MetaToken', candidate)
            if type(audioToken) == 'string' and audioUid == uid then
                token = audioToken
                locationId = candidate
            end
        end
    end

    if not token then return false end

    locationId = locationId or DJ.session
    if type(locationId) ~= 'string' then return false end

    local payload = {
        locationId = locationId,
        token = token,
        duration = duration,
        uid = uid,
    }
    if type(title) == 'string' and #title > 0 then payload.title = title end

    return request('nexdev_djsystem:sv:reportTrackMeta', payload, false) == true
end

function DJ.ReportEnded(uid, reason)
    if type(uid) ~= 'string' or #uid == 0 then return false end

    local locationId = DJ.TrackLocation(uid) or DJ.session
    if type(locationId) ~= 'string' then return false end

    return request('nexdev_djsystem:sv:trackEnded', {
        locationId = locationId,
        uid = uid,
        reason = type(reason) == 'string' and reason or 'ended',
    }, false) == true
end

function DJ.Refresh()
    local response = request('nexdev_djsystem:sv:getBootstrap', {}, false)
    if type(response) ~= 'table' or type(response.locations) ~= 'table' then return false end

    if type(response.settings) == 'table' then DJ.serverSettings = response.settings end
    DJ.SetLocations(response.locations)
    DJ.ready = true

    return true
end

function DJ.OnFrameworkUpdate()
    moduleCall('NUI', 'Push', true)
end

RegisterNetEvent('nexdev_djsystem:cl:state', function(payload)
    if type(payload) ~= 'table' then return end

    local ok, locationId = Validation.locationId(payload.locationId)
    if not ok then return end

    applyState(locationId, payload.state, payload.serverNow, payload.token)
end)

RegisterNetEvent('nexdev_djsystem:cl:tick', function(payload)
    if type(payload) ~= 'table' then return end

    local ok, locationId = Validation.locationId(payload.locationId)
    if not ok then return end

    local state = DJ.states[locationId]
    if not state then return end

    local clientNow = GetGameTimer()
    local serverNow = finite(payload.serverNow, nil)

    if serverNow and serverNow > 0 then
        DJ.clockDelta = serverNow - clientNow
        DJ.clockSynced = true
    end

    local position = mmax(0.0, finite(payload.position, 0.0))
    local playing = payload.playing == true

    state.position = position
    state.stamp = serverNow or state.stamp
    state.playing = playing
    if playing then state.paused = false end

    localClocks[locationId] = { stamp = clientNow, base = position }

    moduleCall('Audio', 'OnTick', locationId, {
        position = position,
        serverNow = serverNow,
        playing = playing,
    })

    if DJ.session == locationId then
        moduleCall('NUI', 'Push', false)
    end
end)

RegisterNetEvent('nexdev_djsystem:cl:locations', function(payload)
    if type(payload) ~= 'table' then return end
    DJ.SetLocations(payload.locations)
end)

RegisterNetEvent('nexdev_djsystem:cl:effects', function(payload)
    if type(payload) ~= 'table' then return end

    local ok, locationId = Validation.locationId(payload.locationId)
    if not ok then return end

    local effectsOk, effects = Validation.effects(payload.effects)
    if not effectsOk then return end

    local state = DJ.states[locationId]
    if state then state.effects = effects end

    moduleCall('Effects', 'OnEffects', locationId, effects)

    if DJ.session == locationId then
        moduleCall('NUI', 'Push', true)
    end
end)

RegisterNetEvent('nexdev_djsystem:cl:permissions', function(payload)
    if type(payload) ~= 'table' then return end

    local ok, locationId = Validation.locationId(payload.locationId)
    if not ok then return end

    local permissions = normalizePermissions(payload.permissions)
    DJ.permissionsById[locationId] = permissions

    moduleCall('Booth', 'OnPermissions', locationId, permissions)

    if DJ.session == locationId then
        DJ.permissions = permissions
        moduleCall('NUI', 'Push', true)
    end
end)

local SESSION_CLOSE_REASONS = {
    out_of_range     = { 'notify.session_lost', 'You walked away from the booth.' },
    range            = { 'notify.session_lost', 'You walked away from the booth.' },
    died             = { 'notify.session_closed', 'Disconnected from the booth.' },
    death            = { 'notify.session_closed', 'Disconnected from the booth.' },
    location_removed = { 'notify.location_unknown', 'That location no longer exists.' },
    removed          = { 'notify.location_unknown', 'That location no longer exists.' },
}

local function closeReasonMessage(reason)
    local known = type(reason) == 'string' and SESSION_CLOSE_REASONS[reason] or nil
    if known then return known[1], known[2] end

    if type(reason) == 'string' and #reason > 0 and #reason <= 64 then
        local words = reason:gsub('[_%-]+', ' '):gsub('%s+', ' '):match('^%s*(.-)%s*$')
        if #words > 0 then
            return 'notify.session_closed_reason', '%s', words:sub(1, 1):upper() .. words:sub(2) .. '.'
        end
    end

    return 'notify.session_closed', 'Disconnected from the booth.'
end

RegisterNetEvent('nexdev_djsystem:cl:sessionClosed', function(payload)
    if type(payload) ~= 'table' then return end

    local ok, locationId = Validation.locationId(payload.locationId)
    if not ok then return end

    pendingPlaylistLoads[locationId] = nil

    if DJ.session ~= locationId then return end

    DJ.session = nil
    DJ.permissions = Utils.DeepClone(EMPTY_PERMISSIONS)

    pcall(SetNuiFocus, false, false)
    pcall(SetNuiFocusKeepInput, false)
    moduleCall('NUI', 'SetVisible', false)

    DJ.Notify('inform', closeReasonMessage(payload.reason))

    Utils.Debug('server closed the session at', locationId, tostring(payload.reason or 'closed'))
end)

RegisterNetEvent('nexdev_djsystem:cl:soundboard', function(payload)
    if type(payload) ~= 'table' then return end

    local ok, locationId = Validation.locationId(payload.locationId)
    if not ok then return end

    local keyOk, soundKey = Validation.text(payload.soundKey, 32)
    if not keyOk or #soundKey == 0 then return end

    local entry = Config.GetSoundboardEntry(soundKey)
    if not entry then return end

    local coords = readPoint(payload.coords)
    if not coords then
        local points = locationPoints[locationId]
        coords = points and points[1] or nil
    end

    if DJ.settings.streamerMode then return end

    if moduleHas('Audio', 'OnSoundboard') then
        moduleCall('Audio', 'OnSoundboard', locationId, soundKey, coords)
        return
    end

    if moduleHas('Audio', 'PlaySfx') then
        moduleCall('Audio', 'PlaySfx', entry.url, entry.volume, coords, locationId)
        return
    end

    if not coords then return end

    local listener = playerCoords()
    if not listener then return end

    local distance = #(listener - coords)
    local range = DJ.Radius(locationId)
    if distance > range then return end

    local gain = Utils.Clamp(finite(entry.volume, 0.7), 0.0, 1.0)
        * (1.0 - (distance / mmax(range, 1.0)))
        * Utils.Clamp(DJ.settings.localVolume, 0.0, 1.0)

    if gain <= 0.01 then return end

    moduleCall('NUI', 'AudioSfx', entry.url, gain)
end)

RegisterNetEvent('nexdev_djsystem:cl:openNearest', function(payload)
    local locationId = type(payload) == 'table' and payload.locationId or nil
    if type(locationId) == 'string' then
        DJ.Open(locationId)
        return
    end
    DJ.OpenNearest()
end)

local function registerRadial()
    if radialRegistered then return end
    if not (lib and type(lib.registerRadial) == 'function') then return end

    local ok = pcall(lib.registerRadial, {
        id = RADIAL_MENU_ID,
        items = {
            {
                label = tr('menu.open_panel', 'Open the DJ panel'),
                icon = 'sliders',
                onSelect = function() DJ.OpenNearest() end,
            },
            {
                label = tr('target.take_over', 'Skip track'),
                icon = 'forward-step',
                onSelect = function() DJ.QuickControl('next') end,
            },
            {
                label = tr('target.stop_music', 'Stop the music'),
                icon = 'stop',
                onSelect = function() DJ.QuickControl('stop') end,
            },
            {
                label = tr('notify.streamer_mode_on', 'Streamer mode'),
                icon = 'eye-slash',
                onSelect = function() DJ.SetStreamerMode(not DJ.settings.streamerMode) end,
            },
        },
    })

    radialRegistered = ok == true or ok == nil
end

local function setRadialVisible(visible)
    if not radialRegistered then return end
    if visible == radialAdded then return end

    if visible then
        if type(lib.addRadialItem) ~= 'function' then return end
        pcall(lib.addRadialItem, {
            id = RADIAL_ITEM_ID,
            label = tr('resource.name', 'DJ system'),
            icon = 'compact-disc',
            menu = RADIAL_MENU_ID,
        })
        radialAdded = true
        return
    end

    if type(lib.removeRadialItem) == 'function' then
        pcall(lib.removeRadialItem, RADIAL_ITEM_ID)
    end
    radialAdded = false
end

local function registerInput()
    if type(Config.Command) == 'string' and #Config.Command > 0 then
        RegisterCommand(Config.Command, function()
            DJ.Toggle()
        end, false)

        pcall(TriggerEvent, 'chat:addSuggestion', '/' .. Config.Command,
            tr('command.dj_help', 'Open the DJ panel for the nearest booth'))
    end

    RegisterCommand(STREAMER_COMMAND, function()
        DJ.SetStreamerMode(not DJ.settings.streamerMode)
    end, false)

    pcall(TriggerEvent, 'chat:addSuggestion', '/' .. STREAMER_COMMAND,
        tr('notify.streamer_mode_on', 'Hide track titles and mute the DJ audio locally'))

    if type(Config.OpenKey) == 'string' and #Config.OpenKey > 0
        and lib and type(lib.addKeybind) == 'function' then
        pcall(lib.addKeybind, {
            name = KEYBIND_NAME,
            description = tr('command.dj_help', 'Open the DJ panel for the nearest booth'),
            defaultKey = Config.OpenKey,
            onPressed = function()
                DJ.Toggle()
            end,
        })
    end
end

local function sessionWatchdog()
    while true do
        local sleep = 1000

        local locationId = DJ.session
        if locationId then
            sleep = SESSION_TICK_MS

            if not DJ.locationById[locationId] then
                DJ.Close('removed')
            else
                local coords, ped = playerCoords()

                if Config.RequirePresence ~= false and ped and IsEntityDead(ped) then
                    DJ.Notify('inform', 'notify.session_closed', 'Disconnected from the booth.')
                    DJ.Close('death')

                elseif not coords and not presenceExempt(locationId) then
                    DJ.Close('no_ped')

                elseif not withinRange(locationId, coords) then
                    DJ.Notify('inform', 'notify.session_lost', 'You walked away from the booth.')
                    DJ.Close('range')
                end
            end
        end

        Wait(sleep)
    end
end

local function radialWatchdog()
    while true do
        Wait(RADIAL_TICK_MS)

        if DJ.ready and radialRegistered then
            local visible = false

            if moduleCall('Creator', 'IsActive') ~= true then
                local locationId = DJ.Nearest()
                visible = locationId ~= nil and DJ.CanLikelyUse(locationId)
            end

            setRadialVisible(visible)
        end
    end
end

CreateThread(function()
    -- The locale module is declared in fxmanifest (`ox_lib 'locale'`), which loads and
    -- populates the dictionary before this runs. Calling lib.locale() again here would
    -- only wipe and re-read it.

    loadSettings()
    moduleCall('Audio', 'SetStreamerMode', DJ.settings.streamerMode)
    applyLocalVolume()

    registerInput()
    registerRadial()

    CreateThread(sessionWatchdog)
    CreateThread(radialWatchdog)

    local attempt = 0
    while not DJ.ready do
        attempt = attempt + 1

        if DJ.Refresh() then
            Utils.Debug('bootstrap complete after', attempt, 'attempt(s)')
            break
        end

        local delay = mmin(BOOTSTRAP_STEP_MS * attempt, BOOTSTRAP_MAX_MS)
        Wait(delay)
    end

    moduleCall('NUI', 'SetLocalSettings', DJ.settings)
end)

if Framework and type(Framework.OnReady) == 'function' then
    Framework.OnReady(function()
        Wait(1500)
        DJ.Refresh()
    end)
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    pcall(SetNuiFocus, false, false)
    pcall(SetNuiFocusKeepInput, false)

    moduleCall('NUI', 'SetVisible', false)
    moduleCall('Audio', 'StopAll', true)
    moduleCall('Effects', 'Clear')
    moduleCall('SoundPoints', 'Clear')
    moduleCall('Booth', 'Clear')
    moduleCall('Creator', 'Close')

    if radialAdded and lib and type(lib.removeRadialItem) == 'function' then
        pcall(lib.removeRadialItem, RADIAL_ITEM_ID)
    end

    if lib and type(lib.hideTextUI) == 'function' then
        pcall(lib.hideTextUI)
    end

    DJ.session = nil
    DJ.states = {}
    DJ.trackIndex = {}
    pendingPlaylistLoads = {}
end)
