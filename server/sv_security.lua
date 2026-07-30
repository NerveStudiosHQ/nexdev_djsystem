Sec = {}

local type, tostring, tonumber = type, tostring, tonumber
local pcall, pairs, select, next = pcall, pairs, select, next
local mfloor, msqrt, mhuge = math.floor, math.sqrt, math.huge
local sformat, sgsub, ssub, sbyte = string.format, string.gsub, string.sub, string.byte
local tremove = table.remove

local BUCKET_IDLE_MS      = 180000
local SWEEP_INTERVAL_MS   = 30000
local TOKEN_TTL_MS        = 60000
local MAX_TOKENS_PER_SRC  = 8
local WEBHOOK_INTERVAL_MS = 2000
local WEBHOOK_BATCH       = 10
local WEBHOOK_QUEUE_MAX   = 120
local WEBHOOK_TIMEOUT_MS  = 15000
local WEBHOOK_BACKOFF_MS  = 15000
local WARN_NOTIFY_MS      = 10000
local TRACE_LOG_MS        = 10000
local PROXIMITY_MAX       = 250.0
local MAX_POINT_SCAN      = 32

local RATE_FALLBACK_RATE  = 2.0
local RATE_FALLBACK_BURST = 4

local STRIKE_DEFAULTS = { warn = 3, kick = 8, ban = 15, decaySeconds = 60 }

local LEVEL_TAG = {
    info  = '^2info ^7',
    warn  = '^3warn ^7',
    error = '^1error^7',
}

local LEVEL_COLOR = {
    info  = 3447003,
    warn  = 16098851,
    error = 15158332,
}

local buckets = {}
local strikes = {}
local refusalLogged = {}
local ledger = {}
local tokens = {}
local tokenCounts = {}

local uidIndex = {}

local logHooks = {}
local banAdapter = nil

local webhookQueue = {}
local webhookDropped = 0
local webhookBusy = false
local webhookSentAt = 0
local webhookBlockedUntil = 0
local webhookThreadRunning = false

local function now()
    local ok, value = pcall(GetGameTimer)
    if ok and type(value) == 'number' then return value end
    return 0
end

local function isFinite(value)
    return type(value) == 'number' and value == value and value ~= mhuge and value ~= -mhuge
end

function Sec.ScrubName(name)
    if type(name) ~= 'string' or #name == 0 then return 'Unknown' end
    if #name > 256 then name = ssub(name, 1, 256) end

    local stripped = sgsub(name, '%^%d', '')

    local ok, clean = Validation.name(stripped)
    if not ok or type(clean) ~= 'string' or #clean == 0 then return 'Unknown' end
    return clean
end

local function describePlayer(src)
    if type(src) ~= 'number' or src <= 0 then return 'Server console', nil end

    local name = 'Unknown'
    local okName, raw = pcall(GetPlayerName, src)
    if okName and type(raw) == 'string' then name = Sec.ScrubName(raw) end

    local identifier
    if Framework and type(Framework.GetIdentifier) == 'function' then
        local okIdent, value = pcall(Framework.GetIdentifier, src)
        if okIdent and type(value) == 'string' and #value > 0 then identifier = value end
    end

    if not identifier then
        local okLicense, license = pcall(GetPlayerIdentifierByType, src, 'license')
        if okLicense and type(license) == 'string' and #license > 0 then identifier = license end
    end

    if type(identifier) == 'string' and (#identifier < 6 or #identifier > 128) then identifier = nil end

    return name, identifier
end

local function notifyPlayer(src, kind, message)
    if type(src) ~= 'number' or src <= 0 then return end
    if not (Framework and type(Framework.Notify) == 'function') then return end
    pcall(Framework.Notify, src, kind, message)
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

local function resolveLocation(locationId)
    if type(locationId) ~= 'string' or #locationId == 0 or #locationId > 48 then return nil end

    if State and type(State.GetLocation) == 'function' then
        local ok, location = pcall(State.GetLocation, locationId)
        if ok and type(location) == 'table' then return location end
    end

    local defaults = Config and Config.DefaultLocations
    if type(defaults) == 'table' then
        for i = 1, #defaults do
            local entry = defaults[i]
            if type(entry) == 'table' and entry.id == locationId then return entry end
        end
    end

    return nil
end

local bucketConfigCache = {}

local RATE_LIMIT_TRACE = {
    location = true,
}

local function bucketConfig(key)
    local cached = bucketConfigCache[key]
    if cached then return cached[1], cached[2] end

    local limits = Config and Config.Security and Config.Security.rateLimits
    local entry = type(limits) == 'table' and limits[key] or nil

    local rate = tonumber(entry and entry.rate)
    local burst = tonumber(entry and entry.burst)

    if not isFinite(rate) or rate <= 0 or rate > 1000 then rate = RATE_FALLBACK_RATE end
    if not isFinite(burst) or burst < 1 or burst > 1000 then burst = RATE_FALLBACK_BURST end
    burst = mfloor(burst)

    bucketConfigCache[key] = { rate, burst }
    return rate, burst
end

function Sec.RateLimit(src, key)
    if src == 0 then return true end
    if type(src) ~= 'number' or src < 0 or src ~= mfloor(src) then return false end
    if type(key) ~= 'string' or #key == 0 or #key > 32 then return false end

    local rate, burst = bucketConfig(key)
    local id = src .. ':' .. key
    local stamp = now()
    local bucket = buckets[id]

    if not bucket then
        bucket = { tokens = burst, stamp = stamp, burst = burst }
        buckets[id] = bucket
    end

    local elapsed = stamp - bucket.stamp
    if elapsed < 0 then elapsed = 0 end
    bucket.stamp = stamp

    if elapsed > 0 then
        bucket.tokens = bucket.tokens + (elapsed / 1000.0) * rate
        if bucket.tokens > burst then bucket.tokens = burst end
    end

    if bucket.tokens < 1.0 then return false end

    bucket.tokens = bucket.tokens - 1.0
    return true
end

function Sec.Validate(payload, schema, src, context)
    local ok, clean = Validation.schema(payload, schema)
    if ok then return true, clean end

    if type(src) == 'number' and src > 0 then
        local detail = tostring(clean)
        if type(context) == 'string' and #context > 0 then
            detail = context .. ' -> ' .. detail
        end
        Sec.Flag(src, 'schema', detail, 2)
    end

    return false, clean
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

local function distance3(ax, ay, az, bx, by, bz)
    local dx, dy, dz = ax - bx, ay - by, az - bz
    return msqrt(dx * dx + dy * dy + dz * dz)
end

local function radiusFor(location)
    local base = tonumber(Config and Config.SessionRange)
    if not isFinite(base) or base <= 0 then base = 12.0 end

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

    local radius = largest + 5.0
    if base > radius then radius = base end
    if radius > PROXIMITY_MAX then radius = PROXIMITY_MAX end
    return radius
end

function Sec.ProximityRadius(locationId)
    return radiusFor(resolveLocation(locationId))
end

local function nearestDistance(src, location)
    local px, py, pz = playerCoords(src)
    if not px then return nil end

    local best

    local ax, ay, az = readXYZ(location.coords)
    if ax then best = distance3(px, py, pz, ax, ay, az) end

    local points = location.soundPoints
    if type(points) == 'table' then
        local count = #points
        if count > MAX_POINT_SCAN then count = MAX_POINT_SCAN end
        for i = 1, count do
            local point = points[i]
            if type(point) == 'table' then
                local sx, sy, sz = readXYZ(point.coords or point)
                if sx then
                    local d = distance3(px, py, pz, sx, sy, sz)
                    if not best or d < best then best = d end
                end
            end
        end
    end

    return best
end

function Sec.DistanceTo(src, locationId)
    local location = resolveLocation(locationId)
    if not location then return nil end
    return nearestDistance(src, location)
end

function Sec.ProximityCheck(src, locationId, force)
    if src == 0 then return true end

    if force ~= true and Config and Config.RequirePresence == false then
        if Perm and type(Perm.IsCreator) == 'function' then
            local ok, allowed = pcall(Perm.IsCreator, src)
            if ok and allowed == true then return true end
        end
    end

    local location = resolveLocation(locationId)
    if not location then return false end

    local distance = nearestDistance(src, location)
    if not distance then return false end

    return distance <= radiusFor(location)
end

function Sec.OnLog(fn)
    if type(fn) ~= 'function' then return end
    logHooks[#logHooks + 1] = fn
end

local function scrubForWebhook(text)
    if type(text) ~= 'string' or #text == 0 then return '-' end

    local ok, clean = Validation.text(text, 512)
    if not ok or type(clean) ~= 'string' or #clean == 0 then return '-' end

    clean = sgsub(clean, '@', '@\226\128\139')
    if #clean > 1000 then clean = ssub(clean, 1, 1000) end
    return clean
end

local function webhookUrl()
    local url = GetConvar('nexdev_djsystem_webhook', '')
    if type(url) ~= 'string' then return nil end
    if #url < 20 or #url > 512 then return nil end
    if ssub(url, 1, 8) ~= 'https://' then return nil end
    return url
end

local function isoTimestamp()
    local ok, stamp = pcall(os.date, '!%Y-%m-%dT%H:%M:%SZ')
    if ok and type(stamp) == 'string' then return stamp end
    return nil
end

local function flushWebhook()
    if webhookBusy then
        if now() - webhookSentAt > WEBHOOK_TIMEOUT_MS then webhookBusy = false else return end
    end

    if now() < webhookBlockedUntil then return end

    local url = webhookUrl()
    if not url then
        webhookQueue = {}
        webhookDropped = 0
        return
    end

    local room = WEBHOOK_BATCH
    if webhookDropped > 0 then room = room - 1 end

    local batch = {}
    for _ = 1, room do
        local embed = tremove(webhookQueue, 1)
        if not embed then break end
        batch[#batch + 1] = embed
    end

    if #batch == 0 then return end

    if webhookDropped > 0 then
        batch[#batch + 1] = {
            title = 'Events dropped',
            description = webhookDropped .. ' further events were dropped to keep the webhook queue bounded.',
            color = LEVEL_COLOR.warn,
            timestamp = isoTimestamp(),
        }
        webhookDropped = 0
    end

    local encoded, body = pcall(json.encode, {
        username = 'nexdev_djsystem',
        allowed_mentions = { parse = {} },
        embeds = batch,
    })

    if not encoded or type(body) ~= 'string' or #body == 0 then return end

    webhookBusy = true
    webhookSentAt = now()

    local ok = pcall(PerformHttpRequest, url, function(status)
        webhookBusy = false
        if type(status) == 'number' and (status < 200 or status > 299) then
            webhookBlockedUntil = now() + WEBHOOK_BACKOFF_MS
            print(sformat('^5[nexdev_djsystem]^7 %s discord webhook rejected the request (status %d); backing off.',
                LEVEL_TAG.error, status))
        end
    end, 'POST', body, { ['Content-Type'] = 'application/json' })

    if not ok then
        webhookBusy = false
        webhookBlockedUntil = now() + WEBHOOK_BACKOFF_MS
    end
end

local function ensureWebhookThread()
    if webhookThreadRunning then return end
    webhookThreadRunning = true

    CreateThread(function()
        while true do
            Wait(WEBHOOK_INTERVAL_MS)
            if #webhookQueue == 0 and not webhookBusy then
                webhookThreadRunning = false
                return
            end
            flushWebhook()
        end
    end)
end

local function queueWebhook(src, name, identifier, action, detail, level)
    if not webhookUrl() then return end

    if #webhookQueue >= WEBHOOK_QUEUE_MAX then
        webhookDropped = webhookDropped + 1
        return
    end

    local fields = {}

    if type(src) == 'number' and src > 0 then
        fields[#fields + 1] = { name = 'Player', value = scrubForWebhook(name .. ' [' .. src .. ']'), inline = true }
        fields[#fields + 1] = { name = 'Identifier', value = scrubForWebhook(identifier), inline = true }
    else
        fields[#fields + 1] = { name = 'Source', value = 'Server console', inline = true }
    end

    if type(detail) == 'string' and #detail > 0 then
        fields[#fields + 1] = { name = 'Detail', value = scrubForWebhook(detail), inline = false }
    end

    webhookQueue[#webhookQueue + 1] = {
        title = ssub(scrubForWebhook(action), 1, 240),
        color = LEVEL_COLOR[level] or LEVEL_COLOR.info,
        fields = fields,
        footer = { text = 'nexdev_djsystem' },
        timestamp = isoTimestamp(),
    }

    ensureWebhookThread()
end

function Sec.Log(src, action, detail, level)
    if type(action) ~= 'string' or #action == 0 then return end
    if #action > 64 then action = ssub(action, 1, 64) end
    if not LEVEL_TAG[level] then level = 'info' end

    if detail ~= nil and type(detail) ~= 'string' then detail = tostring(detail) end
    if type(detail) == 'string' and #detail > 512 then detail = ssub(detail, 1, 512) end

    local name, identifier = describePlayer(src)
    identifier = identifier or 'unknown'

    local toConsole = level == 'error'
    if not toConsole then
        local configured = Config and Config.Security and Config.Security.logToConsole
        toConsole = configured ~= false
    end

    if toConsole then
        if type(src) == 'number' and src > 0 then
            print(sformat('^5[nexdev_djsystem]^7 %s %s^7 [%d] ^9%s^7 %s',
                LEVEL_TAG[level], name, src, action, detail or ''))
        else
            print(sformat('^5[nexdev_djsystem]^7 %s console ^9%s^7 %s',
                LEVEL_TAG[level], action, detail or ''))
        end
    end

    if #logHooks > 0 then
        local entry = {
            src = (type(src) == 'number' and src > 0) and src or nil,
            name = name,
            identifier = identifier,
            action = action,
            detail = detail,
            level = level,
            timestamp = os.time(),
        }
        for i = 1, #logHooks do
            pcall(logHooks[i], entry)
        end
    end

    queueWebhook(src, name, identifier, action, detail, level)
end

local function traceRefusal(kind, src, action, detail)
    if type(src) ~= 'number' or src <= 0 then return end

    local store = refusalLogged[kind]
    if not store then
        store = {}
        refusalLogged[kind] = store
    end

    local stamp = now()
    local last = store[src]
    if last and stamp >= last and (stamp - last) < TRACE_LOG_MS then return end

    store[src] = stamp
    Sec.Log(src, action, detail, 'warn')
end

local function strikeConfig()
    local configured = Config and Config.Security and Config.Security.strikes
    if type(configured) ~= 'table' then return STRIKE_DEFAULTS end

    local warn = tonumber(configured.warn)
    local kick = tonumber(configured.kick)
    local ban = tonumber(configured.ban)
    local decay = tonumber(configured.decaySeconds)

    if not isFinite(warn) or warn < 1 then warn = STRIKE_DEFAULTS.warn end
    if not isFinite(kick) or kick < 1 then kick = STRIKE_DEFAULTS.kick end
    if not isFinite(ban) or ban < 1 then ban = STRIKE_DEFAULTS.ban end
    if not isFinite(decay) or decay < 1 then decay = STRIKE_DEFAULTS.decaySeconds end

    if kick < warn then kick = warn end
    if ban < kick then ban = kick end

    return { warn = warn, kick = kick, ban = ban, decaySeconds = decay }
end

function Sec.SetBanAdapter(fn)
    if type(fn) ~= 'function' then
        banAdapter = nil
        return
    end
    banAdapter = fn
    Sec.Log(0, 'security', 'ban adapter registered', 'info')
end

function Sec.HasBanAdapter()
    return type(banAdapter) == 'function'
end

local function stillConnected(src)
    local ok, name = pcall(GetPlayerName, src)
    return ok and type(name) == 'string' and #name > 0
end

local function kickPlayer(src, reason)
    if not stillConnected(src) then return end
    pcall(DropPlayer, src, tr('notify.strike_warning',
        'Disconnected by the DJ system after repeated invalid requests.') .. ' (' .. reason .. ')')
end

local function banPlayer(src, reason, identifier)
    if not Sec.HasBanAdapter() then return false end
    local ok, applied = pcall(banAdapter, src, reason, identifier)
    return ok and applied ~= false
end

local function decayEntry(entry, stamp, decaySeconds)
    local elapsed = (stamp - entry.stamp) / 1000.0
    if elapsed > 0 then
        entry.count = entry.count - (elapsed / decaySeconds)
        if entry.count < 0 then entry.count = 0 end
        entry.stamp = stamp
    end
    return entry.count
end

function Sec.Strikes(src)
    local entry = strikes[src]
    if not entry then return 0 end

    local elapsed = (now() - entry.stamp) / 1000.0
    if elapsed <= 0 then return entry.count end

    local count = entry.count - (elapsed / strikeConfig().decaySeconds)
    if count < 0 then count = 0 end
    return count
end

function Sec.LedgerStrikes(identifier)
    if type(identifier) ~= 'string' then return 0 end

    local entry = ledger[identifier]
    if not entry then return 0 end

    local elapsed = (now() - entry.stamp) / 1000.0
    if elapsed <= 0 then return entry.count end

    local count = entry.count - (elapsed / strikeConfig().decaySeconds)
    if count < 0 then count = 0 end
    return count
end

function Sec.Flag(src, reason, detail, weight)
    if type(src) ~= 'number' or src <= 0 then return 0 end
    if type(reason) ~= 'string' or #reason == 0 then reason = 'unknown' end
    if #reason > 32 then reason = ssub(reason, 1, 32) end

    weight = tonumber(weight)
    if not isFinite(weight) or weight <= 0 or weight > 10 then weight = 1.0 end

    local stamp = now()
    local config = strikeConfig()
    local name, identifier = describePlayer(src)

    local entry = strikes[src]
    if not entry then
        entry = { count = 0.0, stamp = stamp, warned = 0 }
        strikes[src] = entry
    else
        decayEntry(entry, stamp, config.decaySeconds)
    end
    entry.stamp = stamp
    entry.count = entry.count + weight

    local count = entry.count
    local lifetime = count

    if identifier then
        local record = ledger[identifier]
        if not record then
            record = { count = 0.0, stamp = stamp }
            ledger[identifier] = record
        else
            decayEntry(record, stamp, config.decaySeconds)
        end
        record.stamp = stamp
        record.count = record.count + weight
        lifetime = record.count
    end

    local level = count >= config.kick and 'error' or (count >= config.warn and 'warn' or 'info')
    Sec.Log(src, 'flag:' .. reason,
        sformat('%s (strikes %.1f/%d, lifetime %.1f/%d)', detail or '-', count, config.kick, lifetime, config.ban),
        level)

    if lifetime >= config.ban and Config and Config.Security and Config.Security.autoBan == true then
        if not Sec.HasBanAdapter() then
            Sec.Log(src, 'security:ban_unavailable',
                'autoBan is enabled but no ban adapter is registered — kicking instead. Register one with Sec.SetBanAdapter(fn).',
                'error')
        elseif not identifier then
            Sec.Log(src, 'security:ban_unavailable',
                'autoBan reached but the player identifier could not be resolved — kicking instead.', 'error')
        elseif banPlayer(src, 'nexdev_djsystem: ' .. reason, identifier) then
            Sec.Log(src, 'security:ban',
                sformat('%s banned after %.1f lifetime strikes (%s)', name, lifetime, reason), 'error')
            strikes[src] = nil
            ledger[identifier] = nil
            kickPlayer(src, reason)
            return count
        else
            Sec.Log(src, 'security:ban_failed',
                'the registered ban adapter refused or errored — kicking instead.', 'error')
        end
    end

    if count >= config.kick or lifetime >= config.ban then
        Sec.Log(src, 'security:kick',
            sformat('%s kicked after %.1f strikes (%s)', name, count, reason), 'error')
        strikes[src] = nil
        kickPlayer(src, reason)
        return count
    end

    if count >= config.warn and (stamp - entry.warned) > WARN_NOTIFY_MS then
        entry.warned = stamp
        notifyPlayer(src, 'error', tr('notify.strike_warning',
            'Your requests are being rejected. Continuing will disconnect you.'))
    end

    return count
end

local function isSimpleId(value, maxLength)
    if type(value) ~= 'string' then return false end
    local n = #value
    if n == 0 or n > maxLength then return false end
    for i = 1, n do
        local b = sbyte(value, i)
        local alnum = (b >= 48 and b <= 57) or (b >= 97 and b <= 122) or (b >= 65 and b <= 90)
        if not (alnum or b == 45 or b == 95) then return false end
    end
    return true
end

local function indexToken(uid, token, src)
    local holders = uidIndex[uid]
    if not holders then
        holders = {}
        uidIndex[uid] = holders
    end

    local owned = holders[src]
    if not owned then
        owned = {}
        holders[src] = owned
    end

    owned[token] = true
end

local function unindexToken(uid, token, src)
    local holders = uidIndex[uid]
    if not holders then return end

    local owned = holders[src]
    if not owned then return end

    owned[token] = nil
    if next(owned) == nil then
        holders[src] = nil
        if next(holders) == nil then uidIndex[uid] = nil end
    end
end

local function pruneTokens(src, stamp)
    local store = tokens[src]
    if not store then return 0 end

    local remaining, oldestToken, oldestExpiry = 0, nil, nil
    for token, entry in pairs(store) do
        if entry.expires <= stamp then
            store[token] = nil
            unindexToken(entry.uid, token, src)
        else
            remaining = remaining + 1
            if not oldestExpiry or entry.expires < oldestExpiry then
                oldestExpiry = entry.expires
                oldestToken = token
            end
        end
    end

    if remaining == 0 then
        tokens[src] = nil
        tokenCounts[src] = nil
        return 0, nil
    end

    tokenCounts[src] = remaining
    return remaining, oldestToken
end

function Sec.IssueToken(src, uid)
    if type(src) ~= 'number' or src <= 0 then return nil end
    if not isSimpleId(uid, 32) then return nil end

    local stamp = now()
    local remaining, oldest = pruneTokens(src, stamp)

    local store = tokens[src]
    if not store then
        store = {}
        tokens[src] = store
        remaining = 0
    end

    if remaining >= MAX_TOKENS_PER_SRC and oldest then
        local evicted = store[oldest]
        store[oldest] = nil
        if evicted then unindexToken(evicted.uid, oldest, src) end
        remaining = remaining - 1
    end

    local token = Utils.GenerateUid(16)
    if store[token] then token = Utils.GenerateUid(16) .. Utils.GenerateUid(8) end

    store[token] = { uid = uid, expires = stamp + TOKEN_TTL_MS }
    tokenCounts[src] = remaining + 1
    indexToken(uid, token, src)

    return token
end

function Sec.ConsumeToken(src, uid, token)
    if type(src) ~= 'number' or src <= 0 then return false end
    if not isSimpleId(uid, 32) then return false end
    if not isSimpleId(token, 64) then return false end

    local store = tokens[src]
    if not store then return false end

    local entry = store[token]
    if not entry then return false end

    store[token] = nil
    unindexToken(entry.uid, token, src)

    if next(store) == nil then
        tokens[src] = nil
        tokenCounts[src] = nil
    else
        local count = (tokenCounts[src] or 1) - 1
        if count < 1 then count = 1 end
        tokenCounts[src] = count
    end

    if entry.expires <= now() then return false end
    if entry.uid ~= uid then return false end

    return true
end

function Sec.RevokeTokens(uid)
    if not isSimpleId(uid, 32) then return 0 end

    local holders = uidIndex[uid]
    if not holders then return 0 end
    uidIndex[uid] = nil

    local revoked = 0

    for src, owned in pairs(holders) do
        local store = tokens[src]
        if store then
            for token in pairs(owned) do
                if store[token] ~= nil then
                    store[token] = nil
                    revoked = revoked + 1
                end
            end

            local remaining = 0
            for _ in pairs(store) do remaining = remaining + 1 end

            if remaining == 0 then
                tokens[src] = nil
                tokenCounts[src] = nil
            else
                tokenCounts[src] = remaining
            end
        end
    end

    return revoked
end

function Sec.Guard(src, opts)
    if type(opts) ~= 'table' then return false end
    if type(src) ~= 'number' or src < 0 or src ~= mfloor(src) then return false end

    if opts.key ~= nil then
        if not Sec.RateLimit(src, opts.key) then
            if RATE_LIMIT_TRACE[opts.key] then
                traceRefusal('rate_limit', src, 'rate_limit:refused', tostring(opts.key))
            end
            return false
        end
    end

    local clean = {}
    if opts.schema ~= nil then
        local ok, result = Sec.Validate(opts.payload, opts.schema, src, tostring(opts.key or opts.action or 'payload'))
        if not ok then return false end
        clean = result
    end

    local locationId = opts.locationId
    if locationId == nil and type(clean) == 'table' then locationId = clean.locationId end

    if opts.action ~= nil then
        if not (Perm and type(Perm.Can) == 'function') then return false end

        local ok, allowed = pcall(Perm.Can, src, locationId, opts.action)
        if not ok or allowed ~= true then
            traceRefusal('permission', src, 'permission:refused',
                tostring(opts.action) .. '@' .. tostring(locationId))
            return false
        end
    end

    if opts.proximity ~= false and locationId ~= nil then
        if not Sec.ProximityCheck(src, locationId) then
            traceRefusal('proximity', src, 'proximity:refused', tostring(locationId))
            return false
        end
    end

    return true, clean
end

function Sec.ClearPlayer(src)
    if type(src) ~= 'number' or src <= 0 then return end

    local prefix = src .. ':'
    local prefixLength = #prefix
    for id in pairs(buckets) do
        if ssub(id, 1, prefixLength) == prefix then buckets[id] = nil end
    end

    local store = tokens[src]
    if store then
        for token, entry in pairs(store) do
            unindexToken(entry.uid, token, src)
        end
    end

    for _, store in pairs(refusalLogged) do
        store[src] = nil
    end

    strikes[src] = nil
    tokens[src] = nil
    tokenCounts[src] = nil
end

AddEventHandler('playerDropped', function()
    Sec.ClearPlayer(source)
end)

CreateThread(function()
    while true do
        Wait(SWEEP_INTERVAL_MS)

        local stamp = now()

        for id, bucket in pairs(buckets) do
            if stamp - bucket.stamp > BUCKET_IDLE_MS then buckets[id] = nil end
        end

        local decay = strikeConfig().decaySeconds

        for src, entry in pairs(strikes) do
            local elapsed = (stamp - entry.stamp) / 1000.0
            if elapsed > 0 and (entry.count - (elapsed / decay)) <= 0 then
                strikes[src] = nil
            end
        end

        for identifier, entry in pairs(ledger) do
            local elapsed = (stamp - entry.stamp) / 1000.0
            if elapsed > 0 and (entry.count - (elapsed / decay)) <= 0 then
                ledger[identifier] = nil
            end
        end

        for _, store in pairs(refusalLogged) do
            for src, last in pairs(store) do
                if stamp - last > TRACE_LOG_MS then store[src] = nil end
            end
        end

        for src in pairs(tokens) do
            pruneTokens(src, stamp)
        end
    end
end)

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    if Config and Config.Security and Config.Security.autoBan == true and not Sec.HasBanAdapter() then
        print('^5[nexdev_djsystem]^7 ' .. LEVEL_TAG.warn ..
            ' Config.Security.autoBan is enabled but no ban adapter is registered. ' ..
            'Escalation will stop at a kick until Sec.SetBanAdapter(fn) is called.')
    end
end)
