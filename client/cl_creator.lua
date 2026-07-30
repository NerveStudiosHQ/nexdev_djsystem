Creator = {}

local type, pairs, pcall, tostring, tonumber = type, pairs, pcall, tostring, tonumber
local mfloor, mabs, mhuge, mrad, msin, mcos = math.floor, math.abs, math.huge, math.rad, math.sin, math.cos
local sformat, slower, sfind, ssub, smatch = string.format, string.lower, string.find, string.sub, string.match
local tconcat, tsort = table.concat, table.sort

local MODEL_TIMEOUT   = 12000
local GHOST_ALPHA     = 180

local REACH_MIN       = 0.8
local REACH_MAX       = 14.0
local REACH_STEP      = 0.35
local HEIGHT_STEP     = 0.02
local HEIGHT_MIN      = -6.0
local HEIGHT_MAX      = 6.0
local ROTATE_STEP     = 1.5
local FAST_MULTIPLIER = 4.0
local INPUT_COOLDOWN  = 250

local KEY_CONFIRM     = { 191, 201, 18 }
local KEY_CANCEL      = { 194, 177, 202 }
local KEY_SCROLL_UP   = { 241, 15 }
local KEY_SCROLL_DOWN = { 242, 14 }
local KEY_RAISE       = 32
local KEY_LOWER       = 33
local KEY_ROT_LEFT    = 44
local KEY_ROT_RIGHT   = 38
local KEY_ADD         = 38
local KEY_REMOVE      = 178
local KEY_TYPE        = 37
local KEY_SNAP        = 47
local KEY_FAST        = 21

local ANCHOR_CONTROLS = {
    32, 33, 44, 38, 47,
    191, 201, 18,
    194, 177, 202,
    241, 242, 14, 15,
}

local SOUND_CONTROLS = {
    38, 178,
    191, 201, 18,
    194, 177, 202,
    241, 242, 14, 15,
}

local EFFECT_CONTROLS = {
    38, 178, 37,
    191, 201, 18,
    194, 177, 202,
}

local CTX_ROOT     = 'nexdev_djsystem_creator_root'
local CTX_LIST     = 'nexdev_djsystem_creator_list'
local CTX_EDIT     = 'nexdev_djsystem_creator_edit'
local CTX_MODEL    = 'nexdev_djsystem_creator_model'
local CTX_PRESET   = 'nexdev_djsystem_creator_preset'
local CTX_TYPE     = 'nexdev_djsystem_creator_type'

local FALLOFF_OPTIONS = {
    { value = 'linear',      label = 'Linear — even and predictable' },
    { value = 'quadratic',   label = 'Quadratic — tight, club-like' },
    { value = 'exponential', label = 'Exponential — long soft tail, good outdoors' },
}

local MODE_OPTIONS = {
    { value = 'open',       label = 'Open — anyone may DJ here' },
    { value = 'job',        label = 'Job — only the listed jobs' },
    { value = 'gang',       label = 'Gang — only the listed gangs' },
    { value = 'identifier', label = 'Identifier — only the listed players' },
    { value = 'ace',        label = 'ACE — only holders of the principal below' },
    { value = 'any',        label = 'Any — pass any one of the rules above' },
    { value = 'mixed',      label = 'Mixed — the same as any, kept for older configs' },
}

local TIER_OPTIONS = {
    { value = 'open',  label = 'Anyone in range' },
    { value = 'dj',    label = 'Whoever passes the access mode' },
    { value = 'admin', label = 'Administrators only' },
}

local EFFECT_TYPE_OPTIONS = {
    { value = 'light', label = 'Light — moving wash beam',   icon = 'lightbulb' },
    { value = 'laser', label = 'Laser — thin sweeping beam', icon = 'bolt' },
    { value = 'smoke', label = 'Smoke — ground haze',        icon = 'smog' },
    { value = 'spark', label = 'Sparks — overhead burst',    icon = 'wand-sparkles' },
    { value = 'any',   label = 'Any — renders every subsystem', icon = 'asterisk' },
}

local EFFECT_TYPE_COLOR = {
    light = { 255, 196, 92 },
    laser = { 0, 236, 176 },
    smoke = { 208, 214, 232 },
    spark = { 255, 128, 200 },
    any   = { 150, 170, 255 },
}

local active = false
local sessionToken = 0
local draft = nil
local dirty = false

local ghost = nil
local ghostModel = nil

local hintText = nil
local hintShown = false

local markerInstance = nil
local markerUsable = true

local pendingFinish = nil
local inputBlockedUntil = 0

-- lib.cancelProgress() raises 'No progress bar is active' when nothing is running, and it
-- resolves to a cross-resource export ref, so the error prints instead of reaching our pcall.
-- A progress bar that ran its full duration while we were awaiting the server has already
-- finished, so every cancel site has to ask before it cancels.
local function cancelProgress()
    if type(lib) ~= 'table' or type(lib.cancelProgress) ~= 'function' then return end

    if type(lib.progressActive) == 'function' then
        local ok, isActive = pcall(lib.progressActive)
        if not ok or not isActive then return end
    end

    pcall(lib.cancelProgress)
end

local function finite(value)
    return type(value) == 'number' and value == value and value ~= mhuge and value ~= -mhuge
end

local function num(value, fallback)
    if finite(value) then return value end
    local coerced = tonumber(value)
    if finite(coerced) then return coerced end
    return fallback
end

local function clamp(value, lo, hi)
    value = num(value, lo)
    if value < lo then return lo end
    if value > hi then return hi end
    return value
end

local function round(value, decimals)
    return Utils.Round(value, decimals or 2)
end

local function tr(key, fallback, ...)
    if type(DJ) == 'table' and type(DJ.Locale) == 'function' then
        local ok, text = pcall(DJ.Locale, key, fallback, ...)
        if ok and type(text) == 'string' and #text > 0 then return text end
    end
    if lib and type(lib.locale) == 'function' then
        local ok, text = pcall(lib.locale, key, ...)
        if ok and type(text) == 'string' and #text > 0 and text ~= key then return text end
    end
    if select('#', ...) > 0 then
        local ok, formatted = pcall(sformat, fallback, ...)
        if ok then return formatted end
    end
    return fallback
end

local function notify(kind, key, fallback, ...)
    if type(DJ) == 'table' and type(DJ.Notify) == 'function' then
        pcall(DJ.Notify, kind, key, fallback, ...)
        return
    end
    local message = tr(key, fallback, ...)
    if lib and type(lib.notify) == 'function' then
        pcall(lib.notify, { title = tr('resource.name', 'DJ system'), description = message, type = kind })
    end
end

local function securityCap(key, fallback)
    local value = num(Config and Config.Security and Config.Security[key], fallback)
    if value < 1 then return fallback end
    return mfloor(value)
end

local function audioNumber(key, fallback)
    return num(Config and Config.Audio and Config.Audio[key], fallback)
end

local function playerPed()
    local ped = (cache and cache.ped) or PlayerPedId()
    if not ped or ped == 0 or not DoesEntityExist(ped) then
        ped = PlayerPedId()
        if not ped or ped == 0 or not DoesEntityExist(ped) then return nil end
    end
    return ped
end

local function plainVec(value)
    if value == nil then return nil end

    local kind = type(value)
    if kind == 'vector3' or kind == 'vector4' then
        return { x = value.x + 0.0, y = value.y + 0.0, z = value.z + 0.0 }
    end
    if kind ~= 'table' then return nil end

    local x = num(value.x, nil) or num(value[1], nil)
    local y = num(value.y, nil) or num(value[2], nil)
    local z = num(value.z, nil) or num(value[3], nil)
    if x and y and z then return { x = x, y = y, z = z } end

    return nil
end

local function request(name, payload, fallback)
    if type(DJ) == 'table' and type(DJ.Request) == 'function' then
        local ok, result = pcall(DJ.Request, name, payload, fallback)
        if ok then return result end
        return fallback
    end

    local ok, result = pcall(lib.callback.await, name, false, payload)
    if not ok then return fallback end
    return result
end

local function likelyPermitted()
    if type(DJ) ~= 'table' or type(DJ.permissionsById) ~= 'table' then return true end

    local seen = false
    for _, permissions in pairs(DJ.permissionsById) do
        if type(permissions) == 'table' then
            seen = true
            if permissions.isAdmin == true then return true end
        end
    end

    return not seen
end

local function alive(token)
    return active and token == sessionToken
end

local function destroyGhost()
    if ghost then
        if DoesEntityExist(ghost) then
            SetEntityAsMissionEntity(ghost, true, true)
            DeleteEntity(ghost)
        end
        ghost = nil
    end

    if ghostModel then
        SetModelAsNoLongerNeeded(ghostModel)
        ghostModel = nil
    end
end

local function loadModel(name)
    if type(name) ~= 'string' or #name == 0 or #name > 64 then return nil end

    local hash = joaat(name)
    if not IsModelInCdimage(hash) or not IsModelValid(hash) then
        Utils.Debug('creator: unknown prop model', name)
        return nil
    end

    if HasModelLoaded(hash) then return hash end

    pcall(lib.requestModel, hash, MODEL_TIMEOUT)
    if not HasModelLoaded(hash) then
        Utils.Debug('creator: prop model failed to load', name)
        return nil
    end

    return hash
end

local function spawnGhost(model, x, y, z, heading)
    destroyGhost()

    local hash = loadModel(model)
    if not hash then return false end

    local object = CreateObject(hash, x, y, z, false, false, false)
    if not object or object == 0 or not DoesEntityExist(object) then
        SetModelAsNoLongerNeeded(hash)
        return false
    end

    ghost, ghostModel = object, hash

    SetEntityAlpha(object, GHOST_ALPHA, false)
    SetEntityCollision(object, false, false)
    SetEntityInvincible(object, true)
    SetEntityCanBeDamaged(object, false)
    FreezeEntityPosition(object, true)
    SetEntityHeading(object, heading or 0.0)

    return true
end

local function moveGhost(x, y, z, heading)
    if not ghost or not DoesEntityExist(ghost) then return end
    SetEntityCoordsNoOffset(ghost, x, y, z, false, false, false)
    SetEntityHeading(ghost, heading)
end

local function showHint(text)
    if text == hintText and hintShown then return end
    hintText = text

    if lib and type(lib.showTextUI) == 'function' then
        pcall(lib.showTextUI, text, {
            position = 'left-center',
            icon = 'compact-disc',
            iconColor = (Config and Config.UI and Config.UI.accent) or '#7c5cff',
        })
        hintShown = true
    end
end

local function hideHint()
    hintText = nil
    if not hintShown then return end
    hintShown = false
    if lib and type(lib.hideTextUI) == 'function' then
        pcall(lib.hideTextUI)
    end
end

local function drawAnchorMarker(x, y, z)
    local mz = z - 0.98

    if markerUsable and lib and lib.marker and type(lib.marker.new) == 'function' then
        if not markerInstance then
            local ok, created = pcall(lib.marker.new, {
                type = 1,
                coords = vec3(x, y, mz),
                width = 1.4,
                height = 0.32,
                color = { r = 124, g = 92, b = 255, a = 140 },
                rotate = false,
                faceCamera = false,
                bobUpAndDown = false,
            })

            if ok and type(created) == 'table' and type(created.draw) == 'function' then
                markerInstance = created
            else
                markerUsable = false
            end
        end

        if markerInstance then
            markerInstance.coords = vec3(x, y, mz)
            local ok = pcall(markerInstance.draw, markerInstance)
            if ok then return end
            markerUsable = false
            markerInstance = nil
        end
    end

    DrawMarker(1, x, y, mz, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        1.4, 1.4, 0.32, 124, 92, 255, 140, false, false, 2, false, nil, nil, false)
end

local function drawText3d(x, y, z, text)
    local onScreen, sx, sy = World3dToScreen2d(x, y, z)
    if not onScreen then return end

    SetTextScale(0.32, 0.32)
    SetTextFont(4)
    SetTextColour(255, 255, 255, 215)
    SetTextCentre(true)
    SetTextDropshadow(0, 0, 0, 0, 190)
    SetTextEdge(1, 0, 0, 0, 190)
    SetTextEntry('STRING')
    AddTextComponentSubstringPlayerName(text)
    DrawText(sx, sy)
end

local function drawSoundPoint(point, index, highlight)
    local coords = point.coords
    local distance = num(point.distance, 30.0)
    local r, g, b = 92, 200, 255
    if highlight then r, g, b = 255, 220, 120 end

    DrawMarker(1, coords.x, coords.y, coords.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        distance * 2.0, distance * 2.0, 0.22, r, g, b, highlight and 34 or 20,
        false, false, 2, false, nil, nil, false)

    DrawMarker(28, coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        0.28, 0.28, 0.28, r, g, b, 190, false, false, 2, false, nil, nil, false)

    drawText3d(coords.x, coords.y, coords.z + 0.55,
        sformat('%d  ·  %.0f m', index, distance))
end

local function drawEffectPoint(point, index, highlight)
    local color = EFFECT_TYPE_COLOR[point.type] or EFFECT_TYPE_COLOR.light
    local r, g, b = color[1], color[2], color[3]
    local alpha = highlight and 235 or 170

    DrawMarker(28, point.x, point.y, point.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        0.30, 0.30, 0.30, r, g, b, alpha, false, false, 2, false, nil, nil, false)

    local yaw = mrad(num(point.heading, 0.0))
    local dx = -msin(yaw) * 1.6
    local dy = mcos(yaw) * 1.6
    DrawLine(point.x, point.y, point.z, point.x + dx, point.y + dy, point.z - 0.45, r, g, b, 220)

    drawText3d(point.x, point.y, point.z + 0.55, sformat('%d  ·  %s', index, point.type))
end

local function disableControls(list)
    for i = 1, #list do
        DisableControlAction(0, list[i], true)
    end
end

local function anyJustPressed(list)
    for i = 1, #list do
        if IsDisabledControlJustPressed(0, list[i]) then return true end
    end
    return false
end

local function inputReady()
    return GetGameTimer() >= inputBlockedUntil
end

local function blockInput()
    inputBlockedUntil = GetGameTimer() + INPUT_COOLDOWN
end

local function awaitChoice(id, title, options)
    local resolver = promise.new()
    local done = false

    local function finish(value)
        if done then return end
        done = true
        if pendingFinish == finish then pendingFinish = nil end
        blockInput()
        resolver:resolve(value)
    end

    local built = {}
    for i = 1, #options do
        local option = options[i]
        local value = option.value
        built[i] = {
            title = option.title,
            description = option.description,
            icon = option.icon,
            iconColor = option.iconColor,
            disabled = option.disabled == true,
            metadata = option.metadata,
            onSelect = function()
                finish(value)
            end,
        }
    end

    pendingFinish = finish

    local registered = pcall(lib.registerContext, {
        id = id,
        title = title,
        options = built,
        onExit = function()
            finish(nil)
        end,
    })

    if not registered then
        finish(nil)
        return nil
    end

    local shown = pcall(lib.showContext, id)
    if not shown then
        finish(nil)
        return nil
    end

    return Citizen.Await(resolver)
end

local function defaultBoothModel()
    local models = Config and Config.BoothModels
    if type(models) == 'table' and type(models[1]) == 'table' and type(models[1].model) == 'string' then
        return models[1].model
    end
    return 'ex_prop_ex_dj_01'
end

local function defaultActions()
    return { control = 'dj', queue = 'dj', effects = 'dj', soundboard = 'dj', playlists = 'dj' }
end

local function newDraft(id, label, coords, heading)
    return {
        id = id,
        label = label,
        coords = { x = coords.x, y = coords.y, z = coords.z },
        heading = heading % 360.0,
        booth = {
            model = defaultBoothModel(),
            offset = { x = 0.0, y = 0.0, z = 0.0 },
            heading = 0.0,
            spawn = true,
        },
        soundPoints = {},
        audio = {
            falloff = (Config and Config.Audio and Config.Audio.defaultFalloff) or 'linear',
            distance = audioNumber('defaultDistance', 30.0),
            volume = audioNumber('defaultVolume', 0.5),
            maxVolume = 1.0,
            vehicleMuffle = audioNumber('vehicleMuffle', 0.4),
            indoorBoost = audioNumber('interiorBoost', 1.15),
        },
        permissions = {
            mode = 'open',
            jobs = {},
            gangs = {},
            identifiers = {},
            ace = 'nexdev_djsystem.' .. id,
            actions = defaultActions(),
        },
        effects = Utils.DeepClone((Config and Config.EffectDefaults) or {}),
        effectPoints = {},
        soundboard = true,
        blip = { enabled = true, sprite = 136, color = 27, scale = 0.7 },
        persistent = true,
    }
end

local function draftFromLocation(location)
    local coords = plainVec(location.coords)
    if not coords then return nil end

    local built = newDraft(location.id, type(location.label) == 'string' and location.label or location.id,
        coords, num(location.heading, 0.0))

    local booth = type(location.booth) == 'table' and location.booth or nil
    if booth then
        if type(booth.model) == 'string' and #booth.model > 0 then built.booth.model = booth.model end
        built.booth.offset = plainVec(booth.offset) or built.booth.offset
        built.booth.heading = num(booth.heading, 0.0)
        built.booth.spawn = booth.spawn ~= false
    end

    if type(location.soundPoints) == 'table' then
        local out, count = {}, 0
        for i = 1, #location.soundPoints do
            local entry = location.soundPoints[i]
            if type(entry) == 'table' then
                local point = plainVec(entry.coords) or plainVec(entry)
                if point then
                    count = count + 1
                    out[count] = { coords = point, distance = num(entry.distance, built.audio.distance) }
                end
            end
        end
        built.soundPoints = out
    end

    if type(location.audio) == 'table' then
        local audio = location.audio
        built.audio.falloff = Validation.FALLOFFS[audio.falloff] and audio.falloff or built.audio.falloff
        built.audio.distance = num(audio.distance, built.audio.distance)
        built.audio.volume = num(audio.volume, built.audio.volume)
        built.audio.maxVolume = num(audio.maxVolume, built.audio.maxVolume)
        built.audio.vehicleMuffle = num(audio.vehicleMuffle, built.audio.vehicleMuffle)
        built.audio.indoorBoost = num(audio.indoorBoost, built.audio.indoorBoost)
    end

    local access = type(location.access) == 'table' and location.access or nil
    if access then
        if Validation.PERMISSION_MODES[access.mode] then built.permissions.mode = access.mode end
        local actions = type(access.actions) == 'table' and access.actions or nil
        if actions then
            for key in pairs(built.permissions.actions) do
                local tier = actions[key]
                if Validation.PERMISSION_TIERS[tier] then built.permissions.actions[key] = tier end
            end
        end
    end

    local effectsOk, effects = Validation.effects(location.effects)
    if effectsOk then built.effects = effects end

    if type(location.effectPoints) == 'table' then
        local out, count = {}, 0
        for i = 1, #location.effectPoints do
            local entry = location.effectPoints[i]
            if type(entry) == 'table' then
                local x, y, z = num(entry.x, nil), num(entry.y, nil), num(entry.z, nil)
                if x and y and z then
                    local kind = entry.type
                    if not Validation.EFFECT_POINT_TYPES[kind] then kind = 'light' end
                    count = count + 1
                    out[count] = { x = x, y = y, z = z, heading = num(entry.heading, 0.0), type = kind }
                end
            end
        end
        built.effectPoints = out
    end

    built.soundboard = location.soundboard ~= false

    if type(location.blip) == 'table' then
        built.blip.enabled = location.blip.enabled ~= false
        built.blip.sprite = mfloor(clamp(num(location.blip.sprite, 136), 1, 826))
        built.blip.color = mfloor(clamp(num(location.blip.color, 27), 0, 85))
        built.blip.scale = clamp(num(location.blip.scale, 0.7), 0.1, 2.0)
    end

    built.persistent = true

    return built
end

local function placeAnchor(token, options)
    local model = options.model
    local heading = num(options.heading, 0.0) % 360.0
    local start = options.coords

    local reach = 2.6
    local height = 0.0
    local snap = true

    local ped = playerPed()
    if not ped then return nil end

    if start then
        spawnGhost(model, start.x, start.y, start.z, heading)
    else
        local coords = GetEntityCoords(ped)
        spawnGhost(model, coords.x, coords.y, coords.z, heading)
    end

    local resultCoords, resultHeading = nil, nil
    blockInput()

    while alive(token) do
        ped = playerPed()
        if not ped or IsEntityDead(ped) then break end

        disableControls(ANCHOR_CONTROLS)

        local camCoords = GetGameplayCamCoord()
        local camRot = GetGameplayCamRot(2)
        local pitch = mrad(camRot.x)
        local yaw = mrad(camRot.z)
        local cp = mabs(mcos(pitch))

        local tx = camCoords.x + (-msin(yaw) * cp) * reach
        local ty = camCoords.y + (mcos(yaw) * cp) * reach
        local tz = camCoords.z + msin(pitch) * reach

        if snap then
            local found, groundZ = GetGroundZFor_3dCoord(tx, ty, tz + 1.5, false)
            if found then tz = groundZ end
        end

        tz = tz + height

        moveGhost(tx, ty, tz, heading)
        drawAnchorMarker(tx, ty, tz)

        local fast = IsControlPressed(0, KEY_FAST) and FAST_MULTIPLIER or 1.0

        if IsDisabledControlPressed(0, KEY_RAISE) then
            height = clamp(height + HEIGHT_STEP * fast, HEIGHT_MIN, HEIGHT_MAX)
        elseif IsDisabledControlPressed(0, KEY_LOWER) then
            height = clamp(height - HEIGHT_STEP * fast, HEIGHT_MIN, HEIGHT_MAX)
        end

        if IsDisabledControlPressed(0, KEY_ROT_LEFT) then
            heading = (heading - ROTATE_STEP * fast) % 360.0
        elseif IsDisabledControlPressed(0, KEY_ROT_RIGHT) then
            heading = (heading + ROTATE_STEP * fast) % 360.0
        end

        if anyJustPressed(KEY_SCROLL_UP) then
            reach = clamp(reach + REACH_STEP * fast, REACH_MIN, REACH_MAX)
        elseif anyJustPressed(KEY_SCROLL_DOWN) then
            reach = clamp(reach - REACH_STEP * fast, REACH_MIN, REACH_MAX)
        end

        if IsDisabledControlJustPressed(0, KEY_SNAP) then
            snap = not snap
            height = 0.0
        end

        showHint(sformat(
            '%s  |  [W/S] height %.2f m  |  [Q/E] heading %.0f°  |  [Scroll] reach %.1f m  |  [G] ground snap %s  |  [Enter] confirm  |  [Backspace] cancel',
            options.title or tr('creator.place_booth', 'Place the booth'),
            height, heading, reach, snap and 'on' or 'off'))

        if inputReady() then
            if anyJustPressed(KEY_CONFIRM) then
                resultCoords = { x = tx, y = ty, z = tz }
                resultHeading = heading
                break
            end
            if anyJustPressed(KEY_CANCEL) then
                break
            end
        end

        Wait(0)
    end

    hideHint()
    destroyGhost()
    markerInstance = nil

    if not alive(token) then return nil end
    if not resultCoords then return nil end

    return resultCoords, resultHeading
end

local function chooseBoothModel(token, current, spawnProp, coords, heading)
    local models = (Config and Config.BoothModels) or {}
    local selected = current
    local wantsProp = spawnProp ~= false

    if wantsProp then
        spawnGhost(selected, coords.x, coords.y, coords.z, heading)
    end

    while alive(token) do
        local options = {}
        local count = 0

        count = count + 1
        options[count] = {
            value = '__confirm__',
            title = tr('creator.confirm_placement', 'Confirm placement'),
            description = wantsProp
                and sformat('Use %s', selected)
                or 'No prop is spawned at this location',
            icon = 'check',
        }

        count = count + 1
        options[count] = {
            value = '__none__',
            title = 'No prop',
            description = 'The MLO already has a booth — keep the interaction, spawn nothing',
            icon = 'ban',
        }

        for i = 1, #models do
            local entry = models[i]
            if type(entry) == 'table' and type(entry.model) == 'string' then
                count = count + 1
                options[count] = {
                    value = entry.model,
                    title = type(entry.label) == 'string' and entry.label or entry.model,
                    description = entry.model,
                    icon = (wantsProp and entry.model == selected) and 'circle-check' or 'cube',
                    metadata = (wantsProp and entry.model == selected) and { { label = 'Selected', value = 'yes' } } or nil,
                }
            end
        end

        local answer = awaitChoice(CTX_MODEL, tr('creator.choose_model', 'Booth prop'), options)
        if not alive(token) then break end

        if answer == nil then
            destroyGhost()
            return nil
        end

        if answer == '__confirm__' then
            destroyGhost()
            return selected, wantsProp
        end

        if answer == '__none__' then
            wantsProp = false
            destroyGhost()
            notify('inform', 'creator.preview_off', 'Preview is off.')
        else
            wantsProp = true
            selected = answer
            if not spawnGhost(selected, coords.x, coords.y, coords.z, heading) then
                notify('error', 'creator.model_failed', 'That prop could not be streamed in.')
            end
        end
    end

    destroyGhost()
    return nil
end

local function nearestIndex(list, coords, reader)
    local best, bestIndex = mhuge, 0
    for i = 1, #list do
        local point = reader(list[i])
        local dx = point.x - coords.x
        local dy = point.y - coords.y
        local dz = point.z - coords.z
        local squared = dx * dx + dy * dy + dz * dz
        if squared < best then
            best, bestIndex = squared, i
        end
    end
    return bestIndex
end

local function soundPointCoords(entry) return entry.coords end
local function effectPointCoords(entry) return entry end

local function placeSoundPoints(token, existing, defaultDistance)
    local points = Utils.DeepClone(existing) or {}
    local maxPoints = securityCap('maxSoundPoints', 12)
    local minDistance = audioNumber('minDistance', 2.0)
    local maxDistance = audioNumber('maxDistance', 120.0)
    local confirmed = false

    blockInput()

    while alive(token) do
        local ped = playerPed()
        if not ped or IsEntityDead(ped) then break end

        disableControls(SOUND_CONTROLS)

        local coords = GetEntityCoords(ped)
        local nearest = nearestIndex(points, coords, soundPointCoords)

        for i = 1, #points do
            drawSoundPoint(points[i], i, i == nearest)
        end

        showHint(sformat(
            '%s  |  [E] add (%d/%d)  |  [Del] remove nearest  |  [Scroll] radius  |  [Enter] done  |  [Backspace] cancel',
            tr('creator.add_sound_point', 'Add a sound point here'), #points, maxPoints))

        if inputReady() then
            if IsDisabledControlJustPressed(0, KEY_ADD) then
                if #points >= maxPoints then
                    notify('error', 'error.sound_point_limit',
                        'A location can have at most %s sound points.', maxPoints)
                else
                    points[#points + 1] = {
                        coords = { x = coords.x, y = coords.y, z = coords.z },
                        distance = clamp(defaultDistance, minDistance, maxDistance),
                    }
                    notify('success', 'creator.sound_point_added', 'Sound point %s added.', #points)
                end
            elseif IsDisabledControlJustPressed(0, KEY_REMOVE) then
                if nearest > 0 then
                    table.remove(points, nearest)
                    notify('inform', 'creator.sound_point_removed', 'Sound point removed.')
                end
            elseif anyJustPressed(KEY_SCROLL_UP) then
                if nearest > 0 then
                    local entry = points[nearest]
                    entry.distance = clamp(entry.distance + 1.0, minDistance, maxDistance)
                end
            elseif anyJustPressed(KEY_SCROLL_DOWN) then
                if nearest > 0 then
                    local entry = points[nearest]
                    entry.distance = clamp(entry.distance - 1.0, minDistance, maxDistance)
                end
            elseif anyJustPressed(KEY_CONFIRM) then
                confirmed = true
                break
            elseif anyJustPressed(KEY_CANCEL) then
                break
            end
        end

        Wait(0)
    end

    hideHint()

    if not alive(token) or not confirmed then return nil end
    return points
end

local function chooseEffectType(token, current)
    local options = {}
    for i = 1, #EFFECT_TYPE_OPTIONS do
        local entry = EFFECT_TYPE_OPTIONS[i]
        options[i] = {
            value = entry.value,
            title = entry.label,
            icon = entry.value == current and 'circle-check' or entry.icon,
        }
    end

    local answer = awaitChoice(CTX_TYPE, tr('creator.effect_point_type', 'Emitter type'), options)
    if not alive(token) then return nil end
    if type(answer) ~= 'string' then return nil end
    return answer
end

local function placeEffectPoints(token, existing)
    local points = Utils.DeepClone(existing) or {}
    local maxPoints = securityCap('maxEffectPoints', 24)
    local activeType = 'light'
    local confirmed = false

    blockInput()

    while alive(token) do
        local ped = playerPed()
        if not ped or IsEntityDead(ped) then break end

        disableControls(EFFECT_CONTROLS)

        local coords = GetEntityCoords(ped)
        local nearest = nearestIndex(points, coords, effectPointCoords)

        for i = 1, #points do
            drawEffectPoint(points[i], i, i == nearest)
        end

        showHint(sformat(
            '%s  |  [E] add %s (%d/%d)  |  [Del] remove nearest  |  [Tab] type  |  [Enter] done  |  [Backspace] cancel',
            tr('creator.add_effect_point', 'Add an effect emitter here'),
            activeType, #points, maxPoints))

        if inputReady() then
            if IsDisabledControlJustPressed(0, KEY_ADD) then
                if #points >= maxPoints then
                    notify('error', 'error.effect_point_limit',
                        'A location can have at most %s effect emitters.', maxPoints)
                else
                    points[#points + 1] = {
                        x = coords.x,
                        y = coords.y,
                        z = coords.z,
                        heading = GetEntityHeading(ped) % 360.0,
                        type = activeType,
                    }
                    notify('success', 'creator.effect_point_added', 'Effect emitter %s added.', #points)
                end
            elseif IsDisabledControlJustPressed(0, KEY_REMOVE) then
                if nearest > 0 then
                    table.remove(points, nearest)
                    notify('inform', 'creator.effect_point_removed', 'Effect emitter removed.')
                end
            elseif IsDisabledControlJustPressed(0, KEY_TYPE) then
                hideHint()
                local chosen = chooseEffectType(token, activeType)
                if not alive(token) then break end
                if chosen then activeType = chosen end
            elseif anyJustPressed(KEY_CONFIRM) then
                confirmed = true
                break
            elseif anyJustPressed(KEY_CANCEL) then
                break
            end
        end

        Wait(0)
    end

    hideHint()

    if not alive(token) or not confirmed then return nil end
    return points
end

local function inputDialog(heading, rows)
    local ok, values = pcall(lib.inputDialog, heading, rows, { allowCancel = true })
    blockInput()
    if not ok then return nil end
    if type(values) ~= 'table' then return nil end
    return values
end

local function askIdentity()
    local values = inputDialog(tr('creator.new_location', 'Create a new location'), {
        {
            type = 'input',
            label = tr('creator.set_id', 'Location id'),
            description = tr('creator.set_id_desc',
                'Lowercase letters, numbers, dashes and underscores. Three to forty eight characters.'),
            required = true,
            min = 3,
            max = 48,
        },
        {
            type = 'input',
            label = tr('creator.set_label', 'Display name'),
            description = tr('creator.set_label_desc',
                'Shown on the blip, in the panel and in notifications.'),
            required = true,
            min = 1,
            max = 64,
        },
    })

    if not values then return nil end

    local rawId = type(values[1]) == 'string' and Utils.TrimString(slower(values[1])) or ''
    local idOk, id = Validation.locationId(rawId)
    if not idOk then
        notify('error', 'creator.id_invalid', 'That id is not valid.')
        return nil
    end

    if type(DJ) == 'table' and type(DJ.GetLocation) == 'function' and DJ.GetLocation(id) then
        notify('error', 'creator.id_taken', 'That id is already in use.')
        return nil
    end

    local labelOk, label = Validation.text(values[2], 64)
    if not labelOk or #label == 0 then label = id end

    return id, label
end

local function askLabel(current)
    local values = inputDialog(tr('creator.set_label', 'Display name'), {
        {
            type = 'input',
            label = tr('creator.set_label', 'Display name'),
            description = tr('creator.set_label_desc',
                'Shown on the blip, in the panel and in notifications.'),
            required = true,
            min = 1,
            max = 64,
            default = current,
        },
    })

    if not values then return nil end

    local ok, label = Validation.text(values[1], 64)
    if not ok or #label == 0 then return nil end
    return label
end

local function selectOptions(list)
    local out = {}
    for i = 1, #list do
        out[i] = { value = list[i].value, label = list[i].label }
    end
    return out
end

local function safeLabel(value, fallback)
    local ok, label = Validation.text(value, 64)
    if ok and #label > 0 then return label end
    return fallback
end

local function askAudio(audio)
    local minDistance = mfloor(audioNumber('minDistance', 2.0))
    local maxDistance = mfloor(audioNumber('maxDistance', 120.0))
    if maxDistance <= minDistance then maxDistance = minDistance + 1 end

    local options = selectOptions(FALLOFF_OPTIONS)

    local values = inputDialog(tr('creator.audio_settings', 'Audio'), {
        {
            type = 'select',
            label = tr('creator.falloff', 'Falloff curve'),
            description = 'How quickly the music fades as a listener walks away.',
            required = true,
            options = options,
            default = audio.falloff,
        },
        {
            type = 'slider',
            label = tr('creator.distance', 'Audible range in metres'),
            min = minDistance,
            max = maxDistance,
            step = 1,
            default = mfloor(clamp(audio.distance, minDistance, maxDistance)),
        },
        {
            type = 'slider',
            label = tr('creator.volume', 'Starting volume'),
            description = 'Percent. The volume a session starts at before a DJ touches it.',
            min = 0,
            max = 100,
            step = 1,
            default = mfloor(clamp(audio.volume * 100, 0, 100)),
        },
        {
            type = 'slider',
            label = 'Maximum volume a DJ may set',
            description = 'Percent. Caps the master fader for this booth.',
            min = 10,
            max = 100,
            step = 1,
            default = mfloor(clamp(audio.maxVolume * 100, 10, 100)),
        },
        {
            type = 'slider',
            label = 'Volume inside a closed vehicle',
            description = 'Percent of the normal gain.',
            min = 0,
            max = 100,
            step = 1,
            default = mfloor(clamp(audio.vehicleMuffle * 100, 0, 100)),
        },
        {
            type = 'slider',
            label = 'Indoor boost',
            description = 'Percent. Applied when the listener shares an interior with the booth.',
            min = 50,
            max = 200,
            step = 5,
            default = mfloor(clamp(audio.indoorBoost * 100, 50, 200)),
        },
    })

    if not values then return nil end

    local falloff = values[1]
    if not Validation.FALLOFFS[falloff] then falloff = audio.falloff end

    return {
        falloff = falloff,
        distance = clamp(num(values[2], audio.distance), minDistance, maxDistance),
        volume = clamp(num(values[3], audio.volume * 100) / 100, 0.0, 1.0),
        maxVolume = clamp(num(values[4], audio.maxVolume * 100) / 100, 0.1, 1.0),
        vehicleMuffle = clamp(num(values[5], audio.vehicleMuffle * 100) / 100, 0.0, 1.0),
        indoorBoost = clamp(num(values[6], audio.indoorBoost * 100) / 100, 0.5, 2.0),
    }
end

local function parseGradeMap(text, maxEntries)
    local out, count = {}, 0
    if type(text) ~= 'string' or #text == 0 then return out end

    local flattened = (text:gsub('[\r\n;]', ','))
    local parts = Utils.SplitString(flattened, ',', 64)

    for i = 1, #parts do
        if count >= maxEntries then break end

        local entry = Utils.TrimString(parts[i])
        if #entry > 0 then
            local name, grade = entry, 0
            local colon = sfind(entry, ':', 1, true)
            if colon then
                name = Utils.TrimString(ssub(entry, 1, colon - 1))
                grade = num(Utils.TrimString(ssub(entry, colon + 1)), 0)
            end

            name = slower(name)
            if #name > 0 and #name <= 32 and smatch(name, '^[a-z0-9_%-]+$') then
                out[name] = mfloor(clamp(grade, 0, 100))
                count = count + 1
            end
        end
    end

    return out
end

local function formatGradeMap(map)
    if type(map) ~= 'table' then return '' end

    local parts, count = {}, 0
    for name, grade in pairs(map) do
        count = count + 1
        local level = num(grade, 0)
        parts[count] = level > 0 and sformat('%s:%d', name, mfloor(level)) or tostring(name)
    end

    tsort(parts)
    return tconcat(parts, ', ')
end

local function parseIdentifiers(text, maxEntries)
    if type(text) ~= 'string' or #text == 0 then return {} end

    local flattened = (text:gsub('[\r\n;]', ','))
    local parts = Utils.SplitString(flattened, ',', 128)
    local candidates, count = {}, 0

    for i = 1, #parts do
        if count >= maxEntries then break end

        local entry = slower(Utils.TrimString(parts[i]))
        if #entry >= 3 and #entry <= 64 and smatch(entry, '^[a-z0-9:._%-]+$') then
            count = count + 1
            candidates[count] = entry
        end
    end

    local ok, clean = Validation.identifierList(candidates, maxEntries)
    if not ok then return {} end
    return clean
end

local function askPermissions(permissions, soundboardEnabled)
    local actions = permissions.actions or defaultActions()
    local tierOptions = selectOptions(TIER_OPTIONS)

    local values = inputDialog(tr('creator.permissions', 'Permissions'), {
        {
            type = 'select',
            label = tr('creator.permission_mode', 'Access mode'),
            required = true,
            options = selectOptions(MODE_OPTIONS),
            default = permissions.mode,
        },
        {
            type = 'input',
            label = tr('creator.permission_jobs', 'Allowed jobs'),
            description = 'Comma separated, optional minimum grade after a colon: police:2, ambulance. Server-side lists are never sent to clients, so this starts blank when editing.',
            max = 512,
            default = formatGradeMap(permissions.jobs),
        },
        {
            type = 'input',
            label = tr('creator.permission_gangs', 'Allowed gangs'),
            description = 'Same format as jobs, e.g. ballas:2, vagos. QBCore and Qbox only. Server-side lists are never sent to clients, so this starts blank when editing.',
            max = 512,
            default = formatGradeMap(permissions.gangs),
        },
        {
            type = 'input',
            label = tr('creator.permission_ace', 'ACE principal'),
            description = 'Grant it with: add_ace group.admin <principal> allow',
            max = 64,
            default = permissions.ace,
        },
        {
            type = 'textarea',
            label = 'Allowed identifiers',
            description = 'One per line, e.g. license:abc123. Only used by the identifier and any modes.',
            max = 4096,
            autosize = true,
            default = tconcat(permissions.identifiers or {}, '\n'),
        },
        {
            type = 'select',
            label = 'Who may control playback',
            required = true,
            options = tierOptions,
            default = actions.control,
        },
        {
            type = 'select',
            label = 'Who may manage the queue',
            required = true,
            options = tierOptions,
            default = actions.queue,
        },
        {
            type = 'select',
            label = 'Who may change the lighting rig',
            required = true,
            options = tierOptions,
            default = actions.effects,
        },
        {
            type = 'select',
            label = 'Who may use the soundboard',
            required = true,
            options = tierOptions,
            default = actions.soundboard,
        },
        {
            type = 'select',
            label = 'Who may use playlists',
            required = true,
            options = tierOptions,
            default = actions.playlists,
        },
        {
            type = 'checkbox',
            label = 'Enable the soundboard at this location',
            checked = soundboardEnabled ~= false,
        },
    })

    if not values then return nil end

    local mode = values[1]
    if not Validation.PERMISSION_MODES[mode] then mode = permissions.mode end

    local aceOk, ace = Validation.text(values[4], 64)
    if not aceOk or #ace == 0 then ace = permissions.ace end

    local function tier(value, fallback)
        if Validation.PERMISSION_TIERS[value] then return value end
        return fallback
    end

    return {
        mode = mode,
        jobs = parseGradeMap(values[2], 32),
        gangs = parseGradeMap(values[3], 32),
        ace = ace,
        identifiers = parseIdentifiers(values[5], 64),
        actions = {
            control = tier(values[6], actions.control),
            queue = tier(values[7], actions.queue),
            effects = tier(values[8], actions.effects),
            soundboard = tier(values[9], actions.soundboard),
            playlists = tier(values[10], actions.playlists),
        },
    }, values[11] == true
end

local function askBlip(blip)
    local values = inputDialog(tr('creator.blip_settings', 'Map blip'), {
        {
            type = 'checkbox',
            label = tr('creator.blip_enabled', 'Show a blip'),
            checked = blip.enabled ~= false,
        },
        {
            type = 'number',
            label = tr('creator.blip_sprite', 'Blip sprite id'),
            description = 'See the FiveM blip reference. 136 is a music note.',
            min = 1,
            max = 826,
            default = mfloor(clamp(blip.sprite, 1, 826)),
        },
        {
            type = 'number',
            label = tr('creator.blip_color', 'Blip colour id'),
            min = 0,
            max = 85,
            default = mfloor(clamp(blip.color, 0, 85)),
        },
        {
            type = 'slider',
            label = 'Blip scale',
            description = 'Percent of the default size.',
            min = 10,
            max = 200,
            step = 5,
            default = mfloor(clamp(blip.scale * 100, 10, 200)),
        },
    })

    if not values then return nil end

    return {
        enabled = values[1] == true,
        sprite = mfloor(clamp(num(values[2], blip.sprite), 1, 826)),
        color = mfloor(clamp(num(values[3], blip.color), 0, 85)),
        scale = clamp(num(values[4], blip.scale * 100) / 100, 0.1, 2.0),
    }
end

local function askEffectsPreset(token, current)
    local presets = (Config and Config.EffectPresets) or {}
    local options, count = {}, 0

    count = count + 1
    options[count] = {
        value = '__keep__',
        title = 'Keep the current rig',
        description = 'Leave the lighting exactly as it is.',
        icon = 'rotate-left',
    }

    for i = 1, #presets do
        local preset = presets[i]
        if type(preset) == 'table' and type(preset.key) == 'string' then
            count = count + 1
            options[count] = {
                value = preset.key,
                title = type(preset.label) == 'string' and preset.label or preset.key,
                description = type(preset.description) == 'string' and preset.description or nil,
                icon = 'wand-magic-sparkles',
            }
        end
    end

    local answer = awaitChoice(CTX_PRESET, tr('creator.effects_preset', 'Lighting preset'), options)
    if not alive(token) then return nil end
    if type(answer) ~= 'string' or answer == '__keep__' then return nil end

    local preset = Config and type(Config.GetEffectPreset) == 'function' and Config.GetEffectPreset(answer) or nil
    if type(preset) ~= 'table' or type(preset.effects) ~= 'table' then return nil end

    local ok, effects = Validation.effects(preset.effects)
    if not ok then return nil end

    notify('success', 'notify.effects_preset_applied', 'Applied the %s preset.', preset.label or answer)
    return effects
end

local function countEffectTypes(points)
    local counts = {}
    for i = 1, #points do
        local kind = points[i].type or 'light'
        counts[kind] = (counts[kind] or 0) + 1
    end

    local parts, n = {}, 0
    for kind, amount in pairs(counts) do
        n = n + 1
        parts[n] = sformat('%d %s', amount, kind)
    end
    tsort(parts)

    if n == 0 then return 'none' end
    return tconcat(parts, ', ')
end

local function summaryText(location)
    local label = safeLabel(location.label, location.id)
    local permissions = location.permissions or {}
    local audio = location.audio or {}
    local blip = location.blip or {}

    local access = permissions.mode or 'open'
    local jobs = formatGradeMap(permissions.jobs)
    if #jobs > 0 then access = access .. ' — ' .. jobs end

    local gangs = formatGradeMap(permissions.gangs)
    if #gangs > 0 then access = access .. ' — ' .. gangs end

    local identifiers = permissions.identifiers or {}
    if #identifiers > 0 then
        access = access .. sformat(' — %d identifier(s)', #identifiers)
    end

    local lines = {
        sformat('**%s**  (`%s`)', label, location.id),
        '',
        sformat('Anchor: %.2f, %.2f, %.2f  ·  heading %.0f°',
            location.coords.x, location.coords.y, location.coords.z, num(location.heading, 0.0)),
        sformat('Booth prop: %s',
            location.booth.spawn == false and 'none (MLO booth)' or location.booth.model),
        sformat('Sound points: %d', #(location.soundPoints or {})),
        sformat('Effect emitters: %d (%s)', #(location.effectPoints or {}),
            countEffectTypes(location.effectPoints or {})),
        sformat('Audio: %s falloff  ·  %.0f m  ·  starts at %d%%  ·  ceiling %d%%',
            audio.falloff or 'linear', num(audio.distance, 30.0),
            mfloor(num(audio.volume, 0.5) * 100 + 0.5), mfloor(num(audio.maxVolume, 1.0) * 100 + 0.5)),
        sformat('Access: %s', access),
        sformat('Soundboard: %s', location.soundboard ~= false and 'enabled' or 'disabled'),
        sformat('Lighting: %s', location.effects and location.effects.enabled and 'on' or 'off'),
        sformat('Blip: %s', blip.enabled ~= false
            and sformat('sprite %d, colour %d', mfloor(num(blip.sprite, 136)), mfloor(num(blip.color, 27)))
            or 'hidden'),
    }

    return tconcat(lines, '  \n')
end

local function saveDraft(token)
    if not alive(token) or type(draft) ~= 'table' then return false end

    local ok, normalized = Validation.location(draft)
    if not ok then
        notify('error', 'error.invalid_location',
            'That location could not be saved. Check the id, label and coordinates.')
        Utils.Debug('creator: local validation refused the draft:', tostring(normalized))
        return false
    end

    normalized.persistent = true

    local answer = nil
    local alertOk, alertResult = pcall(lib.alertDialog, {
        header = tr('creator.save', 'Save location'),
        content = summaryText(normalized),
        centered = true,
        cancel = true,
        size = 'md',
        labels = {
            confirm = tr('creator.save', 'Save location'),
            cancel = tr('creator.cancel', 'Cancel'),
        },
    })
    blockInput()

    if alertOk then answer = alertResult end
    if answer ~= 'confirm' then return false end
    if not alive(token) then return false end

    local payload = Validation.SerializeLocation(normalized)

    CreateThread(function()
        pcall(lib.progressCircle, {
            duration = 4000,
            position = 'bottom',
            label = tr('creator.save', 'Save location'),
            useWhileDead = false,
            canCancel = false,
            disable = { move = false, car = false, combat = true, mouse = false },
        })
    end)

    local response = request('nexdev_djsystem:sv:locationSave', { location = payload }, false)

    cancelProgress()

    if type(response) ~= 'table' or type(response.id) ~= 'string' then
        return false
    end

    dirty = false
    notify('success', 'creator.saved', 'Location %s saved.', normalized.label)

    if type(DJ) == 'table' and type(DJ.Refresh) == 'function' then
        pcall(DJ.Refresh)
    end

    return true
end

local function buildEditOptions(isNew)
    local audio = draft.audio
    local permissions = draft.permissions
    local jobs = formatGradeMap(permissions.jobs)

    return {
        {
            value = 'save',
            title = tr('creator.save', 'Save location'),
            description = dirty and 'There are unsaved changes.' or 'Write this location to the database.',
            icon = 'floppy-disk',
        },
        {
            value = 'label',
            title = tr('creator.set_label', 'Display name'),
            description = draft.label,
            icon = 'tag',
        },
        {
            value = 'anchor',
            title = tr('creator.place_booth', 'Place the booth'),
            description = sformat('%.1f, %.1f, %.1f  ·  heading %.0f°',
                draft.coords.x, draft.coords.y, draft.coords.z, draft.heading),
            icon = 'location-dot',
        },
        {
            value = 'model',
            title = tr('creator.choose_model', 'Booth prop'),
            description = draft.booth.spawn == false and 'No prop is spawned' or draft.booth.model,
            icon = 'cube',
        },
        {
            value = 'sound',
            title = 'Sound points',
            description = sformat('%d placed  ·  audible range %.0f m', #draft.soundPoints, audio.distance),
            icon = 'volume-high',
        },
        {
            value = 'effects',
            title = 'Effect emitters',
            description = sformat('%d placed  ·  %s', #draft.effectPoints, countEffectTypes(draft.effectPoints)),
            icon = 'lightbulb',
        },
        {
            value = 'audio',
            title = tr('creator.audio_settings', 'Audio'),
            description = sformat('%s  ·  %.0f m  ·  starts at %d%%',
                audio.falloff, audio.distance, mfloor(audio.volume * 100 + 0.5)),
            icon = 'sliders',
        },
        {
            value = 'permissions',
            title = tr('creator.permissions', 'Permissions'),
            description = #jobs > 0 and sformat('%s — %s', permissions.mode, jobs) or permissions.mode,
            icon = 'user-shield',
        },
        {
            value = 'preset',
            title = tr('creator.effects_preset', 'Lighting preset'),
            description = draft.effects and draft.effects.enabled and 'Rig is on' or 'Rig is off',
            icon = 'wand-magic-sparkles',
        },
        {
            value = 'blip',
            title = tr('creator.blip_settings', 'Map blip'),
            description = draft.blip.enabled and sformat('sprite %d, colour %d', draft.blip.sprite, draft.blip.color)
                or 'hidden',
            icon = 'map-pin',
        },
        {
            value = 'exit',
            title = isNew and tr('creator.cancel', 'Cancel') or tr('creator.exit', 'Exit the creator'),
            description = dirty and 'Unsaved changes will be lost.' or nil,
            icon = 'xmark',
        },
    }
end

local function confirmDiscard()
    if not dirty then return true end

    local ok, answer = pcall(lib.alertDialog, {
        header = tr('creator.exit', 'Exit the creator'),
        content = 'There are unsaved changes to this location. Leave without saving?',
        centered = true,
        cancel = true,
        labels = { confirm = 'Discard', cancel = 'Keep editing' },
    })
    blockInput()

    return ok and answer == 'confirm'
end

local function runEditor(token, isNew)
    while alive(token) do
        local answer = awaitChoice(CTX_EDIT,
            sformat('%s — %s', tr('creator.title', 'DJ location creator'), draft.label),
            buildEditOptions(isNew))

        if not alive(token) then return false end

        if answer == nil or answer == 'exit' then
            if confirmDiscard() then return false end
        elseif answer == 'save' then
            if saveDraft(token) then return true end
        elseif answer == 'label' then
            local label = askLabel(draft.label)
            if label then
                draft.label = label
                dirty = true
            end
        elseif answer == 'anchor' then
            local coords, heading = placeAnchor(token, {
                model = draft.booth.spawn ~= false and draft.booth.model or nil,
                coords = draft.coords,
                heading = draft.heading,
                title = tr('creator.place_booth_desc', 'Move to where the booth should stand, then confirm.'),
            })
            if coords then
                draft.coords = coords
                draft.heading = heading % 360.0
                dirty = true
            end
        elseif answer == 'model' then
            local model, spawn = chooseBoothModel(token, draft.booth.model, draft.booth.spawn,
                draft.coords, draft.heading)
            if model then
                draft.booth.model = model
                draft.booth.spawn = spawn ~= false
                dirty = true
            end
        elseif answer == 'sound' then
            local points = placeSoundPoints(token, draft.soundPoints, draft.audio.distance)
            if points then
                draft.soundPoints = points
                dirty = true
            end
        elseif answer == 'effects' then
            local points = placeEffectPoints(token, draft.effectPoints)
            if points then
                draft.effectPoints = points
                dirty = true
            end
        elseif answer == 'audio' then
            local audio = askAudio(draft.audio)
            if audio then
                draft.audio = audio
                dirty = true
            end
        elseif answer == 'permissions' then
            local permissions, soundboard = askPermissions(draft.permissions, draft.soundboard)
            if permissions then
                draft.permissions = permissions
                draft.soundboard = soundboard == true
                dirty = true
            end
        elseif answer == 'preset' then
            local effects = askEffectsPreset(token, draft.effects)
            if effects then
                draft.effects = effects
                dirty = true
            end
        elseif answer == 'blip' then
            local blip = askBlip(draft.blip)
            if blip then
                draft.blip = blip
                dirty = true
            end
        end
    end

    return false
end

function Creator.Close()
    sessionToken = sessionToken + 1
    active = false
    draft = nil
    dirty = false

    if pendingFinish then
        local finish = pendingFinish
        pendingFinish = nil
        pcall(finish, nil)
    end

    if lib then
        if type(lib.hideContext) == 'function' then pcall(lib.hideContext, false) end
        if type(lib.closeInputDialog) == 'function' then pcall(lib.closeInputDialog) end
        if type(lib.closeAlertDialog) == 'function' then pcall(lib.closeAlertDialog) end
        cancelProgress()
    end

    hideHint()
    destroyGhost()
    markerInstance = nil
end

function Creator.IsActive()
    return active
end

local function beginSession()
    if active then
        notify('inform', 'creator.already_open', 'The location creator is already open.')
        return nil
    end

    if not likelyPermitted() then
        notify('error', 'permission.creator_only',
            'You need the DJ creator permission to do that.')
        return nil
    end

    if type(DJ) == 'table' and type(DJ.IsOpen) == 'function' then
        local ok, open = pcall(DJ.IsOpen)
        if ok and open and type(DJ.Close) == 'function' then
            pcall(DJ.Close, 'creator')
        end
    end

    sessionToken = sessionToken + 1
    active = true
    dirty = false
    draft = nil

    return sessionToken
end

local function endSession(token)
    if token ~= sessionToken then return end
    active = false
    draft = nil
    dirty = false
    hideHint()
    destroyGhost()
    markerInstance = nil
end

function Creator.Create()
    CreateThread(function()
        local token = beginSession()
        if not token then return end

        local id, label = askIdentity()
        if not id or not alive(token) then return endSession(token) end

        local ped = playerPed()
        if not ped then return endSession(token) end

        local start = GetEntityCoords(ped)
        local coords, heading = placeAnchor(token, {
            model = defaultBoothModel(),
            coords = { x = start.x, y = start.y, z = start.z },
            heading = GetEntityHeading(ped),
            title = tr('creator.place_booth_desc', 'Move to where the booth should stand, then confirm.'),
        })
        if not coords or not alive(token) then return endSession(token) end

        draft = newDraft(id, label, coords, heading)
        dirty = true

        local model, spawn = chooseBoothModel(token, draft.booth.model, true, draft.coords, draft.heading)
        if not alive(token) then return endSession(token) end
        if model then
            draft.booth.model = model
            draft.booth.spawn = spawn ~= false
        end

        local soundPoints = placeSoundPoints(token, draft.soundPoints, draft.audio.distance)
        if not alive(token) then return endSession(token) end
        if soundPoints then draft.soundPoints = soundPoints end

        local effectPoints = placeEffectPoints(token, draft.effectPoints)
        if not alive(token) then return endSession(token) end
        if effectPoints then draft.effectPoints = effectPoints end

        local audio = askAudio(draft.audio)
        if not alive(token) then return endSession(token) end
        if audio then draft.audio = audio end

        local permissions, soundboard = askPermissions(draft.permissions, draft.soundboard)
        if not alive(token) then return endSession(token) end
        if permissions then
            draft.permissions = permissions
            draft.soundboard = soundboard == true
        end

        local effects = askEffectsPreset(token, draft.effects)
        if not alive(token) then return endSession(token) end
        if effects then draft.effects = effects end

        local blip = askBlip(draft.blip)
        if not alive(token) then return endSession(token) end
        if blip then draft.blip = blip end

        if not saveDraft(token) then
            if alive(token) then runEditor(token, true) end
        end

        endSession(token)
    end)
end

function Creator.Edit(locationId)
    if type(locationId) ~= 'string' then return end

    CreateThread(function()
        local location = type(DJ) == 'table' and type(DJ.GetLocation) == 'function'
            and DJ.GetLocation(locationId) or nil

        if type(location) ~= 'table' then
            notify('error', 'error.location_missing', 'That location does not exist.')
            return
        end

        local token = beginSession()
        if not token then return end

        local built = draftFromLocation(location)
        if not built then
            notify('error', 'error.invalid_location',
                'That location could not be saved. Check the id, label and coordinates.')
            return endSession(token)
        end

        draft = built
        dirty = false

        if location.persistent ~= true then
            notify('inform', 'creator.config_override',
                'This booth comes from config/locations.lua. Saving stores a database copy that overrides it.')
        end

        runEditor(token, false)
        endSession(token)
    end)
end

function Creator.Delete(locationId)
    if type(locationId) ~= 'string' then return end

    CreateThread(function()
        local location = type(DJ) == 'table' and type(DJ.GetLocation) == 'function'
            and DJ.GetLocation(locationId) or nil

        if type(location) ~= 'table' then
            notify('error', 'error.location_missing', 'That location does not exist.')
            return
        end

        if location.persistent ~= true then
            notify('error', 'creator.config_not_deletable',
                'That booth comes from config/locations.lua and cannot be deleted in game.')
            return
        end

        if not likelyPermitted() then
            notify('error', 'permission.admin_only', 'That action is restricted to administrators.')
            return
        end

        local label = safeLabel(location.label, locationId)

        local ok, answer = pcall(lib.alertDialog, {
            header = tr('creator.delete', 'Delete location'),
            content = tr('creator.delete_confirm', 'Delete %s permanently? This cannot be undone.',
                label),
            centered = true,
            cancel = true,
            labels = {
                confirm = tr('creator.delete', 'Delete location'),
                cancel = tr('creator.cancel', 'Cancel'),
            },
        })

        if not ok or answer ~= 'confirm' then return end

        CreateThread(function()
            pcall(lib.progressCircle, {
                duration = 3000,
                position = 'bottom',
                label = tr('creator.delete', 'Delete location'),
                useWhileDead = false,
                canCancel = false,
                disable = { move = false, car = false, combat = true, mouse = false },
            })
        end)

        local response = request('nexdev_djsystem:sv:locationDelete', { locationId = locationId }, false)

        cancelProgress()

        if response ~= true then return end

        notify('success', 'creator.deleted', 'Location %s deleted.', label)

        if type(DJ) == 'table' and type(DJ.Refresh) == 'function' then
            pcall(DJ.Refresh)
        end
    end)
end

local function locationOptions(persistentOnly)
    local locations = (type(DJ) == 'table' and DJ.locations) or {}
    local options, count = {}, 0

    for i = 1, #locations do
        local location = locations[i]
        if type(location) == 'table' and type(location.id) == 'string' then
            local include = not persistentOnly or location.persistent == true
            if include then
                local distance = nil
                if type(DJ.DistanceTo) == 'function' then
                    local ok, value = pcall(DJ.DistanceTo, location.id)
                    if ok and type(value) == 'number' then distance = value end
                end

                count = count + 1
                options[count] = {
                    value = location.id,
                    title = type(location.label) == 'string' and location.label or location.id,
                    description = distance
                        and sformat('%s  ·  %s', location.id,
                            tr('menu.distance_away', '%s metres away', mfloor(distance + 0.5)))
                        or location.id,
                    icon = location.persistent == true and 'database' or 'file-lines',
                    metadata = {
                        { label = 'Source', value = location.persistent == true and 'database' or 'config' },
                        { label = 'Sound points', value = tostring(#(location.soundPoints or {})) },
                        { label = 'Emitters', value = tostring(#(location.effectPoints or {})) },
                    },
                }
            end
        end
    end

    return options, count
end

function Creator.PickEdit()
    CreateThread(function()
        local options, count = locationOptions(false)
        if count == 0 then
            notify('inform', 'menu.no_locations', 'No DJ locations are configured.')
            return
        end

        local answer = awaitChoice(CTX_LIST, tr('creator.edit_location', 'Edit an existing location'), options)
        if type(answer) == 'string' then Creator.Edit(answer) end
    end)
end

function Creator.PickDelete()
    CreateThread(function()
        local options, count = locationOptions(true)
        if count == 0 then
            notify('inform', 'creator.no_deletable', 'There are no database locations to delete.')
            return
        end

        local answer = awaitChoice(CTX_LIST, tr('creator.delete', 'Delete location'), options)
        if type(answer) == 'string' then Creator.Delete(answer) end
    end)
end

function Creator.Menu()
    CreateThread(function()
        local answer = awaitChoice(CTX_ROOT, tr('creator.title', 'DJ location creator'), {
            {
                value = 'create',
                title = tr('creator.new_location', 'Create a new location'),
                icon = 'plus',
            },
            {
                value = 'edit',
                title = tr('creator.edit_location', 'Edit an existing location'),
                icon = 'pen',
            },
            {
                value = 'delete',
                title = tr('creator.delete', 'Delete location'),
                icon = 'trash',
            },
        })

        if answer == 'create' then
            Creator.Create()
        elseif answer == 'edit' then
            Creator.PickEdit()
        elseif answer == 'delete' then
            Creator.PickDelete()
        end
    end)
end

local function argument(args)
    if type(args) ~= 'table' then return nil end
    local value = args[1]
    if type(value) ~= 'string' then return nil end
    local ok, id = Validation.locationId(slower(Utils.TrimString(value)))
    if not ok then return nil end
    return id
end

RegisterCommand('djcreate', function()
    Creator.Create()
end, false)

RegisterCommand('djedit', function(_, args)
    local id = argument(args)
    if id then
        Creator.Edit(id)
    else
        Creator.PickEdit()
    end
end, false)

RegisterCommand('djdelete', function(_, args)
    local id = argument(args)
    if id then
        Creator.Delete(id)
    else
        Creator.PickDelete()
    end
end, false)

RegisterCommand('djcreator', function()
    Creator.Menu()
end, false)

TriggerEvent('chat:addSuggestion', '/djcreate', tr('creator.new_location', 'Create a new location'))
TriggerEvent('chat:addSuggestion', '/djedit', tr('creator.edit_location', 'Edit an existing location'), {
    { name = 'id', help = tr('command.arg_location', 'Location id') },
})
TriggerEvent('chat:addSuggestion', '/djdelete', tr('creator.delete', 'Delete location'), {
    { name = 'id', help = tr('command.arg_location', 'Location id') },
})
TriggerEvent('chat:addSuggestion', '/djcreator', tr('creator.title', 'DJ location creator'))

CreateThread(function()
    while true do
        Wait(500)

        if active then
            local ped = playerPed()
            if not ped or IsEntityDead(ped) or IsPedFatallyInjured(ped) then
                Creator.Close()
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    Creator.Close()
end)
