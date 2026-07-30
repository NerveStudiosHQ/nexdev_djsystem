Validation = {}

local type, tonumber, tostring, pcall = type, tonumber, tostring, pcall
local pairs, ipairs, select = pairs, ipairs, select
local sbyte, ssub, slower, sfind, smatch = string.byte, string.sub, string.lower, string.find, string.match
local mfloor, mabs, mhuge = math.floor, math.abs, math.huge
local tconcat = table.concat

local MAX_DEPTH = 6
local MAX_NODES = 2000
local MAX_KEYS_PER_TABLE = 512
local MAX_TEXT_INPUT = 8192
local MAX_HOST_LENGTH = 253
local MAX_LABEL_LENGTH = 63
local MAX_COORD_ABS = 20000.0

local SEC_DEFAULTS = {
    maxUrlLength = 512,
    maxQueue = 100,
    maxPlaylists = 25,
    maxPlaylistTracks = 100,
    maxLocations = 100,
    maxSoundPoints = 12,
    maxEffectPoints = 24,
    maxTitle = 120,
    maxName = 48,
    maxTrackDuration = 10800,
}

Validation.CONTROL_ACTIONS = {
    play = true, pause = true, resume = true, stop = true, next = true, prev = true,
    seek = true, volume = true, distance = true, loop = true, shuffle = true,
    skipfwd = true, skipback = true, falloff = true,
}

Validation.QUEUE_OPS = { remove = true, move = true, clear = true, playnow = true }
Validation.LOOP_MODES = { off = true, one = true, all = true }
Validation.FALLOFFS = { linear = true, quadratic = true, exponential = true }
Validation.PLAYLIST_MODES = { replace = true, append = true }
Validation.PERMISSION_MODES = {
    open = true, job = true, gang = true, identifier = true, ace = true, any = true, mixed = true,
}
Validation.PERMISSION_TIERS = { open = true, dj = true, admin = true }
Validation.EFFECT_POINT_TYPES = { light = true, laser = true, smoke = true, spark = true, any = true }
Validation.LIGHT_MODES = { rgb = true, static = true, strobe = true }
Validation.LASER_MODES = { rgb = true, static = true }

Validation.MEDIA_EXTENSIONS = {
    '.mp3', '.ogg', '.wav', '.m4a', '.aac', '.flac', '.opus', '.webm',
}

Validation.YOUTUBE_HOSTS = {
    ['youtube.com'] = true,
    ['www.youtube.com'] = true,
    ['m.youtube.com'] = true,
    ['music.youtube.com'] = true,
    ['youtu.be'] = true,
    ['www.youtu.be'] = true,
    ['youtube-nocookie.com'] = true,
    ['www.youtube-nocookie.com'] = true,
}

local ALLOWED_SCHEMES = { https = true }

local ALLOWED_PORTS = { [443] = true }

local DENY_HOST_EXACT = {
    ['localhost'] = true,
    ['localhost.localdomain'] = true,
    ['ip6-localhost'] = true,
    ['ip6-loopback'] = true,
    ['broadcasthost'] = true,
    ['metadata'] = true,
    ['metadata.google.internal'] = true,
    ['metadata.goog'] = true,
    ['instance-data'] = true,
    ['169.254.169.254'] = true,
    ['fd00:ec2::254'] = true,
}

local DENY_HOST_SUFFIX = {
    '.localhost', '.local', '.internal', '.intranet', '.lan', '.home', '.corp',
    '.localdomain', '.private', '.test', '.example', '.invalid', '.onion', '.arpa',
}

local DENY_HOST_PREFIX_LITERAL = {
    '::1', '::', 'fc00:', 'fc:', 'fd00:', 'fd:', 'fe80:', '[',
}

local DENY_HOST_PREFIX_IPV4 = {
    '127.', '10.', '0.', '169.254.', '192.168.',
    '172.16.', '172.17.', '172.18.', '172.19.', '172.20.', '172.21.', '172.22.', '172.23.',
    '172.24.', '172.25.', '172.26.', '172.27.', '172.28.', '172.29.', '172.30.', '172.31.',
    '100.64.', '100.65.', '100.126.', '100.127.',
}

local PATH_DENY_BYTE = {
    [34] = true,
    [39] = true,
    [60] = true,
    [62] = true,
    [91] = true,
    [92] = true,
    [93] = true,
    [94] = true,
    [96] = true,
    [123] = true,
    [124] = true,
    [125] = true,
}

local TEXT_STRIP_BYTE = {
    [34] = true,
    [38] = true,
    [39] = true,
    [60] = true,
    [62] = true,
    [92] = true,
    [96] = true,
}

local function isDigitB(b) return b ~= nil and b >= 48 and b <= 57 end
local function isLowerB(b) return b ~= nil and b >= 97 and b <= 122 end
local function isUpperB(b) return b ~= nil and b >= 65 and b <= 90 end
local function isAlphaB(b) return isLowerB(b) or isUpperB(b) end
local function isAlnumB(b) return isAlphaB(b) or isDigitB(b) end
local function isHexB(b)
    return isDigitB(b) or (b ~= nil and ((b >= 97 and b <= 102) or (b >= 65 and b <= 70)))
end

local function secNum(key)
    local security = Config and Config.Security
    local value = security and security[key]
    if type(value) == 'number' and value == value and value ~= mhuge and value ~= -mhuge and value > 0 then
        return mfloor(value)
    end
    return SEC_DEFAULTS[key]
end

local function secBool(key, fallback)
    local security = Config and Config.Security
    local value = security and security[key]
    if type(value) == 'boolean' then return value end
    return fallback
end

local function audioNum(key, fallback)
    local audio = Config and Config.Audio
    local value = audio and audio[key]
    if type(value) == 'number' and value == value and value ~= mhuge and value ~= -mhuge then
        return value
    end
    return fallback
end

local function effectNum(key, fallback)
    local effects = Config and Config.Effects
    local value = effects and effects[key]
    if type(value) == 'number' and value == value and value ~= mhuge and value ~= -mhuge and value > 0 then
        return mfloor(value)
    end
    return fallback
end

local function hostInList(host, list)
    if type(list) ~= 'table' then return false end
    for i = 1, #list do
        local entry = list[i]
        if type(entry) == 'string' and #entry > 0 and #entry <= MAX_HOST_LENGTH then
            entry = slower(entry)
            if host == entry then return true end
            if #host > #entry + 1 and ssub(host, -(#entry + 1)) == ('.' .. entry) then
                return true
            end
        end
    end
    return false
end

function Validation.number(value, min, max)
    if type(value) ~= 'number' then return false, 'not_a_number' end
    if value ~= value then return false, 'nan' end
    if value == mhuge or value == -mhuge then return false, 'not_finite' end

    local lo = (type(min) == 'number' and min == min and min ~= mhuge and min ~= -mhuge) and min or -1e12
    local hi = (type(max) == 'number' and max == max and max ~= mhuge and max ~= -mhuge) and max or 1e12
    if lo > hi then lo, hi = hi, lo end

    if value < lo then value = lo elseif value > hi then value = hi end
    return true, value + 0.0
end

function Validation.integer(value, min, max)
    if type(value) ~= 'number' then return false, 'not_a_number' end
    if value ~= value then return false, 'nan' end
    if value == mhuge or value == -mhuge then return false, 'not_finite' end
    if mabs(value) > 9007199254740992 then return false, 'out_of_range' end
    if mfloor(value) ~= value then return false, 'not_an_integer' end

    local lo = (type(min) == 'number' and min == min and mabs(min) ~= mhuge) and mfloor(min) or -2147483648
    local hi = (type(max) == 'number' and max == max and mabs(max) ~= mhuge) and mfloor(max) or 2147483647
    if lo > hi then lo, hi = hi, lo end

    local result = mfloor(value)
    if result < lo then result = lo elseif result > hi then result = hi end
    return true, result
end

function Validation.boolean(value)
    local t = type(value)
    if t == 'boolean' then return true, value end
    if t == 'number' then
        if value == 1 then return true, true end
        if value == 0 then return true, false end
        return false, 'not_a_boolean'
    end
    if t == 'string' and #value <= 5 then
        local lowered = slower(value)
        if lowered == 'true' or lowered == '1' then return true, true end
        if lowered == 'false' or lowered == '0' then return true, false end
    end
    return false, 'not_a_boolean'
end

function Validation.text(value, max)
    if type(value) == 'number' then
        if value ~= value or value == mhuge or value == -mhuge then return false, 'not_finite' end
        value = tostring(value)
    end
    if type(value) ~= 'string' then return false, 'not_a_string' end
    if #value > MAX_TEXT_INPUT then return false, 'too_long' end

    local limit = tonumber(max)
    if not limit or limit ~= limit or limit < 1 then limit = secNum('maxTitle') end
    limit = mfloor(limit)
    if limit > 1024 then limit = 1024 end

    local out, count = {}, 0
    local pendingSpace = false

    for i = 1, #value do
        local b = sbyte(value, i)
        if b < 32 or b == 127 then
            if b == 9 or b == 10 or b == 13 then pendingSpace = (count > 0) end
        elseif b == 32 then
            pendingSpace = (count > 0)
        elseif not TEXT_STRIP_BYTE[b] then
            if pendingSpace then
                count = count + 1
                out[count] = ' '
                pendingSpace = false
            end
            count = count + 1
            out[count] = ssub(value, i, i)
        end
    end

    local result = tconcat(out)

    if #result > limit then
        local cut = limit
        while cut > 0 do
            local b = sbyte(result, cut + 1)
            if b and b >= 128 and b < 192 then cut = cut - 1 else break end
        end
        result = ssub(result, 1, cut)
    end

    return true, result
end

function Validation.name(value)
    return Validation.text(value, secNum('maxName'))
end

function Validation.title(value)
    return Validation.text(value, secNum('maxTitle'))
end

function Validation.enum(value, allowed)
    if type(allowed) ~= 'table' then return false, 'bad_enum' end
    if type(value) ~= 'string' or #value == 0 or #value > 64 then return false, 'not_in_enum' end
    if allowed[value] == true then return true, value end
    for i = 1, #allowed do
        if allowed[i] == value then return true, value end
    end
    return false, 'not_in_enum'
end

function Validation.locationId(value)
    if type(value) ~= 'string' then return false, 'not_a_string' end
    local n = #value
    if n < 3 or n > 48 then return false, 'bad_length' end
    for i = 1, n do
        local b = sbyte(value, i)
        if not (isLowerB(b) or isDigitB(b) or b == 95 or b == 45) then
            return false, 'bad_character'
        end
    end
    return true, value
end

function Validation.color(value)
    if type(value) == 'string' then
        local r, g, b = Utils.HexToRgb(value)
        if not r then return false, 'bad_hex' end
        return true, { r = r, g = g, b = b }
    end

    if type(value) ~= 'table' then return false, 'not_a_color' end

    local r = value.r
    local g = value.g
    local b = value.b
    if r == nil and g == nil and b == nil then
        r, g, b = value[1], value[2], value[3]
    end

    local okR, cleanR = Validation.integer(r, 0, 255)
    local okG, cleanG = Validation.integer(g, 0, 255)
    local okB, cleanB = Validation.integer(b, 0, 255)
    if not okR or not okG or not okB then return false, 'bad_channel' end

    return true, { r = cleanR, g = cleanG, b = cleanB }
end

function Validation.vector3(value, maxAbs)
    local limit = tonumber(maxAbs)
    if not limit or limit ~= limit or limit <= 0 or limit == mhuge then limit = MAX_COORD_ABS end

    local x, y, z

    if type(value) == 'vector3' or type(value) == 'vector4' then
        x, y, z = value.x, value.y, value.z
    elseif type(value) == 'table' then
        x, y, z = value.x, value.y, value.z
        if x == nil and y == nil and z == nil then
            x, y, z = value[1], value[2], value[3]
        end
    else
        return false, 'not_a_vector'
    end

    local okX, cleanX = Validation.number(x, -limit, limit)
    local okY, cleanY = Validation.number(y, -limit, limit)
    local okZ, cleanZ = Validation.number(z, -limit, limit)
    if not okX or not okY or not okZ then return false, 'bad_component' end

    return true, { x = cleanX, y = cleanY, z = cleanZ }
end

local function toVec3(t)
    if vec3 then
        local ok, v = pcall(vec3, t.x, t.y, t.z)
        if ok then return v end
    end
    return t
end

function Validation.identifierList(value, maxN)
    if value == nil then return true, {} end
    if type(value) ~= 'table' then return false, 'not_an_array' end

    local limit = tonumber(maxN)
    if not limit or limit ~= limit or limit < 0 then limit = 32 end
    limit = mfloor(limit)
    if limit > 256 then limit = 256 end

    local out, seen, count = {}, {}, 0

    for i = 1, limit + 1 do
        local entry = value[i]
        if entry == nil then break end
        if i > limit then return false, 'too_many' end
        if type(entry) ~= 'string' then return false, 'not_a_string' end
        if #entry < 3 or #entry > 64 then return false, 'bad_length' end

        local lowered = slower(entry)
        for j = 1, #lowered do
            local b = sbyte(lowered, j)
            if not (isLowerB(b) or isDigitB(b) or b == 58 or b == 45 or b == 95 or b == 46) then
                return false, 'bad_character'
            end
        end

        if not seen[lowered] then
            seen[lowered] = true
            count = count + 1
            out[count] = lowered
        end
    end

    return true, out
end

function Validation.youtubeId(value)
    if type(value) ~= 'string' then return false, 'not_a_string' end
    if #value ~= 11 then return false, 'bad_length' end
    for i = 1, 11 do
        local b = sbyte(value, i)
        if not (isAlnumB(b) or b == 45 or b == 95) then return false, 'bad_character' end
    end
    return true, value
end

local function isPrintableAscii(str)
    for i = 1, #str do
        local b = sbyte(str, i)
        if b < 33 or b > 126 then return false end
    end
    return true
end

local function ipv4Octets(host)
    local parts, count = {}, 0
    local pos, n = 1, #host

    while pos <= n + 1 do
        local dot = sfind(host, '.', pos, true) or (n + 1)
        count = count + 1
        if count > 4 then return nil end
        parts[count] = ssub(host, pos, dot - 1)
        pos = dot + 1
    end

    if count ~= 4 then return nil end

    local octets = {}
    for i = 1, 4 do
        local part = parts[i]
        if #part == 0 or #part > 3 then return nil end
        for j = 1, #part do
            if not isDigitB(sbyte(part, j)) then return nil end
        end
        local value = tonumber(part)
        if not value or value > 255 then return nil end
        octets[i] = value
    end

    return octets[1], octets[2], octets[3], octets[4]
end

local function isDeniedHost(host)
    if DENY_HOST_EXACT[host] then return true, 'denied_host' end

    for i = 1, #DENY_HOST_SUFFIX do
        local suffix = DENY_HOST_SUFFIX[i]
        if #host > #suffix and ssub(host, -#suffix) == suffix then return true, 'denied_host' end
    end

    for i = 1, #DENY_HOST_PREFIX_LITERAL do
        local prefix = DENY_HOST_PREFIX_LITERAL[i]
        if #host >= #prefix and ssub(host, 1, #prefix) == prefix then return true, 'ip_literal' end
    end

    if sfind(host, ':', 1, true) then return true, 'ip_literal' end

    local a, b = ipv4Octets(host)
    if a then
        for i = 1, #DENY_HOST_PREFIX_IPV4 do
            local prefix = DENY_HOST_PREFIX_IPV4[i]
            if ssub(host, 1, #prefix) == prefix then return true, 'private_ip' end
        end
        if a == 0 or a == 10 or a == 127 or a >= 224 then return true, 'private_ip' end
        if a == 169 and b == 254 then return true, 'link_local' end
        if a == 192 and b == 168 then return true, 'private_ip' end
        if a == 172 and b >= 16 and b <= 31 then return true, 'private_ip' end
        if a == 100 and b >= 64 and b <= 127 then return true, 'cgnat_ip' end
        return true, 'ip_literal'
    end

    local numericOnly = true
    for i = 1, #host do
        local byteValue = sbyte(host, i)
        if not (isDigitB(byteValue) or byteValue == 46) then numericOnly = false; break end
    end
    if numericOnly then return true, 'ip_literal' end

    if hostInList(host, Config and Config.Security and Config.Security.blockedHosts) then
        return true, 'blocked_host'
    end

    return false
end

local function validateHost(host)
    if type(host) ~= 'string' then return false, 'bad_host' end

    local n = #host
    if n < 4 or n > MAX_HOST_LENGTH then return false, 'bad_host_length' end

    host = slower(host)
    if sbyte(host, 1) == 46 or sbyte(host, n) == 46 then return false, 'bad_host_dot' end

    local labels, count = {}, 0
    local start = 1
    for i = 1, n do
        local b = sbyte(host, i)
        if b == 46 then
            count = count + 1
            if count > 32 then return false, 'too_many_labels' end
            labels[count] = ssub(host, start, i - 1)
            start = i + 1
        elseif not (isLowerB(b) or isDigitB(b) or b == 45) then
            return false, 'bad_host_character'
        end
    end
    count = count + 1
    labels[count] = ssub(host, start, n)

    if count < 2 then return false, 'host_needs_dot' end

    for i = 1, count do
        local label = labels[i]
        local ln = #label
        if ln == 0 or ln > MAX_LABEL_LENGTH then return false, 'bad_label' end
        if sbyte(label, 1) == 45 or sbyte(label, ln) == 45 then return false, 'bad_label_hyphen' end
    end

    local tld = labels[count]
    if #tld < 2 or #tld > 24 then return false, 'bad_tld' end
    for i = 1, #tld do
        if not isLowerB(sbyte(tld, i)) then return false, 'numeric_tld' end
    end

    local denied, reason = isDeniedHost(host)
    if denied then return false, reason end

    return true, host
end

local function validatePathChars(str, allowQuestion)
    for i = 1, #str do
        local b = sbyte(str, i)
        if PATH_DENY_BYTE[b] then return false, 'bad_path_character' end
        if b == 63 and not allowQuestion then return false, 'bad_path_character' end
        if b == 37 then
            if not (isHexB(sbyte(str, i + 1)) and isHexB(sbyte(str, i + 2))) then
                return false, 'bad_percent_encoding'
            end
        end
    end
    return true
end

local function isDotSegment(segment)
    local lowered = slower(segment)
    if #lowered > 6 then return false end

    local decoded, count = {}, 0
    local i, n = 1, #lowered
    while i <= n do
        if ssub(lowered, i, i + 2) == '%2e' then
            count = count + 1
            decoded[count] = '.'
            i = i + 3
        else
            count = count + 1
            decoded[count] = ssub(lowered, i, i)
            i = i + 1
        end
    end

    local joined = tconcat(decoded)
    return joined == '.' or joined == '..'
end

local function pathSegments(path)
    local segments, count = {}, 0
    local pos, n = 2, #path

    while pos <= n + 1 do
        local slash = sfind(path, '/', pos, true) or (n + 1)
        local segment = ssub(path, pos, slash - 1)
        if #segment > 0 then
            count = count + 1
            if count > 24 then break end
            segments[count] = segment
        end
        pos = slash + 1
    end

    return segments
end

local function queryValue(query, key)
    if type(query) ~= 'string' or #query == 0 then return nil end

    local pos, n = 1, #query
    local guard = 0

    while pos <= n do
        guard = guard + 1
        if guard > 64 then return nil end

        local amp = sfind(query, '&', pos, true) or (n + 1)
        local pair = ssub(query, pos, amp - 1)
        local eq = sfind(pair, '=', 1, true)
        if eq and ssub(pair, 1, eq - 1) == key then
            return ssub(pair, eq + 1)
        end
        pos = amp + 1
    end

    return nil
end

local function parseUrl(raw)
    if type(raw) ~= 'string' then return false, 'not_a_string' end

    local maxLen = secNum('maxUrlLength')
    if #raw == 0 then return false, 'empty' end
    if #raw > maxLen then return false, 'too_long' end
    if not isPrintableAscii(raw) then return false, 'bad_characters' end

    local work = raw
    local hash = sfind(work, '#', 1, true)
    if hash then work = ssub(work, 1, hash - 1) end
    if #work == 0 then return false, 'empty' end

    local colonAt
    for i = 1, #work do
        local b = sbyte(work, i)
        if b == 58 then colonAt = i; break end
        if b == 47 or b == 63 or b == 64 then break end
    end

    local scheme, rest

    if colonAt then
        local candidate = slower(ssub(work, 1, colonAt - 1))
        if #candidate == 0 or #candidate > 16 then return false, 'bad_scheme' end
        if not isAlphaB(sbyte(candidate, 1)) then return false, 'bad_scheme' end
        for i = 2, #candidate do
            local b = sbyte(candidate, i)
            if not (isAlnumB(b) or b == 43 or b == 45 or b == 46) then return false, 'bad_scheme' end
        end
        if not ALLOWED_SCHEMES[candidate] then return false, 'scheme_not_allowed' end

        scheme = candidate
        rest = ssub(work, colonAt + 1)
        if ssub(rest, 1, 2) ~= '//' then return false, 'missing_authority' end
        rest = ssub(rest, 3)
    else
        if sbyte(work, 1) == 47 then return false, 'protocol_relative' end
        scheme = 'https'
        rest = work
    end

    if #rest == 0 then return false, 'empty_authority' end

    local authorityEnd = #rest + 1
    for i = 1, #rest do
        local b = sbyte(rest, i)
        if b == 47 or b == 63 then authorityEnd = i; break end
    end

    local authority = ssub(rest, 1, authorityEnd - 1)
    local tail = ssub(rest, authorityEnd)

    if #authority == 0 then return false, 'empty_authority' end
    if #authority > MAX_HOST_LENGTH + 6 then return false, 'authority_too_long' end
    if sfind(authority, '@', 1, true) then return false, 'credentials_in_url' end
    if sbyte(authority, 1) == 91 then return false, 'ip_literal' end

    local host, port = authority, nil
    local colonCount, colonIndex = 0, nil
    for i = 1, #authority do
        if sbyte(authority, i) == 58 then
            colonCount = colonCount + 1
            colonIndex = i
        end
    end

    if colonCount > 1 then return false, 'ip_literal' end

    if colonCount == 1 then
        host = ssub(authority, 1, colonIndex - 1)
        local portStr = ssub(authority, colonIndex + 1)
        if #portStr == 0 or #portStr > 5 then return false, 'bad_port' end
        for i = 1, #portStr do
            if not isDigitB(sbyte(portStr, i)) then return false, 'bad_port' end
        end
        port = tonumber(portStr)
        if not port or port < 1 or port > 65535 then return false, 'bad_port' end
        if not ALLOWED_PORTS[port] then return false, 'port_not_allowed' end
    end

    local hostOk, cleanHost = validateHost(host)
    if not hostOk then return false, cleanHost end

    local path, query = tail, nil
    local questionAt = sfind(tail, '?', 1, true)
    if questionAt then
        path = ssub(tail, 1, questionAt - 1)
        query = ssub(tail, questionAt + 1)
    end

    if #path == 0 then path = '/' end
    if sbyte(path, 1) ~= 47 then return false, 'bad_path' end
    if #path > 1024 then return false, 'path_too_long' end

    local pathOk, pathErr = validatePathChars(path, false)
    if not pathOk then return false, pathErr end

    if query then
        if #query > 1024 then return false, 'query_too_long' end
        local queryOk, queryErr = validatePathChars(query, true)
        if not queryOk then return false, queryErr end
    end

    local segments = pathSegments(path)
    for i = 1, #segments do
        if isDotSegment(segments[i]) then return false, 'dot_segment' end
    end

    return true, {
        scheme = scheme,
        host = cleanHost,
        port = port,
        path = path,
        query = query,
        segments = segments,
    }
end

local function extractYoutubeId(parts)
    local host = parts.host
    local segments = parts.segments

    if host == 'youtu.be' or host == 'www.youtu.be' then
        return segments[1]
    end

    local first = segments[1]
    if first == 'embed' or first == 'shorts' or first == 'live' or first == 'v' then
        return segments[2]
    end

    if first == 'watch' or first == nil then
        local value = queryValue(parts.query, 'v')
        if value and not sfind(value, '%', 1, true) then return value end
        return nil
    end

    local value = queryValue(parts.query, 'v')
    if value and not sfind(value, '%', 1, true) then return value end
    return nil
end

local function hasMediaExtension(path)
    local lowered = slower(path)
    for i = 1, #Validation.MEDIA_EXTENSIONS do
        local ext = Validation.MEDIA_EXTENSIONS[i]
        if #lowered > #ext and ssub(lowered, -#ext) == ext then return true end
    end
    return false
end

local function classifyUrl(raw)
    if type(raw) ~= 'string' then return false, 'not_a_string' end

    local trimmed = Utils.TrimString(raw)
    if #trimmed == 0 then return false, 'empty' end

    if #trimmed == 11 then
        local idOk, id = Validation.youtubeId(trimmed)
        if idOk then
            return true, {
                kind = 'youtube',
                id = id,
                url = 'https://www.youtube.com/watch?v=' .. id,
            }
        end
    end

    local ok, parts = parseUrl(trimmed)
    if not ok then return false, parts end

    if Validation.YOUTUBE_HOSTS[parts.host] then
        local candidate = extractYoutubeId(parts)
        local idOk, id = Validation.youtubeId(candidate)
        if not idOk then return false, 'no_video_id' end
        return true, {
            kind = 'youtube',
            id = id,
            url = 'https://www.youtube.com/watch?v=' .. id,
        }
    end

    if not secBool('allowDirectLinks', true) then return false, 'direct_links_disabled' end
    if not hasMediaExtension(parts.path) then return false, 'unsupported_media_type' end

    local allowedHosts = Config and Config.Security and Config.Security.allowedHosts
    if type(allowedHosts) == 'table' and #allowedHosts > 0 and not hostInList(parts.host, allowedHosts) then
        return false, 'host_not_allowed'
    end

    local normalized = 'https://' .. parts.host
    if parts.port and parts.port ~= 443 then
        normalized = normalized .. ':' .. parts.port
    end
    normalized = normalized .. parts.path
    if parts.query and #parts.query > 0 then
        normalized = normalized .. '?' .. parts.query
    end

    if #normalized > secNum('maxUrlLength') then return false, 'too_long' end

    return true, { kind = 'direct', id = nil, url = normalized }
end

function Validation.url(value)
    local ok, result, err = pcall(classifyUrl, value)
    if not ok then return false, 'validation_error' end
    return result, err
end

local walkValue, walkSchema

walkValue = function(value, spec, depth, ctx)
    ctx.nodes = ctx.nodes + 1
    if ctx.nodes > MAX_NODES then return false, 'node_limit' end
    if depth > MAX_DEPTH then return false, 'depth_limit' end

    local kind = spec.type or 'any'

    if kind == 'string' then
        local ok, clean = Validation.text(value, spec.max)
        if not ok then return false, clean end
        if spec.min and #clean < spec.min then return false, 'too_short' end
        if spec.pattern then
            local matched, res = pcall(smatch, clean, spec.pattern)
            if not matched or res == nil then return false, 'pattern_mismatch' end
        end
        if spec.values then
            local enumOk, enumVal = Validation.enum(clean, spec.values)
            if not enumOk then return false, 'not_in_enum' end
            return true, enumVal
        end
        return true, clean
    end

    if kind == 'rawstring' then
        if type(value) ~= 'string' then return false, 'not_a_string' end
        local limit = spec.max or 256
        if #value > limit then return false, 'too_long' end
        if spec.min and #value < spec.min then return false, 'too_short' end
        if not isPrintableAscii(value) then return false, 'bad_characters' end
        if spec.pattern then
            local matched, res = pcall(smatch, value, spec.pattern)
            if not matched or res == nil then return false, 'pattern_mismatch' end
        end
        return true, value
    end

    if kind == 'number' then
        return Validation.number(value, spec.min, spec.max)
    end

    if kind == 'integer' then
        return Validation.integer(value, spec.min, spec.max)
    end

    if kind == 'boolean' then
        return Validation.boolean(value)
    end

    if kind == 'color' then
        return Validation.color(value)
    end

    if kind == 'vector3' then
        return Validation.vector3(value, spec.max)
    end

    if kind == 'url' then
        return Validation.url(value)
    end

    if kind == 'enum' then
        return Validation.enum(value, spec.values)
    end

    if kind == 'any' then
        local t = type(value)
        if t == 'string' then
            if #value > (spec.max or 256) then return false, 'too_long' end
            return Validation.text(value, spec.max or 256)
        end
        if t == 'number' then return Validation.number(value, spec.min, spec.max) end
        if t == 'boolean' then return true, value end
        return false, 'unsupported_type'
    end

    if kind == 'table' then
        if type(spec.schema) ~= 'table' then return false, 'bad_schema' end
        return walkSchema(value, spec.schema, depth + 1, ctx)
    end

    if kind == 'array' then
        if type(value) ~= 'table' then return false, 'not_an_array' end

        local maxN = spec.max
        if type(maxN) ~= 'number' or maxN ~= maxN or maxN < 0 then maxN = 100 end
        maxN = mfloor(maxN)
        if maxN > 4096 then maxN = 4096 end

        local count = 0
        for _ in pairs(value) do
            count = count + 1
            if count > maxN then return false, 'array_too_long' end
        end

        if spec.min and count < spec.min then return false, 'array_too_short' end

        local elementSpec = spec.of or { type = 'any' }
        local out = {}
        for i = 1, count do
            local item = value[i]
            if item == nil then return false, 'sparse_array' end
            local ok, clean = walkValue(item, elementSpec, depth + 1, ctx)
            if not ok then return false, 'item_' .. i .. '_' .. tostring(clean) end
            out[i] = clean
        end

        return true, out
    end

    return false, 'unknown_type'
end

walkSchema = function(payload, schema, depth, ctx)
    ctx.nodes = ctx.nodes + 1
    if ctx.nodes > MAX_NODES then return false, 'node_limit' end
    if depth > MAX_DEPTH then return false, 'depth_limit' end
    if type(payload) ~= 'table' then return false, 'not_a_table' end

    local keys = 0
    for _ in pairs(payload) do
        keys = keys + 1
        if keys > MAX_KEYS_PER_TABLE then return false, 'too_many_keys' end
    end

    local out = {}

    for key, spec in pairs(schema) do
        if type(spec) ~= 'table' then return false, 'bad_schema' end

        local value = payload[key]
        if value == nil then
            if not spec.optional then return false, tostring(key) .. '_missing' end
            if spec.default ~= nil then
                if type(spec.default) == 'table' then
                    out[key] = Utils.DeepClone(spec.default)
                else
                    out[key] = spec.default
                end
            end
        else
            local ok, clean = walkValue(value, spec, depth, ctx)
            if not ok then return false, tostring(key) .. '_' .. tostring(clean) end
            out[key] = clean
        end
    end

    return true, out
end

function Validation.schema(payload, schema)
    if type(schema) ~= 'table' then return false, 'bad_schema' end
    local ctx = { nodes = 0 }
    local ok, result, err = pcall(walkSchema, payload, schema, 1, ctx)
    if not ok then return false, 'validation_error' end
    return result, err
end

local FALLBACK_EFFECTS = {
    enabled = true,
    lights = {
        enabled = true, mode = 'rgb', color = { r = 124, g = 92, b = 255 },
        intensity = 0.75, range = 18.0, speed = 0.45, move = true, beat = true, count = 6,
    },
    lasers = {
        enabled = true, mode = 'rgb', color = { r = 0, g = 255, b = 180 },
        intensity = 0.6, length = 24.0, speed = 0.5, sweep = true, beat = true, count = 8,
    },
    smoke = { enabled = false, density = 0.35, color = { r = 220, g = 220, b = 235 } },
    sparks = { enabled = false, intensity = 0.4 },
    strobe = { enabled = false, rate = 0.35 },
}

local function defaultEffects()
    local base = Config and Config.EffectDefaults
    if type(base) == 'table' and type(base.lights) == 'table' and type(base.lasers) == 'table'
        and type(base.smoke) == 'table' and type(base.sparks) == 'table' and type(base.strobe) == 'table' then
        return Utils.DeepClone(base)
    end
    return Utils.DeepClone(FALLBACK_EFFECTS)
end

local function pickNumber(source, key, min, max, fallback)
    local ok, clean = Validation.number(source and source[key], min, max)
    if ok then return clean end
    return fallback
end

local function pickInteger(source, key, min, max, fallback)
    local ok, clean = Validation.integer(source and source[key], min, max)
    if ok then return clean end
    local numOk, num = Validation.number(source and source[key], min, max)
    if numOk then return mfloor(num + 0.5) end
    return fallback
end

local function pickBoolean(source, key, fallback)
    local ok, clean = Validation.boolean(source and source[key])
    if ok then return clean end
    return fallback
end

local function pickEnum(source, key, allowed, fallback)
    local ok, clean = Validation.enum(source and source[key], allowed)
    if ok then return clean end
    return fallback
end

local function pickColor(source, key, fallback)
    local ok, clean = Validation.color(source and source[key])
    if ok then return clean end
    return Utils.DeepClone(fallback)
end

function Validation.effects(value)
    if type(value) ~= 'table' then return false, 'not_a_table' end

    local ok, result = pcall(function()
        local base = defaultEffects()
        local maxLights = effectNum('maxLights', 12)
        local maxLasers = effectNum('maxLasers', 16)

        local lights = type(value.lights) == 'table' and value.lights or nil
        local lasers = type(value.lasers) == 'table' and value.lasers or nil
        local smoke = type(value.smoke) == 'table' and value.smoke or nil
        local sparks = type(value.sparks) == 'table' and value.sparks or nil
        local strobe = type(value.strobe) == 'table' and value.strobe or nil

        return {
            enabled = pickBoolean(value, 'enabled', base.enabled),
            lights = {
                enabled   = pickBoolean(lights, 'enabled', base.lights.enabled),
                mode      = pickEnum(lights, 'mode', Validation.LIGHT_MODES, base.lights.mode),
                color     = pickColor(lights, 'color', base.lights.color),
                intensity = pickNumber(lights, 'intensity', 0.0, 1.0, base.lights.intensity),
                range     = pickNumber(lights, 'range', 0.0, 50.0, base.lights.range),
                speed     = pickNumber(lights, 'speed', 0.0, 1.0, base.lights.speed),
                move      = pickBoolean(lights, 'move', base.lights.move),
                beat      = pickBoolean(lights, 'beat', base.lights.beat),
                count     = pickInteger(lights, 'count', 1, maxLights, base.lights.count),
            },
            lasers = {
                enabled   = pickBoolean(lasers, 'enabled', base.lasers.enabled),
                mode      = pickEnum(lasers, 'mode', Validation.LASER_MODES, base.lasers.mode),
                color     = pickColor(lasers, 'color', base.lasers.color),
                intensity = pickNumber(lasers, 'intensity', 0.0, 1.0, base.lasers.intensity),
                length    = pickNumber(lasers, 'length', 0.0, 60.0, base.lasers.length),
                speed     = pickNumber(lasers, 'speed', 0.0, 1.0, base.lasers.speed),
                sweep     = pickBoolean(lasers, 'sweep', base.lasers.sweep),
                beat      = pickBoolean(lasers, 'beat', base.lasers.beat),
                count     = pickInteger(lasers, 'count', 1, maxLasers, base.lasers.count),
            },
            smoke = {
                enabled = pickBoolean(smoke, 'enabled', base.smoke.enabled),
                density = pickNumber(smoke, 'density', 0.0, 1.0, base.smoke.density),
                color   = pickColor(smoke, 'color', base.smoke.color),
            },
            sparks = {
                enabled   = pickBoolean(sparks, 'enabled', base.sparks.enabled),
                intensity = pickNumber(sparks, 'intensity', 0.0, 1.0, base.sparks.intensity),
            },
            strobe = {
                enabled = pickBoolean(strobe, 'enabled', base.strobe.enabled),
                rate    = pickNumber(strobe, 'rate', 0.0, 1.0, base.strobe.rate),
            },
        }
    end)

    if not ok or type(result) ~= 'table' then return false, 'validation_error' end
    return true, result
end

function Validation.effectPoints(value)
    if value == nil then return true, {} end
    if type(value) ~= 'table' then return false, 'not_an_array' end

    local maxPoints = secNum('maxEffectPoints')
    local out, count = {}, 0

    for i = 1, maxPoints + 1 do
        local entry = value[i]
        if entry == nil then break end
        if i > maxPoints then return false, 'too_many_effect_points' end
        if type(entry) == 'table' then
            local okX, x = Validation.number(entry.x, -MAX_COORD_ABS, MAX_COORD_ABS)
            local okY, y = Validation.number(entry.y, -MAX_COORD_ABS, MAX_COORD_ABS)
            local okZ, z = Validation.number(entry.z, -MAX_COORD_ABS, MAX_COORD_ABS)
            if okX and okY and okZ then
                count = count + 1
                out[count] = {
                    x = x,
                    y = y,
                    z = z,
                    heading = pickNumber(entry, 'heading', -360.0, 360.0, 0.0),
                    type = pickEnum(entry, 'type', Validation.EFFECT_POINT_TYPES, 'light'),
                }
            end
        end
    end

    return true, out
end

function Validation.soundPoints(value, fallbackCoords, fallbackDistance)
    local maxPoints = secNum('maxSoundPoints')
    local minDistance = audioNum('minDistance', 2.0)
    local maxDistance = audioNum('maxDistance', 120.0)
    local defaultDistance = pickNumber({ d = fallbackDistance }, 'd', minDistance, maxDistance,
        audioNum('defaultDistance', 30.0))

    local out, count = {}, 0

    if type(value) == 'table' then
        for i = 1, maxPoints + 1 do
            local entry = value[i]
            if entry == nil then break end
            if i > maxPoints then return false, 'too_many_sound_points' end
            if type(entry) == 'table' then
                local coordsOk, coords = Validation.vector3(entry.coords or entry, MAX_COORD_ABS)
                if coordsOk then
                    count = count + 1
                    out[count] = {
                        coords = toVec3(coords),
                        distance = pickNumber(entry, 'distance', minDistance, maxDistance, defaultDistance),
                    }
                end
            end
        end
    elseif value ~= nil then
        return false, 'not_an_array'
    end

    if count == 0 then
        if type(fallbackCoords) ~= 'table' then return false, 'no_sound_points' end
        out[1] = { coords = toVec3(fallbackCoords), distance = defaultDistance }
    end

    return true, out
end

function Validation.track(value)
    if type(value) ~= 'table' then return false, 'not_a_table' end

    local urlOk, descriptor = Validation.url(value.url)
    if not urlOk then return false, descriptor end

    local titleOk, title = Validation.title(value.title)
    if not titleOk then title = '' end
    if #title == 0 then
        title = descriptor.kind == 'youtube' and ('YouTube ' .. descriptor.id) or 'Audio track'
    end

    local duration = pickNumber(value, 'duration', 0, secNum('maxTrackDuration'), 0)

    local track = {
        kind = descriptor.kind,
        id = descriptor.id,
        url = descriptor.url,
        title = title,
        duration = mfloor(duration + 0.5),
    }

    if descriptor.kind == 'youtube' then
        track.thumbnail = 'https://i.ytimg.com/vi/' .. descriptor.id .. '/mqdefault.jpg'
    end

    return true, track
end

local function validateModelName(value, fallback)
    if type(value) ~= 'string' or #value == 0 or #value > 64 then return fallback end
    local lowered = slower(value)
    for i = 1, #lowered do
        local b = sbyte(lowered, i)
        if not (isLowerB(b) or isDigitB(b) or b == 95) then return fallback end
    end
    return lowered
end

local function validateGradeMap(value, maxEntries)
    local out, count = {}, 0
    if type(value) ~= 'table' then return out end

    for key, grade in pairs(value) do
        if count >= maxEntries then break end
        if type(key) == 'string' and #key > 0 and #key <= 32 then
            local clean = slower(key)
            local valid = true
            for i = 1, #clean do
                local b = sbyte(clean, i)
                if not (isLowerB(b) or isDigitB(b) or b == 95 or b == 45) then valid = false; break end
            end
            if valid then
                local gradeOk, gradeValue = Validation.integer(grade, 0, 100)
                out[clean] = gradeOk and gradeValue or 0
                count = count + 1
            end
        end
    end

    return out
end

function Validation.location(value)
    if type(value) ~= 'table' then return false, 'not_a_table' end

    local ok, result, err = pcall(function()
        local idOk, id = Validation.locationId(value.id)
        if not idOk then return false, 'bad_id' end

        local labelOk, label = Validation.text(value.label, 64)
        if not labelOk or #label == 0 then label = id end

        local coordsOk, coords = Validation.vector3(value.coords, MAX_COORD_ABS)
        if not coordsOk then return false, 'bad_coords' end

        local heading = pickNumber(value, 'heading', -360.0, 360.0, 0.0) % 360.0

        local boothSrc = type(value.booth) == 'table' and value.booth or {}
        local boothModels = Config and Config.BoothModels
        local defaultModel = (type(boothModels) == 'table' and type(boothModels[1]) == 'table'
            and boothModels[1].model) or 'ex_prop_ex_dj_01'
        local offsetOk, offset = Validation.vector3(boothSrc.offset, 50.0)
        if not offsetOk then offset = { x = 0.0, y = 0.0, z = 0.0 } end

        local booth = {
            model = validateModelName(boothSrc.model, defaultModel),
            offset = toVec3(offset),
            heading = pickNumber(boothSrc, 'heading', -360.0, 360.0, 0.0),
            spawn = pickBoolean(boothSrc, 'spawn', true),
        }

        local audioSrc = type(value.audio) == 'table' and value.audio or {}
        local minDistance = audioNum('minDistance', 2.0)
        local maxDistance = audioNum('maxDistance', 120.0)
        local audio = {
            falloff = pickEnum(audioSrc, 'falloff', Validation.FALLOFFS,
                (Config and Config.Audio and Config.Audio.defaultFalloff) or 'linear'),
            distance = pickNumber(audioSrc, 'distance', minDistance, maxDistance,
                audioNum('defaultDistance', 30.0)),
            volume = pickNumber(audioSrc, 'volume', 0.0, 1.0, audioNum('defaultVolume', 0.5)),
            maxVolume = pickNumber(audioSrc, 'maxVolume', 0.0, 1.0, 1.0),
            vehicleMuffle = pickNumber(audioSrc, 'vehicleMuffle', 0.0, 1.0,
                audioNum('vehicleMuffle', 0.4)),
            indoorBoost = pickNumber(audioSrc, 'indoorBoost', 0.5, 2.0,
                audioNum('interiorBoost', 1.15)),
        }
        if audio.volume > audio.maxVolume then audio.volume = audio.maxVolume end

        local pointsOk, soundPoints = Validation.soundPoints(value.soundPoints, coords, audio.distance)
        if not pointsOk then return false, soundPoints end

        local permSrc = type(value.permissions) == 'table' and value.permissions or {}
        local actionSrc = type(permSrc.actions) == 'table' and permSrc.actions or {}
        local identifiersOk, identifiers = Validation.identifierList(permSrc.identifiers, 64)
        if not identifiersOk then identifiers = {} end

        local aceOk, ace = Validation.text(permSrc.ace, 64)
        if not aceOk or #ace == 0 then ace = 'nexdev_djsystem.' .. id end

        local modeRaw = permSrc.mode
        local modeOk, modeClean = Validation.enum(modeRaw, Validation.PERMISSION_MODES)
        if not modeOk and modeRaw ~= nil then return false, 'bad_permission_mode' end

        local permissions = {
            mode = modeOk and modeClean or 'open',
            jobs = validateGradeMap(permSrc.jobs, 32),
            gangs = validateGradeMap(permSrc.gangs, 32),
            identifiers = identifiers,
            ace = ace,
            actions = {
                control = pickEnum(actionSrc, 'control', Validation.PERMISSION_TIERS, 'dj'),
                queue = pickEnum(actionSrc, 'queue', Validation.PERMISSION_TIERS, 'dj'),
                effects = pickEnum(actionSrc, 'effects', Validation.PERMISSION_TIERS, 'dj'),
                soundboard = pickEnum(actionSrc, 'soundboard', Validation.PERMISSION_TIERS, 'dj'),
                playlists = pickEnum(actionSrc, 'playlists', Validation.PERMISSION_TIERS, 'dj'),
            },
        }

        local effectsOk, effects = Validation.effects(value.effects)
        if not effectsOk then effects = defaultEffects() end

        local effectPointsOk, effectPoints = Validation.effectPoints(value.effectPoints)
        if not effectPointsOk then return false, effectPoints end

        local blipSrc = type(value.blip) == 'table' and value.blip or {}
        local blip = {
            enabled = pickBoolean(blipSrc, 'enabled', true),
            sprite = pickInteger(blipSrc, 'sprite', 1, 826, 136),
            color = pickInteger(blipSrc, 'color', 0, 85, 27),
            scale = pickNumber(blipSrc, 'scale', 0.1, 2.0, 0.7),
        }

        return true, {
            id = id,
            label = label,
            coords = toVec3(coords),
            heading = heading,
            booth = booth,
            soundPoints = soundPoints,
            audio = audio,
            permissions = permissions,
            effects = effects,
            effectPoints = effectPoints,
            soundboard = pickBoolean(value, 'soundboard', true),
            blip = blip,
            persistent = pickBoolean(value, 'persistent', false),
        }
    end)

    if not ok then return false, 'validation_error' end
    if result ~= true then return false, tostring(err or result or 'invalid_location') end
    return true, err
end

function Validation.SerializeLocation(location)
    if type(location) ~= 'table' then return {} end

    local copy = Utils.DeepClone(location)

    local function flatten(v)
        if v == nil then return nil end
        return { x = v.x + 0.0, y = v.y + 0.0, z = v.z + 0.0 }
    end

    if copy.coords then copy.coords = flatten(copy.coords) end
    if type(copy.booth) == 'table' and copy.booth.offset then
        copy.booth.offset = flatten(copy.booth.offset)
    end
    if type(copy.soundPoints) == 'table' then
        for i = 1, #copy.soundPoints do
            local point = copy.soundPoints[i]
            if type(point) == 'table' and point.coords then
                point.coords = flatten(point.coords)
            end
        end
    end

    return copy
end
