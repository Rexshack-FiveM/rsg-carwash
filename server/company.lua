-- Running the business: buying and selling it, the safe, upgrades, the team, and whether it takes dirty money. The page at the laptop inside and at the door.
local core, fail = W.core, W.fail
local trading = false

local function buyPrice() return math.floor(Economy.Price('shop', Config.Price)) end
local function sellPrice() return math.floor(W.price * Config.SellBack) end
local function upgradePrice(name) return W.d[name] == 0 and math.floor(Economy.Price('service', Config.Upgrades[name].price)) or nil end
-- At the desk inside, or at the door.
local function here(src)
    if W.inside[src] then return W.near(src, Room.desk, Config.Reach + 2.5) end
    return W.atPlace(src, Places.door, Config.DoorDistance + 2.5)
end

-- For requests of the page: by the owner (need = 'owner') or anybody of the team.
local function mine(src, need)
    local cid, err = W.who(src)
    if not cid then return nil, err end
    local role = W.role(cid)
    if not role or need == 'owner' and role ~= 'owner' then return nil, 'err_access' end
    if W.blocked(src) then return nil, 'err_job' end
    if not here(src) then return nil, 'err_far' end
    return cid
end
W.mine = mine

-- Whole minutes until a time, 0 when it is over.
local function left(at) return math.max(0, math.ceil((at - os.time()) / 60)) end

local function page(src)
    local cid, err = W.who(src)
    if not cid then return fail(err) end
    if not here(src) then return fail('err_far') end
    local role = W.role(cid)
    local out = { ok = true, mode = 'company', role = role, owner = W.owned() and W.ownerName or nil }
    if not W.owned() then
        out.sale = { price = buyPrice(), blocked = W.blocked(src) }
        return out
    end
    if not role or W.blocked(src) then out.role = nil return out end -- others only read whose it is
    local d, on = W.d, core:DirtyMoney() == true
    out.safe, out.name, out.on, out.trade = d.safe, math.floor(d.name + 0.5), on, math.floor(W.tradeValue() * 60 / Config.Trade.minutes)
    out.job, out.jobs, out.jobsMax = W.myJob(cid) ~= nil, W.jobCount(), Config.Job.max
    if on or W.washing() > 0 then
        out.heat, out.hot, out.dirty, out.closed, out.washing, out.room = math.floor(d.heat + 0.5), d.hot, d.dirty, left(d.closed), W.washing(), W.launderRoom()
        out.reopen, out.police, out.cut, out.jobHeat = Config.Heat.reopen, Config.Raid.enabled and Config.Heat.police or nil, Config.Launder.cut, Config.Heat.job
    end
    out.log = MySQL.query.await('SELECT name, kind, amount, created FROM rsg_carwash_log ORDER BY id DESC LIMIT ?', { Config.LogRows }) or {}
    if role ~= 'owner' then return out end
    out.upgrades = {}
    for _, name in ipairs({ 'polish', 'machine', 'books' }) do
        if on or name == 'polish' then out.upgrades[#out.upgrades + 1] = { name = name, price = upgradePrice(name), amount = Config.Upgrades[name].add, percent = math.floor((Config.Upgrades[name].less or Config.Upgrades[name].more or 0) * 100 + 0.5) } end
    end
    out.team, out.maxTeam, out.sale_price, out.sellBack = {}, Config.MaxTeam, sellPrice(), math.floor(Config.SellBack * 100 + 0.5)
    for id, name in pairs(W.team) do out.team[#out.team + 1] = { cid = id, name = name } end
    table.sort(out.team, function(a, b) return a.name < b.name end)
    return out
end
W.on('page', page)

W.on('buy', function(src, shown)
    local cid, err = W.who(src)
    if not cid then return fail(err) end
    if W.blocked(src) then return fail('err_job') end
    if not W.atPlace(src, Places.door, Config.DoorDistance + 2.5) then return fail('err_far') end
    if W.owned() or trading then return fail('err_sold') end
    local price = buyPrice()
    if price ~= shown then return fail('err_price') end
    if not core:RemoveMoney(src, 'bank', price, 'shop:carwash') then return fail('err_bank') end
    trading = true
    local name, d = W.nameOf(src), W.fresh()
    d.raided = W.d.raided
    local ok, n = pcall(MySQL.update.await, "UPDATE rsg_carwash SET owner = ?, owner_name = ?, price = ?, data = ? WHERE id = 1 AND owner = ''", { cid, name, price, json.encode(d) })
    trading = false
    if not ok or n ~= 1 then
        core:PayCharacter(cid, 'bank', price, 'refund:carwash')
        return fail('err_generic')
    end
    W.owner, W.ownerName, W.price, W.d = cid, name, price, d
    Economy.Collect(price, 'sales tax: car wash')
    W.note(name, 'bought', price)
    W.log(Config.LogOwner, 'bought', src, 'Car wash bought', 'alert', { { name = 'Price', value = '$' .. price } })
    for _, id in ipairs(GetPlayers()) do W.sendMine(tonumber(id)) end
    return { ok = true, msg = 'bought' }
end)

W.on('sell', function(src, shown)
    local cid, err = mine(src, 'owner')
    if not cid then return fail(err) end
    if W.jobCount() > 0 then return fail('err_job_busy') end
    if W.warrantOpen() then return fail('err_sell_now') end -- nobody sells their way out of a raid
    local back, safe = sellPrice(), W.d.safe
    if back ~= shown then return fail('err_price') end
    if trading then return fail('err_wait') end
    trading = true
    W.d.safe = 0
    local ok, done = pcall(W.release)
    trading = false
    if not ok or not done then
        W.d.safe = W.d.safe + safe
        return fail('err_generic')
    end
    if back > 0 then core:PayCharacter(cid, 'bank', back, 'refund:carwash') end
    if safe > 0 then core:PayCharacter(cid, 'bank', safe, 'business:carwash') end
    W.log(Config.LogOwner, 'sold', src, 'Car wash sold', 'alert', { { name = 'Returned', value = '$' .. back }, { name = 'Safe', value = '$' .. safe } })
    return { ok = true, close = true, msg = 'sold', args = { back + safe } }
end)

W.on('withdraw', function(src, amount)
    local cid, err = mine(src, 'owner')
    if not cid then return fail(err) end
    amount = W.int(amount, 1, W.d.safe)
    if not amount then return fail('err_safe') end
    W.d.safe = W.d.safe - amount
    if not core:AddMoney(src, 'bank', amount, 'business:carwash') then
        W.d.safe = W.d.safe + amount
        return fail('err_generic')
    end
    W.save()
    W.note(W.nameOf(src), 'withdraw', amount)
    W.log(Config.LogMoney, 'withdraw', src, 'Money taken out of the safe', 'success', { { name = 'Amount', value = '$' .. amount } })
    return { ok = true, msg = 'withdrawn', args = { amount } }
end)

-- Whether the car wash takes dirty money.
W.on('dirty', function(src, yes)
    local cid, err = mine(src, 'owner')
    if not cid then return fail(err) end
    if type(yes) ~= 'boolean' then return fail('err_generic') end
    W.d.dirty = yes
    W.save()
    return { ok = true, msg = 'saved' }
end)

W.on('upgrade', function(src, name, shown)
    local cid, err = mine(src, 'owner')
    if not cid then return fail(err) end
    if type(name) ~= 'string' or not Config.Upgrades[name] then return fail('err_generic') end
    local price = upgradePrice(name)
    if not price or price ~= shown then return fail('err_price') end
    if not core:RemoveMoney(src, 'bank', price, 'service:carwash_upgrade') then return fail('err_bank') end
    Economy.Collect(price, 'sales tax: car wash upgrade')
    W.d[name] = W.d[name] + 1
    W.save()
    W.note(W.nameOf(src), 'upgrade', price)
    W.log(Config.LogOwner, 'upgrade', src, 'Car wash upgraded', 'info', { { name = 'Upgrade', value = name }, { name = 'Price', value = '$' .. price } })
    return { ok = true, msg = 'upgraded' }
end)

---------------------------------------------------------------- the team
W.on('nearby', function(src)
    if not mine(src, 'owner') then return fail('err_access') end
    local list = {} -- who waits outside at the door
    for _, p in ipairs(GetPlayers()) do
        local id = tonumber(p)
        local cid = id ~= src and core:GetCitizenId(id)
        if cid and not W.role(cid) and W.atPlace(id, Places.door, 15.0) then list[#list + 1] = { id = id, name = W.nameOf(id) } end
    end
    return { ok = true, people = list }
end)

W.on('hire', function(src, target)
    local cid, err = mine(src, 'owner')
    if not cid then return fail(err) end
    target = W.int(target, 1, 65535)
    local other = target and core:GetCitizenId(target)
    if not other or W.role(other) or not W.atPlace(target, Places.door, 18.0) then return fail('err_nobody') end
    local n = 0
    for _ in pairs(W.team) do n = n + 1 end
    if n >= Config.MaxTeam then return fail('err_team') end
    W.team[other] = W.nameOf(target)
    MySQL.update('INSERT INTO rsg_carwash_team (citizenid, name) VALUES (?, ?) ON DUPLICATE KEY UPDATE name = VALUES(name)', { other, W.team[other] })
    W.notify(target, 'hired', 'success')
    W.sendMine(target)
    W.log(Config.LogOwner, 'hire', src, 'Worker added', 'info', { { name = 'Name', value = W.team[other] } })
    return { ok = true, msg = 'saved' }
end)

W.on('fire', function(src, other)
    local cid, err = mine(src, 'owner')
    if not cid then return fail(err) end
    local name = type(other) == 'string' and W.team[other]
    if not name then return fail('err_nobody') end
    W.endJobOf(other)
    W.team[other] = nil
    MySQL.update('DELETE FROM rsg_carwash_team WHERE citizenid = ?', { other })
    local target = W.srcOf[other]
    if target then
        W.leave(target)
        W.notify(target, 'fired', 'warn')
        W.sendMine(target)
    end
    W.log(Config.LogOwner, 'fire', src, 'Worker removed', 'info', { { name = 'Name', value = name } })
    return { ok = true, msg = 'saved' }
end)
