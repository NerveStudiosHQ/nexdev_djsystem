SoundPoints = {}

local PRELOAD_MARGIN = 20.0
local PROP_DISTANCE = 45.0
local PROP_RELEASE = 55.0
local MAX_POINTS = 512
local REVISION_INTERVAL = 1000
local RING_SEGMENTS = 24

local mhuge, mabs = math.huge, math.abs
local msin, mcos, mrad = math.sin, math.cos, math.rad

local entries = {}
local insideCount = {}
local overrides = {}
local builtRevision = -1
local building = false

local function finite(value)
    return type(value) == 'number' and value == value and value ~= mhuge and value ~= -mhuge
end

local function num(value, fallback)
    if finite(value) then return value end
    local coerced = tonumber(value)
    if finite(coerced) then return coerced end
    return fallback
end

local function speakerModel(location, point, locationId)
    local candidate = overrides[locationId]

    if candidate == nil and type(point) == 'table' then
        candidate = type(point.model) == 'string' and point.model
            or (type(point.prop) == 'string' and point.prop or nil)
    end

    if candidate == nil and type(location) == 'table' then
        candidate = type(location.speakerModel) == 'string' and location.speakerModel or nil
    end

    if type(candidate) ~= 'string' or #candidate == 0 or #candidate > 64 then return nil end

    local hash = joaat(candidate)
    if not IsModelValid(hash) then
        Utils.Debug('speaker model invalid', candidate)
        return nil
    end

    return candidate, hash
end

local function releaseProp(entry)
    entry.propWanted = false

    if entry.prop and DoesEntityExist(entry.prop) then
        DeleteEntity(entry.prop)
    end

    entry.prop = nil
end

local function spawnProp(entry)
    if entry.prop or entry.propLoading then return end

    local model, hash = speakerModel(entry.location, entry.raw, entry.locationId)
    if not model then return end

    entry.propLoading = true

    CreateThread(function()
        local ok, loaded = pcall(lib.requestModel, hash, 15000)

        if not ok or not loaded or not HasModelLoaded(hash) then
            entry.propLoading = false
            Utils.Debug('speaker model request failed', model, entry.locationId)
            return
        end

        if not entry.propWanted or entry.removed then
            entry.propLoading = false
            SetModelAsNoLongerNeeded(hash)
            return
        end

        local coords = entry.coords
        local z = coords.z - 1.0

        local groundOk, groundZ = GetGroundZFor_3dCoord(coords.x, coords.y, coords.z + 1.0, false)
        if groundOk and finite(groundZ) and (coords.z - groundZ) < 3.5 and groundZ <= coords.z then
            z = groundZ
        end

        local object = CreateObjectNoOffset(hash, coords.x, coords.y, z, false, false, false)
        SetModelAsNoLongerNeeded(hash)
        entry.propLoading = false

        if not object or object == 0 or not DoesEntityExist(object) then return end

        if not entry.propWanted or entry.removed then
            DeleteEntity(object)
            return
        end

        SetEntityHeading(object, entry.heading)
        SetEntityCollision(object, true, true)
        FreezeEntityPosition(object, true)
        SetEntityInvincible(object, true)
        SetEntityAsMissionEntity(object, true, true)

        entry.prop = object
    end)
end

local function draw3dText(coords, text)
    local onScreen, screenX, screenY = World3dToScreen2d(coords.x, coords.y, coords.z)
    if not onScreen then return end

    SetTextScale(0.32, 0.32)
    SetTextFont(4)
    SetTextColour(255, 255, 255, 220)
    SetTextCentre(true)
    SetTextOutline()

    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(screenX, screenY)
end

local function drawRing(centre, radius, r, g, b, a)
    if radius <= 0.5 then return end

    local step = 360.0 / RING_SEGMENTS
    local prevX, prevY

    for i = 0, RING_SEGMENTS do
        local angle = mrad(i * step)
        local x = centre.x + mcos(angle) * radius
        local y = centre.y + msin(angle) * radius

        if prevX then
            DrawLine(prevX, prevY, centre.z, x, y, centre.z, r, g, b, a)
        end

        prevX, prevY = x, y
    end
end

local function drawDebug(entry)
    local coords = entry.coords
    local gain = Audio.Gain(entry.locationId)

    local red, green, blue = 60, 220, 130
    if gain <= 0.0 then red, green, blue = 235, 180, 60 end

    DrawMarker(28, coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        0.45, 0.45, 0.45, red, green, blue, 120, false, false, 2, false, nil, nil, false)

    drawRing(coords, entry.radius, 90, 140, 255, 90)

    local live = Audio.AudibleRadius(entry.locationId)
    if live > 0.0 and mabs(live - entry.radius) > 0.5 then
        drawRing(coords, live, 255, 120, 200, 90)
    end

    local distance = Audio.Distance(entry.locationId)

    draw3dText(vec3(coords.x, coords.y, coords.z + 1.1), ('%s  #%d'):format(entry.locationId, entry.index))
    draw3dText(vec3(coords.x, coords.y, coords.z + 0.9),
        ('r %.0fm  gain %.2f  d %s'):format(entry.radius, gain,
            distance and ('%.1fm'):format(distance) or '-'))
end

local function enterLocation(locationId)
    local count = (insideCount[locationId] or 0) + 1
    insideCount[locationId] = count

    if count == 1 then
        Audio.SetActive(locationId, true)
        Utils.Debug('sound point enter', locationId)
    end
end

local function exitLocation(locationId)
    local count = (insideCount[locationId] or 0) - 1
    if count < 0 then count = 0 end
    insideCount[locationId] = count

    if count == 0 then
        insideCount[locationId] = nil
        Audio.SetActive(locationId, false)
        Utils.Debug('sound point exit', locationId)
    end
end

local function registerPoint(locationId, location, index, raw, coords, distance, heading)
    local radius = Utils.Clamp(distance,
        (Config and Config.Audio and Config.Audio.minDistance) or 2.0,
        (Config and Config.Audio and Config.Audio.maxDistance) or 120.0)

    local entry = {
        locationId = locationId,
        location = location,
        index = index,
        raw = raw,
        coords = coords,
        radius = radius,
        heading = heading,
        inside = false,
        propWanted = false,
        propLoading = false,
        prop = nil,
        removed = false,
    }

    local ok, point = pcall(lib.points.new, {
        coords = coords,
        distance = radius + PRELOAD_MARGIN,

        onEnter = function()
            if entry.removed then return end
            entry.inside = true
            enterLocation(entry.locationId)
        end,

        onExit = function()
            if not entry.inside then return end
            entry.inside = false
            releaseProp(entry)
            exitLocation(entry.locationId)
        end,

        nearby = function(self)
            if entry.removed then return end

            local current = num(self and self.currentDistance, nil)
            if current == nil then
                current = #(GetEntityCoords(PlayerPedId()) - entry.coords)
            end

            if current <= PROP_DISTANCE then
                if not entry.propWanted then
                    entry.propWanted = true
                    spawnProp(entry)
                end
            elseif current > PROP_RELEASE and entry.propWanted then
                releaseProp(entry)
            end

            if Config and Config.Debug then drawDebug(entry) end
        end,
    })

    if not ok or type(point) ~= 'table' then
        if lib and lib.print and lib.print.error then
            lib.print.error(('could not register sound point %s#%d'):format(locationId, index))
        end
        return nil
    end

    entry.point = point
    return entry
end

function SoundPoints.Clear()
    for i = 1, #entries do
        local entry = entries[i]
        entry.removed = true

        releaseProp(entry)

        if entry.point and type(entry.point.remove) == 'function' then
            pcall(entry.point.remove, entry.point)
        end
    end

    entries = {}

    for locationId in pairs(insideCount) do
        Audio.SetActive(locationId, false)
    end

    insideCount = {}
end

function SoundPoints.Rebuild()
    if building then return end
    building = true

    SoundPoints.Clear()

    local map = Audio.EachLocation()

    local ids, count = {}, 0
    for id in pairs(map) do
        count = count + 1
        ids[count] = id
    end
    table.sort(ids)

    local registered = 0

    for i = 1, count do
        local locationId = ids[i]
        local location = map[locationId]
        local norm = Audio.SoundPoints(locationId)
        local heading = num(location.heading, 0.0)
        local rawPoints = type(location.soundPoints) == 'table' and location.soundPoints or nil

        for index = 1, norm.count do
            if registered >= MAX_POINTS then break end

            local normalizedPoint = norm.points[index]
            local raw = rawPoints and rawPoints[index] or nil

            local entry = registerPoint(locationId, location, index, raw,
                normalizedPoint.coords, normalizedPoint.distance, heading)

            if entry then
                registered = registered + 1
                entries[registered] = entry
            end
        end

        if registered >= MAX_POINTS then break end
    end

    builtRevision = Audio.Revision()
    building = false

    Utils.Debug('sound points rebuilt', registered, 'across', count, 'locations')
end

function SoundPoints.Count()
    return #entries
end

function SoundPoints.Inside()
    local out = {}
    for locationId, count in pairs(insideCount) do out[locationId] = count end
    return out
end

function SoundPoints.Nearest()
    local total = #entries
    if total == 0 then return nil, 0, mhuge end

    local coords = GetEntityCoords(PlayerPedId())
    local bestId, bestIndex, bestDistance = nil, 0, mhuge

    for i = 1, total do
        local entry = entries[i]
        local distance = #(coords - entry.coords)
        if distance < bestDistance then
            bestId, bestIndex, bestDistance = entry.locationId, entry.index, distance
        end
    end

    return bestId, bestIndex, bestDistance
end

function SoundPoints.SetSpeakerModel(locationId, model)
    if type(locationId) ~= 'string' then return end

    if model == nil or model == false then
        if overrides[locationId] == nil then return end
        overrides[locationId] = nil
    else
        if type(model) ~= 'string' or #model == 0 or #model > 64 then return end
        if overrides[locationId] == model then return end
        overrides[locationId] = model
    end

    for i = 1, #entries do
        local entry = entries[i]
        if entry.locationId == locationId then
            releaseProp(entry)
            if entry.inside then
                entry.propWanted = true
                spawnProp(entry)
            end
        end
    end
end

CreateThread(function()
    Wait(1500)

    SoundPoints.Rebuild()

    while true do
        Wait(REVISION_INTERVAL)

        if not building and Audio.Revision() ~= builtRevision then
            local ok, err = pcall(SoundPoints.Rebuild)
            if not ok then
                building = false
                if lib and lib.print and lib.print.error then
                    lib.print.error(('sound point rebuild failed: %s'):format(tostring(err)))
                end
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    SoundPoints.Clear()
end)
