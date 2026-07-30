-- ===========================================================================
-- nexdev_djsystem | locale loading
-- ===========================================================================
-- Makes `Config.Locale` the thing that decides which locale file is loaded.
--
-- ox_lib picks a language from its own source otherwise -- the `ox:locale`
-- convar on the server, the player's ox_lib setting on the client -- so
-- `Config.Locale` had no effect at all before this ran. This resolves the
-- config value, checks the file is actually there, and loads it explicitly on
-- both sides.
--
-- English is always the base. A translation file is merged on top of it, so a
-- partial file only falls back for the keys it is missing rather than breaking
-- the feature. That is what lets you ship a half-finished translation.
--
-- Set `Config.Locale = 'auto'` to hand the decision back to ox_lib.
-- ===========================================================================

Locale = Locale or {}

local DEFAULT = 'en'
local RESOURCE = GetCurrentResourceName()

local active = DEFAULT
local requested = DEFAULT
local loaded = false

--- Locale files are named by this value, so it may only ever be a plain file
--- stem -- no separators, no traversal, no extension.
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

--- True when locales/<key>.json exists and is not empty.
local function fileExists(key)
    local ok, data = pcall(LoadResourceFile, RESOURCE, ('%s/%s.json'):format(localePath(), key))
    return ok and type(data) == 'string' and #data > 0
end

local function warnOnce(message)
    print(('[%s] ^3warn^7 %s'):format(RESOURCE, message))
end

-- shared/sh_utils.lua loads after this file, so Utils.Debug does not exist yet.
local function debug(message)
    if Config and Config.Debug then
        print(('[%s] %s'):format(RESOURCE, message))
    end
end

--- Work out which locale file should actually be loaded.
--- Returns the key to load, plus the raw value that was asked for.
function Locale.Resolve()
    local want = Config and Config.Locale

    -- 'auto' defers to ox_lib: the ox:locale convar on the server, the player's
    -- own ox_lib language on the client.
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

--- Load the resolved locale into ox_lib's dictionary.
function Locale.Load()
    local key, raw = Locale.Resolve()
    requested = key

    -- English is loaded unconditionally by ox_lib as the base, so it never needs
    -- the existence check -- but if it is missing the whole file is missing and
    -- that is worth saying out loud rather than warning once per string.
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

    -- lib.locale() reads locales/en.json first and merges the requested language
    -- over the top, then flattens and resolves ${placeholders}. Accessing it is
    -- also what defines the global locale() translator every tr() helper uses.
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

--- The locale that is actually in use, which is not always the one that was asked
--- for -- a missing file falls back to English.
function Locale.Active() return active end
function Locale.Requested() return requested end
function Locale.Ready() return loaded end

--- Translate a key, falling back to the supplied English string. This is the one
--- place that knows ox_lib's translator is a global called `locale`.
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
