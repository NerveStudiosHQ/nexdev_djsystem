Locale = Locale or {}

local DEFAULT = 'en'
local RESOURCE = GetCurrentResourceName()

local active = DEFAULT
local requested = DEFAULT
local loaded = false

local function sanitize(value)
    if type(value) ~= 'string' then return nil end

    value = value:gsub('%s', '')
    if #value == 0 or #value > 16 then return nil end
    if not value:match('^[A-Za-z][A-Za-z0-9_%-]*$') then return nil end

    return value
end

local function localePath()
    return GetResourceMetadata(RESOURCE, 'locales_path', 0) or 'locales'
end

local function fileExists(key)
    local ok, data = pcall(LoadResourceFile, RESOURCE, ('%s/%s.json'):format(localePath(), key))
    return ok and type(data) == 'string' and #data > 0
end

local function warnOnce(message)
    print(('[%s] ^3warn^7 %s'):format(RESOURCE, message))
end

local function debug(message)
    if Config and Config.Debug then
        print(('[%s] %s'):format(RESOURCE, message))
    end
end

function Locale.Resolve()
    local want = Config and Config.Locale

    if type(want) == 'string' and want:lower() == 'auto' then
        local key = DEFAULT
        if lib and type(lib.getLocaleKey) == 'function' then
            local ok, value = pcall(lib.getLocaleKey)
            if ok then key = sanitize(value) or DEFAULT end
        end
        return key, 'auto'
    end

    local clean = sanitize(want)

    if want ~= nil and not clean then
        warnOnce(('Config.Locale is not a usable locale name (%s) -- falling back to %s.')
            :format(tostring(want), DEFAULT))
        return DEFAULT, want
    end

    return clean or DEFAULT, want
end

function Locale.Load()
    local key, raw = Locale.Resolve()
    requested = key

    if key ~= DEFAULT and not fileExists(key) then
        warnOnce(('no locales/%s.json in this resource -- falling back to %s.'):format(key, DEFAULT))
        key = DEFAULT
    end

    if key == DEFAULT and not fileExists(DEFAULT) then
        warnOnce(('locales/%s.json is missing -- every string will use its built-in English fallback.')
            :format(DEFAULT))
        active = DEFAULT
        loaded = false
        return false
    end

    if not (lib and type(lib.locale) == 'function') then
        warnOnce('ox_lib is not available, so no locale could be loaded.')
        return false
    end

    local ok, err = pcall(lib.locale, key)
    if not ok then
        warnOnce(('locales/%s.json could not be parsed (%s) -- check it is valid JSON.')
            :format(key, tostring(err)))
        return false
    end

    active = key
    loaded = true

    if type(raw) == 'string' and raw:lower() == 'auto' then
        debug(('locale: %s (auto)'):format(key))
    else
        debug(('locale: %s'):format(key))
    end

    return true
end

function Locale.Active() return active end
function Locale.Requested() return requested end
function Locale.Ready() return loaded end

function Locale.Get(key, fallback, ...)
    local translate = _G.locale

    if type(key) == 'string' and type(translate) == 'function' then
        local ok, text = pcall(translate, key, ...)
        if ok and type(text) == 'string' and #text > 0 and text ~= key then return text end
    end

    if select('#', ...) > 0 and type(fallback) == 'string' then
        local ok, formatted = pcall(string.format, fallback, ...)
        if ok then return formatted end
    end

    return fallback
end

Locale.Load()
