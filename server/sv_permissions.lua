Perm = {}

local type, tostring, tonumber = type, tostring, tonumber
local pcall, pairs, next = pcall, pairs, next
local mfloor, mhuge = math.floor, math.huge
local slower = string.lower

local CACHE_TTL_MS = 5000

local DEFAULT_TIERS = {
    control = 'dj', queue = 'dj', effects = 'dj', soundboard = 'dj', playlists = 'dj',
}

local ACTION_KEYS = {
    session = '@open', opensession = '@open', open = '@open', view = '@open',
    close = '@free', closesession = '@free', bootstrap = '@free',
    meta = '@free', report = '@free', reporttrackmeta = '@free',

    control = 'control', play = 'control', pause = 'control', resume = 'control',
    stop = 'control', next = 'control', prev = 'control', seek = 'control',
    volume = 'control', distance = 'control', loop = 'control', shuffle = 'control',
    skipfwd = 'control', skipback = 'control', falloff = 'control',

    queue = 'queue', queueadd = 'queue', queueop = 'queue', add = 'queue',
    remove = 'queue', move = 'queue', clear = 'queue', playnow = 'queue',

    effects = 'effects',
    soundboard = 'soundboard', sfx = 'soundboard',

    playlist = 'playlists', playlists = 'playlists',
    playlistsave = 'playlists', playlistload = 'playlists',
    playlistlist = '@free', playlistdelete = '@free', playlistrename = '@free',

    admin = '@admin', locationreload = '@admin', forcestop = '@admin',
    create = '@creator', creator = '@creator', location = '@creator', locationsave = '@creator',
    delete = '@delete', locationdelete = '@delete',
}

local adminCache = {}
local creatorCache = {}
local esxObject, qbObject

local function now()
    local ok, value = pcall(GetGameTimer)
    if ok and type(value) == 'number' then return value end
    return 0
end

function Perm.ClearCache(src)
    if src == nil then
        adminCache = {}
        creatorCache = {}
        return
    end
    if type(src) ~= 'number' then return end
    adminCache[src] = nil
    creatorCache[src] = nil
end

AddEventHandler('playerDropped', function()
    Perm.ClearCache(source)
end)

local function isConnected(src)
    if type(src) ~= 'number' or src <= 0 or src ~= mfloor(src) then return false end
    local ok, name = pcall(GetPlayerName, src)
    return ok and type(name) == 'string' and #name > 0
end

local function aceAllowed(src, object)
    if type(object) ~= 'string' or #object == 0 or #object > 128 then return false end

    -- IsPlayerAceAllowed takes the player source as a STRING, and it does not
    -- always hand back a boolean — it can return 1/0. `allowed == true` is
    -- therefore false for a granted ace, so normalise instead of comparing.
    local ok, allowed = pcall(IsPlayerAceAllowed, tostring(src), object)
    if not ok then return false end
    if type(allowed) == 'number' then return allowed ~= 0 end
    return allowed == true
end

--- Reads a server convar, falling back to the Config value when unset. Lets an
--- ACE principal be set from server.cfg without editing config.lua:
---   setr nexdev_djsystem_admin_ace "nexdev_djsystem.admin"
---@param name string Convar name
---@param fallback string Value from Config.Permissions
---@return string
local function convarOr(name, fallback)
    local ok, value = pcall(GetConvar, name, '')
    if ok and type(value) == 'string' and #value > 0 then return value end
    return fallback
end

local function resourceRunning(resource)
    local ok, state = pcall(GetResourceState, resource)
    return ok and (state == 'started' or state == 'starting')
end

local function callMethod(obj, name, ...)
    if type(obj) ~= 'table' then return nil end
    local fn = obj[name]
    if type(fn) ~= 'function' then return nil end

    local ok, result = pcall(fn, obj, ...)
    if ok and result ~= nil then return result end

    local ok2, result2 = pcall(fn, ...)
    if ok2 then return result2 end

    return nil
end

local function gradeNumber(value)
    local kind = type(value)

    if kind == 'number' then
        if value ~= value or value == mhuge or value == -mhuge then return 0 end
        return mfloor(value)
    end

    if kind == 'string' then
        local parsed = tonumber(value)
        if parsed and parsed == parsed and parsed ~= mhuge and parsed ~= -mhuge then
            return mfloor(parsed)
        end
        return 0
    end

    if kind == 'table' then
        local keys = { 'level', 'grade', 'rank', 'id' }
        for i = 1, #keys do
            local candidate = value[keys[i]]
            local candidateKind = type(candidate)
            if candidateKind == 'number' then
                if candidate == candidate and candidate ~= mhuge and candidate ~= -mhuge then
                    return mfloor(candidate)
                end
            elseif candidateKind == 'string' then
                local parsed = tonumber(candidate)
                if parsed then return mfloor(parsed) end
            end
        end
        if type(value[1]) == 'number' then return mfloor(value[1]) end
    end

    return 0
end

local function requiredGrade(map, name)
    if type(map) ~= 'table' or type(name) ~= 'string' or #name == 0 then return nil end

    local key = slower(name)
    local direct = map[key]
    if direct ~= nil and direct ~= false then return gradeNumber(direct) end

    for i = 1, #map do
        local entry = map[i]
        if type(entry) == 'string' and slower(entry) == key then return 0 end
        if type(entry) == 'table' and type(entry.name) == 'string' and slower(entry.name) == key then
            return gradeNumber(entry.grade)
        end
    end

    return nil
end

local function isPopulated(map)
    return type(map) == 'table' and next(map) ~= nil
end

local function getESX()
    if esxObject then return esxObject end
    if not resourceRunning('es_extended') then return nil end

    local ok, object = pcall(function() return exports['es_extended']:getSharedObject() end)
    if ok and type(object) == 'table' then
        esxObject = object
        return object
    end

    return nil
end

local function getQBCore()
    if qbObject then return qbObject end
    if not resourceRunning('qb-core') then return nil end

    local ok, object = pcall(function() return exports['qb-core']:GetCoreObject() end)
    if ok and type(object) == 'table' then
        qbObject = object
        return object
    end

    return nil
end

local function esxGroup(src)
    local ESX = getESX()
    if not ESX or type(ESX.GetPlayerFromId) ~= 'function' then return nil end

    local ok, player = pcall(ESX.GetPlayerFromId, src)
    if not ok or type(player) ~= 'table' then return nil end

    local group = callMethod(player, 'getGroup')
    if type(group) == 'string' and #group > 0 then return slower(group) end
    if type(player.group) == 'string' and #player.group > 0 then return slower(player.group) end

    return nil
end

local function qbGroup(src)
    local QBCore = getQBCore()
    local functions = QBCore and QBCore.Functions

    if type(functions) == 'table' and type(functions.GetPermission) == 'function' then
        local ok, permission = pcall(functions.GetPermission, src)
        if ok then
            if type(permission) == 'string' and #permission > 0 then return slower(permission) end
            if type(permission) == 'table' then
                for key, value in pairs(permission) do
                    if value == true and type(key) == 'string' and #key > 0 then return slower(key) end
                    if type(value) == 'string' and #value > 0 then return slower(value) end
                end
            end
        end
    end

    local player
    if type(functions) == 'table' and type(functions.GetPlayer) == 'function' then
        local ok, result = pcall(functions.GetPlayer, src)
        if ok and type(result) == 'table' then player = result end
    end

    if not player and Framework and type(Framework.GetPlayer) == 'function' then
        local ok, result = pcall(Framework.GetPlayer, src)
        if ok and type(result) == 'table' then player = result end
    end

    local data = player and player.PlayerData
    local metadata = type(data) == 'table' and data.metadata or nil
    if type(metadata) == 'table' then
        local group = metadata.group or metadata.permission or metadata.rank
        if type(group) == 'string' and #group > 0 then return slower(group) end
    end

    return nil
end

local function qbHasPermission(src, group)
    local QBCore = getQBCore()
    local functions = QBCore and QBCore.Functions
    if type(functions) ~= 'table' or type(functions.HasPermission) ~= 'function' then return false end

    local ok, allowed = pcall(functions.HasPermission, src, group)
    return ok and allowed == true
end

local function qbxHasPermission(src, group)
    if not resourceRunning('qbx_core') then return false end
    local ok, allowed = pcall(function() return exports.qbx_core:HasPermission(src, group) end)
    return ok and allowed == true
end

local function qbxGroup(src)
    if not resourceRunning('qbx_core') then return nil end

    local ok, player = pcall(function() return exports.qbx_core:GetPlayer(src) end)
    if not ok or type(player) ~= 'table' then return nil end

    local data = player.PlayerData
    local metadata = type(data) == 'table' and data.metadata or nil
    if type(metadata) == 'table' then
        local group = metadata.group or metadata.permission or metadata.rank
        if type(group) == 'string' and #group > 0 then return slower(group) end
    end

    return nil
end

local function oxPlayer(src)
    if not resourceRunning('ox_core') then return nil end
    local ok, player = pcall(function() return exports.ox_core:GetPlayer(src) end)
    if ok and type(player) == 'table' then return player end
    return nil
end

local function oxHasGroup(src, group)
    local player = oxPlayer(src)
    if not player then return false end

    local matched = callMethod(player, 'hasGroup', group)
    if matched ~= nil and matched ~= false then return true end

    local groups = callMethod(player, 'getGroups')
    if type(groups) == 'table' then
        for key, value in pairs(groups) do
            if type(key) == 'string' and slower(key) == group and value ~= false and value ~= nil then
                return true
            end
            if type(value) == 'string' and slower(value) == group then return true end
        end
    end

    return false
end

local function oxGroup(src)
    local player = oxPlayer(src)
    if not player then return nil end

    local groups = callMethod(player, 'getGroups')
    if type(groups) == 'table' then
        for key, value in pairs(groups) do
            if type(key) == 'string' and #key > 0 and value ~= false and value ~= nil then
                return slower(key)
            end
            if type(value) == 'string' and #value > 0 then return slower(value) end
        end
    end

    return nil
end

function Perm.GetGroup(src)
    if not isConnected(src) then return nil end

    if Framework and type(Framework.GetGroup) == 'function' then
        local ok, group = pcall(Framework.GetGroup, src)
        if ok and type(group) == 'string' and #group > 0 then return slower(group) end
    end

    local name = Framework and Framework.name or 'standalone'

    if name == 'esx' then return esxGroup(src) end
    if name == 'qb' then return qbGroup(src) end
    if name == 'qbx' then return qbxGroup(src) end
    if name == 'ox' then return oxGroup(src) end

    return nil
end


function Perm.ResolveLocation(locationId)
    if type(locationId) ~= 'string' or #locationId < 3 or #locationId > 48 then return nil end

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

local function tierFor(location, key)
    local permissions = type(location.permissions) == 'table' and location.permissions or nil
    local actions = permissions and type(permissions.actions) == 'table' and permissions.actions or nil
    local tier = actions and actions[key]

    if type(tier) == 'string' then
        tier = slower(tier)
        if Validation.PERMISSION_TIERS[tier] then return tier end
    end

    return DEFAULT_TIERS[key] or 'dj'
end

function Perm.IsAdmin(src)
    if src == 0 then return true end
    if not isConnected(src) then return false end

    local cached = adminCache[src]
    local stamp = now()
    if cached and cached.expires > stamp then return cached.value end

    local permissions = (Config and type(Config.Permissions) == 'table') and Config.Permissions or {}

    -- ACE is the ONLY source of admin. A player's framework group or job is
    -- state any other resource can write, so authorising from it lets anything
    -- that can set a group hand out admin. An ACE is server-config only.
    local result = aceAllowed(src, convarOr('nexdev_djsystem_admin_ace', permissions.adminAce or 'nexdev_djsystem.admin'))


    adminCache[src] = { value = result, expires = stamp + CACHE_TTL_MS }
    return result
end

function Perm.IsCreator(src)
    if src == 0 then return true end
    if not isConnected(src) then return false end

    if Perm.IsAdmin(src) then return true end

    local cached = creatorCache[src]
    local stamp = now()
    if cached and cached.expires > stamp then return cached.value end

    local permissions = (Config and type(Config.Permissions) == 'table') and Config.Permissions or {}
    local result = aceAllowed(src, convarOr('nexdev_djsystem_creator_ace', permissions.creatorAce or 'nexdev_djsystem.creator'))

    creatorCache[src] = { value = result, expires = stamp + CACHE_TTL_MS }
    return result
end

local function jobPasses(src, permissions)
    if not isPopulated(permissions.jobs) then return false end

    local job
    if Framework and type(Framework.GetJob) == 'function' then
        local ok, value = pcall(Framework.GetJob, src)
        if ok and type(value) == 'table' then job = value end
    end

    if not job or type(job.name) ~= 'string' or #job.name == 0 then return false end

    local required = requiredGrade(permissions.jobs, job.name)
    if required == nil then return false end

    return gradeNumber(job.grade) >= required
end

local function gangPasses(src, permissions)
    if not isPopulated(permissions.gangs) then return false end

    local gang
    if Framework and type(Framework.GetGang) == 'function' then
        local ok, value = pcall(Framework.GetGang, src)
        if ok and type(value) == 'table' then gang = value end
    end

    if not gang or type(gang.name) ~= 'string' or #gang.name == 0 then return false end

    local required = requiredGrade(permissions.gangs, gang.name)
    if required == nil then return false end

    return gradeNumber(gang.grade) >= required
end

local function identifierPasses(src, permissions)
    local list = permissions.identifiers
    if type(list) ~= 'table' or #list == 0 then return false end

    local wanted = {}
    for i = 1, #list do
        local entry = list[i]
        if type(entry) == 'string' and #entry > 0 then wanted[slower(entry)] = true end
    end

    if next(wanted) == nil then return false end

    if Framework and type(Framework.GetIdentifier) == 'function' then
        local ok, identifier = pcall(Framework.GetIdentifier, src)
        if ok and type(identifier) == 'string' and wanted[slower(identifier)] then return true end
    end

    local ok, identifiers = pcall(GetPlayerIdentifiers, src)
    if ok and type(identifiers) == 'table' then
        local count = #identifiers
        if count > 32 then count = 32 end
        for i = 1, count do
            local entry = identifiers[i]
            if type(entry) == 'string' and wanted[slower(entry)] then return true end
        end
    end

    return false
end

local function acePasses(src, permissions)
    return aceAllowed(src, permissions.ace)
end

local function meetsMode(src, location)
    local permissions = type(location.permissions) == 'table' and location.permissions or {}
    local mode = permissions.mode
    mode = (type(mode) == 'string' and #mode > 0) and slower(mode) or 'open'

    if mode == 'open' then return true end
    if mode == 'job' then return jobPasses(src, permissions) end
    if mode == 'gang' then return gangPasses(src, permissions) end
    if mode == 'identifier' then return identifierPasses(src, permissions) end
    if mode == 'ace' then return acePasses(src, permissions) end

    if mode == 'any' or mode == 'mixed' then
        local configured = false

        if isPopulated(permissions.jobs) then
            configured = true
            if jobPasses(src, permissions) then return true end
        end

        if isPopulated(permissions.gangs) then
            configured = true
            if gangPasses(src, permissions) then return true end
        end

        if type(permissions.identifiers) == 'table' and #permissions.identifiers > 0 then
            configured = true
            if identifierPasses(src, permissions) then return true end
        end

        if type(permissions.ace) == 'string' and #permissions.ace > 0 then
            configured = true
            if acePasses(src, permissions) then return true end
        end

        return not configured
    end

    return false
end

function Perm.IsDJ(src, locationId)
    if src == 0 then return true end
    if not isConnected(src) then return false end
    if Perm.IsAdmin(src) then return true end

    local location = Perm.ResolveLocation(locationId)
    if not location then return false end

    return meetsMode(src, location)
end

function Perm.Can(src, locationId, action)
    if type(action) ~= 'string' or #action == 0 or #action > 32 then return false end

    local key = ACTION_KEYS[slower(action)]
    if not key then return false end

    if src == 0 then return true end
    if not isConnected(src) then return false end

    if key == '@admin' then return Perm.IsAdmin(src) end
    if key == '@creator' then return Perm.IsCreator(src) end
    if key == '@delete' then return Perm.CanDelete(src, locationId) end
    if key == '@free' then return true end

    local location = Perm.ResolveLocation(locationId)
    if not location then return false end

    if key == '@open' then return true end

    if key == 'soundboard' and location.soundboard == false then return false end

    if Perm.IsAdmin(src) then return true end

    local tier = tierFor(location, key)
    if tier == 'admin' then return false end
    if tier == 'open' then return true end

    return meetsMode(src, location)
end

function Perm.Resolve(src, locationId)
    local isAdmin = Perm.IsAdmin(src)
    local location = Perm.ResolveLocation(locationId)

    if not location then
        return {
            canControl = false,
            canManageQueue = false,
            canEffects = false,
            canPlaylists = false,
            canSoundboard = false,
            isAdmin = isAdmin,
            isDJ = false,
        }
    end

    local isDJ = isAdmin or (isConnected(src) and meetsMode(src, location)) or false

    local function allow(key)
        if isAdmin then return true end
        local tier = tierFor(location, key)
        if tier == 'admin' then return false end
        if tier == 'open' then return true end
        return isDJ
    end

    return {
        canControl = allow('control'),
        canManageQueue = allow('queue'),
        canEffects = allow('effects'),
        canPlaylists = allow('playlists'),
        canSoundboard = location.soundboard ~= false and allow('soundboard'),
        isAdmin = isAdmin,
        isDJ = isDJ,
    }
end

function Perm.CanCreate(src)
    return Perm.IsCreator(src)
end

function Perm.CanDelete(src, locationId)
    if src == 0 then return true end
    if not isConnected(src) then return false end
    if Perm.IsAdmin(src) then return true end
    if not Perm.IsCreator(src) then return false end

    local location = Perm.ResolveLocation(locationId)
    if not location then return false end

    return location.persistent == true
end

-- Diagnostic: prints exactly what the server sees when it evaluates your admin
-- ACE. Run in-game as `/djperms`, or from the server console as `djperms <id>`.
-- Output goes to the server console.
RegisterCommand('djperms', function(source, args)
    local src = source
    if src == 0 then
        src = tonumber(args and args[1] or '') or 0
        if src == 0 then
            print('^3[nexdev_djsystem]^7 usage from console: djperms <playerId>')
            return
        end
    end

    local permissions = (Config and type(Config.Permissions) == 'table') and Config.Permissions or {}
    local adminObj = convarOr('nexdev_djsystem_admin_ace', permissions.adminAce or 'nexdev_djsystem.admin')
    local creatorObj = convarOr('nexdev_djsystem_creator_ace', permissions.creatorAce or 'nexdev_djsystem.creator')

    local name = GetPlayerName(src) or '?'
    print(('^5[nexdev_djsystem]^7 ace report for ^5%s^7 (id %s)'):format(name, tostring(src)))
    print(('  convar nexdev_djsystem_admin_ace   = %q'):format(GetConvar('nexdev_djsystem_admin_ace', '<unset>')))
    print(('  convar nexdev_djsystem_creator_ace = %q'):format(GetConvar('nexdev_djsystem_creator_ace', '<unset>')))
    print(('  admin ace object checked   = %q -> %s'):format(adminObj, tostring(aceAllowed(src, adminObj))))
    print(('  creator ace object checked = %q -> %s'):format(creatorObj, tostring(aceAllowed(src, creatorObj))))
    print(('  Perm.IsAdmin   = %s'):format(tostring(Perm.IsAdmin(src))))
    print(('  Perm.IsCreator = %s'):format(tostring(Perm.IsCreator(src))))
end, false)
