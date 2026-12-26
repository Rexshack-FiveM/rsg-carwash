-- Inside the office: the laptop, the money that is being washed (for the police) and the way out.
local built = false

local function fade(out)
    if out then DoScreenFadeOut(400) else DoScreenFadeIn(600) end
    local limit = GetGameTimer() + 1500
    while not (out and IsScreenFadedOut() or not out and IsScreenFadedIn()) and GetGameTimer() < limit do Wait(0) end
end

-- Moves the player and waits until the floor is there, so nobody falls through the map.
local function put(x, y, z, heading, interior)
    local ped = PlayerPedId()
    ClearPedTasksImmediately(ped)
    FreezeEntityPosition(ped, true)
    RequestCollisionAtCoord(x, y, z)
    SetEntityCoordsNoOffset(ped, x, y, z, false, false, false)
    SetEntityHeading(ped, heading)
    SetGameplayCamRelativeHeading(0.0)
    local limit = GetGameTimer() + 8000
    while GetGameTimer() < limit do
        local id = interior and GetInteriorAtCoords(x, y, z) or 0
        if (not interior or id ~= 0 and IsInteriorReady(id)) and HasCollisionLoadedAroundEntity(ped) then break end
        RequestCollisionAtCoord(x, y, z)
        Wait(50)
    end
    FreezeEntityPosition(ped, false)
end

---------------------------------------------------------------- spots
local function here() return C.inside end
-- An officer searches the office. The server looks at how long it took.
local function search()
    if C.busy then return end
    C.busy = true
    local res = C.request('raid')
    if res then
        local ped = PlayerPedId()
        TaskStartScenarioInPlace(ped, 'PROP_HUMAN_BUM_BIN', 0, true)
        local till, stopped = GetGameTimer() + res.seconds * 1000, false
        while GetGameTimer() < till do
            C.help('help_search', math.ceil((till - GetGameTimer()) / 1000))
            if C.dead() or not C.inside or #(GetEntityCoords(ped) - Room.money) > Config.Reach + 2.0 or IsControlJustPressed(0, 73) then stopped = true break end
            Wait(0)
        end
        ClearPedTasks(ped)
        if not stopped then
            res = C.request('raidDone')
            if res then C.notify(res.msg, 'success', table.unpack(res.args or {})) end
        end
    end
    C.busy = false
end
local function addSpots()
    C.addSpot('laptop', { pos = Room.desk, radius = 0.8, dist = Config.Reach, options = {
        { name = 'laptop', label = 'target_laptop', icon = 'fa-solid fa-laptop', can = function() return here() and C.role ~= nil end, act = function() C.openPage('page') end } } })
    C.addSpot('money', { pos = Room.money, radius = 0.9, dist = Config.Reach, options = {
        { name = 'money', label = 'target_search', icon = 'fa-solid fa-magnifying-glass', can = function() return here() and C.warrant end, act = search } } })
    C.addSpot('exit', { pos = Room.exit + vector3(0.0, 0.0, 1.0), radius = 1.0, dist = Config.Reach, options = {
        { name = 'exit', label = 'target_exit', icon = 'fa-solid fa-door-open', can = here, act = function() C.request('leave') end } } })
end
local function loop()
    while C.inside do
        local e = Room.exit
        DrawMarker(1, e.x, e.y, e.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.7, 0.7, 0.2, 96, 165, 250, 110, false, false, 2, false, nil, nil, false)
        if C.warrant then DrawMarker(2, Room.money.x, Room.money.y, Room.money.z + 0.7, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.3, 0.3, 0.3, 251, 146, 60, 190, true, false, 2, false, nil, nil, false) end
        Wait(0)
    end
end

---------------------------------------------------------------- in and out
local function reset()
    C.inside = false
    if built then for _, name in ipairs({ 'laptop', 'money', 'exit' }) do C.removeSpot(name) end end
    built = false
end

RegisterNetEvent('rsg-carwash:client:enter', function()
    C.closePage()
    C.moving, C.inside = true, true
    fade(true)
    put(Room.exit.x, Room.exit.y, Room.exit.z + 1.0, Room.entry, true)
    C.moving = false
    if not C.inside then return fade(false) end -- sent out again meanwhile
    built = true
    addSpots()
    fade(false)
    loop()
end)
RegisterNetEvent('rsg-carwash:client:leave', function()
    C.closePage()
    reset()
    C.moving = true
    fade(true)
    put(Places.outside.x, Places.outside.y, Places.outside.z + 1.0, Places.outside.w, false)
    C.moving = false
    fade(false)
end)
RegisterNetEvent('rsg-carwash:client:gone', function() -- somewhere else already
    C.closePage()
    reset()
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    local was = C.inside
    reset()
    if not was then return end
    FreezeEntityPosition(PlayerPedId(), false)
    SetEntityCoordsNoOffset(PlayerPedId(), Places.outside.x, Places.outside.y, Places.outside.z + 1.0, false, false, false)
    DoScreenFadeIn(0)
end)
