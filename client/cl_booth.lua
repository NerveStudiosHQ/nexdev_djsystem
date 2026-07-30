Booth = {}

local SPAWN_DISTANCE = 90.0
local REVISION_INTERVAL = 1000
local TEXTUI_REFRESH = 500
local MODEL_TIMEOUT = 15000

local KEY_INTERACT = 38

local mhuge = math.huge

local booths = {}
local blips = {}
local permCache = {}
local builtRevision = -1
local building = false
local useTarget = false

local EMPTY = {}

local function finite(value)
    return type(value) == 'number' and value == value and value ~= mhuge and value ~= -mhuge
end

local function num(value, fallback)
    if finite(value) then return value end
    local coerced = tonumber(value)
    if finite(coerced) then return coerced end
    return fallback
end

local function toVec3(value)
    if value == nil then return nil end

    local kind = type(value)
    if kind == 'vector3' then return value end
    if kind == 'vector4' then return vec3(value.x, value.y, value.z) end
    if kind ~= 'table' then return nil end

    local x = num(value.x, nil) or num(value[1], nil)
    local y = num(value.y, nil) or num(value[2], nil)
    local z = num(value.z, nil) or num(value[3], nil)
    if x and y and z then return vec3(x, y, z) end

    return nil
end

-- ox_lib's translator is a global also called `locale`, which this helper shadows by name,
-- so it has to be reached through _G or the call would recurse into this function.
local function locale(key, ...)
    local translate = _G.locale

    if type(translate) == 'function' then
        local ok, text = pcall(translate, key, ...)
        if ok and type(text) == 'string' and #text > 0 and text ~= key then return text end
    end

    return key
end

local function targetAvailable()
    if not (Config and Config.UseTarget) then return false end
    return GetResourceState('ox_target') == 'started'
end

local function targetDistance()
    return Utils.Clamp(num(Config and Config.TargetDistance, 2.0), 0.5, 10.0)
end

function Booth.Permissions(locationId)
    if type(locationId) ~= 'string' then return nil end

    if type(DJ) == 'table' then
        if type(DJ.GetPermissions) == 'function' then
            local ok, result = pcall(DJ.GetPermissions, locationId)
            if ok and type(result) == 'table' then return result end
        end
        if type(DJ.permissions) == 'table' and type(DJ.permissions[locationId]) == 'table' then
            return DJ.permissions[locationId]
        end
    end

    return permCache[locationId]
end

function Booth.OnPermissions(locationId, permissions)
    if type(locationId) ~= 'string' then return end

    if type(permissions) ~= 'table' then
        permCache[locationId] = nil
        return
    end

    permCache[locationId] = {
        canControl = permissions.canControl == true,
        canManageQueue = permissions.canManageQueue == true,
        canEffects = permissions.canEffects == true,
        canPlaylists = permissions.canPlaylists == true,
        canSoundboard = permissions.canSoundboard == true,
        isAdmin = permissions.isAdmin == true,
        isDJ = permissions.isDJ == true,
    }
end

function Booth.IsAdmin(locationId)
    local permissions = Booth.Permissions(locationId)
    return permissions ~= nil and permissions.isAdmin == true
end

function Booth.StateOf(locationId)
    if type(locationId) ~= 'string' then return nil end

    if type(DJ) == 'table' then
        if type(DJ.GetState) == 'function' then
            local ok, result = pcall(DJ.GetState, locationId)
            if ok and type(result) == 'table' then return result end
        end
        if type(DJ.states) == 'table' and type(DJ.states[locationId]) == 'table' then
            return DJ.states[locationId]
        end
    end

    return nil
end

function Booth.PanelOpen()
    if type(DJ) == 'table' then
        if type(DJ.IsOpen) == 'function' then
            local ok, result = pcall(DJ.IsOpen)
            if ok then return result == true end
        end
        if type(DJ.open) == 'boolean' then return DJ.open end
    end
    return IsNuiFocused()
end

function Booth.Use(locationId)
    if type(locationId) ~= 'string' then return false end

    if type(DJ) == 'table' and type(DJ.Open) == 'function' then
        local ok = pcall(DJ.Open, locationId)
        if ok then return true end
    end

    if lib and type(lib.notify) == 'function' then
        lib.notify({ type = 'error', description = locale('error.generic') })
    end

    return false
end

function Booth.OpenSettings(locationId)
    if type(locationId) ~= 'string' then return false end

    -- Opens the booth manager on its list rather than jumping straight to this booth;
    -- Admin.Open takes no target.
    if type(Admin) == 'table' and type(Admin.Open) == 'function' then
        local ok, opened = pcall(Admin.Open)
        if ok and opened then return true end
    end

    if type(DJ) == 'table' and type(DJ.OpenSettings) == 'function' then
        local ok = pcall(DJ.OpenSettings, locationId)
        if ok then return true end
    end

    return Booth.Use(locationId)
end

function Booth.CanStop(locationId)
    if type(DJ) ~= 'table' or type(DJ.Control) ~= 'function' or type(DJ.Open) ~= 'function' then
        return false
    end

    local state = Booth.StateOf(locationId)
    if not state or state.playing ~= true then return false end

    local permissions = Booth.Permissions(locationId)
    if not permissions then return false end

    return permissions.canControl == true or permissions.isAdmin == true
end

function Booth.StopMusic(locationId)
    if type(locationId) ~= 'string' then return false end
    if type(DJ) ~= 'table' or type(DJ.Control) ~= 'function' then return false end

    if DJ.session ~= locationId then
        if type(DJ.Open) ~= 'function' then return false end
        local opened, result = pcall(DJ.Open, locationId, true)
        if not opened or result ~= true then return false end
    end

    local ok, applied = pcall(DJ.Control, 'stop')
    return ok and applied == true
end

local function buildOptions(locationId)
    local distance = targetDistance()
    local icon = (Config and type(Config.TargetIcon) == 'string' and Config.TargetIcon)
        or 'fa-solid fa-compact-disc'

    return {
        {
            name = 'nexdev_djsystem:open:' .. locationId,
            icon = icon,
            label = locale('target.open_booth'),
            distance = distance,
            onSelect = function() Booth.Use(locationId) end,
        },
        {
            name = 'nexdev_djsystem:stop:' .. locationId,
            icon = 'fa-solid fa-circle-stop',
            label = locale('target.stop_music'),
            distance = distance,
            canInteract = function() return Booth.CanStop(locationId) end,
            onSelect = function() Booth.StopMusic(locationId) end,
        },
        {
            name = 'nexdev_djsystem:settings:' .. locationId,
            icon = 'fa-solid fa-sliders',
            label = locale('target.edit_location'),
            distance = distance,
            canInteract = function() return Booth.IsAdmin(locationId) end,
            onSelect = function() Booth.OpenSettings(locationId) end,
        },
    }
end

local function optionNames(locationId)
    return {
        'nexdev_djsystem:open:' .. locationId,
        'nexdev_djsystem:stop:' .. locationId,
        'nexdev_djsystem:settings:' .. locationId,
    }
end

local function attachEntityTarget(record)
    if not record.entity or not DoesEntityExist(record.entity) then return end

    local ok = pcall(function()
        exports.ox_target:addLocalEntity(record.entity, buildOptions(record.locationId))
    end)

    record.entityTargeted = ok

    if not ok then
        Utils.Debug('ox_target addLocalEntity failed', record.locationId)
    end
end

local function detachEntityTarget(record)
    if not record.entityTargeted then return end
    record.entityTargeted = false

    if not record.entity or not DoesEntityExist(record.entity) then return end

    pcall(function()
        exports.ox_target:removeLocalEntity(record.entity, optionNames(record.locationId))
    end)
end

local function attachZoneTarget(record)
    if record.targetZone then return end

    local ok, zoneId = pcall(function()
        return exports.ox_target:addBoxZone({
            coords = record.anchor,
            size = vec3(2.4, 2.4, 2.2),
            rotation = record.heading,
            debug = (Config and Config.Debug) == true,
            options = buildOptions(record.locationId),
        })
    end)

    if ok and zoneId ~= nil then
        record.targetZone = zoneId
    else
        Utils.Debug('ox_target addBoxZone failed', record.locationId)
    end
end

local function detachZoneTarget(record)
    if record.targetZone == nil then return end

    pcall(function() exports.ox_target:removeZone(record.targetZone) end)
    record.targetZone = nil
end

local function promptText(locationId)
    local location = Audio.GetLocation(locationId)
    local label = location and type(location.label) == 'string' and location.label or locationId

    local state = Booth.StateOf(locationId)
    if state then
        if state.playing == true then return locale('textui.booth_playing', label) end
        return locale('textui.booth_idle', label)
    end

    return locale('textui.open_booth')
end

local function showPrompt(record)
    local text = promptText(record.locationId)
    if text == record.promptText then return end

    record.promptText = text

    if lib and type(lib.showTextUI) == 'function' then
        lib.showTextUI(text, { position = 'left-center' })
    end
end

local function hidePrompt(record)
    if not record.promptShown then return end
    record.promptShown = false
    record.promptText = nil

    if lib and type(lib.hideTextUI) == 'function' then lib.hideTextUI() end
end

local function attachFallbackZone(record)
    if record.zone then return end

    local ok, zone = pcall(lib.zones.sphere, {
        coords = record.anchor,
        radius = targetDistance() + 0.6,
        debug = (Config and Config.Debug) == true,

        onEnter = function()
            record.promptShown = true
            record.promptText = nil
            record.promptStamp = 0
            showPrompt(record)
        end,

        onExit = function()
            hidePrompt(record)
        end,

        inside = function()
            if Booth.PanelOpen() then
                if record.promptShown then hidePrompt(record) end
                return
            end

            if not record.promptShown then
                record.promptShown = true
                record.promptText = nil
                showPrompt(record)
            end

            local now = GetGameTimer()
            if (now - (record.promptStamp or 0)) >= TEXTUI_REFRESH then
                record.promptStamp = now
                showPrompt(record)
            end

            if IsControlJustReleased(0, KEY_INTERACT) then
                hidePrompt(record)
                Booth.Use(record.locationId)
            end
        end,
    })

    if ok and type(zone) == 'table' then
        record.zone = zone
    else
        Utils.Debug('lib.zones.sphere failed', record.locationId)
    end
end

local function detachFallbackZone(record)
    if not record.zone then return end

    hidePrompt(record)

    if type(record.zone.remove) == 'function' then
        pcall(record.zone.remove, record.zone)
    end

    record.zone = nil
end

local function despawnProp(record)
    record.propWanted = false

    detachEntityTarget(record)

    if record.entity and DoesEntityExist(record.entity) then
        DeleteEntity(record.entity)
    end

    record.entity = nil
end

local function propFallback(record)
    if record.removed or not record.active then return end
    if useTarget then
        attachZoneTarget(record)
    else
        attachFallbackZone(record)
    end
end

local function spawnProp(record)
    if record.entity or record.propLoading then return end

    if not record.model then
        propFallback(record)
        return
    end

    local hash = joaat(record.model)
    if not IsModelValid(hash) then
        Utils.Debug('booth model invalid', record.model, record.locationId)
        propFallback(record)
        return
    end

    record.propLoading = true

    CreateThread(function()
        local ok, loaded = pcall(lib.requestModel, hash, MODEL_TIMEOUT)

        if not ok or not loaded or not HasModelLoaded(hash) then
            record.propLoading = false
            Utils.Debug('booth model request failed', record.model, record.locationId)
            propFallback(record)
            return
        end

        if record.removed or not record.propWanted then
            record.propLoading = false
            SetModelAsNoLongerNeeded(hash)
            return
        end

        local coords = record.propCoords
        local object = CreateObjectNoOffset(hash, coords.x, coords.y, coords.z, false, false, false)
        SetModelAsNoLongerNeeded(hash)
        record.propLoading = false

        if not object or object == 0 or not DoesEntityExist(object) then
            propFallback(record)
            return
        end

        if record.removed or not record.propWanted then
            DeleteEntity(object)
            return
        end

        SetEntityHeading(object, record.heading)
        SetEntityCollision(object, true, true)
        FreezeEntityPosition(object, true)
        SetEntityInvincible(object, true)
        SetEntityAsMissionEntity(object, true, true)

        record.entity = object

        if useTarget then attachEntityTarget(record) end
    end)
end

local function activate(record)
    if record.active then return end
    record.active = true

    if record.spawnProp then
        record.propWanted = true
        spawnProp(record)
    end

    if useTarget then
        if not record.spawnProp then attachZoneTarget(record) end
    else
        attachFallbackZone(record)
    end
end

local function deactivate(record)
    if not record.active then return end
    record.active = false

    despawnProp(record)
    detachZoneTarget(record)
    detachFallbackZone(record)
end

local function createBlip(locationId, location)
    local blipCfg = type(location.blip) == 'table' and location.blip or EMPTY
    if blipCfg.enabled == false then return end

    local coords = toVec3(location.coords)
    if not coords then return end

    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    if not blip or blip == 0 then return end

    SetBlipSprite(blip, math.floor(Utils.Clamp(num(blipCfg.sprite, 136), 1, 826)))
    SetBlipColour(blip, math.floor(Utils.Clamp(num(blipCfg.color, 27), 0, 85)))
    SetBlipScale(blip, Utils.Clamp(num(blipCfg.scale, 0.7), 0.1, 2.0) + 0.0)
    SetBlipAsShortRange(blip, true)
    SetBlipDisplay(blip, 4)

    local label = type(location.label) == 'string' and #location.label > 0 and location.label
        or locale('resource.name')

    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(label)
    EndTextCommandSetBlipName(blip)

    blips[locationId] = blip
end

local function clearBlips()
    for locationId, blip in pairs(blips) do
        if blip and DoesBlipExist(blip) then RemoveBlip(blip) end
        blips[locationId] = nil
    end
end

function Booth.Clear()
    for locationId, record in pairs(booths) do
        record.removed = true

        deactivate(record)

        if record.point and type(record.point.remove) == 'function' then
            pcall(record.point.remove, record.point)
        end

        booths[locationId] = nil
    end

    clearBlips()
end

local function buildRecord(locationId, location)
    local anchor = toVec3(location.coords)
    if not anchor then return nil end

    local boothCfg = type(location.booth) == 'table' and location.booth or EMPTY
    local offset = toVec3(boothCfg.offset) or vec3(0.0, 0.0, 0.0)

    local heading = (num(location.heading, 0.0) + num(boothCfg.heading, 0.0)) % 360.0

    local model = type(boothCfg.model) == 'string' and #boothCfg.model > 0 and boothCfg.model or nil
    local spawnProp = boothCfg.spawn ~= false and model ~= nil

    local record = {
        locationId = locationId,
        anchor = anchor,
        propCoords = anchor + offset,
        heading = heading,
        model = model,
        spawnProp = spawnProp,
        active = false,
        entity = nil,
        entityTargeted = false,
        propWanted = false,
        propLoading = false,
        targetZone = nil,
        zone = nil,
        promptShown = false,
        promptText = nil,
        promptStamp = 0,
        removed = false,
    }

    local ok, point = pcall(lib.points.new, {
        coords = anchor,
        distance = SPAWN_DISTANCE,
        onEnter = function()
            if record.removed then return end
            activate(record)
        end,
        onExit = function()
            deactivate(record)
        end,
    })

    if ok and type(point) == 'table' then
        record.point = point
    else
        Utils.Debug('booth point registration failed, falling back to always-on', locationId)
        activate(record)
    end

    return record
end

function Booth.Rebuild()
    if building then return end
    building = true

    Booth.Clear()

    useTarget = targetAvailable()

    local map, count = Audio.EachLocation()

    local ids, total = {}, 0
    for id in pairs(map) do
        total = total + 1
        ids[total] = id
    end
    table.sort(ids)

    for i = 1, total do
        local locationId = ids[i]
        local location = map[locationId]

        local record = buildRecord(locationId, location)
        if record then booths[locationId] = record end

        createBlip(locationId, location)
    end

    builtRevision = Audio.Revision()
    building = false

    Utils.Debug('booths rebuilt', total, 'locations, target =', useTarget, 'known =', count)
end

function Booth.Entity(locationId)
    local record = type(locationId) == 'string' and booths[locationId] or nil
    if not record or not record.entity then return nil end
    if not DoesEntityExist(record.entity) then return nil end
    return record.entity
end

function Booth.Anchor(locationId)
    local record = type(locationId) == 'string' and booths[locationId] or nil
    return record and record.anchor or nil
end

function Booth.Nearest(maxDistance)
    local coords = GetEntityCoords(PlayerPedId())
    local limit = num(maxDistance, mhuge)
    local bestId, bestDistance = nil, mhuge

    for locationId, record in pairs(booths) do
        local distance = #(coords - record.anchor)
        if distance < bestDistance then bestId, bestDistance = locationId, distance end
    end

    if bestId == nil or bestDistance > limit then return nil, mhuge end
    return bestId, bestDistance
end

function Booth.Streamed()
    local out, n = {}, 0
    for locationId, record in pairs(booths) do
        if record.active then
            n = n + 1
            out[n] = locationId
        end
    end
    return out
end

CreateThread(function()
    Wait(1500)

    Booth.Rebuild()

    while true do
        Wait(REVISION_INTERVAL)

        local targetNow = targetAvailable()

        if not building and (Audio.Revision() ~= builtRevision or targetNow ~= useTarget) then
            local ok, err = pcall(Booth.Rebuild)
            if not ok then
                building = false
                if lib and lib.print and lib.print.error then
                    lib.print.error(('booth rebuild failed: %s'):format(tostring(err)))
                end
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    Booth.Clear()
end)
