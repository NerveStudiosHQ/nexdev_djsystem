Playlists = {}

local type, tonumber, pcall = type, tonumber, pcall
local mfloor = math.floor
local tsort = table.sort

local MAX_LIST_ROWS = 200
local MAX_PLAYLIST_NAME = 64

local function securityCap(key, fallback)
    local security = Config and Config.Security
    local value = tonumber(security and security[key])
    if not value or value ~= value or value < 1 then return fallback end
    return mfloor(value)
end

local function isAdmin(src)
    if type(Perm) == 'table' and type(Perm.IsAdmin) == 'function' then
        local ok, result = pcall(Perm.IsAdmin, src)
        if ok then return result == true end
    end

    local ace = (Config and Config.Permissions and Config.Permissions.adminAce) or 'nexdev_djsystem.admin'
    -- The native can return 1/0 rather than a boolean, so never compare to true.
    local ok, allowed = pcall(IsPlayerAceAllowed, tostring(src), ace)
    if not ok then return false end
    if type(allowed) == 'number' then return allowed ~= 0 end
    return allowed == true
end

local function normaliseSource(src)
    src = tonumber(src)
    if not src or src ~= src or src <= 0 then return nil end
    return mfloor(src)
end

local function normaliseId(value)
    local ok, id = Validation.integer(value, 1, 4294967295)
    if not ok then return nil end
    return id
end

local function normaliseName(value)
    local ok, name = Validation.text(value, MAX_PLAYLIST_NAME)
    if not ok then return nil end

    name = Utils.TrimString(name)
    if #name == 0 then return nil end

    return name
end

local function sanitiseTracks(source, limit)
    local out, count, rejected = {}, 0, 0
    if type(source) ~= 'table' then return out, 0, 0 end

    for i = 1, limit do
        local entry = source[i]
        if entry == nil then break end

        local ok, track = Validation.track(entry)
        if ok then
            count = count + 1
            out[count] = track
        else
            rejected = rejected + 1
        end
    end

    return out, count, rejected
end

local function visibility(row, identifier, locationId)
    local mine = row.owner == identifier
    local shared = row.shared == true
        and (row.location_id == nil or row.location_id == locationId)
    return mine, shared
end

function Playlists.List(src, locationId)
    local out = {}

    local player = normaliseSource(src)
    if not player then return out end

    local locationOk, cleanLocation = Validation.locationId(locationId)
    if not locationOk then return out end

    if not DB.Available() then return out end

    local identifier = Framework.GetIdentifier(player)
    if type(identifier) ~= 'string' or #identifier == 0 then return out end

    local rows = DB.GetPlaylists(identifier, cleanLocation)
    if type(rows) ~= 'table' then return out end

    local maxTracks = securityCap('maxPlaylistTracks', 100)
    local count = 0

    for i = 1, #rows do
        if count >= MAX_LIST_ROWS then break end

        local row = rows[i]
        local mine, shared = visibility(row, identifier, cleanLocation)

        if mine or shared then
            local tracks = 0
            for index = 1, maxTracks do
                if row.tracks[index] == nil then break end
                tracks = index
            end

            count = count + 1
            out[count] = {
                id = row.id,
                name = row.name,
                count = tracks,
                shared = row.shared,
                owner_name = mine and '' or row.owner_name,
                mine = mine,
            }
        end
    end

    tsort(out, function(a, b)
        if a.mine ~= b.mine then return a.mine end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)

    return out
end

function Playlists.Save(src, payload)
    local player = normaliseSource(src)
    if not player then return false end
    if type(payload) ~= 'table' then return false end
    if not DB.Available() then return false end

    local locationOk, locationId = Validation.locationId(payload.locationId)
    if not locationOk then return false end

    local name = normaliseName(payload.name)
    if not name then return false end

    local sharedOk, shared = Validation.boolean(payload.shared)
    if not sharedOk then shared = false end

    local maxTracks = securityCap('maxPlaylistTracks', 100)
    local tracks, trackCount = sanitiseTracks(payload.tracks, maxTracks)
    if trackCount == 0 then return false end

    local identifier = Framework.GetIdentifier(player)
    if type(identifier) ~= 'string' or #identifier == 0 then return false end

    local playerName = Framework.GetName(player)

    if payload.id ~= nil then
        local playlistId = normaliseId(payload.id)
        if not playlistId then return false end

        local row = DB.GetPlaylist(playlistId)
        if not row then return false end

        if row.owner ~= identifier and not isAdmin(player) then return false end

        if not DB.UpdatePlaylist(playlistId, row.owner, name, tracks, shared, row.location_id) then
            return false
        end

        DB.Log(identifier, playerName, locationId, 'playlist_update', {
            id = playlistId,
            name = name,
            tracks = trackCount,
            shared = shared,
            owner = row.owner,
        })

        return playlistId
    end

    local maxPlaylists = securityCap('maxPlaylists', 25)
    if DB.CountPlaylists(identifier) >= maxPlaylists then return false end

    local newId = DB.SavePlaylist(identifier, playerName, locationId, name, tracks, shared)
    if not newId then return false end

    DB.Log(identifier, playerName, locationId, 'playlist_save', {
        id = newId,
        name = name,
        tracks = trackCount,
        shared = shared,
    })

    return newId
end

function Playlists.Rename(src, id, name)
    local player = normaliseSource(src)
    if not player then return false end
    if not DB.Available() then return false end

    local playlistId = normaliseId(id)
    if not playlistId then return false end

    local cleanName = normaliseName(name)
    if not cleanName then return false end

    local row = DB.GetPlaylist(playlistId)
    if not row then return false end

    local identifier = Framework.GetIdentifier(player)
    if type(identifier) ~= 'string' or #identifier == 0 then return false end

    local owner = row.owner == identifier
    if not owner and not isAdmin(player) then return false end

    if not DB.RenamePlaylist(playlistId, cleanName, row.owner) then
        return false
    end

    DB.Log(identifier, Framework.GetName(player), row.location_id, 'playlist_rename', {
        id = playlistId,
        name = cleanName,
        previous = row.name,
        owner = row.owner,
        admin = not owner,
    })

    return true
end

function Playlists.Delete(src, id)
    local player = normaliseSource(src)
    if not player then return false end
    if not DB.Available() then return false end

    local playlistId = normaliseId(id)
    if not playlistId then return false end

    local row = DB.GetPlaylist(playlistId)
    if not row then return false end

    local identifier = Framework.GetIdentifier(player)
    if type(identifier) ~= 'string' or #identifier == 0 then return false end

    local owner = row.owner == identifier
    if not owner and not isAdmin(player) then return false end

    if not DB.DeletePlaylist(playlistId, row.owner) then return false end

    DB.Log(identifier, Framework.GetName(player), row.location_id, 'playlist_delete', {
        id = playlistId,
        name = row.name,
        owner = row.owner,
        admin = not owner,
    })

    return true
end

function Playlists.Load(src, locationId, id, mode)
    local player = normaliseSource(src)
    if not player then return false, 'replace' end

    local modeOk, cleanMode = Validation.enum(mode, Validation.PLAYLIST_MODES)
    if not modeOk then cleanMode = 'replace' end

    local locationOk, cleanLocation = Validation.locationId(locationId)
    if not locationOk then return false, cleanMode end

    if not DB.Available() then return false, cleanMode end

    local playlistId = normaliseId(id)
    if not playlistId then return false, cleanMode end

    local row = DB.GetPlaylist(playlistId)
    if not row then return false, cleanMode end

    local identifier = Framework.GetIdentifier(player)
    if type(identifier) ~= 'string' or #identifier == 0 then return false, cleanMode end

    local mine, shared = visibility(row, identifier, cleanLocation)
    if not (mine or shared or isAdmin(player)) then return false, cleanMode end

    local limit = securityCap('maxPlaylistTracks', 100)
    local queueCap = securityCap('maxQueue', 100)
    if queueCap < limit then limit = queueCap end

    local tracks, count, rejected = sanitiseTracks(row.tracks, limit)
    if count == 0 then return false, cleanMode end

    local playerName = Framework.GetName(player)
    for i = 1, count do
        tracks[i].uid = Utils.GenerateUid(8)
        tracks[i].addedBy = playerName
        tracks[i]._addedById = identifier
    end

    if rejected > 0 then
        Utils.Debug(('playlist %d: dropped %d track(s) that no longer pass validation'):format(playlistId, rejected))
    end

    return tracks, cleanMode, {
        identifier = identifier,
        playerName = playerName,
        id = playlistId,
        name = row.name,
        rejected = rejected,
        mode = cleanMode,
    }
end

function Playlists.LogLoad(info, locationId, added)
    if type(info) ~= 'table' then return end
    if not DB.Available() then return end

    local locationOk, cleanLocation = Validation.locationId(locationId)
    if not locationOk then return end

    DB.Log(info.identifier, info.playerName, cleanLocation, 'playlist_load', {
        id = info.id,
        name = info.name,
        tracks = tonumber(added) or 0,
        rejected = info.rejected,
        mode = info.mode,
    })
end

function Playlists.Count(src)
    local maxPlaylists = securityCap('maxPlaylists', 25)

    local player = normaliseSource(src)
    if not player or not DB.Available() then return 0, maxPlaylists end

    local identifier = Framework.GetIdentifier(player)
    if type(identifier) ~= 'string' or #identifier == 0 then return 0, maxPlaylists end

    return DB.CountPlaylists(identifier), maxPlaylists
end
