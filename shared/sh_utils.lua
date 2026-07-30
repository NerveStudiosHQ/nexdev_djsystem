Utils = {}

local type, tonumber, tostring = type, tonumber, tostring
local pairs, ipairs, next = pairs, ipairs, next
local sbyte, ssub, sformat, srep, slower = string.byte, string.sub, string.format, string.rep, string.lower
local sfind, sgsub = string.find, string.gsub
local mfloor, mabs, mhuge, mmax, mmin = math.floor, math.abs, math.huge, math.max, math.min
local tconcat, tremove, tinsert = table.concat, table.remove, table.insert
local random = math.random

Utils.IsServer = IsDuplicityVersion() and true or false
Utils.IsClient = not Utils.IsServer

local function cloneInto(src, seen, depth)
    if depth > 24 then return nil end
    local existing = seen[src]
    if existing then return existing end

    local out = {}
    seen[src] = out

    for k, v in pairs(src) do
        local kt, vt = type(k), type(v)
        if kt ~= 'function' and kt ~= 'thread' and kt ~= 'userdata' then
            if vt == 'table' then
                out[k] = cloneInto(v, seen, depth + 1)
            elseif vt ~= 'function' and vt ~= 'thread' then
                out[k] = v
            end
        end
    end

    return out
end

function Utils.DeepClone(value)
    if type(value) ~= 'table' then return value end
    if lib and lib.table and lib.table.deepclone then
        local ok, res = pcall(lib.table.deepclone, value)
        if ok and type(res) == 'table' then return res end
    end
    return cloneInto(value, {}, 1)
end

function Utils.TableCount(t)
    if type(t) ~= 'table' then return 0 end
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

function Utils.ArrayRemove(t, index)
    if type(t) ~= 'table' then return nil end
    index = tonumber(index)
    if not index then return nil end
    index = mfloor(index)
    if index < 1 or index > #t then return nil end
    return tremove(t, index)
end

function Utils.ArrayMove(t, from, to)
    if type(t) ~= 'table' then return false end
    from, to = tonumber(from), tonumber(to)
    if not from or not to then return false end
    from, to = mfloor(from), mfloor(to)
    local n = #t
    if from < 1 or from > n or to < 1 or to > n or from == to then return false end
    local value = tremove(t, from)
    tinsert(t, to, value)
    return true
end

function Utils.Shuffle(t)
    if type(t) ~= 'table' then return t end
    for i = #t, 2, -1 do
        local j = random(1, i)
        t[i], t[j] = t[j], t[i]
    end
    return t
end

function Utils.Round(value, decimals)
    value = tonumber(value)
    if not value or value ~= value or value == mhuge or value == -mhuge then return 0 end
    decimals = tonumber(decimals) or 0
    if decimals < 0 then decimals = 0 elseif decimals > 10 then decimals = 10 end
    local mult = 10 ^ decimals
    local scaled = value * mult
    if scaled >= 0 then
        return mfloor(scaled + 0.5) / mult
    end
    return -mfloor(-scaled + 0.5) / mult
end

function Utils.Clamp(value, min, max)
    min = tonumber(min) or 0
    max = tonumber(max) or 1
    if min > max then min, max = max, min end
    value = tonumber(value)
    if not value or value ~= value then return min end
    if value == mhuge then return max end
    if value == -mhuge then return min end
    if value < min then return min end
    if value > max then return max end
    return value
end

function Utils.Lerp(a, b, t)
    a = tonumber(a) or 0
    b = tonumber(b) or 0
    t = Utils.Clamp(t, 0.0, 1.0)
    return a + (b - a) * t
end

function Utils.HsvToRgb(h, s, v)
    h = tonumber(h) or 0
    s = Utils.Clamp(s, 0.0, 1.0)
    v = Utils.Clamp(v, 0.0, 1.0)

    if h ~= h or h == mhuge or h == -mhuge then h = 0 end
    h = h % 360
    if h < 0 then h = h + 360 end

    if s <= 0 then
        local grey = mfloor(v * 255 + 0.5)
        return grey, grey, grey
    end

    local sector = h / 60
    local i = mfloor(sector)
    local f = sector - i
    local p = v * (1 - s)
    local q = v * (1 - s * f)
    local t = v * (1 - s * (1 - f))
    local r, g, b

    if i == 0 then r, g, b = v, t, p
    elseif i == 1 then r, g, b = q, v, p
    elseif i == 2 then r, g, b = p, v, t
    elseif i == 3 then r, g, b = p, q, v
    elseif i == 4 then r, g, b = t, p, v
    else r, g, b = v, p, q end

    return mfloor(r * 255 + 0.5), mfloor(g * 255 + 0.5), mfloor(b * 255 + 0.5)
end

local HEX_DIGITS = { '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f' }

local function byteToHex(v)
    v = mfloor(Utils.Clamp(v, 0, 255))
    return HEX_DIGITS[mfloor(v / 16) + 1] .. HEX_DIGITS[(v % 16) + 1]
end

function Utils.RgbToHex(r, g, b)
    return '#' .. byteToHex(r) .. byteToHex(g) .. byteToHex(b)
end

local function hexDigitValue(byteValue)
    if byteValue >= 48 and byteValue <= 57 then return byteValue - 48 end
    if byteValue >= 97 and byteValue <= 102 then return byteValue - 87 end
    if byteValue >= 65 and byteValue <= 70 then return byteValue - 55 end
    return nil
end

function Utils.HexToRgb(hex)
    if type(hex) ~= 'string' then return nil end
    local s = hex
    if sbyte(s, 1) == 35 then s = ssub(s, 2) end

    local n = #s
    if n ~= 3 and n ~= 6 then return nil end

    local digits = {}
    for i = 1, n do
        local v = hexDigitValue(sbyte(s, i))
        if not v then return nil end
        digits[i] = v
    end

    if n == 3 then
        return digits[1] * 17, digits[2] * 17, digits[3] * 17
    end
    return digits[1] * 16 + digits[2], digits[3] * 16 + digits[4], digits[5] * 16 + digits[6]
end

function Utils.FormatTime(seconds)
    seconds = tonumber(seconds)
    if not seconds or seconds ~= seconds or seconds == mhuge or seconds == -mhuge or seconds < 0 then
        return '0:00'
    end
    seconds = mfloor(seconds)
    if seconds > 359999 then seconds = 359999 end

    local hours = mfloor(seconds / 3600)
    local minutes = mfloor((seconds % 3600) / 60)
    local secs = seconds % 60

    if hours > 0 then
        return sformat('%d:%02d:%02d', hours, minutes, secs)
    end
    return sformat('%d:%02d', minutes, secs)
end

function Utils.TrimString(str)
    if type(str) ~= 'string' then return '' end
    local n = #str
    if n == 0 then return '' end

    local first = 1
    while first <= n do
        local b = sbyte(str, first)
        if b == 32 or (b >= 9 and b <= 13) then first = first + 1 else break end
    end

    local last = n
    while last >= first do
        local b = sbyte(str, last)
        if b == 32 or (b >= 9 and b <= 13) then last = last - 1 else break end
    end

    if last < first then return '' end
    return ssub(str, first, last)
end

function Utils.StartsWith(str, prefix)
    if type(str) ~= 'string' or type(prefix) ~= 'string' then return false end
    if #prefix == 0 then return true end
    if #prefix > #str then return false end
    return ssub(str, 1, #prefix) == prefix
end

function Utils.EndsWith(str, suffix)
    if type(str) ~= 'string' or type(suffix) ~= 'string' then return false end
    if #suffix == 0 then return true end
    if #suffix > #str then return false end
    return ssub(str, #str - #suffix + 1) == suffix
end

function Utils.SplitString(str, separator, limit)
    local out = {}
    if type(str) ~= 'string' then return out end
    if type(separator) ~= 'string' or #separator == 0 then
        out[1] = str
        return out
    end

    limit = tonumber(limit) or 256
    if limit < 1 then limit = 1 elseif limit > 4096 then limit = 4096 end

    local pos = 1
    local n = #str
    while pos <= n + 1 do
        if #out >= limit - 1 then
            out[#out + 1] = ssub(str, pos)
            return out
        end
        local found = sfind(str, separator, pos, true)
        if not found then
            out[#out + 1] = ssub(str, pos)
            return out
        end
        out[#out + 1] = ssub(str, pos, found - 1)
        pos = found + #separator
    end

    return out
end

local uidSeeded = false
local uidCounter = 0

local function seedOnce()
    if uidSeeded then return end
    uidSeeded = true

    local timer = 0
    if GetGameTimer then
        local ok, value = pcall(GetGameTimer)
        if ok and type(value) == 'number' then timer = mfloor(value) end
    end

    local clockPart = mfloor((os.clock() * 1000000) % 1000000)
    local timePart = mfloor(os.time() % 1000000)

    math.randomseed((timePart * 1000 + (timer % 1000)) ~ clockPart)

    for _ = 1, 8 do random() end
end

function Utils.GenerateUid(len)
    seedOnce()

    len = tonumber(len)
    if not len or len ~= len then len = 8 end
    len = mfloor(len)
    if len < 4 then len = 4 elseif len > 32 then len = 32 end

    uidCounter = (uidCounter + 1) % 256

    local chars = {}
    for i = 1, len do
        chars[i] = HEX_DIGITS[random(1, 16)]
    end

    chars[len] = HEX_DIGITS[(uidCounter % 16) + 1]
    chars[len - 1] = HEX_DIGITS[(mfloor(uidCounter / 16) % 16) + 1]

    return tconcat(chars)
end

function Utils.SafeJsonDecode(str, fallback)
    if type(str) ~= 'string' then return fallback end
    if #str == 0 then return fallback end
    local ok, decoded = pcall(json.decode, str)
    if not ok or decoded == nil then return fallback end
    return decoded
end

function Utils.SafeJsonEncode(value, fallback)
    local ok, encoded = pcall(json.encode, value)
    if not ok or type(encoded) ~= 'string' then return fallback or '{}' end
    return encoded
end

function Utils.Debug(...)
    if not (Config and Config.Debug) then return end

    local parts = {}
    local n = select('#', ...)
    for i = 1, n do
        local value = select(i, ...)
        if type(value) == 'table' then
            parts[i] = Utils.SafeJsonEncode(value, '<table>')
        else
            parts[i] = tostring(value)
        end
    end

    local message = tconcat(parts, ' ')
    if lib and lib.print and lib.print.debug then
        lib.print.debug(message)
    else
        print('[nexdev_djsystem] ' .. message)
    end
end
