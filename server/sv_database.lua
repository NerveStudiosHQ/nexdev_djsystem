DB = {}

local type, tonumber, tostring, pcall = type, tonumber, tostring, pcall
local mfloor = math.floor

local LOG_RETENTION_DAYS = 30
local LOG_BUFFER_MAX = 200
local MAX_JSON_BYTES = 262144
local READY_TIMEOUT = 60000
local CONNECT_PROBE_INTERVAL = 500

local TABLE_LOCATIONS = 'nexdev_djsystem_locations'
local TABLE_PLAYLISTS = 'nexdev_djsystem_playlists'
local TABLE_LOGS = 'nexdev_djsystem_logs'

local SCHEMA = {
    [[CREATE TABLE IF NOT EXISTS `nexdev_djsystem_locations` (
        `id` VARCHAR(48) NOT NULL PRIMARY KEY,
        `label` VARCHAR(64) NOT NULL,
        `data` LONGTEXT NOT NULL,
        `created_by` VARCHAR(64) DEFAULT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `nexdev_djsystem_playlists` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
        `owner` VARCHAR(64) NOT NULL,
        `owner_name` VARCHAR(64) NOT NULL DEFAULT '',
        `location_id` VARCHAR(48) DEFAULT NULL,
        `name` VARCHAR(64) NOT NULL,
        `tracks` LONGTEXT NOT NULL,
        `shared` TINYINT(1) NOT NULL DEFAULT 0,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        INDEX `idx_owner` (`owner`),
        INDEX `idx_loc` (`location_id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `nexdev_djsystem_logs` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
        `identifier` VARCHAR(64) NOT NULL,
        `name` VARCHAR(64) NOT NULL DEFAULT '',
        `location_id` VARCHAR(48) DEFAULT NULL,
        `action` VARCHAR(32) NOT NULL,
        `detail` TEXT,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        INDEX `idx_ident` (`identifier`),
        INDEX `idx_created` (`created_at`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
}

DB.Ready = false

local schemaEnsured = false
local prunedOnce = false
local readyCallbacks = {}
local logBuffer = {}
local logBufferCount = 0

local function printError(message)
    if lib and lib.print and lib.print.error then
        lib.print.error(message)
    else
        print('[nexdev_djsystem] [error] ' .. message)
    end
end

local function printWarn(message)
    if lib and lib.print and lib.print.warn then
        lib.print.warn(message)
    else
        print('[nexdev_djsystem] [warn] ' .. message)
    end
end

local function reportSqlError(context, err)
    printError(('database %s failed: %s'):format(tostring(context), tostring(err)))
end

local function rawCall(kind, sql, params, context)
    local root = MySQL
    if type(root) ~= 'table' then
        printError('oxmysql is not loaded — MySQL global is missing')
        return nil
    end

    local branch = root[kind]
    local fn = type(branch) == 'table' and branch.await or nil
    if type(fn) ~= 'function' then
        printError(('oxmysql does not expose MySQL.%s.await'):format(tostring(kind)))
        return nil
    end

    local ok, result = pcall(fn, sql, params or {})
    if not ok then
        reportSqlError(context, result)
        return nil
    end

    return result
end

local function call(kind, sql, params, context)
    if not DB.Ready then return nil end
    return rawCall(kind, sql, params, context)
end

local function securityCap(key, fallback)
    local security = Config and Config.Security
    local value = security and security[key]
    value = tonumber(value)
    if not value or value ~= value or value < 1 then return fallback end
    return mfloor(value)
end

local function markReady()
    if DB.Ready then return end
    DB.Ready = true

    local queued = readyCallbacks
    readyCallbacks = {}

    for i = 1, #queued do
        local cb = queued[i]
        CreateThread(function() pcall(cb) end)
    end
end

function DB.Available()
    return DB.Ready == true
end

function DB.Await(timeoutMs)
    if DB.Ready then return true end

    local limit = tonumber(timeoutMs)
    if not limit or limit ~= limit or limit <= 0 then limit = 30000 end

    local deadline = GetGameTimer() + limit
    while not DB.Ready and GetGameTimer() < deadline do
        Wait(25)
    end

    return DB.Ready
end

function DB.OnReady(cb)
    if type(cb) ~= 'function' then return end

    if DB.Ready then
        CreateThread(function() pcall(cb) end)
        return
    end

    readyCallbacks[#readyCallbacks + 1] = cb
end

function DB.EnsureSchema()
    if schemaEnsured then return true end

    for i = 1, #SCHEMA do
        local result = rawCall('query', SCHEMA[i], {}, 'schema statement ' .. i)
        if result == nil then
            printError('schema creation failed — locations and playlists will not persist')
            return false
        end
    end

    schemaEnsured = true
    return true
end

local function normaliseLocationRow(row)
    if type(row) ~= 'table' then return nil, 'not_a_row' end

    local idOk, id = Validation.locationId(row.id)
    if not idOk then return nil, 'bad_id' end

    local decoded = Utils.SafeJsonDecode(row.data, nil)
    if type(decoded) ~= 'table' then return nil, 'bad_json' end

    decoded.id = id

    local labelOk, label = Validation.text(row.label, 64)
    if labelOk and #label > 0 then decoded.label = label end

    decoded.persistent = true

    local ok, location = Validation.location(decoded)
    if not ok then return nil, tostring(location) end

    return location
end

function DB.LoadLocations()
    local out = {}
    if not DB.Ready then return out end

    local rows = call('query',
        'SELECT `id`, `label`, `data` FROM `' .. TABLE_LOCATIONS .. '` ORDER BY `id` ASC LIMIT 1000',
        {}, 'LoadLocations')

    if type(rows) ~= 'table' then return out end

    local maxLocations = securityCap('maxLocations', 100)
    local count = 0

    for i = 1, #rows do
        if count >= maxLocations then
            printWarn(('database holds more than Config.Security.maxLocations (%d) locations — the remainder were ignored')
                :format(maxLocations))
            break
        end

        local location, reason = normaliseLocationRow(rows[i])
        if location then
            count = count + 1
            out[count] = location
        else
            local id = type(rows[i]) == 'table' and tostring(rows[i].id) or '?'
            printWarn(('skipping corrupt location row "%s": %s'):format(id, tostring(reason)))
        end
    end

    return out
end

function DB.GetLocation(id)
    if not DB.Ready then return nil end

    local idOk, cleanId = Validation.locationId(id)
    if not idOk then return nil end

    local row = call('single',
        'SELECT `id`, `label`, `data` FROM `' .. TABLE_LOCATIONS .. '` WHERE `id` = ?',
        { cleanId }, 'GetLocation')

    if type(row) ~= 'table' then return nil end

    local location = normaliseLocationRow(row)
    return location
end

function DB.CountLocations()
    if not DB.Ready then return 0 end

    local value = call('scalar',
        'SELECT COUNT(*) FROM `' .. TABLE_LOCATIONS .. '`',
        {}, 'CountLocations')

    return mfloor(tonumber(value) or 0)
end

function DB.SaveLocation(id, label, data, createdBy)
    if not DB.Ready then return false, 'database_unavailable' end

    local idOk, cleanId = Validation.locationId(id)
    if not idOk then return false, 'bad_id' end
    if type(data) ~= 'table' then return false, 'bad_data' end

    local payload = Utils.DeepClone(data)
    if type(payload) ~= 'table' then return false, 'bad_data' end

    payload.id = cleanId

    local labelOk, cleanLabel = Validation.text(label, 64)
    if labelOk and #cleanLabel > 0 then payload.label = cleanLabel end
    payload.persistent = true

    local locationOk, location = Validation.location(payload)
    if not locationOk then return false, tostring(location) end

    local encoded = Utils.SafeJsonEncode(Validation.SerializeLocation(location), '')
    if #encoded == 0 then return false, 'encode_failed' end
    if #encoded > MAX_JSON_BYTES then return false, 'too_large' end

    local ownerOk, owner = Validation.text(createdBy, 64)
    if not ownerOk or #owner == 0 then owner = 'console' end

    local exists = call('scalar',
        'SELECT 1 FROM `' .. TABLE_LOCATIONS .. '` WHERE `id` = ?',
        { cleanId }, 'SaveLocation existence check')

    if not exists then
        local maxLocations = securityCap('maxLocations', 100)
        if DB.CountLocations() >= maxLocations then
            return false, 'location_limit'
        end
    end

    local affected = call('update',
        'INSERT INTO `' .. TABLE_LOCATIONS .. '` (`id`, `label`, `data`, `created_by`) VALUES (?, ?, ?, ?) '
        .. 'ON DUPLICATE KEY UPDATE `label` = ?, `data` = ?',
        { cleanId, location.label, encoded, owner, location.label, encoded },
        'SaveLocation upsert')

    if affected == nil then return false, 'query_failed' end

    return true
end

function DB.DeleteLocation(id)
    if not DB.Ready then return false end

    local idOk, cleanId = Validation.locationId(id)
    if not idOk then return false end

    local affected = call('update',
        'DELETE FROM `' .. TABLE_LOCATIONS .. '` WHERE `id` = ?',
        { cleanId }, 'DeleteLocation')

    return (tonumber(affected) or 0) > 0
end

local function cleanOwner(value)
    local ok, owner = Validation.text(value, 64)
    if not ok or #owner < 3 then return nil end
    return owner
end

local function cleanPlaylistId(value)
    local ok, id = Validation.integer(value, 1, 4294967295)
    if not ok then return nil end
    return id
end

local function decodePlaylistRow(row)
    if type(row) ~= 'table' then return nil end

    local id = cleanPlaylistId(row.id)
    if not id then return nil end

    local owner = type(row.owner) == 'string' and row.owner or ''
    if #owner == 0 then return nil end

    local tracks = Utils.SafeJsonDecode(row.tracks, nil)
    if type(tracks) ~= 'table' then tracks = {} end

    local nameOk, name = Validation.text(row.name, 64)
    if not nameOk then name = '' end

    local ownerNameOk, ownerName = Validation.text(row.owner_name, 64)
    if not ownerNameOk then ownerName = '' end

    local locationId
    local locationOk, cleanLocation = Validation.locationId(row.location_id)
    if locationOk then locationId = cleanLocation end

    return {
        id = id,
        owner = owner,
        owner_name = ownerName,
        location_id = locationId,
        name = name,
        tracks = tracks,
        shared = (tonumber(row.shared) or 0) ~= 0,
    }
end

local function encodeTracks(tracks)
    if type(tracks) ~= 'table' then return nil, 0 end

    local maxTracks = securityCap('maxPlaylistTracks', 100)
    local out, count = {}, 0

    for i = 1, maxTracks do
        local entry = tracks[i]
        if entry == nil then break end
        if type(entry) == 'table' then
            count = count + 1
            out[count] = entry
        end
    end

    local encoded = Utils.SafeJsonEncode(out, '')
    if #encoded == 0 or #encoded > MAX_JSON_BYTES then return nil, count end

    return encoded, count
end

function DB.GetPlaylists(identifier, locationId)
    local out = {}
    if not DB.Ready then return out end

    local owner = cleanOwner(identifier)
    if not owner then return out end

    local locationOk, cleanLocation = Validation.locationId(locationId)
    if not locationOk then cleanLocation = '' end

    local rows = call('query',
        'SELECT `id`, `owner`, `owner_name`, `location_id`, `name`, `tracks`, `shared` FROM `'
        .. TABLE_PLAYLISTS .. '` '
        .. 'WHERE `owner` = ? OR (`shared` = 1 AND (`location_id` = ? OR `location_id` IS NULL)) '
        .. 'ORDER BY `name` ASC LIMIT 500',
        { owner, cleanLocation }, 'GetPlaylists')

    if type(rows) ~= 'table' then return out end

    local count = 0
    for i = 1, #rows do
        local decoded = decodePlaylistRow(rows[i])
        if decoded then
            count = count + 1
            out[count] = decoded
        end
    end

    return out
end

function DB.GetPlaylist(id)
    if not DB.Ready then return nil end

    local cleanId = cleanPlaylistId(id)
    if not cleanId then return nil end

    local row = call('single',
        'SELECT `id`, `owner`, `owner_name`, `location_id`, `name`, `tracks`, `shared` FROM `'
        .. TABLE_PLAYLISTS .. '` WHERE `id` = ?',
        { cleanId }, 'GetPlaylist')

    if type(row) ~= 'table' then return nil end

    return decodePlaylistRow(row)
end

function DB.CountPlaylists(owner)
    if not DB.Ready then return 0 end

    local cleaned = cleanOwner(owner)
    if not cleaned then return 0 end

    local value = call('scalar',
        'SELECT COUNT(*) FROM `' .. TABLE_PLAYLISTS .. '` WHERE `owner` = ?',
        { cleaned }, 'CountPlaylists')

    return mfloor(tonumber(value) or 0)
end

function DB.SavePlaylist(owner, ownerName, locationId, name, tracks, shared)
    if not DB.Ready then return nil end

    local cleanedOwner = cleanOwner(owner)
    if not cleanedOwner then return nil end

    local nameOk, cleanName = Validation.text(name, 64)
    if not nameOk then return nil end
    cleanName = Utils.TrimString(cleanName)
    if #cleanName == 0 then return nil end

    local ownerNameOk, cleanOwnerName = Validation.text(ownerName, 64)
    if not ownerNameOk then cleanOwnerName = '' end

    local locationOk, cleanLocation = Validation.locationId(locationId)
    if not locationOk then return nil end

    local encoded, count = encodeTracks(tracks)
    if not encoded or count == 0 then return nil end

    local maxPlaylists = securityCap('maxPlaylists', 25)
    if DB.CountPlaylists(cleanedOwner) >= maxPlaylists then return nil end

    local insertId = call('insert',
        'INSERT INTO `' .. TABLE_PLAYLISTS
        .. '` (`owner`, `owner_name`, `location_id`, `name`, `tracks`, `shared`) VALUES (?, ?, ?, ?, ?, ?)',
        { cleanedOwner, cleanOwnerName, cleanLocation, cleanName, encoded, shared and 1 or 0 },
        'SavePlaylist')

    local id = tonumber(insertId)
    if not id or id < 1 then return nil end

    return mfloor(id)
end

function DB.UpdatePlaylist(id, owner, name, tracks, shared, locationId)
    if not DB.Ready then return false end

    local cleanId = cleanPlaylistId(id)
    if not cleanId then return false end

    local cleanedOwner = cleanOwner(owner)
    if not cleanedOwner then return false end

    local nameOk, cleanName = Validation.text(name, 64)
    if not nameOk then return false end
    cleanName = Utils.TrimString(cleanName)
    if #cleanName == 0 then return false end

    local cleanLocation
    if locationId ~= nil then
        local locationOk, cleaned = Validation.locationId(locationId)
        if not locationOk then return false end
        cleanLocation = cleaned
    end

    local encoded, count = encodeTracks(tracks)
    if not encoded or count == 0 then return false end

    local query, params

    if cleanLocation then
        query = 'UPDATE `' .. TABLE_PLAYLISTS
            .. '` SET `name` = ?, `tracks` = ?, `shared` = ?, `location_id` = ? WHERE `id` = ? AND `owner` = ?'
        params = { cleanName, encoded, shared and 1 or 0, cleanLocation, cleanId, cleanedOwner }
    else
        query = 'UPDATE `' .. TABLE_PLAYLISTS
            .. '` SET `name` = ?, `tracks` = ?, `shared` = ?, `location_id` = NULL WHERE `id` = ? AND `owner` = ?'
        params = { cleanName, encoded, shared and 1 or 0, cleanId, cleanedOwner }
    end

    local affected = call('update', query, params, 'UpdatePlaylist')

    if affected == nil then return false end

    if (tonumber(affected) or 0) > 0 then return true end

    local still = call('scalar',
        'SELECT 1 FROM `' .. TABLE_PLAYLISTS .. '` WHERE `id` = ? AND `owner` = ?',
        { cleanId, cleanedOwner }, 'UpdatePlaylist confirmation')

    return still ~= nil and still ~= false
end

function DB.RenamePlaylist(id, name, owner)
    if not DB.Ready then return false end

    local cleanId = cleanPlaylistId(id)
    if not cleanId then return false end

    local nameOk, cleanName = Validation.text(name, 64)
    if not nameOk then return false end
    cleanName = Utils.TrimString(cleanName)
    if #cleanName == 0 then return false end

    local cleanedOwner
    if owner ~= nil then
        cleanedOwner = cleanOwner(owner)
        if not cleanedOwner then return false end
    end

    local query, params, confirmQuery, confirmParams

    if cleanedOwner then
        query = 'UPDATE `' .. TABLE_PLAYLISTS .. '` SET `name` = ? WHERE `id` = ? AND `owner` = ?'
        params = { cleanName, cleanId, cleanedOwner }
        confirmQuery = 'SELECT 1 FROM `' .. TABLE_PLAYLISTS .. '` WHERE `id` = ? AND `owner` = ?'
        confirmParams = { cleanId, cleanedOwner }
    else
        query = 'UPDATE `' .. TABLE_PLAYLISTS .. '` SET `name` = ? WHERE `id` = ?'
        params = { cleanName, cleanId }
        confirmQuery = 'SELECT 1 FROM `' .. TABLE_PLAYLISTS .. '` WHERE `id` = ?'
        confirmParams = { cleanId }
    end

    local affected = call('update', query, params, 'RenamePlaylist')

    if affected == nil then return false end

    if (tonumber(affected) or 0) > 0 then return true end

    local still = call('scalar', confirmQuery, confirmParams, 'RenamePlaylist confirmation')

    return still ~= nil and still ~= false
end

function DB.DeletePlaylist(id, owner)
    if not DB.Ready then return false end

    local cleanId = cleanPlaylistId(id)
    if not cleanId then return false end

    local affected
    if owner == nil then
        affected = call('update',
            'DELETE FROM `' .. TABLE_PLAYLISTS .. '` WHERE `id` = ?',
            { cleanId }, 'DeletePlaylist')
    else
        local cleanedOwner = cleanOwner(owner)
        if not cleanedOwner then return false end
        affected = call('update',
            'DELETE FROM `' .. TABLE_PLAYLISTS .. '` WHERE `id` = ? AND `owner` = ?',
            { cleanId, cleanedOwner }, 'DeletePlaylist')
    end

    return (tonumber(affected) or 0) > 0
end

local LOG_SQL = 'INSERT INTO `' .. TABLE_LOGS
    .. '` (`identifier`, `name`, `location_id`, `action`, `detail`) VALUES (?, ?, ?, ?, ?)'

local function dispatchLog(params)
    local root = MySQL
    if type(root) ~= 'table' then return end

    local insert = root.insert
    local kind = type(insert)
    if kind ~= 'function' and kind ~= 'table' then return end

    pcall(insert, LOG_SQL, params)
end

local function flushLogBuffer()
    if logBufferCount == 0 then return end

    local buffered = logBuffer
    local total = logBufferCount
    logBuffer = {}
    logBufferCount = 0

    for i = 1, total do
        dispatchLog(buffered[i])
    end
end

function DB.Log(identifier, name, locationId, action, detail)
    local actionOk, cleanAction = Validation.text(action, 32)
    if not actionOk or #cleanAction == 0 then return end

    local identifierOk, cleanIdentifier = Validation.text(identifier, 64)
    if not identifierOk or #cleanIdentifier == 0 then cleanIdentifier = 'unknown' end

    local nameOk, cleanName = Validation.text(name, 64)
    if not nameOk then cleanName = '' end

    local cleanLocation = ''
    local locationOk, resolvedLocation = Validation.locationId(locationId)
    if locationOk then cleanLocation = resolvedLocation end

    local cleanDetail = ''
    if type(detail) == 'table' then
        local encoded = Utils.SafeJsonEncode(detail, '')
        if #encoded > 0 then
            if #encoded > 4000 then encoded = encoded:sub(1, 4000) end
            cleanDetail = encoded
        end
    elseif detail ~= nil then
        local detailOk, text = Validation.text(detail, 1024)
        if detailOk then cleanDetail = text end
    end

    local params = { cleanIdentifier, cleanName, cleanLocation, cleanAction, cleanDetail }

    if not DB.Ready then
        if logBufferCount >= LOG_BUFFER_MAX then return end
        logBufferCount = logBufferCount + 1
        logBuffer[logBufferCount] = params
        return
    end

    dispatchLog(params)
end

local function pruneLogs()
    if prunedOnce then return end
    prunedOnce = true

    local affected = rawCall('update',
        'DELETE FROM `' .. TABLE_LOGS .. '` WHERE `created_at` < DATE_SUB(NOW(), INTERVAL '
        .. LOG_RETENTION_DAYS .. ' DAY)',
        {}, 'log prune')

    local removed = tonumber(affected) or 0
    if removed > 0 then
        Utils.Debug(('pruned %d audit rows older than %d days'):format(removed, LOG_RETENTION_DAYS))
    end
end

local function waitForConnection()
    local deadline = GetGameTimer() + READY_TIMEOUT

    while GetGameTimer() < deadline do
        local ok, state = pcall(GetResourceState, 'oxmysql')
        if ok and state == 'started' and type(MySQL) == 'table' then
            local probe = rawCall('scalar', 'SELECT 1', {}, 'connectivity probe')
            if probe ~= nil then return true end
        end
        Wait(CONNECT_PROBE_INTERVAL)
    end

    return false
end

CreateThread(function()
    if not waitForConnection() then
        printError('oxmysql did not become available — DJ locations will load from config only and playlists are disabled')
        return
    end

    if not DB.EnsureSchema() then return end

    markReady()
    flushLogBuffer()
    pruneLogs()

    Utils.Debug('database layer ready')
end)
