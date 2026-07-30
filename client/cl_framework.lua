local type, pairs, pcall, tostring, tonumber = type, pairs, pcall, tostring, tonumber
local mfloor = math.floor

local DEFAULT_JOB_NAME  = 'unemployed'
local DEFAULT_JOB_LABEL = 'Unemployed'
local REFRESH_INTERVAL  = 10000
local CORE_RETRY_DELAY  = 250
local CORE_RETRY_MAX    = 80

local NOTIFY_TYPES = { inform = true, error = true, success = true, warning = true }

local NOTIFY_ALIAS = {
    info = 'inform', primary = 'inform', hint = 'inform', neutral = 'inform',
    warn = 'warning', caution = 'warning',
    danger = 'error', fail = 'error', failure = 'error', negative = 'error',
    ok = 'success', done = 'success', positive = 'success',
}

local core
local isLoaded = false
local currentJob = { name = DEFAULT_JOB_NAME, grade = 0, label = DEFAULT_JOB_LABEL }
local currentGang = nil
local currentGroups = {}
local readyQueue = {}
local readyCount = 0

local function tr(key, fallback, ...)
    if lib and type(lib.locale) == 'function' then
        local ok, text = pcall(lib.locale, key, ...)
        if ok and type(text) == 'string' and #text > 0 and text ~= key then return text end
    end
    if select('#', ...) > 0 then
        local ok, formatted = pcall(string.format, fallback, ...)
        if ok then return formatted end
    end
    return fallback
end

local function identifierName(value)
    if type(value) ~= 'string' or #value == 0 or #value > 64 then return nil end
    local lowered = value:lower()
    if #lowered > 32 then return nil end
    if lowered:find('[^a-z0-9_%-]') then return nil end
    return lowered
end

local function displayLabel(value, fallback)
    local ok, clean = Validation.text(value, 48)
    if ok and #clean > 0 then return clean end
    return fallback
end

local function gradeValue(value)
    if type(value) == 'table' then
        local nested = value.level
        if nested == nil then nested = value.grade end
        if nested == nil then nested = value.rank end
        value = nested
    end

    local ok, clean = Validation.integer(value, 0, 100)
    if ok then return clean end

    local numOk, num = Validation.number(value, 0, 100)
    if numOk then return mfloor(num) end

    return 0
end

local function normaliseJob(raw)
    if type(raw) ~= 'table' then return nil end

    local name = identifierName(raw.name)
    if not name then return nil end

    local grade = raw.grade
    if grade == nil then grade = raw.grade_level end
    if grade == nil then grade = raw.level end

    return {
        name = name,
        grade = gradeValue(grade),
        label = displayLabel(raw.label, name),
    }
end

local function normaliseGang(raw)
    if type(raw) ~= 'table' then return nil end

    local name = identifierName(raw.name)
    if not name or name == 'none' or name == 'nogang' then return nil end

    return {
        name = name,
        grade = gradeValue(raw.grade),
        label = displayLabel(raw.label, name),
    }
end

local function normaliseGroups(raw)
    local out = {}
    if type(raw) ~= 'table' then return out end

    local count = 0
    for key, value in pairs(raw) do
        if count >= 32 then break end
        local name = identifierName(key)
        if name then
            out[name] = gradeValue(value)
            count = count + 1
        end
    end

    return out
end

local function jobFromGroups(groups)
    local bestName, bestGrade

    for name, grade in pairs(groups) do
        if not bestName or grade > bestGrade or (grade == bestGrade and name < bestName) then
            bestName, bestGrade = name, grade
        end
    end

    if not bestName then return nil end
    return { name = bestName, grade = bestGrade, label = bestName }
end

local function sameJob(a, b)
    if not a or not b then return a == b end
    return a.name == b.name and a.grade == b.grade and a.label == b.label
end

local function dispatchUpdate()
    local store = DJ
    if type(store) ~= 'table' or type(store.OnFrameworkUpdate) ~= 'function' then return end
    pcall(store.OnFrameworkUpdate)
end

local function setJob(raw, quiet)
    local job = normaliseJob(raw)
    if not job then return false end
    if sameJob(job, currentJob) then return false end

    currentJob = job
    Utils.Debug('framework job ->', job.name, job.grade)
    if not quiet then dispatchUpdate() end
    return true
end

local function setGang(raw, quiet)
    local gang = normaliseGang(raw)
    if sameJob(gang, currentGang) then return false end

    currentGang = gang
    if not quiet then dispatchUpdate() end
    return true
end

local function setGroups(raw, quiet)
    currentGroups = normaliseGroups(raw)

    local job = jobFromGroups(currentGroups)
    if job then
        return setJob(job, quiet)
    end

    return false
end

local function setLoaded(value)
    value = value == true
    if isLoaded == value then return end

    isLoaded = value
    Utils.Debug('framework loaded ->', tostring(value))

    if value and readyCount > 0 then
        local queue = readyQueue
        readyQueue, readyCount = {}, 0

        for i = 1, #queue do
            local callback = queue[i]
            CreateThread(function()
                local ok, err = pcall(callback)
                if not ok then
                    lib.print.error(('Framework.OnReady callback failed: %s'):format(tostring(err)))
                end
            end)
        end
    end

    dispatchUpdate()
end

local function clearIdentity()
    currentJob = { name = DEFAULT_JOB_NAME, grade = 0, label = DEFAULT_JOB_LABEL }
    currentGang = nil
    currentGroups = {}
    setLoaded(false)
end

local function resourceUp(name)
    if type(name) ~= 'string' or #name == 0 then return false end
    local ok, state = pcall(GetResourceState, name)
    return ok and state == 'started'
end

local function acquireCore()
    local name = Framework.name

    if name == 'esx' then
        if not resourceUp('es_extended') then return false end

        local ok, object = pcall(function() return exports['es_extended']:getSharedObject() end)
        if ok and type(object) == 'table' then
            core = object
            return true
        end

        pcall(TriggerEvent, 'esx:getSharedObject', function(object)
            if type(object) == 'table' then core = object end
        end)

        return type(core) == 'table'
    end

    if name == 'qb' then
        if not resourceUp('qb-core') then return false end
        local ok, object = pcall(function() return exports['qb-core']:GetCoreObject() end)
        if ok and type(object) == 'table' then
            core = object
            return true
        end
        return false
    end

    if name == 'qbx' then
        if not resourceUp('qbx_core') then return false end
        local ok, object = pcall(function() return exports.qbx_core:GetCoreObject() end)
        if ok and type(object) == 'table' then core = object end
        return true
    end

    if name == 'ox' then
        return resourceUp('ox_core')
    end

    return true
end

local function readPlayerData()
    local name = Framework.name

    if name == 'esx' then
        if type(core) ~= 'table' then return nil end
        local ok, data = pcall(function() return core.GetPlayerData() end)
        if ok and type(data) == 'table' then return data end
        return nil
    end

    if name == 'qb' then
        if type(core) ~= 'table' or type(core.Functions) ~= 'table' then return nil end
        local ok, data = pcall(function() return core.Functions.GetPlayerData() end)
        if ok and type(data) == 'table' then return data end
        return nil
    end

    if name == 'qbx' then
        local ok, data = pcall(function() return exports.qbx_core:GetPlayerData() end)
        if ok and type(data) == 'table' then return data end

        if type(core) == 'table' and type(core.Functions) == 'table' then
            local shimOk, shimData = pcall(function() return core.Functions.GetPlayerData() end)
            if shimOk and type(shimData) == 'table' then return shimData end
        end

        return nil
    end

    if name == 'ox' then
        local ok, data = pcall(function() return exports.ox_core:GetPlayerData() end)
        if ok and type(data) == 'table' then return data end

        local playerOk, player = pcall(function() return exports.ox_core:GetPlayer() end)
        if playerOk and type(player) == 'table' then return player end

        return nil
    end

    return nil
end

local function applyPlayerData(data, quiet)
    if type(data) ~= 'table' then return false end

    local name = Framework.name

    if name == 'ox' then
        local groups = data.groups
        if type(groups) ~= 'table' and type(data.get) == 'function' then
            local ok, resolved = pcall(data.get, data, 'groups')
            if ok and type(resolved) == 'table' then groups = resolved end
        end
        setGroups(groups, quiet)
        return true
    end

    setJob(data.job, quiet)
    setGang(data.gang, quiet)
    return true
end

local function readLoaded(data)
    local name = Framework.name

    if name == 'standalone' then
        local ok, started = pcall(NetworkIsSessionStarted)
        return ok and started == true
    end

    if name == 'esx' and type(core) == 'table' and type(core.IsPlayerLoaded) == 'function' then
        local ok, loaded = pcall(core.IsPlayerLoaded)
        if ok then return loaded == true end
    end

    if type(data) ~= 'table' then return false end

    if data.citizenid or data.identifier or data.stateId or data.charId then return true end
    if type(data.job) == 'table' and type(data.job.name) == 'string' then return true end
    if type(data.groups) == 'table' then return true end

    return false
end

local function refresh(quiet)
    local data = readPlayerData()
    if data then applyPlayerData(data, quiet) end
    setLoaded(readLoaded(data))
    return data ~= nil
end

function Framework.GetJob()
    return { name = currentJob.name, grade = currentJob.grade, label = currentJob.label }
end

function Framework.GetGang()
    if not currentGang then return nil end
    return { name = currentGang.name, grade = currentGang.grade, label = currentGang.label }
end

function Framework.GetGroups()
    local out = {}
    for name, grade in pairs(currentGroups) do out[name] = grade end
    return out
end

function Framework.IsLoaded()
    return isLoaded
end

function Framework.OnReady(callback)
    if type(callback) ~= 'function' then return end

    if isLoaded then
        CreateThread(function()
            local ok, err = pcall(callback)
            if not ok then
                lib.print.error(('Framework.OnReady callback failed: %s'):format(tostring(err)))
            end
        end)
        return
    end

    readyCount = readyCount + 1
    readyQueue[readyCount] = callback
end

function Framework.Notify(notifyType, message)
    if type(notifyType) ~= 'string' or not NOTIFY_TYPES[notifyType] then
        notifyType = NOTIFY_ALIAS[notifyType] or 'inform'
    end

    local ok, description = Validation.text(message, 240)
    if not ok or #description == 0 then return end

    if not (lib and type(lib.notify) == 'function') then
        print(('[nexdev_djsystem] %s: %s'):format(notifyType, description))
        return
    end

    pcall(lib.notify, {
        id = 'nexdev_djsystem',
        title = tr('resource.name', 'DJ system'),
        description = description,
        type = notifyType,
        icon = 'compact-disc',
        duration = notifyType == 'error' and 6000 or 4000,
    })
end

function Framework.RefreshIdentity()
    return refresh(false)
end

RegisterNetEvent('esx:playerLoaded', function(xPlayer)
    if type(xPlayer) == 'table' then
        setJob(xPlayer.job, true)
    end
    setLoaded(true)
    refresh(false)
end)

RegisterNetEvent('esx:setJob', function(job)
    setJob(job)
end)

RegisterNetEvent('esx:setJob2', function(job)
    setJob(job)
end)

RegisterNetEvent('esx:onPlayerLogout', function()
    clearIdentity()
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    setLoaded(true)
    refresh(false)
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    clearIdentity()
end)

RegisterNetEvent('QBCore:Client:OnJobUpdate', function(job)
    setJob(job)
end)

RegisterNetEvent('QBCore:Client:OnGangUpdate', function(gang)
    setGang(gang)
end)

RegisterNetEvent('QBCore:Player:SetPlayerData', function(data)
    if type(data) ~= 'table' then return end
    applyPlayerData(data, false)
end)

RegisterNetEvent('qbx_core:client:playerLoggedOut', function()
    clearIdentity()
end)

RegisterNetEvent('ox:playerLoaded', function()
    setLoaded(true)
    refresh(false)
end)

RegisterNetEvent('ox:playerLogout', function()
    clearIdentity()
end)

RegisterNetEvent('ox:setGroup', function(group, grade)
    local name = identifierName(group)
    if not name then return end

    local resolved = gradeValue(grade)
    if resolved <= 0 then
        currentGroups[name] = nil
    else
        currentGroups[name] = resolved
    end

    local job = jobFromGroups(currentGroups)
    if job then
        setJob(job)
    else
        currentJob = { name = DEFAULT_JOB_NAME, grade = 0, label = DEFAULT_JOB_LABEL }
        dispatchUpdate()
    end
end)

RegisterNetEvent('nexdev_djsystem:cl:notify', function(payload)
    if type(payload) ~= 'table' then return end

    local notifyType = payload.type
    if type(notifyType) ~= 'string' or not NOTIFY_TYPES[notifyType] then
        notifyType = NOTIFY_ALIAS[notifyType] or 'inform'
    end

    local ok, description = Validation.text(payload.description, 240)
    if not ok or #description == 0 then return end

    Framework.Notify(notifyType, description)
end)

CreateThread(function()
    while true do
        local ok, started = pcall(NetworkIsSessionStarted)
        if ok and started then break end
        Wait(250)
    end

    if Framework.name == 'standalone' and type(Framework.Refresh) == 'function' then
        for _ = 1, 20 do
            if Framework.name ~= 'standalone' then break end
            pcall(Framework.Refresh)
            if Framework.name ~= 'standalone' then break end
            Wait(500)
        end
    end

    for _ = 1, CORE_RETRY_MAX do
        if acquireCore() then break end
        Wait(CORE_RETRY_DELAY)
    end

    if Framework.name ~= 'standalone' and not core and (Framework.name == 'esx' or Framework.name == 'qb') then
        lib.print.warn(('could not reach the %s core object — jobs will read as "%s" until it responds.')
            :format(Framework.name, DEFAULT_JOB_NAME))
    end

    refresh(true)
    setLoaded(readLoaded(readPlayerData()))

    Utils.Debug('client framework bridge ready:', Framework.name, currentJob.name)

    while true do
        Wait(REFRESH_INTERVAL)
        refresh(false)
    end
end)

AddEventHandler('onClientResourceStart', function(resource)
    if resource == GetCurrentResourceName() then return end
    if Framework.name ~= 'standalone' then return end
    if type(Framework.Refresh) ~= 'function' then return end

    CreateThread(function()
        Wait(1000)
        pcall(Framework.Refresh)
        if Framework.name == 'standalone' then return end

        for _ = 1, 20 do
            if acquireCore() then break end
            Wait(CORE_RETRY_DELAY)
        end

        refresh(false)
        Utils.Debug('framework appeared late, bridge re-bound to', Framework.name)
    end)
end)
