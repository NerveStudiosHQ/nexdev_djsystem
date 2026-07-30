local type, tonumber, tostring, pcall = type, tonumber, tostring, pcall
local pairs = pairs
local mfloor = math.floor
local sformat, slower, ssub, sfind, sgsub = string.format, string.lower, string.sub, string.find, string.gsub

local OEMBED_TIMEOUT_MS = 10000
local OEMBED_MAX_BYTES  = 16384
local VERSION_REPO      = 'nexdev/nexdev_djsystem'
local ITEM_EVENT        = 'nexdev_djsystem:cl:openNearest'
local MAX_LIST_LINES    = 24
local STALE_LOG_MS      = 10000

local function securityCap(key, fallback)
    local value = tonumber(Config and Config.Security and Config.Security[key])
    if not value or value ~= value or value < 1 then return fallback end
    return mfloor(value)
end

local MAX_URL        = securityCap('maxUrlLength', 512)
local MAX_TITLE      = securityCap('maxTitle', 120)
local MAX_QUEUE      = securityCap('maxQueue', 100)
local MAX_PL_TRACKS  = securityCap('maxPlaylistTracks', 100)
local MAX_DURATION   = securityCap('maxTrackDuration', 10800)

local function isConnected(src)
    if type(src) ~= 'number' or src <= 0 then return false end
    local ok, name = pcall(GetPlayerName, src)
    return ok and type(name) == 'string' and #name > 0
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

local function identityOf(src)
    if type(src) ~= 'number' or src <= 0 then return 'console', 'Server' end

    local identifier = 'unknown'
    local okIdent, value = pcall(Framework.GetIdentifier, src)
    if okIdent and type(value) == 'string' and #value > 0 then identifier = value end

    local name = 'Unknown'
    local okName, resolved = pcall(Framework.GetName, src)
    if okName and type(resolved) == 'string' and #resolved > 0 then name = resolved end

    return identifier, name
end

local function record(src, locationId, action, detail, persist)
    local text = detail
    if type(text) == 'table' then text = Utils.SafeJsonEncode(text, '') end
    if locationId and type(text) == 'string' and #text > 0 then
        text = locationId .. ' ' .. text
    elseif locationId then
        text = locationId
    end

    Sec.Log(src, action, text, 'info')

    if persist and DB and type(DB.Log) == 'function' then
        local identifier, name = identityOf(src)
        DB.Log(identifier, name, locationId, action, detail)
    end
end

local staleLogged = {}

local function hasSession(src, locationId, what)
    if State.HasSession(src, locationId) then return true end

    local stamp = State.Now()
    local last = staleLogged[src]

    if not last or stamp < last or (stamp - last) >= STALE_LOG_MS then
        staleLogged[src] = stamp
        Sec.Log(src, 'session:stale', what .. '@' .. locationId, 'warn')
    end

    return false
end

local LOCATION_ID = { type = 'string', min = 3, max = 48, pattern = '^[a-z0-9_%-]+$' }

local LOCATION_ID_OPTIONAL = { type = 'string', min = 3, max = 48, pattern = '^[a-z0-9_%-]+$', optional = true }

local PLAYLIST_ID = { type = 'integer', min = 0, max = 4294967295 }

local function validPlaylistId(value)
    return type(value) == 'number' and value >= 1
end

local SCHEMA_EMPTY = {}

local SCHEMA_LOCATION = {
    locationId = LOCATION_ID,
}

local CONTROL_VALUE_MAX = 100000
local CONTROL_STRING_MAX = 32

local SCHEMA_CONTROL = {
    locationId = LOCATION_ID,
    action = { type = 'enum', values = Validation.CONTROL_ACTIONS },
    value = { type = 'any', min = -CONTROL_VALUE_MAX, max = CONTROL_VALUE_MAX, optional = true },
}

local SCHEMA_TRACK_ENDED = {
    locationId = LOCATION_ID,
    uid = { type = 'rawstring', min = 4, max = 32, pattern = '^[A-Za-z0-9]+$' },
    reason = { type = 'string', max = 16, optional = true, default = 'ended' },
}

local SCHEMA_QUEUE_ADD = {
    locationId = LOCATION_ID,
    url = { type = 'rawstring', min = 4, max = MAX_URL },
}

local SCHEMA_QUEUE_OP = {
    locationId = LOCATION_ID,
    op = { type = 'enum', values = Validation.QUEUE_OPS },
    index = { type = 'integer', min = 0, max = 4096, optional = true, default = 0 },
    toIndex = { type = 'integer', min = 0, max = 4096, optional = true, default = 0 },
}

local SCHEMA_META = {
    locationId = LOCATION_ID,
    token = { type = 'rawstring', min = 8, max = 64, pattern = '^[A-Za-z0-9_%-]+$' },
    duration = { type = 'number', min = 0, max = MAX_DURATION },
    title = { type = 'string', max = MAX_TITLE, optional = true },
    uid = { type = 'rawstring', min = 4, max = 32, pattern = '^[A-Za-z0-9]+$', optional = true },
}

local SCHEMA_EFFECTS = {
    locationId = LOCATION_ID,
    effects = { type = 'table', schema = State.EFFECTS_SCHEMA },
}

local SCHEMA_SOUNDBOARD = {
    locationId = LOCATION_ID,
    soundKey = { type = 'string', min = 1, max = 32, pattern = '^[a-z0-9_]+$' },
}

local SCHEMA_PLAYLIST_SAVE = {
    locationId = LOCATION_ID,
    name = { type = 'string', min = 1, max = 64 },
    shared = { type = 'boolean', optional = true, default = false },
    id = { type = 'integer', min = 0, max = 4294967295, optional = true },
    tracks = {
        type = 'array', min = 1, max = MAX_PL_TRACKS,
        of = { type = 'table', schema = {
            url = { type = 'rawstring', min = 4, max = MAX_URL },
            title = { type = 'string', max = MAX_TITLE, optional = true },
            duration = { type = 'number', min = 0, max = MAX_DURATION, optional = true },
        } },
    },
}

local SCHEMA_PLAYLIST_DELETE = {
    id = PLAYLIST_ID,
    locationId = LOCATION_ID_OPTIONAL,
}

local SCHEMA_PLAYLIST_RENAME = {
    id = PLAYLIST_ID,
    name = { type = 'string', min = 1, max = 64 },
    locationId = LOCATION_ID_OPTIONAL,
}

local SCHEMA_PLAYLIST_LOAD = {
    locationId = LOCATION_ID,
    id = PLAYLIST_ID,
    mode = { type = 'enum', values = Validation.PLAYLIST_MODES, optional = true, default = 'replace' },
}

local SCHEMA_LOCATION_SAVE = {
    location = { type = 'table', schema = {
        id = { type = 'string', min = 3, max = 48, pattern = '^[a-z0-9_%-]+$' },
        label = { type = 'string', min = 1, max = 64, optional = true },
    } },
}

local URL_ERRORS = {
    too_long = 'error.url_too_long',
    unsupported_media_type = 'error.unsupported_media',
    direct_links_disabled = 'error.direct_links_disabled',
    host_not_allowed = 'error.host_not_allowed',
    blocked_host = 'error.blocked_host',
    scheme_not_allowed = 'error.insecure_url',
    protocol_relative = 'error.insecure_url',
    no_video_id = 'error.no_video_id',
}

local URL_ERROR_TEXT = {
    ['error.url_too_long'] = 'That link is too long.',
    ['error.unsupported_media'] = 'Direct links must point at an mp3, ogg, wav, m4a, aac, flac, opus or webm file.',
    ['error.direct_links_disabled'] = 'Direct audio links are disabled on this server. Use a YouTube link.',
    ['error.host_not_allowed'] = 'That host is not on the allow list.',
    ['error.blocked_host'] = 'That host is blocked.',
    ['error.insecure_url'] = 'Only https links are accepted.',
    ['error.no_video_id'] = 'No video id could be read from that link.',
    ['error.invalid_url'] = 'That link is not a supported YouTube or audio URL.',
}

local function urlErrorKey(reason)
    local key = type(reason) == 'string' and URL_ERRORS[reason] or nil
    return key or 'error.invalid_url'
end

local function fallbackTitle(descriptor)
    if descriptor.kind == 'youtube' and type(descriptor.id) == 'string' then
        return 'YouTube ' .. descriptor.id
    end

    local url = descriptor.url or ''
    local question = sfind(url, '?', 1, true)
    if question then url = ssub(url, 1, question - 1) end

    local segments = Utils.SplitString(url, '/', 32)
    local last = segments[#segments] or ''

    for i = #last, 1, -1 do
        if ssub(last, i, i) == '.' then
            last = ssub(last, 1, i - 1)
            break
        end
    end

    last = sgsub(last, '[_%%%-]+', ' ')

    local ok, clean = Validation.title(last)
    if ok and #clean > 0 then return clean end

    return 'Audio track'
end

local function fetchYoutubeTitle(videoId)
    if type(videoId) ~= 'string' or #videoId ~= 11 then return nil end

    local endpoint = 'https://www.youtube.com/oembed?url=https%3A%2F%2Fwww.youtube.com%2Fwatch%3Fv%3D'
        .. videoId .. '&format=json'

    local resolved = promise.new()
    local settled = false

    local function settle(value)
        if settled then return end
        settled = true
        resolved:resolve(value)
    end

    local dispatched = pcall(PerformHttpRequest, endpoint, function(status, body)
        if type(status) == 'number' and status >= 200 and status < 300 and type(body) == 'string' then
            settle(body)
        else
            settle(false)
        end
    end, 'GET', '', {
        ['User-Agent'] = 'nexdev_djsystem',
        ['Accept'] = 'application/json',
    })

    if not dispatched then return nil end

    SetTimeout(OEMBED_TIMEOUT_MS, function() settle(false) end)

    local okAwait, body = pcall(Citizen.Await, resolved)
    if not okAwait or type(body) ~= 'string' then return nil end
    if #body == 0 or #body > OEMBED_MAX_BYTES then return nil end

    local decoded = Utils.SafeJsonDecode(body, nil)
    if type(decoded) ~= 'table' then return nil end

    local ok, title = Validation.title(decoded.title)
    if not ok or #title == 0 then return nil end

    return title
end

local function buildTrack(src, descriptor, title, fromApi)
    local identifier, name = identityOf(src)

    local track = {
        uid = Utils.GenerateUid(8),
        kind = descriptor.kind,
        id = descriptor.id,
        url = descriptor.url,
        title = title,
        duration = 0,
        addedBy = src > 0 and name or 'Server',
    }

    if src > 0 and identifier ~= 'unknown' then
        track._addedById = identifier
    elseif src > 0 then
        Sec.Log(src, 'track:unattributed',
            'Framework.GetIdentifier returned no identifier, so ' .. tostring(track.uid)
            .. ' cannot be attributed and this player\'s duration report for it will be refused',
            'warn')
    end

    if descriptor.kind == 'youtube' and type(descriptor.id) == 'string' then
        track.thumbnail = 'https://i.ytimg.com/vi/' .. descriptor.id .. '/mqdefault.jpg'
    end

    if fromApi then track.titleFromApi = true end

    return track
end

local function presetList()
    local out = {}
    local presets = Config.EffectPresets

    if type(presets) ~= 'table' then return out end

    for i = 1, #presets do
        local preset = presets[i]
        if type(preset) == 'table' and type(preset.key) == 'string' then
            out[#out + 1] = {
                key = preset.key,
                label = preset.label,
                description = preset.description,
                effects = preset.effects,
            }
        end
    end

    return out
end

local function soundboardList()
    local out = {}
    local entries = Config.Soundboard

    if type(entries) ~= 'table' then return out end

    for i = 1, #entries do
        local entry = entries[i]
        if type(entry) == 'table' and type(entry.key) == 'string' then
            out[#out + 1] = {
                key = entry.key,
                label = entry.label,
                icon = entry.icon,
                category = entry.category,
                volume = entry.volume,
            }
        end
    end

    return out
end

local function bootstrapSettings(src)
    local audio = Config.Audio or {}
    local ui = Config.UI or {}
    local effects = Config.Effects or {}

    return {
        ui = {
            accent = ui.accent,
            scale = ui.scale,
            anchor = ui.anchor,
            blur = ui.blur == false and 0
                or (type(ui.blur) == 'number' and Utils.Clamp(Utils.Round(ui.blur, 0), 0, 40) or 18),
            compact = ui.compact == true,
        },
        streamerMode = Config.StreamerModeDefault == true,
        sessionRange = Config.SessionRange,
        soundboardCooldown = Config.SoundboardCooldown,
        audio = {
            updateInterval = audio.updateInterval,
            fadeMs = audio.fadeMs,
            resyncInterval = Config.ResyncInterval,
            maxDrift = Config.MaxDriftSeconds,
            minDistance = audio.minDistance,
            maxDistance = audio.maxDistance,
            vehicleMuffle = audio.vehicleMuffle,
            interiorBoost = audio.interiorBoost,
            falloffs = { 'linear', 'quadratic', 'exponential' },
        },
        effects = {
            maxLights = effects.maxLights,
            maxLasers = effects.maxLasers,
            drawDistance = effects.drawDistance,
            beatReactive = effects.beatReactive ~= false,
        },
        limits = {
            maxQueue = MAX_QUEUE,
            maxUrlLength = MAX_URL,
            maxTitle = MAX_TITLE,
            maxPlaylists = securityCap('maxPlaylists', 25),
            maxPlaylistTracks = MAX_PL_TRACKS,
            maxTrackDuration = MAX_DURATION,
            maxSoundPoints = securityCap('maxSoundPoints', 12),
            maxEffectPoints = securityCap('maxEffectPoints', 24),
            maxLocations = securityCap('maxLocations', 100),
        },
        allowDirectLinks = not (Config.Security and Config.Security.allowDirectLinks == false),
        presets = presetList(),
        soundboard = soundboardList(),
        boothModels = Config.BoothModels,
        speakerModels = Config.SpeakerModels,
        isAdmin = Perm.IsAdmin(src),
        isCreator = Perm.IsCreator(src),
    }
end

lib.callback.register('nexdev_djsystem:sv:getBootstrap', function(source, payload)
    local src = source

    local ok = Sec.Guard(src, {
        key = 'bootstrap',
        payload = type(payload) == 'table' and payload or {},
        schema = SCHEMA_EMPTY,
        action = 'bootstrap',
        proximity = false,
    })
    if not ok then return false end

    return {
        locations = State.GetLocations(),
        settings = bootstrapSettings(src),
    }
end)

lib.callback.register('nexdev_djsystem:sv:openSession', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'session',
        payload = payload,
        schema = SCHEMA_LOCATION,
        action = 'session',
    })
    if not ok then return false end

    if not State.OpenSession(src, clean.locationId) then return false end

    local state = State.Get(clean.locationId)
    if not state then return false end

    record(src, clean.locationId, 'session:open')

    return {
        state = State.PublicState(state),
        permissions = Perm.Resolve(src, clean.locationId),
    }
end)

lib.callback.register('nexdev_djsystem:sv:closeSession', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'session',
        payload = payload,
        schema = SCHEMA_LOCATION,
        action = 'close',
        proximity = false,
    })
    if not ok then return false end

    if State.CloseSession(src, clean.locationId) then
        record(src, clean.locationId, 'session:close')
    end

    return true
end)

local AUDITED_CONTROLS = { play = true, stop = true, next = true, prev = true }

lib.callback.register('nexdev_djsystem:sv:control', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'control',
        payload = payload,
        schema = SCHEMA_CONTROL,
        action = 'control',
    })
    if not ok then return false end

    if type(clean.value) == 'string' and #clean.value > CONTROL_STRING_MAX then
        Sec.Flag(src, 'schema', 'control value too long', 2)
        return false
    end

    if not hasSession(src, clean.locationId, 'control') then return false end

    local applied = State.Control(src, clean.locationId, clean.action, clean.value)
    if not applied then return false end

    record(src, clean.locationId, 'control:' .. clean.action,
        clean.value ~= nil and tostring(clean.value) or nil,
        AUDITED_CONTROLS[clean.action] == true)

    return true
end)

lib.callback.register('nexdev_djsystem:sv:queueAdd', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'queueAdd',
        payload = payload,
        schema = SCHEMA_QUEUE_ADD,
        action = 'queueadd',
    })
    if not ok then return false end

    if not hasSession(src, clean.locationId, 'queueAdd') then return false end

    local urlOk, descriptor = Validation.url(clean.url)
    if not urlOk then
        local key = urlErrorKey(descriptor)
        notify(src, 'error', key, URL_ERROR_TEXT[key] or URL_ERROR_TEXT['error.invalid_url'])
        return false
    end

    local state = State.Get(clean.locationId)
    if not state then return false end

    if #state.queue >= MAX_QUEUE then
        notify(src, 'error', 'error.queue_full', 'The queue is full. It holds at most %s tracks.', MAX_QUEUE)
        return false
    end

    local title, fromApi
    if descriptor.kind == 'youtube' then
        title = fetchYoutubeTitle(descriptor.id)
        fromApi = title ~= nil
    end

    if not title then title = fallbackTitle(descriptor) end

    if not isConnected(src) then return false end
    if not State.HasSession(src, clean.locationId) then return false end

    local track = buildTrack(src, descriptor, title, fromApi)

    local added, reason = State.QueueAdd(src, clean.locationId, track)
    if not added then
        if reason == 'queue_full' then
            notify(src, 'error', 'error.queue_full',
                'The queue is full. It holds at most %s tracks.', MAX_QUEUE)
        end
        return false
    end

    local token = Sec.IssueToken(src, track.uid)

    record(src, clean.locationId, 'queue:add', {
        uid = track.uid, kind = track.kind, url = track.url, title = track.title,
    }, true)

    notify(src, 'success', 'notify.track_added', 'Added %s to the queue.', track.title)

    return { track = State.PublicTrack(track), token = token }
end)

lib.callback.register('nexdev_djsystem:sv:queueOp', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'queueOp',
        payload = payload,
        schema = SCHEMA_QUEUE_OP,
        action = 'queueop',
    })
    if not ok then return false end

    if not hasSession(src, clean.locationId, 'queueOp') then return false end

    local applied = State.QueueOp(src, clean.locationId, clean.op, clean.index, clean.toIndex)
    if not applied then return false end

    record(src, clean.locationId, 'queue:' .. clean.op,
        sformat('index %d -> %d', clean.index or 0, clean.toIndex or 0),
        clean.op == 'clear' or clean.op == 'playnow')

    return true
end)

local function queuedBy(track, src)
    if type(track) ~= 'table' or type(src) ~= 'number' or src <= 0 then return false end

    local stamped = track._addedById
    if type(stamped) ~= 'string' or #stamped == 0 or stamped == 'unknown' then return false end

    return identityOf(src) == stamped
end

lib.callback.register('nexdev_djsystem:sv:reportTrackMeta', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'meta',
        payload = payload,
        schema = SCHEMA_META,
        action = 'meta',
        proximity = false,
    })
    if not ok then return false end

    local state = State.Peek(clean.locationId)
    if not state then return false end

    local uid = clean.uid
    if uid == nil then uid = state.track and state.track.uid or nil end
    if type(uid) ~= 'string' then return false end

    local track = State.FindTrack(clean.locationId, uid)
    if not track then return false end

    if not (State.IsDJ(src, clean.locationId)
        or Perm.Can(src, clean.locationId, 'control')
        or queuedBy(track, src)) then
        return false
    end

    if not Sec.ConsumeToken(src, uid, clean.token) then
        return false
    end

    local reported = tonumber(clean.duration) or 0
    if reported < 1 then return false end

    local duration = mfloor(reported + 0.5)
    if duration > MAX_DURATION then duration = MAX_DURATION end

    local title = nil
    if track.titleFromApi ~= true then title = clean.title end

    local applied, changed = State.SetTrackMeta(src, clean.locationId, uid, duration, title)
    if applied and changed then
        record(src, clean.locationId, 'track:meta', sformat('%s %ds', uid, duration))
    end

    return applied
end)

lib.callback.register('nexdev_djsystem:sv:trackEnded', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'meta',
        payload = payload,
        schema = SCHEMA_TRACK_ENDED,
        action = 'report',
        proximity = false,
    })
    if not ok then return false end

    local accepted = State.ReportEnded(src, clean.locationId, clean.uid)
    if accepted then
        record(src, clean.locationId, 'track:ended', sformat('%s (%s)', clean.uid, clean.reason or 'ended'))
    end

    return accepted
end)

lib.callback.register('nexdev_djsystem:sv:effects', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'effects',
        payload = payload,
        schema = SCHEMA_EFFECTS,
        action = 'effects',
    })
    if not ok then return false end

    if not hasSession(src, clean.locationId, 'effects') then return false end

    local applied = State.SetEffects(src, clean.locationId, clean.effects)
    if applied then
        record(src, clean.locationId, 'effects:set')
    end

    return applied
end)

lib.callback.register('nexdev_djsystem:sv:soundboard', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'soundboard',
        payload = payload,
        schema = SCHEMA_SOUNDBOARD,
        action = 'soundboard',
    })
    if not ok then return false end

    if not hasSession(src, clean.locationId, 'soundboard') then return false end

    local played, reason = State.Soundboard(src, clean.locationId, clean.soundKey)
    if not played then
        if reason == 'cooldown' then
            notify(src, 'inform', 'error.soundboard_cooldown',
                'Wait a moment before triggering another sound.')
        elseif reason == 'unknown_sound' then
            notify(src, 'error', 'error.soundboard_unknown', 'That sound does not exist.')
        elseif reason == 'soundboard_disabled' then
            notify(src, 'error', 'error.soundboard_disabled',
                'The soundboard is disabled at this location.')
        end
        return false
    end

    record(src, clean.locationId, 'soundboard', clean.soundKey)
    return true
end)

local function refreshedPlaylists(src, locationId)
    if type(locationId) ~= 'string' or #locationId == 0 then return nil end
    if not DB.Available() then return nil end

    local list = Playlists.List(src, locationId)
    return type(list) == 'table' and list or nil
end

lib.callback.register('nexdev_djsystem:sv:playlistList', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'playlist',
        payload = payload,
        schema = SCHEMA_LOCATION,
        action = 'playlistlist',
        proximity = false,
    })
    if not ok then return false end

    if not DB.Available() then
        notify(src, 'error', 'error.database', 'The database is unavailable. Try again shortly.')
        return false
    end

    return Playlists.List(src, clean.locationId)
end)

lib.callback.register('nexdev_djsystem:sv:playlistSave', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'playlist',
        payload = payload,
        schema = SCHEMA_PLAYLIST_SAVE,
        action = 'playlistsave',
        proximity = false,
    })
    if not ok then return false end

    if clean.id ~= nil and not validPlaylistId(clean.id) then
        Sec.Flag(src, 'schema', 'playlistSave id', 2)
        return false
    end

    if not DB.Available() then
        notify(src, 'error', 'error.database', 'The database is unavailable. Try again shortly.')
        return false
    end

    local id = Playlists.Save(src, clean)
    if not id then
        local used, allowed = Playlists.Count(src)
        if clean.id == nil and used >= allowed then
            notify(src, 'error', 'error.playlist_limit',
                'You have reached your limit of %s saved playlists.', allowed)
        else
            notify(src, 'error', 'error.generic', 'Something went wrong.')
        end
        return false
    end

    record(src, clean.locationId, 'playlist:save', sformat('%s (%d)', clean.name, id), true)
    notify(src, 'success', 'notify.playlist_saved', 'Saved the playlist %s.', clean.name)

    return { id = id, playlists = refreshedPlaylists(src, clean.locationId) }
end)

lib.callback.register('nexdev_djsystem:sv:playlistRename', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'playlist',
        payload = payload,
        schema = SCHEMA_PLAYLIST_RENAME,
        action = 'playlistrename',
        proximity = false,
    })
    if not ok then return false end

    if not validPlaylistId(clean.id) then
        Sec.Flag(src, 'schema', 'playlistRename id', 2)
        return false
    end

    if not DB.Available() then
        notify(src, 'error', 'error.database', 'The database is unavailable. Try again shortly.')
        return false
    end

    if not Playlists.Rename(src, clean.id, clean.name) then
        notify(src, 'error', 'error.playlist_missing', 'That playlist could not be found.')
        return false
    end

    record(src, nil, 'playlist:rename', sformat('%d -> %s', clean.id, clean.name), true)
    notify(src, 'success', 'notify.playlist_renamed', 'Renamed the playlist to %s.', clean.name)

    return { ok = true, playlists = refreshedPlaylists(src, clean.locationId) }
end)

lib.callback.register('nexdev_djsystem:sv:playlistDelete', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'playlist',
        payload = payload,
        schema = SCHEMA_PLAYLIST_DELETE,
        action = 'playlistdelete',
        proximity = false,
    })
    if not ok then return false end

    if not validPlaylistId(clean.id) then
        Sec.Flag(src, 'schema', 'playlistDelete id', 2)
        return false
    end

    if not DB.Available() then
        notify(src, 'error', 'error.database', 'The database is unavailable. Try again shortly.')
        return false
    end

    if not Playlists.Delete(src, clean.id) then
        notify(src, 'error', 'error.playlist_missing', 'That playlist could not be found.')
        return false
    end

    record(src, nil, 'playlist:delete', tostring(clean.id), true)
    notify(src, 'success', 'notify.playlist_deleted', 'Playlist deleted.')

    return { ok = true, playlists = refreshedPlaylists(src, clean.locationId) }
end)

lib.callback.register('nexdev_djsystem:sv:playlistLoad', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'playlist',
        payload = payload,
        schema = SCHEMA_PLAYLIST_LOAD,
        action = 'playlistload',
    })
    if not ok then return false end

    if not validPlaylistId(clean.id) then
        Sec.Flag(src, 'schema', 'playlistLoad id', 2)
        return false
    end

    if not hasSession(src, clean.locationId, 'playlistLoad') then return false end

    if not DB.Available() then
        notify(src, 'error', 'error.database', 'The database is unavailable. Try again shortly.')
        return false
    end

    local tracks, mode, loadInfo = Playlists.Load(src, clean.locationId, clean.id, clean.mode)
    if not tracks then
        notify(src, 'error', 'error.playlist_empty', 'That playlist has no tracks in it.')
        return false
    end

    if not isConnected(src) or not State.HasSession(src, clean.locationId) then return false end

    local applied, added = State.QueueSet(src, clean.locationId, tracks, mode)
    if not applied then return false end

    Playlists.LogLoad(loadInfo, clean.locationId, added)

    record(src, clean.locationId, 'playlist:load', sformat('%d (%s, %d tracks)', clean.id, mode, added), true)
    notify(src, 'success', 'notify.playlist_loaded', 'Loaded %s tracks from the playlist.', added)

    return true
end)

lib.callback.register('nexdev_djsystem:sv:locationSave', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'location',
        payload = payload,
        schema = SCHEMA_LOCATION_SAVE,
        action = 'locationsave',
        proximity = false,
    })
    if not ok then return false end

    if not Perm.CanCreate(src) then return false end

    if not DB.Available() then
        notify(src, 'error', 'error.database', 'The database is unavailable. Try again shortly.')
        return false
    end

    local raw = payload.location
    if type(raw) ~= 'table' then return false end

    local normalised, location = State.NormalizeLocation(raw)
    if not normalised then
        notify(src, 'error', 'error.invalid_location',
            'That location could not be saved. Check the id, label and coordinates.')
        record(src, clean.location.id, 'location:rejected', tostring(location))
        return false
    end

    if location.id ~= clean.location.id then
        Sec.Flag(src, 'schema', 'locationSave id mismatch', 2)
        return false
    end

    location.persistent = true

    local existing = State.GetLocation(location.id)
    if not (existing and existing.persistent == true) then
        local maxLocations = securityCap('maxLocations', 100)
        if State.PersistentCount() >= maxLocations then
            notify(src, 'error', 'error.location_limit',
                'The server has reached its limit of %s saved locations.', maxLocations)
            return false
        end
    end

    local identifier = identityOf(src)
    local previous = existing and Utils.DeepClone(existing) or nil

    local added = State.AddLocation(location)
    if not added then return false end

    local saved, reason = State.Persist(location.id, identifier)
    if not saved then
        if previous then
            State.AddLocation(previous)
        else
            State.RemoveLocation(location.id)
        end

        if reason == 'location_limit' then
            notify(src, 'error', 'error.location_limit',
                'The server has reached its limit of %s saved locations.',
                securityCap('maxLocations', 100))
        else
            notify(src, 'error', 'error.invalid_location',
                'That location could not be saved. Check the id, label and coordinates.')
        end

        record(src, location.id, 'location:save_failed', tostring(reason), true)
        return false
    end

    State.SendLocations()

    local sessions = State.sessions[location.id]
    if sessions then
        for holder in pairs(sessions) do
            State.SendState(holder, location.id)
            State.SendPermissions(holder, location.id)
        end
    end

    record(src, location.id, 'location:save', location.label, true)
    notify(src, 'success', 'notify.location_saved', 'Saved the location %s.', location.label)

    return { id = location.id }
end)

lib.callback.register('nexdev_djsystem:sv:locationDelete', function(source, payload)
    local src = source

    local ok, clean = Sec.Guard(src, {
        key = 'location',
        payload = payload,
        schema = SCHEMA_LOCATION,
        action = 'locationdelete',
        proximity = false,
    })
    if not ok then return false end

    if not Perm.CanDelete(src, clean.locationId) then return false end

    local location = State.GetLocation(clean.locationId)
    if not location then
        notify(src, 'error', 'error.location_missing', 'That location does not exist.')
        return false
    end

    if location.persistent ~= true then
        notify(src, 'error', 'error.location_missing', 'That location does not exist.')
        return false
    end

    if not DB.Available() then
        notify(src, 'error', 'error.database', 'The database is unavailable. Try again shortly.')
        return false
    end

    if not DB.DeleteLocation(clean.locationId) then
        notify(src, 'error', 'error.location_missing', 'That location does not exist.')
        return false
    end

    local removed, restored = State.RemoveLocation(clean.locationId)
    if not removed then return false end

    State.SendLocations()

    record(src, clean.locationId, 'location:delete', restored and 'config entry restored' or nil, true)
    notify(src, 'success', 'notify.location_deleted', 'Location deleted.')

    return true
end)

local function handleItemUse(src)
    if not isConnected(src) then return end
    if not Sec.RateLimit(src, 'session') then return end

    local locationId, distance = State.Nearest(src)
    if not locationId or distance > Sec.ProximityRadius(locationId) then
        notify(src, 'error', 'notify.no_location_nearby', 'There is no DJ booth nearby.')
        return
    end

    if not Perm.Can(src, locationId, 'session') then
        notify(src, 'error', 'notify.no_permission', 'You are not allowed to do that here.')
        return
    end

    record(src, locationId, 'item:use', Config.Item.name)
    TriggerClientEvent(ITEM_EVENT, src, { locationId = locationId })
end

local function registerUsableItem()
    local item = Config.Item
    if type(item) ~= 'table' or item.enabled ~= true then return end
    if type(item.name) ~= 'string' or #item.name == 0 then return end

    local okState, state = pcall(GetResourceState, 'ox_inventory')
    if not okState or state ~= 'started' then
        lib.print.warn(('Config.Item.enabled is true but ox_inventory is not started — "%s" was not registered.')
            :format(item.name))
        return
    end

    local ok = pcall(function()
        exports.ox_inventory:registerUsableItem(item.name, function(src)
            handleItemUse(src)
        end)
    end)

    if ok then
        Utils.Debug(('registered usable item "%s"'):format(item.name))
    else
        lib.print.error(('failed to register the usable item "%s" with ox_inventory'):format(item.name))
    end
end

local adminAce = (Config.Permissions and Config.Permissions.adminAce) or 'nexdev_djsystem.admin'

local function reply(src, message)
    if type(src) == 'number' and src > 0 then
        if Framework and type(Framework.Notify) == 'function' then
            pcall(Framework.Notify, src, 'inform', message)
        end
        return
    end
    print('^5[nexdev_djsystem]^7 ' .. message)
end

lib.addCommand('djstop', {
    help = tr('command.djstop_help', 'Force stop playback at a DJ location'),
    params = {
        { name = 'location', type = 'string', help = tr('command.arg_location', 'Location id') },
    },
    restricted = adminAce,
}, function(source, args)
    local src = source

    local ok, locationId = Validation.locationId(args.location)
    if not ok or not State.GetLocation(locationId) then
        reply(src, tr('error.location_missing', 'That location does not exist.'))
        return
    end

    State.Stop(0, locationId)
    State.ReleaseDJ(locationId, 'admin')

    record(src, locationId, 'admin:stop', nil, true)
    reply(src, tr('admin.force_stopped', 'Force stopped playback at %s.', locationId))
end)

lib.addCommand('djreload', {
    help = tr('command.djreload_help', 'Reload DJ locations from the database'),
    restricted = adminAce,
}, function(source)
    local src = source

    CreateThread(function()
        if not DB.Available() then
            reply(src, tr('error.database', 'The database is unavailable. Try again shortly.'))
            return
        end

        local total = State.Reload()
        record(src, nil, 'admin:reload', tostring(total), true)
        reply(src, tr('admin.reloaded', 'Reloaded %s DJ locations.', total))
    end)
end)

lib.addCommand('djadmin', {
    help = tr('command.djadmin_help', 'List, stop or clear DJ sessions'),
    params = {
        { name = 'action', type = 'string', help = 'list | stop | kick' },
        { name = 'target', type = 'string', optional = true,
          help = tr('command.arg_location', 'Location id') .. ' / ' .. tr('command.arg_player', 'Server id of the player') },
    },
    restricted = adminAce,
}, function(source, args)
    local src = source
    local action = slower(tostring(args.action or ''))

    if action == 'list' then
        local lines, count = {}, 0

        for locationId, location in pairs(State.locations) do
            if count >= MAX_LIST_LINES then break end

            local state = State.states[locationId]
            local dj = state and state.dj
            local track = state and state.track

            count = count + 1
            lines[count] = sformat('%s (%s) — dj: %s — listeners: %d — sessions: %d — %s',
                locationId,
                location.persistent and 'db' or 'config',
                dj and sformat('%s [%d]', dj.name, dj.serverId) or 'none',
                state and state.listeners or 0,
                State.SessionCount(locationId),
                track and track.title or 'idle')
        end

        if count == 0 then
            reply(src, tr('menu.no_locations', 'No DJ locations are configured.'))
            return
        end

        print('^5[nexdev_djsystem]^7 DJ locations:')
        for i = 1, count do
            print('  ' .. lines[i])
        end

        if src > 0 then
            reply(src, sformat('%d DJ location(s); the full listing was written to the server console.', count))
        end

        record(src, nil, 'admin:list')
        return
    end

    if action == 'stop' then
        local ok, locationId = Validation.locationId(args.target)
        if not ok or not State.GetLocation(locationId) then
            reply(src, tr('error.location_missing', 'That location does not exist.'))
            return
        end

        State.Stop(0, locationId)
        State.ReleaseDJ(locationId, 'admin')

        record(src, locationId, 'admin:stop', nil, true)
        reply(src, tr('admin.force_stopped', 'Force stopped playback at %s.', locationId))
        return
    end

    if action == 'kick' then
        local target = tonumber(args.target)
        if not target or target ~= mfloor(target) or not isConnected(target) then
            reply(src, tr('admin.player_not_found', 'No player with that server id is online.'))
            return
        end

        local closed = State.CloseAllSessions(target, 'closed_by_an_admin')

        for locationId, state in pairs(State.states) do
            if state.dj and state.dj.serverId == target then
                State.ReleaseDJ(locationId, 'admin')
            end
        end

        record(src, nil, 'admin:kick', sformat('%d (%d session(s))', target, closed), true)
        reply(src, tr('admin.session_closed', 'Closed the DJ session for %s.', GetPlayerName(target) or target))
        return
    end

    reply(src, 'Usage: /djadmin list | /djadmin stop <locationId> | /djadmin kick <serverId>')
end)

AddEventHandler('playerDropped', function()
    local src = source
    if type(src) ~= 'number' or src <= 0 then return end

    State.PlayerDropped(src)
    Sec.ClearPlayer(src)
    Perm.ClearCache(src)

    staleLogged[src] = nil

    if Framework and type(Framework.ClearCache) == 'function' then
        pcall(Framework.ClearCache, src)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    for locationId, bucket in pairs(State.sessions) do
        for src in pairs(bucket) do
            bucket[src] = nil
        end
        State.sessions[locationId] = nil

        local state = State.states[locationId]
        if state then state.dj = nil end
    end

    Sec.Log(0, 'shutdown', 'DJ system stopped', 'info')
end)

CreateThread(function()
    Wait(500)

    if lib and type(lib.versionCheck) == 'function' then
        pcall(lib.versionCheck, VERSION_REPO)
    end

    registerUsableItem()

    if Sec and type(Sec.OnLog) == 'function' and DB and type(DB.Log) == 'function' then
        Sec.OnLog(function(entry)
            if entry.level == 'info' then return end
            DB.Log(entry.identifier, entry.name, nil, entry.action, entry.detail)
        end)
    end

    Sec.Log(0, 'startup', sformat('DJ system ready (framework: %s)', tostring(Framework.name)), 'info')
end)
