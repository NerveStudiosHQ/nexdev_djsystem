Framework = Framework or {}

local type, tonumber, tostring, pcall = type, tonumber, tostring, pcall
local pairs = pairs
local sbyte, sformat, slower = string.byte, string.format, string.lower
local mfloor = math.floor

local NOTIFY_TYPES = { inform = true, error = true, success = true, warning = true }

local IDENTIFIER_ORDER = { 'license', 'license2', 'fivem', 'steam', 'discord', 'xbl', 'live' }

local IDENTIFIER_BLOCKED_PREFIX = { ['ip'] = true }

local FRAMEWORK_RESOURCES = {
    ['es_extended'] = true,
    ['qb-core'] = true,
    ['qbx_core'] = true,
    ['ox_core'] = true,
}

local ACE_GROUP_PREFIX = 'group.'

local BOOT_TIMEOUT = 60000
local PROBE_GRACE = 5000
local ACQUIRE_RETRY = 5000

local core
local coreFor
local lastAcquireAttempt = 0

local frameworkReady = false
local readyCallbacks = {}
local identityCache = {}

local readyPromise
do
    local ok, p = pcall(function() return promise.new() end)
    if ok and p then readyPromise = p end
end

Framework.readyPromise = readyPromise

local function warn(message)
    if lib and lib.print and lib.print.warn then
        lib.print.warn(message)
    else
        print('[nexdev_djsystem] ' .. message)
    end
end

local function normaliseSource(src)
    src = tonumber(src)
    if not src or src ~= src or src <= 0 then return nil end
    src = mfloor(src)
    if src > 65535 then return nil end
    return src
end

local function fnv1a(str)
    local hash = 2166136261
    for i = 1, #str do
        hash = hash ~ sbyte(str, i)
        hash = (hash * 16777619) & 0xFFFFFFFF
    end
    return sformat('%08x', hash)
end

local function resourceStarted(resource)
    local ok, state = pcall(GetResourceState, resource)
    return ok and state == 'started'
end

local function oxInventoryAvailable()
    return resourceStarted('ox_inventory')
end

local function acquireESX()
    local ok, obj = pcall(function()
        return exports['es_extended']:getSharedObject()
    end)
    if ok and type(obj) == 'table' then return obj end

    local legacy
    pcall(TriggerEvent, 'esx:getSharedObject', function(shared)
        legacy = shared
    end)
    if type(legacy) == 'table' then return legacy end

    return nil
end

local function acquireQB()
    local ok, obj = pcall(function()
        return exports['qb-core']:GetCoreObject()
    end)
    if ok and type(obj) == 'table' then return obj end
    return nil
end

local function acquireQBX()
    if not resourceStarted('qbx_core') then return nil end

    local ok, obj = pcall(function()
        return exports.qbx_core:GetCoreObject()
    end)
    if ok and type(obj) == 'table' then return obj end

    return { qbx = true }
end

local function acquireOX()
    if not resourceStarted('ox_core') then return nil end

    if type(require) == 'function' then
        local ok, mod = pcall(require, '@ox_core.lib.init')
        if ok and type(mod) == 'table' and type(mod.GetPlayer) == 'function' then
            return mod
        end
    end

    return { oxExports = true }
end

local function getCore(force)
    local name = Framework.name

    if name == 'standalone' then return nil end
    if core and coreFor == name then return core end

    local now = GetGameTimer()
    if not force and (now - lastAcquireAttempt) < ACQUIRE_RETRY then return nil end
    lastAcquireAttempt = now

    local acquired
    if name == 'esx' then
        acquired = acquireESX()
    elseif name == 'qb' then
        acquired = acquireQB()
    elseif name == 'qbx' then
        acquired = acquireQBX()
    elseif name == 'ox' then
        acquired = acquireOX()
    end

    if acquired then
        core = acquired
        coreFor = name
        return core
    end

    return nil
end

local function invalidateCore()
    core = nil
    coreFor = nil
    lastAcquireAttempt = 0
end

local function markReady()
    if frameworkReady then return end
    frameworkReady = true
    Framework.ready = true

    if readyPromise then
        pcall(function() readyPromise:resolve(Framework.name) end)
    end

    local queued = readyCallbacks
    readyCallbacks = {}

    for i = 1, #queued do
        local cb = queued[i]
        CreateThread(function()
            pcall(cb, Framework.name)
        end)
    end
end

function Framework.IsReady()
    return frameworkReady
end

function Framework.Await(timeoutMs)
    if frameworkReady then return true end

    local limit = tonumber(timeoutMs)
    if not limit or limit ~= limit or limit <= 0 then limit = 30000 end

    local deadline = GetGameTimer() + limit
    while not frameworkReady and GetGameTimer() < deadline do
        Wait(25)
    end

    return frameworkReady
end

function Framework.OnReady(cb)
    if type(cb) ~= 'function' then return end

    if frameworkReady then
        CreateThread(function() pcall(cb, Framework.name) end)
        return
    end

    readyCallbacks[#readyCallbacks + 1] = cb
end

function Framework.GetPlayer(src)
    src = normaliseSource(src)
    if not src then return nil end

    local name = Framework.name
    if name == 'standalone' then return nil end

    local obj = getCore()
    if not obj then return nil end

    if name == 'esx' then
        local ok, player = pcall(function()
            return obj.GetPlayerFromId(src)
        end)
        if ok and type(player) == 'table' then return player end
        return nil
    end

    if name == 'qb' then
        local ok, player = pcall(function()
            return obj.Functions.GetPlayer(src)
        end)
        if ok and type(player) == 'table' then return player end
        return nil
    end

    if name == 'qbx' then
        local ok, player = pcall(function()
            return exports.qbx_core:GetPlayer(src)
        end)
        if ok and type(player) == 'table' then return player end
        return nil
    end

    if name == 'ox' then
        if type(obj.GetPlayer) == 'function' then
            local ok, player = pcall(obj.GetPlayer, src)
            if ok and player ~= nil then return player end
        end
        local ok, player = pcall(function()
            return exports.ox_core:GetPlayer(src)
        end)
        if ok and player ~= nil then return player end
        return nil
    end

    return nil
end

local function deterministicFallback(src)
    local parts = {}
    local count = 0

    local ok, total = pcall(GetNumPlayerIdentifiers, src)
    if ok and type(total) == 'number' then
        for i = 0, mfloor(total) - 1 do
            local gotOne, ident = pcall(GetPlayerIdentifier, src, i)
            if gotOne and type(ident) == 'string' and #ident > 0 then
                local colon = ident:find(':', 1, true)
                local kind = colon and slower(ident:sub(1, colon - 1)) or ''
                if not IDENTIFIER_BLOCKED_PREFIX[kind] then
                    count = count + 1
                    parts[count] = ident
                end
            end
        end
    end

    if count > 0 then
        table.sort(parts)
        return 'anon:' .. fnv1a(table.concat(parts, '|'))
    end

    local gotName, playerName = pcall(GetPlayerName, src)
    local seed = (gotName and type(playerName) == 'string' and playerName or '') .. '#' .. src
    warn(('player %d presents no stable identifier — using a session-scoped owner key'):format(src))
    return 'anon:' .. fnv1a(seed)
end

local function nativeIdentifier(src)
    for i = 1, #IDENTIFIER_ORDER do
        local kind = IDENTIFIER_ORDER[i]
        local ok, value = pcall(GetPlayerIdentifierByType, src, kind)
        if ok and type(value) == 'string' and #value > #kind + 1 then
            return value
        end
    end
    return nil
end

local function frameworkIdentifier(src)
    local name = Framework.name
    if name == 'standalone' then return nil end

    local player = Framework.GetPlayer(src)
    if not player then return nil end

    if name == 'esx' then
        local ok, ident = pcall(function() return player.identifier end)
        if ok and type(ident) == 'string' and #ident >= 3 then return ident end
        return nil
    end

    if name == 'qb' or name == 'qbx' then
        local ok, data = pcall(function() return player.PlayerData end)
        if ok and type(data) == 'table' then
            if type(data.citizenid) == 'string' and #data.citizenid >= 3 then
                return 'char:' .. data.citizenid
            end
            if type(data.license) == 'string' and #data.license >= 3 then
                return data.license
            end
        end
        return nil
    end

    if name == 'ox' then
        local ok, charId = pcall(function() return player.charId end)
        if ok and type(charId) == 'number' and charId > 0 then
            return 'char:' .. mfloor(charId)
        end
        local gotState, stateId = pcall(function() return player.stateId end)
        if gotState and type(stateId) == 'string' and #stateId >= 3 then
            return 'char:' .. stateId
        end
        return nil
    end

    return nil
end

function Framework.GetIdentifier(src)
    local player = normaliseSource(src)
    if not player then return 'anon:invalid' end

    local cached = identityCache[player]
    if cached and cached.identifier then return cached.identifier end

    local resolved = frameworkIdentifier(player)
        or nativeIdentifier(player)
        or deterministicFallback(player)

    local ok, clean = Validation.text(resolved, 64)
    if not ok or #clean == 0 then
        clean = 'anon:' .. fnv1a(tostring(resolved))
    end

    cached = identityCache[player] or {}
    cached.identifier = clean
    identityCache[player] = cached

    return clean
end

local function rawName(src)
    local name = Framework.name
    local player = Framework.GetPlayer(src)

    if player then
        if name == 'esx' then
            local ok, value = pcall(function() return player.getName() end)
            if ok and type(value) == 'string' and #value > 0 then return value end
            local gotField, field = pcall(function() return player.name end)
            if gotField and type(field) == 'string' and #field > 0 then return field end
        elseif name == 'qb' or name == 'qbx' then
            local ok, info = pcall(function() return player.PlayerData.charinfo end)
            if ok and type(info) == 'table' then
                local first = type(info.firstname) == 'string' and info.firstname or ''
                local last = type(info.lastname) == 'string' and info.lastname or ''
                local joined = (first .. ' ' .. last)
                if #joined > 1 then return joined end
            end
            local gotName, value = pcall(function() return player.PlayerData.name end)
            if gotName and type(value) == 'string' and #value > 0 then return value end
        elseif name == 'ox' then
            local ok, first = pcall(function() return player.firstName end)
            local gotLast, last = pcall(function() return player.lastName end)
            local joined = ((ok and type(first) == 'string') and first or '') .. ' ' ..
                ((gotLast and type(last) == 'string') and last or '')
            if #joined > 1 then return joined end
            local gotGet, value = pcall(function() return player.get('name') end)
            if gotGet and type(value) == 'string' and #value > 0 then return value end
        end
    end

    local ok, value = pcall(GetPlayerName, src)
    if ok and type(value) == 'string' and #value > 0 then return value end

    return ''
end

function Framework.GetName(src)
    local player = normaliseSource(src)
    if not player then return 'Unknown' end

    local maxName = (Config and Config.Security and Config.Security.maxName) or 48

    local ok, clean = Validation.text(rawName(player), maxName)
    if not ok or #clean == 0 then
        clean = 'Player ' .. player
    end

    local cached = identityCache[player] or {}
    cached.name = clean
    identityCache[player] = cached

    return clean
end

local function emptyJob()
    return { name = 'unemployed', grade = 0, label = 'Unemployed' }
end

function Framework.GetJob(src)
    local player = normaliseSource(src)
    if not player then return emptyJob() end

    local name = Framework.name
    local target = Framework.GetPlayer(player)
    if not target then return emptyJob() end

    if name == 'esx' then
        local ok, job = pcall(function() return target.getJob() end)
        if ok and type(job) == 'table' then
            local gradeOk, grade = Validation.integer(job.grade, 0, 100)
            local labelOk, label = Validation.text(job.label or job.name, 48)
            local nameOk, jobName = Validation.text(job.name, 48)
            return {
                name = (nameOk and #jobName > 0) and slower(jobName) or 'unemployed',
                grade = gradeOk and grade or 0,
                label = (labelOk and #label > 0) and label or 'Unemployed',
            }
        end
        return emptyJob()
    end

    if name == 'qb' or name == 'qbx' then
        local ok, job = pcall(function() return target.PlayerData.job end)
        if ok and type(job) == 'table' then
            local grade = 0
            if type(job.grade) == 'table' then
                local gradeOk, value = Validation.integer(job.grade.level, 0, 100)
                grade = gradeOk and value or 0
            else
                local gradeOk, value = Validation.integer(job.grade, 0, 100)
                grade = gradeOk and value or 0
            end

            local nameOk, jobName = Validation.text(job.name, 48)
            local labelOk, label = Validation.text(job.label or job.name, 48)

            return {
                name = (nameOk and #jobName > 0) and slower(jobName) or 'unemployed',
                grade = grade,
                label = (labelOk and #label > 0) and label or 'Unemployed',
            }
        end
        return emptyJob()
    end

    if name == 'ox' then
        local groups = Framework.GetGroups(player)
        local bestName, bestGrade = nil, -1
        for group, grade in pairs(groups) do
            if group ~= 'user' and grade > bestGrade then
                bestName, bestGrade = group, grade
            end
        end
        if bestName then
            return { name = bestName, grade = bestGrade < 0 and 0 or bestGrade, label = bestName }
        end
        return emptyJob()
    end

    return emptyJob()
end

function Framework.GetGang(src)
    local player = normaliseSource(src)
    if not player then return nil end

    local name = Framework.name
    if name ~= 'qb' and name ~= 'qbx' then return nil end

    local target = Framework.GetPlayer(player)
    if not target then return nil end

    local ok, gang = pcall(function() return target.PlayerData.gang end)
    if not ok or type(gang) ~= 'table' then return nil end

    local nameOk, gangName = Validation.text(gang.name, 48)
    if not nameOk or #gangName == 0 then return nil end

    local grade = 0
    if type(gang.grade) == 'table' then
        local gradeOk, value = Validation.integer(gang.grade.level, 0, 100)
        grade = gradeOk and value or 0
    else
        local gradeOk, value = Validation.integer(gang.grade, 0, 100)
        grade = gradeOk and value or 0
    end

    gangName = slower(gangName)
    if gangName == 'none' or gangName == 'nogang' then return nil end

    return { name = gangName, grade = grade }
end

function Framework.HasJob(src, jobs)
    if type(jobs) ~= 'table' then return false end

    local player = normaliseSource(src)
    if not player then return false end

    if Framework.name == 'ox' then
        local groups = Framework.GetGroups(player)
        for group, required in pairs(jobs) do
            local grade = groups[group]
            if grade ~= nil then
                local reqOk, minimum = Validation.integer(required, 0, 100)
                if grade >= (reqOk and minimum or 0) then return true end
            end
        end
        return false
    end

    local job = Framework.GetJob(player)
    local required = jobs[job.name]
    if required == nil then return false end

    local reqOk, minimum = Validation.integer(required, 0, 100)
    return job.grade >= (reqOk and minimum or 0)
end

function Framework.HasGang(src, gangs)
    if type(gangs) ~= 'table' then return false end

    local gang = Framework.GetGang(src)
    if not gang then return false end

    local required = gangs[gang.name]
    if required == nil then return false end

    local reqOk, minimum = Validation.integer(required, 0, 100)
    return gang.grade >= (reqOk and minimum or 0)
end

function Framework.GetGroups(src)
    local player = normaliseSource(src)
    if not player then return {} end

    local name = Framework.name
    local target = Framework.GetPlayer(player)
    local out = {}

    if name == 'esx' and target then
        local ok, group = pcall(function() return target.getGroup() end)
        if ok and type(group) == 'string' and #group > 0 then
            out[slower(group)] = 0
        end
        return out
    end

    if name == 'qb' and target then
        local obj = getCore()
        if obj then
            local ok, permission = pcall(function()
                return obj.Functions.GetPermission(player)
            end)
            if ok then
                if type(permission) == 'string' and #permission > 0 then
                    out[slower(permission)] = 0
                elseif type(permission) == 'table' then
                    for key, value in pairs(permission) do
                        if type(key) == 'string' and value then
                            out[slower(key)] = 0
                        elseif type(value) == 'string' then
                            out[slower(value)] = 0
                        end
                    end
                end
            end
        end
        return out
    end

    if name == 'ox' and target then
        if type(target.getGroups) == 'function' then
            local ok, groups = pcall(target.getGroups, target)
            if not ok or type(groups) ~= 'table' then
                ok, groups = pcall(function() return target.getGroups() end)
            end
            if ok and type(groups) == 'table' then
                for group, grade in pairs(groups) do
                    if type(group) == 'string' and #group > 0 and #group <= 48 then
                        local gradeOk, value = Validation.integer(grade, 0, 100)
                        out[slower(group)] = gradeOk and value or 0
                    end
                end
            end
        end
        return out
    end

    return out
end

function Framework.GetGroup(src)
    local groups = Framework.GetGroups(src)
    local bestName, bestGrade = nil, -1

    for group, grade in pairs(groups) do
        if grade > bestGrade then
            bestName, bestGrade = group, grade
        end
    end

    return bestName or 'user'
end

function Framework.HasGroup(src, groups)
    if type(groups) ~= 'table' then return false end

    local player = normaliseSource(src)
    if not player then return false end

    local held = Framework.GetGroups(player)

    for i = 1, #groups do
        local group = groups[i]
        if type(group) == 'string' and #group > 0 and #group <= 48 then
            local lowered = slower(group)
            if held[lowered] ~= nil then return true end

            local ok, allowed = pcall(IsPlayerAceAllowed, tostring(player), ACE_GROUP_PREFIX .. lowered)
            if ok and allowed then return true end
        end
    end

    return false
end

local function normaliseItem(item)
    if type(item) ~= 'string' then return nil end
    local n = #item
    if n == 0 or n > 64 then return nil end
    return slower(item)
end

local function normaliseCount(count)
    count = tonumber(count)
    if not count or count ~= count then return 1 end
    count = mfloor(count)
    if count < 1 then return 1 end
    if count > 1000 then return 1000 end
    return count
end

function Framework.HasItem(src, item, count)
    local player = normaliseSource(src)
    if not player then return false end

    item = normaliseItem(item)
    if not item then return false end
    count = normaliseCount(count)

    if oxInventoryAvailable() then
        local ok, result = pcall(function()
            return exports.ox_inventory:Search(player, 'count', item)
        end)
        if ok then
            return (tonumber(result) or 0) >= count
        end
    end

    local name = Framework.name
    local target = Framework.GetPlayer(player)
    if not target then return false end

    if name == 'esx' then
        local ok, entry = pcall(function() return target.getInventoryItem(item) end)
        if ok and type(entry) == 'table' then
            return (tonumber(entry.count) or 0) >= count
        end
        return false
    end

    if name == 'qb' or name == 'qbx' then
        local ok, entry = pcall(function() return target.Functions.GetItemByName(item) end)
        if ok and type(entry) == 'table' then
            return (tonumber(entry.amount) or tonumber(entry.count) or 0) >= count
        end
        return false
    end

    return false
end

function Framework.RemoveItem(src, item, count)
    local player = normaliseSource(src)
    if not player then return false end

    item = normaliseItem(item)
    if not item then return false end
    count = normaliseCount(count)

    if oxInventoryAvailable() then
        local ok, removed = pcall(function()
            return exports.ox_inventory:RemoveItem(player, item, count)
        end)
        if ok then
            return removed ~= false
        end
    end

    local name = Framework.name
    local target = Framework.GetPlayer(player)
    if not target then return false end

    if name == 'esx' then
        if not Framework.HasItem(player, item, count) then return false end
        local ok = pcall(function() return target.removeInventoryItem(item, count) end)
        return ok
    end

    if name == 'qb' or name == 'qbx' then
        local ok, removed = pcall(function() return target.Functions.RemoveItem(item, count) end)
        if ok then return removed ~= false end
        return false
    end

    return false
end

function Framework.Notify(src, notifyType, message)
    local player = normaliseSource(src)
    if not player then return end

    if type(notifyType) ~= 'string' or not NOTIFY_TYPES[notifyType] then
        notifyType = 'inform'
    end

    local ok, description = Validation.text(message, 240)
    if not ok or #description == 0 then return end

    TriggerClientEvent('nexdev_djsystem:cl:notify', player, {
        type = notifyType,
        description = description,
    })
end

function Framework.ClearCache(src)
    local player = normaliseSource(src)
    if player then
        identityCache[player] = nil
    else
        identityCache = {}
    end
end

local function sourceFromEventArg(value)
    if type(value) == 'number' then return normaliseSource(value) end
    if type(value) ~= 'table' then return nil end

    local direct = normaliseSource(rawget(value, 'source'))
    if direct then return direct end

    local data = rawget(value, 'PlayerData')
    if type(data) == 'table' then
        return normaliseSource(rawget(data, 'source'))
    end

    return nil
end

local function onPlayerLoaded(a, b)
    local src = sourceFromEventArg(a) or sourceFromEventArg(b)
    if src then identityCache[src] = nil end
end

AddEventHandler('esx:playerLoaded', onPlayerLoaded)
AddEventHandler('QBCore:Server:PlayerLoaded', onPlayerLoaded)
AddEventHandler('qbx_core:server:playerLoaded', onPlayerLoaded)
AddEventHandler('ox:playerLoaded', onPlayerLoaded)

AddEventHandler('playerDropped', function()
    local src = normaliseSource(source)
    if src then identityCache[src] = nil end
end)

AddEventHandler('onResourceStart', function(resource)
    if FRAMEWORK_RESOURCES[resource] then
        invalidateCore()
        Framework.Refresh()
        identityCache = {}
        getCore(true)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if FRAMEWORK_RESOURCES[resource] then
        invalidateCore()
        identityCache = {}
    end
end)

CreateThread(function()
    local configured = Config and Config.Framework
    local forcedStandalone = type(configured) == 'string' and slower(configured) == 'standalone'
    local startedAt = GetGameTimer()

    if not forcedStandalone then
        while (GetGameTimer() - startedAt) < BOOT_TIMEOUT do
            Framework.Refresh()

            if Framework.name == 'standalone' then
                if (GetGameTimer() - startedAt) >= PROBE_GRACE then break end
            elseif getCore(true) then
                break
            end

            Wait(200)
        end

        if Framework.name ~= 'standalone' and not getCore(true) then
            warn(("detected '%s' but its core object could not be acquired — jobs, gangs and framework inventory will be unavailable until it responds")
                :format(Framework.name))
        end
    end

    markReady()
    Utils.Debug('framework bridge ready:', Framework.name, Framework.resource or 'none')
end)
