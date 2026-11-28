local webhook = 'webhook_url'
local flagged = {}


local function getIds(src)
    local ids = {}

    for _, id in ipairs(GetPlayerIdentifiers(src)) do
        local kind = id:match('^(%w+):')
        ids[kind] = id
    end

    return ids
end



MySQL.ready(function()
    MySQL.query([[
        CREATE TABLE IF NOT EXISTS httpguard_bans (
            id INT AUTO_INCREMENT PRIMARY KEY,
            name VARCHAR(100),
            license VARCHAR(100),
            discord VARCHAR(60),
            steam VARCHAR(60),
            ip VARCHAR(60),
            created TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )
    ]])

    MySQL.query('ALTER TABLE httpguard_bans ADD COLUMN IF NOT EXISTS ip VARCHAR(60) AFTER steam')
end)



AddEventHandler('playerConnecting', function(_, _, deferrals)
    local ids = getIds(source)

    deferrals.defer()
    Wait(0)

    local ban = MySQL.single.await('SELECT id FROM httpguard_bans WHERE license = ? OR discord = ? OR steam = ?', {
        ids.license, ids.discord or '-', ids.steam or '-'
    })

    if ban then
        return deferrals.done(('You are banned. Ban ID: #%s'):format(ban.id))
    end

    deferrals.done()
end)



local function logConsole(name, src, ids)
    print('')
    print('^1  httpguard^7  exploit detected')
    print(('^7  player    ^3%s ^7(%s)'):format(name, src))
    print(('^7  license   ^3%s'):format(ids.license or 'n/a'))
    print(('^7  discord   ^3%s'):format(ids.discord or 'n/a'))
    print(('^7  ip        ^3%s'):format(ids.ip and ids.ip:sub(4) or 'n/a'))
    print('^7  action    ^1dropped and banned^7')
    print('')
end



local function sendWebhook(name, src, ids)
    local discord = ids.discord and ('<@%s>'):format(ids.discord:sub(9)) or 'not linked'

    PerformHttpRequest(webhook, function() end, 'POST', json.encode({
        username = 'httpguard',
        embeds = {{
            title = 'Exploit Detected',
            color = 0xE74C3C,
            description = ('**Player:** %s\n**ID:** %s\n**License:** %s\n**Discord:** %s\n**Steam:** %s\n**IP:** ||%s||'):format(
                name, src, ids.license or 'n/a', discord, ids.steam or 'n/a', ids.ip and ids.ip:sub(4) or 'n/a'
            ),
            footer = { text = 'Dropped and banned' },
            timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
        }},
    }), { ['Content-Type'] = 'application/json' })
end



RegisterNetEvent('__cfx_internal:httpResponse', function()
    local src = tonumber(source)

    if not src or src <= 0 or flagged[src] then return end

    flagged[src] = true

    local name = GetPlayerName(src) or 'unknown'
    local ids = getIds(src)

    DropPlayer(src, 'You have been removed by the server anticheat.')

    MySQL.insert('INSERT INTO httpguard_bans (name, license, discord, steam, ip) VALUES (?, ?, ?, ?, ?)', {
        name, ids.license, ids.discord, ids.steam, ids.ip
    })

    logConsole(name, src, ids)
    sendWebhook(name, src, ids)
end)



AddEventHandler('playerDropped', function()
    local src = tonumber(source)

    SetTimeout(5000, function()
        flagged[src] = nil
    end)
end)


-- errors ? contact me on discord : _1n7
-- https://discord.gg/UbFugvFcGH