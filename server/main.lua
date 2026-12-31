-- The state of the car wash, and what the other server files share (table W). There is one car wash, kept in memory; every change is saved at once.
W = {
    core = exports['rsg-core'],
    ready = false,
    owner = '', ownerName = '', price = 0,
    team = {},     -- [citizenid] = name, without the owner
    srcOf = {},    -- [citizenid] = src; cleared on logout because server IDs are reused
    inside = {},   -- [src] = { at }
    batches = {},  -- [id] = money that is being washed, see server/launder.lua
    d = nil,       -- everything that is saved as JSON, see fresh()
}
local core, RES = W.core, GetCurrentResourceName()
local busy, blocked, visited = {}, {}, {}
for _, job in ipairs(Config.BlockedJobs) do blocked[job] = true end

-- hot: the heat reached 100 and is not down again yet. tipped: the police had their tip for this time. closed, raided: times.
local function fresh() return { safe = 0, name = Config.Name.start + 0.0, heat = 0.0, hot = false, tipped = false, dirty = false, closed = 0, raided = 0, machine = 0, books = 0, polish = 0 } end
W.fresh = fresh

function W.fail(err, ...) return { ok = false, err = err, args = select('#', ...) > 0 and { ... } or nil } end
local fail = W.fail
function W.notify(src, key, kind, ...)
    if src then core:Notify(src, { description = L(key, ...), type = kind or 'info', icon = 'car' }) end
end
function W.log(on, event, src, title, level, fields)
    if on then core:Log('carwash', event, { src = src, title = title, level = level or 'info', fields = fields }) end
end
function W.flag(src, what, weight)
    if GetResourceState('rsg-anticheat') == 'started' then exports['rsg-anticheat']:Flag(src, 'carwash', what, weight or 3) end
end
function W.guard(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then print(('^1[rsg-carwash] %s^0'):format(tostring(err))) end
    return ok
end
function W.int(v, min, max)
    v = math.tointeger(v)
    return v and v >= min and v <= max and v or nil
end
function W.nameOf(src)
    local d = core:GetPlayerData(src)
    local ci = d and d.charinfo or {}
    return (('%s %s'):format(ci.firstname or '', ci.lastname or ''):gsub('^%s+', ''):gsub('%s+$', '')):sub(1, 60)
end
function W.posOf(src)
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 then return GetEntityCoords(ped), ped end
end
function W.flat(a, b) return #(vector2(a.x, a.y) - vector2(b.x, b.y)) end
function W.near(src, at, dist)
    local pos = W.posOf(src)
    return pos ~= nil and W.flat(pos, at) <= dist and math.abs(pos.z - at.z) < 4.0
end
-- On foot in the normal world, close to a place.
function W.atPlace(src, at, dist)
    local _, ped = W.posOf(src)
    return ped ~= nil and GetPlayerRoutingBucket(src) == 0 and GetVehiclePedIsIn(ped, false) == 0 and W.near(src, at, dist)
end
function W.blocked(src)
    local j = core:GetJob(src)
    return j ~= nil and blocked[j.name] == true
end
function W.cuffed(src)
    if GetResourceState('rsg-police') ~= 'started' then return false end
    local ok, held = pcall(function() return exports['rsg-police']:IsCuffed(src) or exports['rsg-police']:IsJailed(src) end)
    return ok and held == true
end
-- The player's citizen id when they can do something now, or nil and an error key.
function W.who(src)
    if not W.ready then return nil, 'err_generic' end
    local cid = core:GetCitizenId(src)
    if not cid then return nil, 'err_generic' end
    if core:IsDead(src) ~= false then return nil, 'err_dead' end
    if W.cuffed(src) then return nil, 'err_cuffed' end
    return cid
end
function W.owned() return W.owner ~= '' end
-- 'owner', 'team' or nil.
function W.role(cid)
    if not cid or not W.owned() then return nil end
    return W.owner == cid and 'owner' or W.team[cid] and 'team' or nil
end
function W.teamList()
    local list = { W.srcOf[W.owner] }
    for cid in pairs(W.team) do list[#list + 1] = W.srcOf[cid] end
    return list
end
function W.tell(key, kind, ...) for _, src in ipairs(W.teamList()) do W.notify(src, key, kind, ...) end end

-- Money that did not come from or go to a player's own account, for rsg-economy's ledger.
function W.ledger(cid, account, amount, reason)
    if amount ~= 0 then TriggerEvent('rsg-core:server:offlineMoneyChanged', cid, account, amount, reason, RES) end
end

function W.reputation(src, tracks, reason)
    if type(tracks) ~= 'table' or GetResourceState('rsg-reputation') ~= 'started' then return end
    CreateThread(function()
        for track, points in pairs(tracks) do
            W.guard(function()
                if points > 0 then exports['rsg-reputation']:Add(src, track, points, reason)
                elseif points < 0 then exports['rsg-reputation']:Remove(src, track, -points, reason) end
            end)
        end
    end)
end

-- One request at a time for each player: some of them wait for the database.
function W.on(name, fn)
    Callback.register(name, function(src, ...)
        if busy[src] then return fail('err_wait') end
        busy[src] = true
        local ok, res = pcall(fn, src, ...)
        busy[src] = nil
        if ok then return res end
        print(('^1[rsg-carwash] %s failed: %s^0'):format(name, tostring(res)))
        return fail('err_generic')
    end)
end

---------------------------------------------------------------- database
function W.save() MySQL.update('UPDATE rsg_carwash SET data = ? WHERE id = 1', { json.encode(W.d) }) end
function W.note(name, kind, amount)
    MySQL.insert('INSERT INTO rsg_carwash_log (name, kind, amount, created) VALUES (?, ?, ?, ?)', { name or '', kind, amount or 0, os.time() })
end
local function clean(data)
    local out = fresh()
    for k, v in pairs(type(data) == 'table' and data or {}) do if type(out[k]) == type(v) then out[k] = v end end
    return out
end

---------------------------------------------------------------- the good name and the heat
function W.addName(n) W.d.name = math.max(0.0, math.min(100.0, W.d.name + n)) end
function W.heat(n)
    local d, H = W.d, Config.Heat
    d.heat = math.max(0.0, math.min(100.0, d.heat + n))
    if d.heat >= 100 and not d.hot then
        d.hot = true
        W.tell('heat_full', 'error')
    elseif d.hot and d.heat <= H.reopen then
        d.hot = false
        W.tell('heat_down', 'success')
    end
    if d.heat < H.police then d.tipped = false
    elseif not d.tipped and W.owned() then
        d.tipped = true
        W.tip()
    end
end

-- Takes the car wash away from its owner. Money that is being washed stays with the man outside. Yields.
function W.release()
    if not W.owned() then return false end
    W.endJobs()
    local old, d = W.owner, fresh()
    d.raided = W.d.raided
    if MySQL.update.await("UPDATE rsg_carwash SET owner = '', owner_name = '', price = 0, data = ? WHERE id = 1 AND owner = ?", { json.encode(d), old }) ~= 1 then return false end
    for src in pairs(W.inside) do W.leave(src) end
    W.owner, W.ownerName, W.price, W.team, W.d = '', '', 0, {}, d
    W.batchesToStreet()
    W.endWarrant()
    MySQL.update('DELETE FROM rsg_carwash_team')
    MySQL.update('DELETE FROM rsg_carwash_log')
    for _, id in ipairs(GetPlayers()) do W.sendMine(tonumber(id)) end
    return true
end

---------------------------------------------------------------- players
function W.sendMine(src)
    local cid = core:GetCitizenId(src)
    if cid then TriggerClientEvent('rsg-carwash:client:mine', src, { role = W.role(cid), owned = W.owned(), owner = W.owned() and W.ownerName or nil, warrant = W.mayRaid(src) }) end
end
local function arrived(src)
    local cid = core:GetCitizenId(src)
    if not cid then return end
    W.srcOf[cid] = src
    W.sendMine(src)
    W.sendJob(src)
end
local function gone(src)
    for cid, s in pairs(W.srcOf) do if s == src then W.srcOf[cid] = nil end end
    W.clear(src)
end
AddEventHandler('rsg-core:server:playerLoaded', function(src) if W.ready then arrived(src) end end)
AddEventHandler('rsg-core:server:playerUnloaded', function(src)
    gone(src)
    TriggerClientEvent('rsg-carwash:client:mine', src, {})
end)
AddEventHandler('playerDropped', function()
    gone(source)
    busy[source] = nil
end)
RegisterNetEvent('rsg-carwash:server:hello', function() if W.ready then arrived(source) end end)
AddEventHandler('rsg-core:server:characterDeleted', function(cid)
    if type(cid) ~= 'string' then return end
    if W.owner == cid then W.release()
    elseif W.team[cid] then W.team[cid] = nil MySQL.update('DELETE FROM rsg_carwash_team WHERE citizenid = ?', { cid }) end
    W.forget(cid)
end)

-- A player drove through the wash next door (rsg-customs). A server event, so no client can send it.
AddEventHandler('rsg-customs:server:washPaid', function(src, site, paid)
    local P, cid = Config.PlayerWash, core:GetCitizenId(src)
    if not W.ready or not W.owned() or site ~= P.site or type(paid) ~= 'number' then return end
    W.d.safe = W.d.safe + math.floor(paid * P.share)
    if cid and (not visited[cid] or os.time() - visited[cid] >= P.minutes * 60) then
        visited[cid] = os.time()
        W.addName(Config.Name.wash)
        W.heat(-Config.Heat.wash)
    end
    W.save()
end)

function W.more() return W.d.polish > 0 and 1 + Config.Upgrades.polish.more or 1 end
-- Customers who come by themselves.
function W.tradeValue()
    local T = Config.Trade
    return math.floor(Economy.Price('fare', math.max(1, math.floor((T.low + (T.high - T.low) * W.d.name / 100) * W.more() + 0.5))))
end
function W.trade()
    if not W.owned() then return end
    local d, T = W.d, Config.Trade
    if not d.hot and d.safe < T.safe then d.safe = d.safe + W.tradeValue() end
    W.addName(-Config.Name.lose)
    W.heat(-Config.Heat.trade)
    W.save()
end

---------------------------------------------------------------- the start
MySQL.ready(function()
    local ok = W.guard(function()
        if Config.AutoDatabase then
            for statement in (LoadResourceFile(RES, 'sql/rsg-carwash.sql') or ''):gmatch('[^;]+') do
                if statement:find('CREATE') then MySQL.query.await(statement) end
            end
        end
        local r = MySQL.single.await('SELECT * FROM rsg_carwash WHERE id = 1')
        if not r then
            MySQL.query.await('INSERT IGNORE INTO rsg_carwash (id, data) VALUES (1, ?)', { json.encode(fresh()) })
            r = { owner = '', owner_name = '', price = 0 }
        end
        local good, data = pcall(json.decode, r.data or '')
        W.owner, W.ownerName, W.price, W.d = r.owner, r.owner_name, r.price, clean(good and data or nil)
        for _, t in ipairs(MySQL.query.await('SELECT * FROM rsg_carwash_team') or {}) do W.team[t.citizenid] = t.name end
        MySQL.update('DELETE FROM rsg_carwash_log WHERE created < ?', { os.time() - Config.LogKeepDays * 86400 })
        for _, b in ipairs(MySQL.query.await('SELECT * FROM rsg_carwash_batches') or {}) do W.batches[b.id] = b end
    end)
    if not ok then return end
    W.ready = true
    for _, id in ipairs(GetPlayers()) do arrived(tonumber(id)) end
    local next = os.time() + Config.Trade.minutes * 60
    while true do
        Wait(5000)
        W.guard(W.tickBatches, os.time())
        if os.time() >= next then
            next = os.time() + Config.Trade.minutes * 60
            W.guard(W.trade)
        end
    end
end)

---------------------------------------------------------------- staff
exports('GetTaken', function()
    if not W.ready or not W.owned() then return {} end
    return { { key = 'handson', label = L('wash_name'), owner = W.owner, name = W.ownerName, price = W.price, safe = W.d.safe } }
end)
-- owner: who has it according to the caller. Nothing is paid back to the owner.
exports('TakeBack', function(key, owner)
    if key ~= 'handson' or not W.ready or not W.owned() or W.owner ~= owner then return false end
    local name = W.ownerName
    if not W.release() then return false end
    W.log(Config.LogOwner, 'released', nil, 'Car wash taken back by staff', 'admin', { { name = 'Owner', value = name } })
    return true
end)
exports('GetOwner', function() return W.owned() and W.owner or nil end)
exports('GetRole', function(src) return W.role(core:GetCitizenId(tonumber(src))) end)

if Config.TestCommand then
    RegisterCommand(Config.TestCommand, function(src, args)
        if src ~= 0 and not IsPlayerAceAllowed(src, Config.Ace) then return W.notify(src, 'err_access', 'error') end
        if not W.ready then return end
        local what, n = args[1], tonumber(args[2])
        if what ~= 'ready' and what ~= 'heat' and what ~= 'job' and what ~= 'release' then return src == 0 and print('carwash [ready | heat <0-100> | job <place> | release]') or W.notify(src, 'err_usage', 'info') end
        if what == 'ready' then W.allReady()
        elseif what == 'job' then
            if src == 0 then return end
            local res = W.startJob(src, W.int(n, 1, #Customers))
            if not res.ok then return W.notify(src, res.err, 'error') end
        elseif not W.owned() then return src == 0 and print('Nobody owns the car wash.') or W.notify(src, 'err_unowned', 'warn')
        elseif what == 'release' then W.release()
        else
            W.d.raided = 0
            W.heat(math.max(0, math.min(100, n or 0)) - W.d.heat)
            W.save()
        end
        W.log(Config.LogAdmin, 'admin', src ~= 0 and src or nil, 'Staff command', 'admin', { { name = 'Command', value = table.concat(args, ' '):sub(1, 60) } })
        if src == 0 then print('Done.') else W.notify(src, 'saved', 'success') end
    end, false)
end
