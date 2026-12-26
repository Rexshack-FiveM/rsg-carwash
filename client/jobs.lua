-- The pickup job: the route to the customer, washing the car by hand, the repair, and the way back. The server knows every step.
local J = Config.Job
local job, blip, blipKey
local dirt = nil      -- how dirty the car is: 15 is the game's own dirtiest
local SCRUB = { 'timetable@floyd@clean_kitchen@base', 'base' }
local SPONGE = 'prop_sponge_01'
local SIDES = { { 0.0, 1.0 }, { -1.0, 0.0 }, { 0.0, -1.0 }, { 1.0, 0.0 } } -- front, left, back, right

local function route(key, pos, label)
    if blipKey == key then return end
    if blip and DoesBlipExist(blip) then RemoveBlip(blip) end
    blip, blipKey = nil, key
    if not key then return end
    blip = AddBlipForCoord(pos.x, pos.y, pos.z)
    SetBlipSprite(blip, 1)
    SetBlipColour(blip, 5)
    SetBlipRoute(blip, true)
    SetBlipRouteColour(blip, 5)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(label)
    EndTextCommandSetBlipName(blip)
end
local function entity(net)
    if not net or not NetworkDoesNetworkIdExist(net) then return end
    local e = NetworkGetEntityFromNetworkId(net)
    return e ~= 0 and DoesEntityExist(e) and e or nil
end
-- The car is made by the server a little above the ground, with its engine off.
local function settle(car)
    if not NetworkHasControlOfEntity(car) or not HasCollisionLoadedAroundEntity(car) then return false end
    SetVehicleOnGroundProperly(car)
    return true
end
local function startEngine(car)
    local fuel = tonumber(Entity(car).state.fuel)
    if (fuel and fuel <= 0) or GetVehicleEngineHealth(car) <= 0 then return end
    SetVehicleNeedsToBeHotwired(car, false)
    SetVehicleUndriveable(car, false)
    SetVehicleEngineOn(car, true, false, false)
end
local function control(car)
    local limit = GetGameTimer() + 1500
    while not NetworkHasControlOfEntity(car) and GetGameTimer() < limit do NetworkRequestControlOfEntity(car) Wait(50) end
    return NetworkHasControlOfEntity(car)
end
-- Where the worker stands to wash a side, and where the hood is.
local function side(car, i)
    local min, max = GetModelDimensions(GetEntityModel(car))
    local s = SIDES[i]
    return GetOffsetFromEntityInWorldCoords(car, s[1] * (max.x + 0.55), s[2] * ((s[2] > 0 and max.y or -min.y) + 0.55), 0.0)
end

---------------------------------------------------------------- work at the car
-- Stands there for so many seconds. False when the player walked off or stopped it with X.
local function busyFor(car, at, seconds, key)
    local ped, till = PlayerPedId(), GetGameTimer() + seconds * 1000
    while GetGameTimer() < till do
        C.help(key, math.ceil((till - GetGameTimer()) / 1000))
        if C.dead() or not job or not DoesEntityExist(car) or IsPedRagdoll(ped) or #(GetEntityCoords(ped).xy - at.xy) > 2.5 or IsControlJustPressed(0, 73) then return false end
        Wait(0)
    end
    return true
end
local function face(ped, car, at)
    local p = GetEntityCoords(car)
    SetEntityHeading(ped, GetHeadingFromVector_2d(p.x - at.x, p.y - at.y))
end
local function work(what)
    if C.busy or C.moving or not job or job.stage ~= 'work' or C.dead() then return end
    local car = entity(job.net)
    if not car then return end
    C.busy = true
    local ped, id = PlayerPedId(), job.id
    local at = GetEntityCoords(ped)
    face(ped, car, at)
    local sponge
    if what == 'side' then
        if C.dict(SCRUB[1]) then TaskPlayAnim(ped, SCRUB[1], SCRUB[2], 4.0, -4.0, -1, 1, 0.0, false, false, false) else TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_MAID_CLEAN', 0, true) end
        local hash = C.model(SPONGE)
        if hash then
            sponge = CreateObject(hash, at.x, at.y, at.z, true, true, false) -- networked, so others see it
            SetModelAsNoLongerNeeded(hash)
            if sponge ~= 0 then
                SetEntityCollision(sponge, false, false)
                AttachEntityToEntity(sponge, ped, GetPedBoneIndex(ped, 28422), 0.0, 0.0, -0.01, 90.0, 0.0, 0.0, true, true, false, true, 1, true)
            end
        end
    else TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_WELDING', 0, true) end
    local done = busyFor(car, at, what == 'side' and J.scrub or J.repair, what == 'side' and 'help_scrub' or 'help_repair')
    ClearPedTasks(ped)
    if sponge and DoesEntityExist(sponge) then DeleteEntity(sponge) end
    if done and job and job.id == id and C.request('task', id, what) then
        if control(car) then
            if what == 'side' then
                dirt = math.max(0.0, (dirt or 15.0) - 3.75)
                SetVehicleDirtLevel(car, dirt)
            else
                local was = dirt or GetVehicleDirtLevel(car)
                SetVehicleFixed(car)
                SetVehicleEngineHealth(car, 1000.0)
                SetVehicleBodyHealth(car, 1000.0)
                SetVehicleDirtLevel(car, was)
            end
        end
    end
    C.busy = false
end

---------------------------------------------------------------- the job
local function arrow(at, height, size) DrawMarker(2, at.x, at.y, at.z + height, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, size, size, size, 45, 212, 191, 190, true, false, 2, false, nil, nil, false) end

local function loop(id)
    local settled, tries, nextSlow, nextTry, shown, spotKey = false, 0, 0, 0, nil, nil
    local target
    dirt = nil
    while job and job.id == id do
        local wait, now, ped = 250, GetGameTimer(), PlayerPedId()
        local home, car = Customers[job.place], entity(job.net)
        local driver = car and GetPedInVehicleSeat(car, -1) == ped
        local dest = job.stage == 'bring' and Places.bay or job.stage == 'back' and home or nil
        if now >= nextSlow then
            nextSlow = now + 250
            if car and not settled then
                settled = settle(car)
                if settled and job.stage == 'fetch' then dirt = 15.0 SetVehicleDirtLevel(car, dirt) end
            end
            local key
            if job.stage == 'work' then
                route(nil)
                key = 'job_work'
            elseif dest and driver then
                route(job.stage, dest, L(job.stage == 'back' and 'blip_customer' or 'wash_name'))
                key = 'job_' .. job.stage
            elseif car then
                local p = GetEntityCoords(car)
                route(('car%d,%d'):format(p.x // 20, p.y // 20), p, L('blip_car'))
                key = job.stage == 'fetch' and 'job_get_in' or 'job_car'
            else
                route('fetch', home, L('blip_customer'))
                key = 'job_fetch'
            end
            local hurt = job.stage == 'work' and car and not job.fixed and math.min(GetVehicleBodyHealth(car), GetVehicleEngineHealth(car)) < J.hurt
            local line = key .. job.sides .. tostring(hurt)
            if line ~= shown then
                shown = line
                C.hud('job', { title = L('ui_job'), text = L(key), count = job.stage == 'work' and L('job_sides', job.sides, #SIDES) or nil, left = hurt and L('job_hurt') or nil })
            end
            if driver then
                if GetIsVehicleEngineRunning(car) then tries = 15 -- from now on the worker may switch it off
                elseif tries < 15 or IsControlPressed(0, 71) then tries = tries + 1 startEngine(car) end
            end
            -- Where to stand and what can be done there.
            local want = job.stage == 'work' and car and not IsPedInAnyVehicle(ped, true) and ('%d%s'):format(job.sides, tostring(hurt)) or nil
            if want ~= spotKey then
                spotKey, target = want, nil
                C.removeSpot('side')
                if want and job.sides < #SIDES then
                    target = side(car, job.sides + 1)
                    local options = { { name = 'scrub', label = 'target_scrub', icon = 'fa-solid fa-soap', can = function() return job ~= nil and job.stage == 'work' end, act = function() work('side') end } }
                    if hurt then table.insert(options, 1, { name = 'repair', label = 'target_repair', icon = 'fa-solid fa-wrench', can = function() return job ~= nil and job.stage == 'work' and not job.fixed end, act = function() work('repair') end }) end
                    C.addSpot('side', { pos = target, radius = 1.3, dist = Config.Reach, first = true, options = options })
                end
            end
        end
        if target and job.stage == 'work' then
            wait = 0
            if not C.busy then arrow(target, 1.4, 0.4) end
        elseif car and not driver and #(GetEntityCoords(ped) - GetEntityCoords(car)) < 40.0 and job.stage ~= 'work' then
            wait = 0
            arrow(GetEntityCoords(car), 1.9, 0.6)
        elseif driver and dest and #(GetEntityCoords(car).xy - dest.xy) < 40.0 then
            wait = 0
            DrawMarker(1, dest.x, dest.y, dest.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 5.0, 5.0, 0.8, 45, 212, 191, 110, false, false, 2, false, nil, nil, false)
            if #(GetEntityCoords(car).xy - dest.xy) < J.stop then
                if GetEntitySpeed(car) > 1.0 then C.help('help_stop')
                elseif now >= nextTry then
                    nextTry = now + 3000
                    local what = job.stage == 'bring' and 'arrive' or 'deliver'
                    CreateThread(function()
                        Wait(500) -- the server has to see where the car stands
                        if job and job.id == id and C.request(what, id) and what == 'arrive' then TaskLeaveVehicle(ped, car, 0) end
                    end)
                end
            end
        end
        Wait(wait)
    end
    C.removeSpot('side')
end

local function stop()
    local car, ped = job and entity(job.net), PlayerPedId()
    job = nil
    route(nil)
    C.hud('job', nil)
    if car and IsPedInVehicle(ped, car, false) then TaskLeaveVehicle(ped, car, 0) end
end
RegisterNetEvent('rsg-carwash:client:job', function(new)
    if not new then if job then stop() end return end
    local fresh = not job or job.id ~= new.id
    job = new
    if fresh then CreateThread(function() loop(new.id) end) end
end)

-- Back at the character screen.
AddEventHandler('rsg-core:client:dataChanged', function(data) if not data and job then stop() end end)
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if blip then RemoveBlip(blip) end
    if C.busy then ClearPedTasks(PlayerPedId()) end
end)
