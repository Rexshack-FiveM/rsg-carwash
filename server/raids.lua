-- The police: a tip when the heat is high, a warrant, and searching the office. What is being washed there is taken and goes to the treasury.
local core, fail, C = W.core, W.fail, Config.Raid
local warrant, asked = nil, {} -- warrant: until when; asked[src]: the last command
local acting = {}              -- [src] = when they began to search
local knows = {}               -- [src] = true: their page shows the warrant

-- The grade of somebody who is on duty with the police, or nil.
local function officer(src)
    local job = core:GetJob(src)
    if not job or job.name ~= C.job then return end
    if GetResourceState('rsg-police') == 'started' then
        local ok, on = pcall(function() return exports['rsg-police']:IsOnDuty(src) end)
        if not ok or on ~= true then return end
    end
    return tonumber(job.grade) or 0
end
-- People of the car wash and those with money in it are left out, so nobody warns their own people.
local function involved(cid)
    if W.role(cid) then return true end
    for _, b in pairs(W.batches) do if b.kind == 'wash' and b.citizenid == cid then return true end end
    return false
end
local function officers()
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        if officer(src) and not involved(core:GetCitizenId(src)) then list[#list + 1] = src end
    end
    return list
end
local function awake()
    local n = 0
    for cid in pairs(W.srcOf) do if involved(cid) then n = n + 1 end end
    return n >= C.online
end

function W.warrantOpen() return warrant ~= nil and warrant > os.time() and W.owned() end
function W.mayRaid(src) return W.warrantOpen() and officer(src) ~= nil and not involved(core:GetCitizenId(src)) end
local function refresh()
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        local now = W.mayRaid(src) or nil
        if knows[src] ~= now then
            knows[src] = now
            W.sendMine(src)
            local cid = core:GetCitizenId(src)
            if not now and W.inside[src] and not W.role(cid) then W.leave(src) end -- the time is up, or they went off duty
        end
    end
end
function W.endWarrant()
    if not warrant then return end
    warrant = nil
    W.guard(refresh)
end
function W.tip()
    if not C.enabled then return end
    for _, src in ipairs(officers()) do W.notify(src, 'police_tip', 'warn', C.command) end
end
CreateThread(function()
    while true do
        Wait(5000)
        if warrant and not W.warrantOpen() then warrant = nil end
        if warrant or next(knows) then W.guard(refresh) end
    end
end)
AddEventHandler('playerDropped', function() asked[source], acting[source], knows[source] = nil, nil, nil end)
AddEventHandler('rsg-core:server:playerUnloaded', function(src) acting[src], knows[src] = nil, nil end)

if not C.enabled then return end

RegisterCommand(C.command, function(src)
    if src == 0 or not W.ready or asked[src] and GetGameTimer() - asked[src] < 2000 then return end
    asked[src] = GetGameTimer()
    local cid, err = W.who(src)
    if not cid then return W.notify(src, err, 'error') end
    local grade = officer(src)
    if not grade or grade < C.grade then return W.notify(src, 'err_officer', 'error') end
    if W.warrantOpen() then return W.notify(src, 'err_warrant_open', 'info') end
    -- One answer for everything that is missing, so the command tells nothing about the car wash.
    if not W.owned() or W.d.heat < Config.Heat.police or involved(cid) or os.time() - W.d.raided < C.againHours * 3600 or not awake() then return W.notify(src, 'err_grounds', 'error') end
    warrant = os.time() + C.minutes * 60
    refresh()
    for _, id in ipairs(officers()) do W.notify(id, 'warrant', 'warn', C.minutes) end
    W.log(Config.LogRaids, 'warrant', src, 'Warrant for the car wash', 'warn')
end, false)

local function may(src)
    local cid, err = W.who(src)
    if not cid then return nil, err end
    if not W.mayRaid(src) then return nil, 'err_warrant' end
    if not W.inside[src] or not W.near(src, Room.money, Config.Reach + 2.5) then return nil, 'err_far' end
    return cid
end
W.on('raid', function(src)
    local cid, err = may(src)
    if not cid then return fail(err) end
    acting[src] = GetGameTimer()
    return { ok = true, seconds = C.seconds }
end)
W.on('raidDone', function(src)
    local took = acting[src] and GetGameTimer() - acting[src] or 0
    acting[src] = nil
    if took < C.seconds * 1000 - 400 or took > C.seconds * 1000 + 10000 then return fail('err_generic') end
    local cid, err = may(src)
    if not cid then return fail(err) end
    warrant = nil -- one search for each warrant
    local total, whose = W.seize()
    local d = W.d
    d.raided, d.closed = os.time(), os.time() + C.closedMinutes * 60
    W.heat(math.min(0, C.heatAfter - d.heat))
    W.save()
    W.note('', 'raid', total)
    local reward = math.min(C.rewardMax, math.floor(total * C.reward / 100))
    if total > reward then Economy.Deposit(total - reward, 'dirty money found by the police') end
    if reward > 0 then core:AddMoney(src, 'bank', reward, 'job:police') end
    W.tell('raided', 'error')
    for owner, sum in pairs(whose) do W.notify(W.srcOf[owner], 'raid_lost', 'error', sum) end
    W.log(Config.LogRaids, 'raid', src, 'Car wash searched by the police', 'alert', { { name = 'Found', value = '$' .. total }, { name = 'Reward', value = '$' .. reward } })
    refresh()
    return { ok = true, msg = total > 0 and 'raid_found' or 'raid_none', args = total > 0 and { total, reward } or nil }
end)
