Admin = Admin or {}

local PICK_KIND = {
    coords = true,
    booth = true,
    soundpoint = true,
    effectpoint = true,
}

local isOpen = false
local activePick = nil
local ghost = nil

local function tr(key, fallback, ...)
    local ok, value = pcall(locale, key, ...)
    if ok and type(value) == 'string' and value ~= key and #value > 0 then return value end
    return fallback
end

local function request(name, payload, fallback)
    local ok, result = pcall(lib.callback.await, name, false, payload)
    if not ok then
        Utils.Debug('admin callback failed:', name, tostring(result))
        return fallback
    end
    return result
end

local function notify(notifyType, message)
    if Framework and type(Framework.Notify) == 'function' then
        Framework.Notify(notifyType, message)
    end
end

local function mayAdminister()
    local server = DJ and DJ.serverSettings
    if type(server) ~= 'table' then return false end
    return server.isCreator == true or server.isAdmin == true
end

local function vec3ToTable(v)
    if type(v) ~= 'table' and type(v) ~= 'vector3' then return nil end
    local x, y, z = v.x, v.y, v.z
    if type(x) ~= 'number' or type(y) ~= 'number' or type(z) ~= 'number' then return nil end
    return { x = x, y = y, z = z }
end

local function projectBooth(location)
    local soundPoints = {}
    for i = 1, #(location.soundPoints or {}) do
        local point = location.soundPoints[i]
        local coords = vec3ToTable(point.coords)
        if coords then
            soundPoints[#soundPoints + 1] = {
                coords = coords,
                distance = tonumber(point.distance) or 30.0,
            }
        end
    end

    local effectPoints = {}
    for i = 1, #(location.effectPoints or {}) do
        local point = location.effectPoints[i]
        local coords = vec3ToTable(point) or vec3ToTable(point.coords)
        if coords then
            effectPoints[#effectPoints + 1] = {
                x = coords.x, y = coords.y, z = coords.z,
                heading = tonumber(point.heading) or 0.0,
                type = type(point.type) == 'string' and point.type or 'light',
            }
        end
    end

    local booth = type(location.booth) == 'table' and location.booth or {}
    local audio = type(location.audio) == 'table' and location.audio or {}
    local access = type(location.permissions) == 'table' and location.permissions
        or (type(location.access) == 'table' and location.access or {})
    local blip = type(location.blip) == 'table' and location.blip or {}

    return {
        id = location.id,
        label = location.label,
        coords = vec3ToTable(location.coords),
        heading = tonumber(location.heading) or 0.0,
        persistent = location.persistent == true,
        booth = {
            model = type(booth.model) == 'string' and booth.model or '',
            spawn = booth.spawn ~= false,
            heading = tonumber(booth.heading) or 0.0,
        },
        soundPoints = soundPoints,
        audio = {
            falloff = type(audio.falloff) == 'string' and audio.falloff or 'linear',
            distance = tonumber(audio.distance) or 30.0,
            volume = tonumber(audio.volume) or 0.5,
            maxVolume = tonumber(audio.maxVolume) or 1.0,
        },
        permissions = {
            mode = type(access.mode) == 'string' and access.mode or 'open',
            jobs = type(access.jobs) == 'table' and access.jobs or {},
            gangs = type(access.gangs) == 'table' and access.gangs or {},
            identifiers = type(access.identifiers) == 'table' and access.identifiers or {},
            ace = type(access.ace) == 'string' and access.ace or '',
        },
        effectPoints = effectPoints,
        soundboard = location.soundboard ~= false,
        blip = {
            enabled = blip.enabled == true,
            sprite = tonumber(blip.sprite) or 136,
            color = tonumber(blip.color) or 27,
            scale = tonumber(blip.scale) or 0.7,
        },
    }
end

local function boothList()
    local list = {}
    for i = 1, #(DJ.locations or {}) do
        list[#list + 1] = projectBooth(DJ.locations[i])
    end
    return list
end

local function adminConfig()
    local security = (Config and Config.Security) or {}
    local audio = (Config and Config.Audio) or {}

    local boothModels = {}
    for i = 1, #((Config and Config.BoothModels) or {}) do
        local entry = Config.BoothModels[i]
        boothModels[#boothModels + 1] = {
            model = entry.model or entry[1],
            label = entry.label or entry.model or entry[1],
        }
    end

    local speakerModels = {}
    for i = 1, #((Config and Config.SpeakerModels) or {}) do
        local entry = Config.SpeakerModels[i]
        speakerModels[#speakerModels + 1] = {
            model = entry.model or entry[1],
            label = entry.label or entry.model or entry[1],
        }
    end

    local modes = {}
    for i = 1, #((Validation and Validation.PERMISSION_MODES) or {}) do
        modes[#modes + 1] = Validation.PERMISSION_MODES[i]
    end
    if #modes == 0 then
        modes = { 'open', 'any', 'job', 'gang', 'identifier', 'ace', 'mixed' }
    end

    return {
        accent = (Config and Config.UI and Config.UI.accent) or nil,
        boothModels = boothModels,
        speakerModels = speakerModels,
        falloffs = { 'linear', 'quadratic', 'exponential' },
        permissionModes = modes,
        limits = {
            maxSoundPoints = tonumber(security.maxSoundPoints) or 12,
            maxEffectPoints = tonumber(security.maxEffectPoints) or 24,
            maxLocations = tonumber(security.maxLocations) or 100,
        },
        audio = {
            minDistance = tonumber(audio.minDistance) or 2.0,
            maxDistance = tonumber(audio.maxDistance) or 120.0,
        },
    }
end

local function pushBooths()
    NUI.Send('adminBooths', { booths = boothList() })
end

function Admin.Open()
    if isOpen then return true end

    if not mayAdminister() then
        notify('error', tr('notify.no_permission', 'You do not have permission to do that.'))
        return false
    end

    if NUI.IsOpen() then
        DJ.Close('admin_opened')
    end

    isOpen = true
    NUI.Send('setAdmin', {
        open = true,
        booths = boothList(),
        config = adminConfig(),
    })

    pcall(SetNuiFocus, true, true)
    pcall(SetNuiFocusKeepInput, false)
    return true
end

function Admin.Close()
    if not isOpen then return end

    isOpen = false
    Admin.CancelPick()

    NUI.Send('setAdmin', { open = false, booths = {}, config = {} })
    pcall(SetNuiFocus, false, false)
end

function Admin.IsOpen()
    return isOpen
end

local function destroyGhost()
    if ghost and DoesEntityExist(ghost) then
        DeleteEntity(ghost)
    end
    ghost = nil
end

local function answerPick(value, cancelled)
    local pick = activePick
    activePick = nil
    destroyGhost()

    pcall(lib.hideTextUI)
    pcall(SetNuiFocus, true, true)

    NUI.Send('adminPick', {
        field = pick and pick.field or '',
        value = value,
        cancelled = cancelled == true,
        opts = pick and pick.opts or {},
    })
    NUI.Send('adminPlacing', { active = false })
end

function Admin.CancelPick()
    if activePick then answerPick(nil, true) end
end

local function runBoothPlacer(model)
    local ped = PlayerPedId()
    local loaded = false

    if type(model) == 'string' and #model > 0 then
        loaded = pcall(lib.requestModel, model, 5000)
    end

    if loaded then
        local coords = GetEntityCoords(ped)
        ghost = CreateObjectNoOffset(joaat(model), coords.x, coords.y, coords.z, false, false, false)
        if ghost and DoesEntityExist(ghost) then
            SetEntityAlpha(ghost, 180, false)
            SetEntityCollision(ghost, false, false)
            FreezeEntityPosition(ghost, true)
        end
    end

    lib.showTextUI(tr('creator.place_hint',
        '[E] Confirm  •  [Q]/[R] Rotate  •  [Backspace] Cancel'))

    local heading = GetEntityHeading(ped)

    CreateThread(function()
        while activePick do
            Wait(0)

            local pedNow = PlayerPedId()
            local forward = GetEntityForwardVector(pedNow)
            local base = GetEntityCoords(pedNow)
            local x = base.x + forward.x * 1.6
            local y = base.y + forward.y * 1.6
            local z = base.z - 0.95

            DisableControlAction(0, 38, true)
            DisableControlAction(0, 44, true)
            DisableControlAction(0, 45, true)
            DisableControlAction(0, 177, true)

            if IsDisabledControlPressed(0, 44) then heading = (heading - 1.6) % 360.0 end
            if IsDisabledControlPressed(0, 45) then heading = (heading + 1.6) % 360.0 end

            if ghost and DoesEntityExist(ghost) then
                SetEntityCoordsNoOffset(ghost, x, y, z, false, false, false)
                SetEntityHeading(ghost, heading)
            else
                DrawMarker(21, x, y, z + 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                    0.6, 0.6, 0.6, 124, 92, 255, 160, false, false, 2, false, nil, nil, false)
            end

            if IsDisabledControlJustReleased(0, 38) then
                answerPick({ x = x, y = y, z = z, heading = heading, model = model }, false)
                return
            end

            if IsDisabledControlJustReleased(0, 177) then
                answerPick(nil, true)
                return
            end

            if IsEntityDead(pedNow) then
                answerPick(nil, true)
                return
            end
        end
    end)
end

function Admin.Pick(field, kind, opts)
    if not isOpen then return end
    if activePick then return end
    if not PICK_KIND[kind] then return end

    activePick = { field = field, kind = kind, opts = type(opts) == 'table' and opts or {} }

    if kind == 'booth' then
        NUI.Send('adminPlacing', { active = true })
        pcall(SetNuiFocus, false, false)
        runBoothPlacer(activePick.opts.model)
        return
    end

    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    answerPick({
        x = coords.x,
        y = coords.y,
        z = coords.z,
        heading = GetEntityHeading(ped),
    }, false)
end

RegisterNUICallback('admin:close', function(_, cb)
    Admin.Close()
    cb(true)
end)

RegisterNUICallback('admin:pick', function(data, cb)
    if type(data) ~= 'table' then return cb(false) end

    local field = type(data.field) == 'string' and data.field:sub(1, 32) or ''
    local kind = type(data.kind) == 'string' and data.kind or ''

    if #field == 0 or not PICK_KIND[kind] then return cb(false) end

    Admin.Pick(field, kind, data.opts)
    cb(true)
end)

RegisterNUICallback('admin:save', function(data, cb)
    if not isOpen or type(data) ~= 'table' or type(data.booth) ~= 'table' then
        return cb({ ok = false })
    end

    local response = request('nexdev_djsystem:sv:locationSave', { location = data.booth }, false)
    local ok = type(response) == 'table' and type(response.id) == 'string'

    cb({ ok = ok, booths = boothList() })
end)

RegisterNUICallback('admin:delete', function(data, cb)
    if not isOpen or type(data) ~= 'table' or type(data.id) ~= 'string' then
        return cb({ ok = false })
    end

    local response = request('nexdev_djsystem:sv:locationDelete', { locationId = data.id }, false)
    cb({ ok = response == true, booths = boothList() })
end)

RegisterNUICallback('admin:teleport', function(data, cb)
    if not isOpen or type(data) ~= 'table' or type(data.id) ~= 'string' then
        return cb(false) end

    local location = DJ.locationById[data.id]
    local coords = location and location.coords
    if not coords then return cb(false) end

    local ped = PlayerPedId()
    SetEntityCoords(ped, coords.x, coords.y, coords.z, false, false, false, false)
    if type(location.heading) == 'number' then
        SetEntityHeading(ped, location.heading)
    end

    cb(true)
end)

AddEventHandler('nexdev_djsystem:cl:locations', function()
    if isOpen then pushBooths() end
end)

local function toggle()
    if Admin.IsOpen() then
        Admin.Close()
    else
        Admin.Open()
    end
end

-- The booth manager is the only builder now. /djcreate, /djedit, /djdelete and /djcreator
-- used to open an ox_lib dialog wizard; they are kept as aliases so existing muscle memory,
-- chat suggestions and documentation still land somewhere sensible.
local COMMANDS = {
    { name = 'djbooths',  help = 'Open the DJ booth manager' },
    { name = 'djcreate',  help = 'Open the DJ booth manager to add a booth' },
    { name = 'djedit',    help = 'Open the DJ booth manager to edit a booth' },
    { name = 'djdelete',  help = 'Open the DJ booth manager to delete a booth' },
    { name = 'djcreator', help = 'Open the DJ booth manager' },
}

for i = 1, #COMMANDS do
    local entry = COMMANDS[i]
    RegisterCommand(entry.name, toggle, false)
    TriggerEvent('chat:addSuggestion', '/' .. entry.name, entry.help)
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    destroyGhost()
    pcall(lib.hideTextUI)
    pcall(SetNuiFocus, false, false)
end)
