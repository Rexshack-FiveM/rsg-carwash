Config = {}

Config.AutoDatabase = true   -- create the tables on start (false: import sql/rsg-carwash.sql yourself)
Config.UseTarget = true      -- rsg-target; without it a marker and the E key are used
Config.DoorDistance = 2.5    -- metres from the door and from the man outside
Config.Reach = 2.2           -- metres from the things inside and from the car that is washed
-- Dirty money itself is switched on and off in rsg-core: Config.DirtyMoney.Enabled.

-- The business. There is one. Prices are in dollars, before rsg-economy's multipliers and tax.
Config.Price = 180000
Config.SellBack = 0.5        -- part of the price somebody gets back when selling it (upgrades are not paid back)
Config.MaxTeam = 8           -- workers the owner can hire
Config.BlockedJobs = { 'police', 'ambulance' } -- whoever is working one of these cannot buy the car wash, work in it or have money washed
Config.LeaveCommand = 'washleave' -- walks out of the office when the door does not work (false for none)
Config.Upgrades = {
    machine = { price = 60000, add = 50000 }, -- so much more dirty money at the same time
    books = { price = 80000, less = 0.3 },    -- an accountant: dirty money raises the heat by this part less
    polish = { price = 40000, more = 0.25 },  -- better products: customers pay the business this part more
}

-- Customers who drive in by themselves. What they bring depends on the good name of the wash (0 to 100), which grows with pickup jobs.
Config.Trade = { minutes = 10, low = 20, high = 80, safe = 50000 } -- dollars each time at 0 and at 100; they stop paying in when the safe holds this much
Config.Name = { start = 20, job = 4, wash = 0.5, lose = 0.5, wrecked = 5 }    -- what a pickup job and a player's wash add, what is lost each time (Trade.minutes) and for a customer's car that is lost
Config.PlayerWash = { site = 'innocence', share = 0.8, minutes = 10 } -- players who drive through the wash next door (rsg-customs): the part of the price (without tax) for the safe. minutes: how often one player counts for heat and name

-- The pickup job: fetch a customer's car, wash it by hand, repair it when needed, and bring it back.
Config.Job = {
    base = 70, perKm = 14, tip = 45,   -- for the worker. The tip shrinks with every dent
    house = 60,                        -- what the customer pays the business, into the safe
    max = 5,                           -- jobs at the same time
    wait = 30, lostWait = 600,         -- seconds until the same worker gets another job; the same after losing a customer's car
    timeout = 1800, alone = 240,       -- seconds until the job ends by itself; the same when the worker is offline
    scrub = 6, repair = 12,            -- seconds for one side of the car, and for the repair
    spawn = 160.0,                     -- metres: the car appears when the worker is this close
    stop = 7.0,                        -- metres from the bay and from the customer
    hurt = 950,                        -- below this body or engine health (of 1000) the car can be repaired
    maxSpeed = 75.0,                   -- metres a second; faster is refused and reported to rsg-anticheat
    plate = 'WASH', fuel = 70,
    models = { 'astron', 'asbo', 'kanjo', 'cheetah2', 'z190', 'voodoo2', 'growler', 'tailgater2', 'club', 'hustler', 'vigero2' }, -- the game's own list
}

-- Washing dirty money.
Config.Launder = {
    min = 100,
    most = 25000,            -- one person at the same time
    room = 50000,            -- everybody together at the same time (see the machine upgrade)
    loss = 20,               -- percent that is lost
    cut = 10,                -- percent for the owner, out of what is lost
    minutes = 10, perMinute = 500, -- at least so many minutes, and one more for every so many dollars above that
    -- The man outside takes money for himself while the car wash takes none: nobody owns it, the owner does not want it, or it is too hot.
    street = { loss = 35, most = 10000, minutes = 20, perMinute = 250 },
}

-- Heat: how much the tax office and the police suspect, in percent.
Config.Heat = {
    per1000 = 1.0,           -- for every $1,000 of dirty money
    job = 6.0,               -- a finished pickup job takes away
    wash = 1.0,              -- a player who drives through the wash
    trade = 0.5,             -- customers who come by themselves, each time (Trade.minutes)
    police = 75,             -- from here on the police get a tip, and can ask for a warrant
    reopen = 80,             -- at 100 the car wash takes no dirty money and earns nothing by itself until it is back at this
}

-- The police.
Config.Raid = {
    enabled = true,
    command = 'washwarrant',
    job = 'police', grade = 1,  -- lowest grade that can ask for a warrant. Every officer on duty can search
    minutes = 30,               -- how long a warrant is good for
    seconds = 10,               -- searching the office
    online = 1,                 -- so many people of the car wash, or with money in it, have to be online
    againHours = 12,            -- real hours until the next warrant
    closedMinutes = 60,         -- after a raid the car wash takes no dirty money for this long
    heatAfter = 30,             -- the heat after a raid
    reward = 10, rewardMax = 1000, -- percent of what was found for the officer, in dollars at most
}

Config.Reputation = { job = { citizen = 2 }, launder = { street = 1, citizen = -1 }, launderFrom = 1000, launderMinutes = 60 } -- needs rsg-reputation. false for none. launder: for at least so many dollars, once in so many minutes

Config.Blip = { sprite = 100, colour = 3, scale = 0.8 } -- everybody sees it. false for none
Config.BlipOwner = '%s (%s)' -- name on the map once it has an owner: the business, then the owner. false leaves the owner out

Config.LogRows = 30          -- lines of history on the page
Config.LogKeepDays = 30
Config.Ace = 'rsg.admin'
Config.TestCommand = 'carwash' -- staff: ready, heat, job or release (false for none)

-- Discord (channel carwash of rsg-core)
Config.LogOwner = true       -- buying, selling, upgrades and team
Config.LogMoney = true       -- the safe
Config.LogLaunder = true     -- dirty money brought and collected
Config.LogAlert = 20000      -- from this amount on with the level alert
Config.LogJobs = true        -- pickup jobs
Config.LogRaids = true       -- warrants and searches
Config.LogAdmin = true
