Framework = Framework or {}

local PROBE_ORDER = {
    { name = 'qbx', resource = 'qbx_core' },
    { name = 'ox',  resource = 'ox_core' },
    { name = 'esx', resource = 'es_extended' },
    { name = 'qb',  resource = 'qb-core' },
}

local RESOURCE_FOR_NAME = {
    esx = 'es_extended',
    qb = 'qb-core',
    qbx = 'qbx_core',
    ox = 'ox_core',
    standalone = false,
}

local function resourceAvailable(resource)
    if type(resource) ~= 'string' or #resource == 0 then return false end
    local ok, state = pcall(GetResourceState, resource)
    if not ok or type(state) ~= 'string' then return false end
    return state == 'started' or state == 'starting'
end

local function detect()
    local configured = Config and Config.Framework

    if type(configured) == 'string' then
        configured = configured:lower()

        if configured ~= 'auto' and RESOURCE_FOR_NAME[configured] ~= nil then
            local resource = RESOURCE_FOR_NAME[configured]

            if resource == false then
                return 'standalone', nil
            end

            if not resourceAvailable(resource) then
                local message = ("Config.Framework is forced to '%s' but resource '%s' is not running — falling back to standalone.")
                    :format(configured, resource)
                if lib and lib.print and lib.print.warn then
                    lib.print.warn(message)
                else
                    print('[nexdev_djsystem] ' .. message)
                end
                return 'standalone', nil
            end

            return configured, resource
        end
    end

    for i = 1, #PROBE_ORDER do
        local entry = PROBE_ORDER[i]
        if resourceAvailable(entry.resource) then
            return entry.name, entry.resource
        end
    end

    return 'standalone', nil
end

Framework.name, Framework.resource = detect()

function Framework.Refresh()
    Framework.name, Framework.resource = detect()
    return Framework.name, Framework.resource
end

function Framework.Is(name)
    return Framework.name == name
end

function Framework.IsStandalone()
    return Framework.name == 'standalone'
end
