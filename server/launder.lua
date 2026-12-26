-- Washing dirty money. The car wash takes it (kind 'wash': the owner gets a cut, the heat rises, the police can find it), or else the man outside
-- does it for himself (kind 'street': dearer and slower). A batch: { id, citizenid, kind, amount, back, cut, ready }. cut is 0 once the owner has it.
local core, fail, batches, L_ = W.core, W.fail, W.batches, Config.Launder
local adding, repAt = {}, {}

local function on() return core:DirtyMoney() == true end
local function sum(test)
    local n = 0
    for _, b in pairs(batches) do if test(b) then n = n + b.amount end end
    return n
end
function W.washing() return sum(function(b) return b.kind == 'wash' end) end
function W.launderRoom() return L_.room + (W.d.machine > 0 and Config.Upgrades.machine.add or 0) end
local function open() return W.owned() and W.d.dirty and not W.d.hot and os.time() >= W.d.closed end
W.launderOpen = open

-- What this character can bring now, and on what terms.
local function terms(cid)
    local kind = open() and 'wash' or 'street'
    local T = kind == 'wash' and L_ or L_.street
    local most = T.most - sum(function(b) return b.citizenid == cid and b.kind == kind end)
    if kind == 'wash' then most = math.min(most, W.launderRoom() - W.washing()) end
    return { kind = kind, loss = T.loss, most = math.max(0, most), min = L_.min, minutes = T.minutes, perMinute = T.perMinute }
end

local function talk(src)
    local cid, err = W.who(src)
    if not cid then return nil, err end
    if not W.atPlace(src, Places.man, Config.DoorDistance + 2.5) then return nil, 'err_far' end
    if W.blocked(src) then return nil, 'err_police' end
    return cid
end

W.on('talk', function(src)
    local cid, err = talk(src)
    if not cid then return fail(err) end
    local list, now = {}, os.time()
    for _, b in pairs(batches) do
        if b.citizenid == cid then list[#list + 1] = { id = b.id, amount = b.amount, back = b.back, left = math.max(0, math.ceil((b.ready - now) / 60)) } end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return { ok = true, mode = 'talk', on = on(), dirty = core:GetMoney(src, 'dirty') or 0, terms = terms(cid), batches = list }
end)

-- kind and loss: what the page showed. Nobody gets worse terms than they saw.
W.on('launder', function(src, amount, kind, loss)
    local cid, err = talk(src)
    if not cid then return fail(err) end
    if not on() then return fail('err_generic') end
    local t = terms(cid)
    if t.kind ~= kind or t.loss ~= loss then return fail('err_changed') end
    amount = W.int(amount, 1, 2000000000)
    if not amount then return fail('err_amount') end
    if amount < t.min then return fail('err_min', t.min) end
    if amount > t.most then return fail('err_most', t.most) end
    if adding[cid] then return fail('err_wait') end
    if not core:RemoveMoney(src, 'dirty', amount, 'transfer:launder') then return fail('err_dirty') end
    local wash = kind == 'wash'
    local b = { citizenid = cid, kind = kind, amount = amount, back = math.floor(amount * (100 - t.loss) / 100), cut = wash and math.floor(amount * L_.cut / 100) or 0,
        ready = os.time() + math.max(t.minutes, math.ceil(amount / t.perMinute)) * 60 }
    -- In the list before the database answers, so two people at once never bring more than there is room for.
    local hold = {}
    batches[hold], adding[cid] = b, true
    local ok, id = pcall(MySQL.insert.await, 'INSERT INTO rsg_carwash_batches (citizenid, kind, amount, back, cut, ready) VALUES (?, ?, ?, ?, ?, ?)', { cid, kind, amount, b.back, b.cut, b.ready })
    batches[hold], adding[cid] = nil, nil
    if not ok or not id then
        if core:GetCitizenId(src) == cid then core:AddMoney(src, 'dirty', amount, 'transfer:launder') else core:OfflineMoney(cid, 'dirty', amount, 'transfer:launder') end
        return fail('err_generic')
    end
    b.id = id
    batches[id] = b
    if wash and not W.owned() then -- sold while the database was busy
        b.kind, b.cut = 'street', 0
        MySQL.update("UPDATE rsg_carwash_batches SET kind = 'street', cut = 0 WHERE id = ?", { id })
    end
    W.ledger(cid, 'dirty', b.back - amount, 'launder:loss')
    if b.kind == 'wash' then
        W.heat(amount / 1000 * Config.Heat.per1000 * (W.d.books > 0 and 1 - Config.Upgrades.books.less or 1))
        W.save()
        W.note('', 'dirty', amount) -- without a name: the owner has the books, and the police could read them
    end
    local R, now = Config.Reputation, os.time()
    if R and amount >= R.launderFrom and (not repAt[cid] or now - repAt[cid] >= R.launderMinutes * 60) then
        repAt[cid] = now
        W.reputation(src, R.launder, 'crime_carwash')
    end
    W.log(Config.LogLaunder, 'launder', src, 'Dirty money brought', amount >= Config.LogAlert and 'alert' or 'warn', { { name = 'Amount', value = '$' .. amount }, { name = 'Gets back', value = '$' .. b.back }, { name = 'Taken by', value = b.kind == 'wash' and 'the car wash' or 'the man outside' } })
    return { ok = true, msg = 'laundering', args = { b.back, math.ceil((b.ready - now) / 60) } }
end)

W.on('collect', function(src)
    local cid, err = talk(src)
    if not cid then return fail(err) end
    local now, total, taken = os.time(), 0, {}
    for id, b in pairs(batches) do
        if type(id) == 'number' and b.citizenid == cid and b.ready <= now and b.cut == 0 then taken[#taken + 1] = b total = total + b.back end
    end
    if #taken == 0 then return fail('err_not_ready') end
    for _, b in ipairs(taken) do batches[b.id] = nil end -- before paying, so nothing is ever paid twice
    local function back() for _, b in ipairs(taken) do batches[b.id] = b end end
    local marks, ids = {}, {}
    for i, b in ipairs(taken) do marks[i], ids[i] = '?', b.id end
    local ok, n = pcall(MySQL.update.await, 'DELETE FROM rsg_carwash_batches WHERE id IN (' .. table.concat(marks, ', ') .. ')', ids)
    if not ok or not n then back() return fail('err_generic') end
    if core:GetCitizenId(src) ~= cid or not core:AddMoney(src, 'cash', total, 'transfer:launder') then
        if not core:OfflineMoney(cid, 'cash', total, 'transfer:launder') then -- they left just now, or can hold no more
            for _, b in ipairs(taken) do
                b.id = MySQL.insert.await('INSERT INTO rsg_carwash_batches (citizenid, kind, amount, back, cut, ready) VALUES (?, ?, ?, ?, ?, ?)', { cid, b.kind, b.amount, b.back, 0, b.ready })
                batches[b.id] = b
            end
        end
        return fail('err_generic')
    end
    W.log(Config.LogLaunder, 'collect', src, 'Washed money collected', total >= Config.LogAlert and 'alert' or 'success', { { name = 'Amount', value = '$' .. total } })
    return { ok = true, msg = 'collected', args = { total } }
end)

-- Batches that are done: the owner gets the cut, the one who brought it a message.
function W.tickBatches(now)
    local got = 0
    for id, b in pairs(batches) do
        if type(id) == 'number' and b.ready <= now then
            if b.cut > 0 then
                got, b.cut = got + b.cut, 0
                MySQL.update('UPDATE rsg_carwash_batches SET cut = 0 WHERE id = ?', { id })
            end
            if not b.told and W.srcOf[b.citizenid] then
                b.told = true
                W.notify(W.srcOf[b.citizenid], 'money_ready', 'success', b.back)
            end
        end
    end
    if got > 0 and W.owned() then
        W.d.safe = W.d.safe + got
        W.save()
        W.note('', 'cut', got)
    end
end
function W.allReady()
    for _, b in pairs(batches) do b.ready = math.min(b.ready, os.time()) end
    MySQL.update('UPDATE rsg_carwash_batches SET ready = LEAST(ready, ?)', { os.time() })
    W.tickBatches(os.time())
end
function W.batchesToStreet()
    for _, b in pairs(batches) do b.kind, b.cut = 'street', 0 end
    MySQL.update("UPDATE rsg_carwash_batches SET kind = 'street', cut = 0")
end
function W.forget(cid)
    for id, b in pairs(batches) do if b.citizenid == cid then batches[id] = nil W.ledger(cid, 'dirty', -b.back, 'character:deleted') end end
    MySQL.update('DELETE FROM rsg_carwash_batches WHERE citizenid = ?', { cid })
end
-- The police take everything the car wash has. Returns what it was worth and whose it was.
function W.seize()
    local total, whose = 0, {}
    for id, b in pairs(batches) do
        if type(id) == 'number' and b.kind == 'wash' then
            batches[id] = nil
            total, whose[b.citizenid] = total + b.back, (whose[b.citizenid] or 0) + b.back
            W.ledger(b.citizenid, 'dirty', -b.back, 'launder:seized')
        end
    end
    MySQL.update("DELETE FROM rsg_carwash_batches WHERE kind = 'wash'")
    return total, whose
end
