local flagged = {}
local lastAlert = {}
local dbReady = false

local function query(sql, params)
    local p = promise.new()
    exports.oxmysql:query(sql, params or {}, function(result)
        p:resolve(result or {})
    end)
    return Citizen.Await(p)
end

local function getIdentifiers(src)
    local ids = { license = 'n/a', ip = 'n/a' }

    for _, id in ipairs(GetPlayerIdentifiers(src)) do
        local kind, value = id:match('^(%w+):(.+)$')

        if kind == 'license' then
            ids.license = id
        elseif kind == 'discord' then
            ids.discord = value
        elseif kind == 'steam' then
            ids.steam = id
        elseif kind == 'fivem' then
            ids.fivem = id
        elseif kind == 'ip' then
            ids.ip = value
        end
    end

    return ids
end

CreateThread(function()
    local tries = 0

    while GetResourceState('oxmysql') ~= 'started' and tries < 60 do
        Wait(1000)
        tries = tries + 1
    end

    if GetResourceState('oxmysql') ~= 'started' then
        print('^1[httpguard]^7 oxmysql is not running, bans are disabled')
        return
    end

    query([[
        CREATE TABLE IF NOT EXISTS `httpguard_bans` (
            `id` INT AUTO_INCREMENT PRIMARY KEY,
            `name` VARCHAR(100),
            `license` VARCHAR(100),
            `discord` VARCHAR(60),
            `steam` VARCHAR(60),
            `fivem` VARCHAR(60),
            `ip` VARCHAR(60),
            `reason` VARCHAR(255),
            `created` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            INDEX (`license`),
            INDEX (`discord`),
            INDEX (`steam`),
            INDEX (`fivem`),
            INDEX (`ip`)
        )
    ]])

    dbReady = true
    print('^2[httpguard]^7 ready')
end)

local function addBan(name, ids)
    if not dbReady then return end

    query('INSERT INTO httpguard_bans (name, license, discord, steam, fivem, ip, reason) VALUES (?, ?, ?, ?, ?, ?, ?)', {
        name,
        ids.license,
        ids.discord or '',
        ids.steam or '',
        ids.fivem or '',
        ids.ip,
        Config.BanReason,
    })
end

local function findBan(ids)
    local where = { 'license = ?' }
    local params = { ids.license }

    if ids.discord then
        where[#where + 1] = 'discord = ?'
        params[#params + 1] = ids.discord
    end

    if ids.steam then
        where[#where + 1] = 'steam = ?'
        params[#params + 1] = ids.steam
    end

    if ids.fivem then
        where[#where + 1] = 'fivem = ?'
        params[#params + 1] = ids.fivem
    end

    if Config.BanByIP and ids.ip ~= 'n/a' then
        where[#where + 1] = 'ip = ?'
        params[#params + 1] = ids.ip
    end

    local rows = query('SELECT id, reason FROM httpguard_bans WHERE ' .. table.concat(where, ' OR ') .. ' LIMIT 1', params)
    return rows[1]
end

AddEventHandler('playerConnecting', function(_, _, deferrals)
    if not dbReady then return end

    local src = source
    deferrals.defer()
    Wait(0)
    deferrals.update('Checking ban list...')

    local ban = findBan(getIdentifiers(src))

    if ban then
        deferrals.done(('\nYou are banned.\nReason: %s\nBan ID: #%s'):format(ban.reason, ban.id))
    else
        deferrals.done()
    end
end)

RegisterCommand(Config.UnbanCommand, function(src, args)
    local function reply(msg)
        if src == 0 then
            print(msg)
        else
            TriggerClientEvent('chat:addMessage', src, { args = { 'httpguard', (msg:gsub('%^%d', '')) } })
        end
    end

    local key = args[1]

    if not key then
        return reply(('^3Usage:^7 %s <license:xxx | discord:xxx | steam:xxx | id>'):format(Config.UnbanCommand))
    end

    local sql, value

    if tonumber(key) then
        sql, value = 'DELETE FROM httpguard_bans WHERE id = ?', tonumber(key)
    elseif key:find('^license:') then
        sql, value = 'DELETE FROM httpguard_bans WHERE license = ?', key
    elseif key:find('^discord:') then
        sql, value = 'DELETE FROM httpguard_bans WHERE discord = ?', key:sub(9)
    elseif key:find('^steam:') then
        sql, value = 'DELETE FROM httpguard_bans WHERE steam = ?', key
    else
        return reply('^1[httpguard]^7 Unknown format')
    end

    local result = query(sql, { value })
    reply(('^2[httpguard]^7 Removed ^3%s^7 ban(s) for %s'):format(result.affectedRows or 0, key))
end, true)

local function consoleAlert(src, name, ids, ping)
    local bar = string.rep('━', 56)

    local function row(label, value)
        print(('^1┃^7  %-10s ^3%s^7'):format(label, tostring(value)))
    end

    print('')
    print('^1┏' .. bar .. '^7')
    print('^1┃  HTTPGUARD^7 - ^1EXPLOIT DETECTED^7')
    print('^1┣' .. bar .. '^7')
    row('Player', name)
    row('ID', src)
    row('Ping', ping .. ' ms')
    row('License', ids.license)
    row('Discord', ids.discord or 'not linked')
    row('Steam', ids.steam or 'not linked')
    row('IP', ids.ip)
    row('Event', '__cfx_internal:httpResponse')
    row('Action', '^1DROPPED + BANNED')
    row('Time', os.date('%Y-%m-%d %H:%M:%S'))
    print('^1┗' .. bar .. '^7')
    print('')
end

local function discordAlert(src, name, ids, ping)
    local webhook = "webhook_url"

    if webhook == '' then
        print(('^3[httpguard]^7 No webhook set, add ^5set %s "url"^7 to server.cfg'):format(Config.WebhookConvar))
        return
    end

    local fields = {
        { name = 'Player', value = ('`%s`'):format(name), inline = true },
        { name = 'Server ID', value = ('`%s`'):format(src), inline = true },
        { name = 'Ping', value = ('`%s ms`'):format(ping), inline = true },
        { name = 'License', value = ('`%s`'):format(ids.license), inline = false },
        { name = 'Discord', value = ids.discord and ('<@%s> (`%s`)'):format(ids.discord, ids.discord) or '`not linked`', inline = true },
        { name = 'Steam', value = ('`%s`'):format(ids.steam or 'not linked'), inline = true },
    }

    if Config.ShowIP then
        fields[#fields + 1] = { name = 'IP', value = ('||%s||'):format(ids.ip), inline = true }
    end

    fields[#fields + 1] = { name = 'Event', value = '`__cfx_internal:httpResponse`', inline = false }
    fields[#fields + 1] = { name = 'Action', value = '**Dropped and permanently banned**', inline = false }

    local payload = {
        username = Config.BotName,
        avatar_url = Config.BotAvatar ~= '' and Config.BotAvatar or nil,
        content = Config.PingRole ~= '' and ('<@&%s>'):format(Config.PingRole) or nil,
        embeds = {
            {
                title = 'Exploit Detected',
                description = 'A client tried to spoof an internal event to lag or crash the server.',
                color = 0xE74C3C,
                fields = fields,
                footer = { text = Config.ServerName .. ' | httpguard' },
                timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
            },
        },
    }

    PerformHttpRequest(webhook, function() end, 'POST', json.encode(payload), { ['Content-Type'] = 'application/json' })
end
-- fucking trap
RegisterNetEvent('__cfx_internal:httpResponse', function()
    local src = tonumber(source)
    if not src or src <= 0 then return end
    if flagged[src] then return end

    flagged[src] = true

    local name = GetPlayerName(src) or 'unknown'
    local ids = getIdentifiers(src)
    local ping = GetPlayerPing(src) or 0

    DropPlayer(src, Config.DropMessage)
    consoleAlert(src, name, ids, ping)
    addBan(name, ids)

    local now = os.time()

    if not lastAlert[ids.license] or now - lastAlert[ids.license] >= Config.AlertCooldown then
        lastAlert[ids.license] = now
        discordAlert(src, name, ids, ping)
    end
end)

AddEventHandler('playerDropped', function()
    local src = tonumber(source)

    if src then
        SetTimeout(5000, function()
            flagged[src] = nil
        end)
    end
end)


-- errors ? contact me on discord : _1n7
-- https://discord.gg/UbFugvFcGH