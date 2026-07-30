NUI = {}

local type, pairs, pcall, tonumber, tostring = type, pairs, pcall, tonumber, tostring
local mfloor, mhuge = math.floor, math.huge

local PUSH_INTERVAL_MS   = 200
local PUSH_MIN_GAP_MS    = 60
local PUSH_TICK_MS       = 80
local HEARTBEAT_TIMEOUT  = 10000
local ENERGY_INTERVAL_MS = 66
local ERROR_TOAST_GAP_MS = 5000
local RAW_KEY_ESCAPE     = 27

local FALLOFF_LIST = { 'linear', 'quadratic', 'exponential' }

local PLAYLIST_OPS = { list = true, save = true, rename = true, delete = true, load = true }

local uiVisible = false
local openedAt = 0
local lastPush = 0
local pendingPush = false
local lastHeartbeat = 0
local heartbeatSeen = false
local heartbeatWarned = false
local lastEnergy = 0
local lastErrorToast = 0
local escapeHeld = false

local function tr(key, fallback, ...)
    if DJ and type(DJ.Locale) == 'function' then
        return DJ.Locale(key, fallback, ...)
    end
    return fallback
end

local function moduleCall(moduleName, fnName, ...)
    if DJ and type(DJ.ModuleCall) == 'function' then
        return DJ.ModuleCall(moduleName, fnName, ...)
    end

    local module = _G[moduleName]
    if type(module) ~= 'table' or type(module[fnName]) ~= 'function' then return nil end

    local ok, result = pcall(module[fnName], ...)
    if not ok then return nil end
    return result
end

local function securityNumber(key, fallback)
    local security = Config and Config.Security
    local value = security and tonumber(security[key])
    if not value or value ~= value or value == mhuge or value <= 0 then return fallback end
    return value
end

local function audioNumber(key, fallback)
    local audio = Config and Config.Audio
    local value = audio and tonumber(audio[key])
    if not value or value ~= value or value == mhuge or value == -mhuge then return fallback end
    return value
end

local function finiteNumber(value, fallback)
    value = tonumber(value)
    if not value or value ~= value or value == mhuge or value == -mhuge then return fallback end
    return value
end

function NUI.Send(action, data)
    if type(action) ~= 'string' or #action == 0 then return false end

    local payload = type(data) == 'table' and data or {}
    payload.action = action

    local ok = pcall(SendNUIMessage, payload)
    if not ok then
        Utils.Debug('SendNUIMessage failed for', action)
        return false
    end

    return true
end

local function buildStatePayload()
    local locationId = DJ.session
    local location = locationId and DJ.GetLocation(locationId) or nil
    local stored = locationId and DJ.GetState(locationId) or nil

    local state = stored
    if stored then
        state = {}
        for key, value in pairs(stored) do state[key] = value end
        state.soundboardEnabled = not (location and location.soundboard == false)
    end

    return {
        locationId = locationId,
        location = location,
        state = state,
        permissions = DJ.permissions,
        localPosition = locationId and DJ.Position(locationId) or 0.0,
        settings = DJ.settings,
        streamerMode = DJ.IsStreamerMode(),
        listeners = state and state.listeners or 0,
    }
end

local function sendState()
    lastPush = GetGameTimer()
    pendingPush = false
    NUI.Send('setState', buildStatePayload())
end

function NUI.Push(immediate)
    if not uiVisible then return false end

    local now = GetGameTimer()

    if immediate and (now - lastPush) >= PUSH_MIN_GAP_MS then
        sendState()
        return true
    end

    pendingPush = true
    return false
end

local function serverConfig()
    local server = type(DJ.serverSettings) == 'table' and DJ.serverSettings or {}

    local soundboard = {}
    if type(server.soundboard) == 'table' then
        for i = 1, #server.soundboard do
            local entry = server.soundboard[i]
            if type(entry) == 'table' and type(entry.key) == 'string' then
                soundboard[#soundboard + 1] = {
                    key = entry.key,
                    label = entry.label,
                    icon = entry.icon,
                    category = entry.category,
                    volume = entry.volume,
                }
            end
        end
    end

    local presets = {}
    if type(server.presets) == 'table' then
        for i = 1, #server.presets do
            local preset = server.presets[i]
            if type(preset) == 'table' and type(preset.key) == 'string' then
                presets[#presets + 1] = {
                    key = preset.key,
                    label = preset.label,
                    effects = preset.effects,
                }
            end
        end
    end

    local limits = type(server.limits) == 'table' and server.limits or {}

    local accent
    do
        local raw = Config and Config.UI and Config.UI.accent
        if type(raw) == 'string' and raw:match('^#%x%x%x%x%x%x$') then
            accent = raw:lower()
        end
    end

    return {
        accent = accent,
        soundboard = soundboard,
        presets = presets,
        audio = {
            maxDistance = audioNumber('maxDistance', 120.0),
            minDistance = audioNumber('minDistance', 2.0),
            falloffs = FALLOFF_LIST,
        },
        limits = {
            maxQueue = finiteNumber(limits.maxQueue, securityNumber('maxQueue', 100)),
            maxPlaylists = finiteNumber(limits.maxPlaylists, securityNumber('maxPlaylists', 25)),
            maxPlaylistTracks = finiteNumber(limits.maxPlaylistTracks,
                securityNumber('maxPlaylistTracks', 100)),
            maxUrlLength = finiteNumber(limits.maxUrlLength, securityNumber('maxUrlLength', 512)),
            maxTitle = finiteNumber(limits.maxTitle, securityNumber('maxTitle', 120)),
        },
    }
end

function NUI.SetLocations(locations)
    NUI.Send('setLocations', {
        locations = type(locations) == 'table' and locations or DJ.locations,
        config = serverConfig(),
    })
end

function NUI.SetLocalSettings(settings)
    NUI.Send('setLocalSettings', {
        settings = type(settings) == 'table' and settings or DJ.settings,
    })
end

function NUI.Toast(toastType, message)
    if type(message) ~= 'string' or #message == 0 then return end
    NUI.Send('toast', { type = toastType or 'inform', message = message })
end

function NUI.IsOpen()
    return uiVisible
end

function NUI.SetVisible(visible)
    visible = visible == true

    uiVisible = visible
    pendingPush = false

    pcall(SetNuiFocus, visible, visible)
    pcall(SetNuiFocusKeepInput, false)

    NUI.Send('setVisible', { visible = visible })

    if visible then
        openedAt = GetGameTimer()
        lastHeartbeat = openedAt
        escapeHeld = true

        NUI.SetLocations(DJ.locations)
        NUI.SetLocalSettings(DJ.settings)
        sendState()
    else
        moduleCall('Effects', 'SetEnergy', 0.0)
    end
end

function NUI.AudioSfx(url, volume)
    if type(url) ~= 'string' or #url == 0 then return false end

    return NUI.Send('audio:sfx', {
        url = url,
        volume = Utils.Clamp(volume, 0.0, 1.0),
    })
end

local function markHeartbeat()
    lastHeartbeat = GetGameTimer()
end

local function callback(name, fn)
    RegisterNUICallback(name, function(data, cb)
        local replied = false

        local function reply(value)
            if replied then return end
            replied = true
            if value == nil then value = false end
            pcall(cb, value)
        end

        local ok, err = pcall(fn, type(data) == 'table' and data or {}, reply)
        if not ok then
            Utils.Debug(('NUI callback "%s" errored: %s'):format(name, tostring(err)))
        end

        reply(false)
    end)
end

local function requireSession()
    return type(DJ.session) == 'string' and DJ.session or nil
end

local function rowId(value)
    local ok, clean = Validation.integer(value, 0, 4294967295)
    if not ok or clean < 1 then return nil end
    return clean
end

local function controlValue(action, raw)
    if action == 'seek' then
        local ok, value = Validation.number(raw, 0.0, securityNumber('maxTrackDuration', 10800))
        if not ok then return nil, false end
        return value, true
    end

    if action == 'volume' then
        local ok, value = Validation.number(raw, 0.0, 1.0)
        if not ok then return nil, false end
        return value, true
    end

    if action == 'distance' then
        local ok, value = Validation.number(raw,
            audioNumber('minDistance', 2.0), audioNumber('maxDistance', 120.0))
        if not ok then return nil, false end
        return value, true
    end

    if action == 'falloff' then
        local ok, value = Validation.enum(raw, Validation.FALLOFFS)
        if not ok then return nil, false end
        return value, true
    end

    if action == 'loop' then
        if raw == nil then return nil, true end
        local ok, value = Validation.enum(raw, Validation.LOOP_MODES)
        if not ok then return nil, false end
        return value, true
    end

    if action == 'shuffle' then
        if raw == nil then return nil, true end
        local ok, value = Validation.boolean(raw)
        if not ok then return nil, false end
        return value, true
    end

    if action == 'skipfwd' or action == 'skipback' then
        if raw == nil then return nil, true end
        local ok, value = Validation.number(raw, 1.0, 600.0)
        if not ok then return nil, false end
        return value, true
    end

    return nil, true
end

local function playlistTrack(raw)
    if type(raw) ~= 'table' then return nil end

    local ok, clean = Validation.schema(raw, {
        url = { type = 'rawstring', min = 4, max = mfloor(securityNumber('maxUrlLength', 512)) },
        title = { type = 'string', max = mfloor(securityNumber('maxTitle', 120)), optional = true },
        duration = { type = 'number', min = 0, max = securityNumber('maxTrackDuration', 10800), optional = true },
    })
    if not ok then return nil end

    local urlOk = Validation.url(clean.url)
    if not urlOk then return nil end

    return {
        url = clean.url,
        title = clean.title,
        duration = clean.duration,
    }
end

local function tracksFromState()
    local out, count = {}, 0
    local limit = mfloor(securityNumber('maxPlaylistTracks', 100))

    local state = DJ.GetState(DJ.session)
    if not state then return out end

    if state.track then
        count = count + 1
        out[count] = {
            url = state.track.url,
            title = state.track.title,
            duration = state.track.duration,
        }
    end

    for i = 1, #state.queue do
        if count >= limit then break end
        local track = state.queue[i]
        count = count + 1
        out[count] = { url = track.url, title = track.title, duration = track.duration }
    end

    return out
end

callback('ui:close', function(_, reply)
    DJ.Close('ui')
    reply(true)
end)

callback('ui:heartbeat', function(_, reply)
    markHeartbeat()

    if not heartbeatSeen then
        heartbeatSeen = true
        Utils.Debug('NUI heartbeat established')

        if uiVisible then
            NUI.SetLocations(DJ.locations)
            NUI.SetLocalSettings(DJ.settings)
            sendState()
        end
    end

    moduleCall('Audio', 'SetNuiReady', true)

    reply(true)
end)

callback('ui:control', function(data, reply)
    if not requireSession() then return reply(false) end

    local ok, action = Validation.enum(data.action, Validation.CONTROL_ACTIONS)
    if not ok then return reply(false) end

    local value, valueOk = controlValue(action, data.value)
    if not valueOk then return reply(false) end

    reply(DJ.Control(action, value))
end)

callback('ui:queueAdd', function(data, reply)
    if not requireSession() then return reply(false) end

    local ok, clean = Validation.schema(data, {
        url = { type = 'rawstring', min = 4, max = mfloor(securityNumber('maxUrlLength', 512)) },
    })
    if not ok then
        NUI.Toast('error', tr('error.invalid_url',
            'That link is not a supported YouTube or audio URL.'))
        return reply(false)
    end

    local urlOk = Validation.url(clean.url)
    if not urlOk then
        NUI.Toast('error', tr('error.invalid_url',
            'That link is not a supported YouTube or audio URL.'))
        return reply(false)
    end

    local track = DJ.QueueAdd(clean.url)
    if not track then return reply(false) end

    reply({ track = track })
end)

callback('ui:queueOp', function(data, reply)
    if not requireSession() then return reply(false) end

    local ok, clean = Validation.schema(data, {
        op = { type = 'enum', values = Validation.QUEUE_OPS },
        index = { type = 'integer', min = 0, max = 4096, optional = true, default = 0 },
        toIndex = { type = 'integer', min = 0, max = 4096, optional = true, default = 0 },
    })
    if not ok then return reply(false) end

    reply(DJ.QueueOp(clean.op, clean.index, clean.toIndex))
end)

callback('ui:effects', function(data, reply)
    if not requireSession() then return reply(false) end

    local ok, effects = Validation.effects(data.effects)
    if not ok then return reply(false) end

    reply(DJ.SetEffects(effects))
end)

callback('ui:soundboard', function(data, reply)
    local locationId = requireSession()
    if not locationId then return reply(false) end

    local ok, clean = Validation.schema(data, {
        soundKey = { type = 'string', min = 1, max = 32, pattern = '^[a-z0-9_]+$' },
    })
    if not ok then return reply(false) end

    if not Config.GetSoundboardEntry(clean.soundKey) then
        NUI.Toast('error', tr('error.soundboard_unknown', 'That sound does not exist.'))
        return reply(false)
    end

    local location = DJ.GetLocation(locationId)
    if location and location.soundboard == false then
        NUI.Toast('error', tr('error.soundboard_disabled',
            'The soundboard is disabled at this location.'))
        return reply(false)
    end

    reply(DJ.Soundboard(clean.soundKey))
end)

callback('ui:playlist', function(data, reply)
    local opOk, op = Validation.enum(data.op, PLAYLIST_OPS)
    if not opOk then return reply(false) end

    if op == 'list' then
        if not requireSession() then return reply(false) end
        return reply(DJ.PlaylistList())
    end

    if op == 'delete' then
        local id = rowId(data.id)
        if not id then return reply(false) end
        return reply(DJ.PlaylistDelete(id))
    end

    if op == 'load' then
        if not requireSession() then return reply(false) end

        local id = rowId(data.id)
        if not id then return reply(false) end

        local modeOk, mode = Validation.enum(data.mode, Validation.PLAYLIST_MODES)
        if not modeOk then
            if data.mode ~= nil then return reply(false) end
            mode = 'replace'
        end

        return reply(DJ.PlaylistLoad(id, mode))
    end

    if op == 'rename' then
        local id = rowId(data.id)
        if not id then return reply(false) end

        local renameOk, renamed = Validation.text(data.name, 64)
        if not renameOk or #renamed == 0 then
            NUI.Toast('error', tr('error.playlist_name', 'Give the playlist a name first.'))
            return reply(false)
        end

        return reply(DJ.PlaylistRename(id, renamed))
    end

    if not requireSession() then return reply(false) end

    local nameOk, name = Validation.text(data.name, 64)
    if not nameOk or #name == 0 then
        NUI.Toast('error', tr('error.playlist_name', 'Give the playlist a name first.'))
        return reply(false)
    end

    local sharedOk, shared = Validation.boolean(data.shared)
    if not sharedOk then shared = false end

    local id
    if data.id ~= nil then
        id = rowId(data.id)
        if not id then return reply(false) end
    end

    local limit = mfloor(securityNumber('maxPlaylistTracks', 100))
    local tracks, count = {}, 0

    if type(data.tracks) == 'table' then
        local total = #data.tracks
        if total > limit then total = limit end

        for i = 1, total do
            local track = playlistTrack(data.tracks[i])
            if track then
                count = count + 1
                tracks[count] = track
            end
        end
    else
        tracks = tracksFromState()
        count = #tracks
    end

    if count == 0 then
        NUI.Toast('error', tr('error.playlist_empty', 'That playlist has no tracks in it.'))
        return reply(false)
    end

    local result = DJ.PlaylistSave({
        name = name,
        shared = shared,
        id = id,
        tracks = tracks,
    })

    reply(result or false)
end)

callback('ui:settings', function(data, reply)
    if type(data.settings) ~= 'table' then return reply(false) end

    reply({ settings = DJ.ApplySettings(data.settings) })
end)

callback('audio:ready', function(data, reply)
    local ok, clean = Validation.schema(data, {
        uid = { type = 'rawstring', min = 4, max = 32, pattern = '^[A-Za-z0-9]+$' },
        duration = { type = 'number', min = 0, max = securityNumber('maxTrackDuration', 10800) },
        title = { type = 'string', max = mfloor(securityNumber('maxTitle', 120)), optional = true },
    })
    if not ok then return reply(false) end

    local locOk, locationId = Validation.locationId(data.locationId)
    if not locOk then locationId = DJ.session end

    moduleCall('Audio', 'OnReady', locationId, clean.uid, clean.duration, clean.title)

    if clean.duration < 1 then
        return reply(false)
    end

    reply(DJ.ReportMeta(clean.uid, clean.duration, clean.title))
end)

callback('audio:ended', function(data, reply)
    local ok, clean = Validation.schema(data, {
        uid = { type = 'rawstring', min = 4, max = 32, pattern = '^[A-Za-z0-9]+$' },
    })
    if not ok then return reply(false) end

    moduleCall('Audio', 'OnEnded', clean.uid)

    reply(DJ.ReportEnded(clean.uid, 'ended'))
end)

callback('audio:error', function(data, reply)
    local ok, clean = Validation.schema(data, {
        uid = { type = 'rawstring', min = 4, max = 32, pattern = '^[A-Za-z0-9]+$' },
        message = { type = 'string', max = 120, optional = true, default = '' },
    })
    if not ok then return reply(false) end

    Utils.Debug('audio error for', clean.uid, clean.message)
    moduleCall('Audio', 'OnError', clean.uid, clean.message)

    local now = GetGameTimer()
    if (now - lastErrorToast) > ERROR_TOAST_GAP_MS then
        lastErrorToast = now
        NUI.Toast('error', tr('error.audio_failed',
            'The audio stream could not be loaded. It may be region locked or private.'))
    end

    reply(DJ.ReportEnded(clean.uid, 'error'))
end)

callback('audio:energy', function(data, reply)
    local now = GetGameTimer()
    if (now - lastEnergy) < ENERGY_INTERVAL_MS then return reply(false) end
    lastEnergy = now

    local ok, value = Validation.number(data.value, 0.0, 1.0)
    if not ok then return reply(false) end

    moduleCall('Effects', 'SetEnergy', value)
    moduleCall('Audio', 'SetEnergy', value)
    reply(true)
end)

CreateThread(function()
    while true do
        if uiVisible then
            local now = GetGameTimer()
            if pendingPush or (now - lastPush) >= PUSH_INTERVAL_MS then
                sendState()
            end
            Wait(PUSH_TICK_MS)
        else
            Wait(500)
        end
    end
end)

CreateThread(function()
    local hasRawKey = type(IsRawKeyPressed) == 'function'

    while true do
        if uiVisible then
            local now = GetGameTimer()

            if hasRawKey then
                local ok, pressed = pcall(IsRawKeyPressed, RAW_KEY_ESCAPE)
                pressed = ok and pressed == true

                if pressed and not escapeHeld and (now - openedAt) > 400 then
                    escapeHeld = true
                    DJ.Close('escape')
                elseif not pressed then
                    escapeHeld = false
                end
            end

            if heartbeatSeen and openedAt > 0 then
                if (now - lastHeartbeat) > HEARTBEAT_TIMEOUT then
                    lib.print.warn('the DJ interface stopped responding — closing it and releasing focus.')

                    moduleCall('Audio', 'SetNuiReady', false)

                    DJ.Close('ui_timeout')
                end
            elseif not heartbeatWarned and (now - openedAt) > HEARTBEAT_TIMEOUT then
                heartbeatWarned = true
                Utils.Debug('the interface has never posted ui:heartbeat; the focus watchdog is inactive.')
            end

            Wait(100)
        else
            Wait(500)
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    uiVisible = false
    pcall(SetNuiFocus, false, false)
    pcall(SetNuiFocusKeepInput, false)
end)
