-- The pickup job of the team: fetch a customer's car, bring it to the wash, wash it by hand, repair it when needed, and bring it back.
-- The server makes the car and knows every step: fetch, bring, work, back.
local core, fail, J = W.core, W.fail, Config.Job
local jobs, making, waits = {}, {}, {} -- jobs[citizenid]; making[citizenid]: the car is being made; waits[citizenid]: when they get another job
local nextId = 0
local SIDES = 4

local function remove(ent) if ent and DoesEntityExist(ent) then DeleteEntity(ent) end end
local function alive(j) return j.car ~= nil and DoesEntityExist(j.car) end
local function health(j) return math.min(GetVehicleBodyHealth(j.car), GetVehicleEngineHealth(j.car)) end
function W.jobCount() local n = 0 for _ in pairs(jobs) do n = n + 1 end return n end
function W.myJob(cid) return jobs[cid] end

local function picture(j)
    if not j then return nil end
    return { id = j.id, net = j.net, stage = j.stage, place = j.place, sides = j.sides, fixed = j.fixed }
end
function W.sendJob(src) TriggerClientEvent('rsg-carwash:client:job', src, picture(jobs[core:GetCitizenId(src) or ''])) end
local function send(j) local src = W.srcOf[j.cid] if src then TriggerClientEvent('rsg-carwash:client:job', src, picture(j)) end end

-- lost: the customer's car is gone or a wreck.
local function endJob(j, reason, lost, now)
    if jobs[j.cid] ~= j then return end
    jobs[j.cid] = nil
    waits[j.cid] = os.time() + (lost and J.lostWait or J.wait)
    if lost and W.owned() then
        W.addName(-Config.Name.wrecked)
        W.save()
    end
    local src = W.srcOf[j.cid]
    if src then
        TriggerClientEvent('rsg-carwash:client:job', src, nil)
        if reason then W.notify(src, reason, 'warn') end
    end
    if now then remove(j.car) else SetTimeout(6000, function() remove(j.car) end) end
end
function W.endJobOf(cid) if jobs[cid] then endJob(jobs[cid], 'job_cancelled') end end
function W.endJobs()
    local list = {}
    for cid in pairs(jobs) do list[#list + 1] = cid end
    for _, cid in ipairs(list) do W.endJobOf(cid) end
end

---------------------------------------------------------------- the car
-- Parked traffic is moved off a spot. False when a player's or a script's vehicle stands there.
local function clearSpot(at, radius)
    local parked = {}
    for _, v in ipairs(GetAllVehicles()) do
        if #(GetEntityCoords(v) - vector3(at.x, at.y, at.z)) < radius then
            local kind = GetEntityPopulationType(v) -- 2 to 5: made by the game itself
            if kind < 2 or kind > 5 or GetPedInVehicleSeat(v, -1) ~= 0 then return false end
            parked[#parked + 1] = v
        end
    end
    for _, v in ipairs(parked) do DeleteEntity(v) end
    return true
end
local function makeCar(at, model)
    local v = CreateVehicleServerSetter(joaat(model), 'automobile', at.x, at.y, at.z + 0.6, at.w)
    local tries = 0
    while (not v or v == 0 or not DoesEntityExist(v)) and tries < 40 do Wait(50) tries = tries + 1 end
    if not v or v == 0 or not DoesEntityExist(v) then return end
    SetVehicleNumberPlateText(v, ('%s%04d'):format(J.plate:sub(1, 4), math.random(0, 9999)))
    SetVehicleDoorsLocked(v, 1)
    if GetResourceState('rsg-fuel') == 'started' then exports['rsg-fuel']:SetFuel(v, J.fuel) else Entity(v).state:set('fuel', J.fuel, true) end
    return v
end
-- The worker comes near: the car is made now, so it does not stand around at a place where nobody is.
local function bringOut(j, src)
    local pos = W.posOf(src)
    if making[j.cid] or not pos or W.flat(pos, Customers[j.place]) > J.spawn then return end
    if not clearSpot(Customers[j.place], 3.5) then
        if W.flat(pos, Customers[j.place]) < 30.0 and os.time() - (j.told or 0) > 20 then
            j.told = os.time()
            W.notify(src, 'err_spot', 'warn')
        end
        return
    end
    making[j.cid] = true
    CreateThread(function()
        local ok, made = pcall(makeCar, Customers[j.place], j.model)
        making[j.cid] = nil
        if jobs[j.cid] ~= j then return remove(ok and made or nil) end
        if not ok or not made then return endJob(j, 'err_generic') end
        j.car, j.net, j.from, j.fromAt = made, NetworkGetNetworkIdFromEntity(made), GetEntityCoords(made), os.time()
        send(j)
    end)
end

---------------------------------------------------------------- the steps
-- at: a place for staff who test, or nil.
function W.startJob(src, at)
    local cid, err = W.who(src)
    if not cid then return fail(err) end
    if not W.role(cid) then return fail('err_access') end
    if W.blocked(src) then return fail('err_job') end
    if jobs[cid] or making[cid] then return fail('err_job_busy') end
    if W.jobCount() >= J.max then return fail('err_jobs_max') end
    local wait = (waits[cid] or 0) - os.time()
    if wait > 0 and not at then return fail('err_job_wait', wait) end
    nextId = nextId + 1
    local place = at or math.random(#Customers)
    if not at and place == W.lastPlace then place = place % #Customers + 1 end
    W.lastPlace = place
    local j = { id = nextId, cid = cid, name = W.nameOf(src), place = place, model = J.models[math.random(#J.models)], stage = 'fetch', sides = 0, fixed = false, started = os.time() }
    jobs[cid] = j
    send(j)
    return { ok = true, close = true, msg = 'job_started' }
end
W.on('work', function(src)
    local cid, err = W.mine(src)
    if not cid then return fail(err) end
    return W.startJob(src)
end)
W.on('jobCancel', function(src)
    local cid = core:GetCitizenId(src)
    if not cid or not jobs[cid] then return fail('err_no_job') end
    endJob(jobs[cid], 'job_cancelled')
    return { ok = true }
end)

local function mineNow(src, id, stage)
    local cid, err = W.who(src)
    if not cid then return nil, err end
    local j = jobs[cid]
    if not j or j.id ~= id or j.stage ~= stage or not alive(j) then return nil, 'err_no_job' end
    if W.blocked(src) then return nil, 'err_job' end
    return j
end
local function tooFast(src, j, pos)
    local dist, took = W.flat(j.from, pos), os.time() - j.fromAt
    if took + 1 >= dist / J.maxSpeed then return false end
    W.flag(src, ('car %dm in %ds'):format(math.floor(dist), took), 4)
    return true
end
local function driving(src, j) return GetPedInVehicleSeat(j.car, -1) == GetPlayerPed(src) end

local function finish(src, j)
    local good = math.max(0.0, math.min(1.0, (health(j) - 700) / 300))
    local km = W.flat(Customers[j.place], Places.bay) / 1000
    local pay = math.floor(Economy.Price('fare', math.floor(J.base + J.perKm * km + 0.5)))
    local tip = math.floor(Economy.Price('fare', math.max(1, math.floor(J.tip * good + 0.5))))
    if good <= 0 then tip = 0 end
    local house = math.floor(Economy.Price('fare', math.floor(J.house * W.more() + 0.5)))
    endJob(j)
    W.d.safe = W.d.safe + house
    W.addName(Config.Name.job * good)
    W.heat(-Config.Heat.job)
    W.save()
    W.note(j.name, 'job', house)
    if core:AddMoney(src, 'cash', pay + tip, 'job:carwash') then W.notify(src, tip > 0 and 'job_paid' or 'job_paid_none', 'success', pay, tip > 0 and tip or nil) end
    if Config.Reputation then W.reputation(src, Config.Reputation.job, 'job_carwash') end
    W.log(Config.LogJobs, 'job', src, 'Customer car washed', 'success', { { name = 'Pay and tip', value = ('$%d + $%d'):format(pay, tip) }, { name = 'For the safe', value = '$' .. house } })
end

-- The car stands at the wash.
W.on('arrive', function(src, id)
    local j, err = mineNow(src, id, 'bring')
    if not j then return fail(err) end
    local pos = GetEntityCoords(j.car)
    if not driving(src, j) or W.flat(pos, Places.bay) > J.stop + 3.0 then return fail('err_far') end
    if tooFast(src, j, pos) then return fail('err_generic') end
    j.stage, j.last = 'work', GetGameTimer()
    send(j)
    return { ok = true }
end)

-- One side is washed (what = 'side'), or the car is repaired ('repair'). The server looks at how long it took.
W.on('task', function(src, id, what)
    local j, err = mineNow(src, id, 'work')
    if not j then return fail(err) end
    if what ~= 'side' and what ~= 'repair' then return fail('err_generic') end
    local pos = GetEntityCoords(j.car)
    if W.flat(pos, Places.bay) > J.stop + 8.0 or not W.atPlace(src, pos, 6.0) then return fail('err_far') end
    local need = (what == 'side' and J.scrub or J.repair) * 1000 - 500
    if GetGameTimer() - j.last < need then return fail('err_wait') end
    if what == 'repair' then
        if j.fixed or health(j) >= J.hurt then return fail('err_no_repair') end
        j.fixed = true
    else j.sides = j.sides + 1 end
    j.last = GetGameTimer()
    if j.sides >= SIDES then j.stage, j.from, j.fromAt = 'back', pos, os.time() end
    send(j)
    return { ok = true }
end)

W.on('deliver', function(src, id)
    local j, err = mineNow(src, id, 'back')
    if not j then return fail(err) end
    local pos = GetEntityCoords(j.car)
    if not driving(src, j) or W.flat(pos, Customers[j.place]) > J.stop + 3.0 then return fail('err_far') end
    if tooFast(src, j, pos) then return fail('err_generic') end
    finish(src, j)
    return { ok = true }
end)

---------------------------------------------------------------- the clock
local function tick(j, now)
    if now - j.started > J.timeout then return endJob(j, 'job_late', j.stage ~= 'fetch') end
    local src = W.srcOf[j.cid]
    if src then j.alone = nil else
        j.alone = j.alone or now
        if now - j.alone > J.alone then endJob(j, nil, false, true) end
        return
    end
    if not j.car then return bringOut(j, src) end
    if not DoesEntityExist(j.car) then return endJob(j, 'job_lost', j.stage ~= 'fetch') end
    if now - j.fromAt > 10 and j.stage ~= 'fetch' and GetVehicleEngineHealth(j.car) <= 0 then return endJob(j, 'job_wrecked', true) end
    if j.stage == 'fetch' and driving(src, j) then
        j.stage, j.from, j.fromAt = 'bring', GetEntityCoords(j.car), now
        send(j)
    end
end
CreateThread(function()
    while true do
        Wait(1000)
        local list = {}
        for _, j in pairs(jobs) do list[#list + 1] = j end
        for _, j in ipairs(list) do W.guard(tick, j, os.time()) end
    end
end)
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, j in pairs(jobs) do remove(j.car) end
end)
