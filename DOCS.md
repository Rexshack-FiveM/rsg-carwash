# rsg-carwash: documentation

Version 1.1.0. Places come from the game's scripts `am_mp_sb_car_wash.c` and `fm_content_car_wash_detailing.c`. The server decides about money, places, times and heat; the client shows them.

## Files
| File | What it does |
|---|---|
| `shared/config.lua`, `shared/places.lua` | Settings; the door, the bay, the office and 20 customers |
| `server/main.lua` | The state, the good name and the heat, customers who come by themselves, exports, staff command |
| `server/company.lua` | The page: buying, selling, safe, upgrades, team |
| `server/launder.lua` | Bringing and collecting dirty money |
| `server/jobs.lua` | Pickup jobs |
| `server/raids.lua` | Tip, warrant and search |
| `server/room.lua` | The office (routing bucket 47001) |
| `client/*.lua`, `html/` | Door, man, office, pickup job, page |

## Settings
| Setting | Meaning |
|---|---|
| `Price`, `SellBack`, `MaxTeam`, `BlockedJobs` | $180,000 before tax; half of it back when sold; 8 workers; police and medics on duty are kept out |
| `Upgrades` | `polish` $40,000 (+25% for the business), `machine` $60,000 (+$50,000 at the same time), `books` $80,000 (30% less heat) |
| `Trade`, `Name` | Every 10 minutes customers bring $20 to $80, depending on the good name; what raises and lowers it |
| `PlayerWash` | 80% of what players pay at the wash next door (`innocence` in rsg-customs), without the tax |
| `Job` | Pay $70 + $14 for each km + a tip of up to $45; $60 for the safe; five jobs at the same time |
| `Launder` | Minimum $100, $25,000 for each person and $50,000 for all at the same time, 20% lost, 10% for the owner; `street`: the man on his own |
| `Heat` | What raises and lowers it, when the police hear of it, and when it opens again |
| `Raid` | Grade for a warrant (1), 30 minutes, 10 seconds to search, 12 hours until the next, closed for 60 minutes, reward 10% up to $1,000 |
| `Reputation` | 2 `citizen` for a pickup job; 1 `street` and -1 `citizen` for $1,000 or more of dirty money, at most once an hour |

`Config.Raid.enabled = false` keeps the police out. The heat still closes the car wash at 100%.

## Rules
- The terms are fixed when the money is handed over. If the car wash is sold or taken back, what is being washed stays with the man outside and can be collected as agreed; only the owner's share is gone.
- A warrant needs heat of 75%, 12 hours since the last raid, and at least one person of the car wash, or with money in it, online. Officers who belong to the car wash or have money in it hear nothing. The answer to `/washwarrant` does not say what is missing. The owner is not told, but cannot sell the car wash while there is a warrant.
- A raid also takes money that is ready but was not collected. Money the man washes on his own is safe.
- The history on the page never shows who brought dirty money.
- When a character is deleted, their money in the wash is gone, and a car wash they own is for sale again.

## Money (rsg-economy)
`shop:carwash`, `service:carwash_upgrade`, `refund:carwash`, `business:carwash` (out of the safe), `job:carwash` (pickup jobs, in the automatic balance at $900 an hour), `transfer:launder` (dirty in, clean out), `launder:loss` and `launder:seized` (dirty money that is gone). Seized money goes to the treasury; the officer's reward is `job:police`.

## Tables
`rsg_carwash` (one row: owner, price, state as JSON), `rsg_carwash_team`, `rsg_carwash_log`, `rsg_carwash_batches` (`amount` dirty, `back` clean, `cut` for the owner, `ready` as a time).

## For other resources
- `exports['rsg-carwash']:GetOwner()`: citizen ID or nil. `GetRole(src)`: `owner`, `team` or nil. `GetTaken()` and `TakeBack(key, owner)`: for rsg-admin.
- A crime of your own pays dirty money when its reason starts with `crime:`. Nothing else is needed. See `Config.DirtyMoney` in rsg-core.

## Commands
`/washleave`, `/washwarrant` (police), `/carwash ready | heat <0-100> | job <1-20> | release` (`rsg.admin`).

## Discord log
Channel `carwash`: `set rsg_webhook_carwash "..."`. Events: `bought`, `sold`, `released`, `upgrade`, `hire`, `fire`, `withdraw`, `launder`, `collect`, `job`, `warrant`, `raid`, `admin`. Switches: `Config.LogOwner`, `LogMoney`, `LogLaunder`, `LogJobs`, `LogRaids`, `LogAdmin`; `Config.LogAlert` is the amount from which dirty money is an alert.

## To check in game
Tested outside the game only. Look at:
1. Where the man stands (an estimate, `Places.man`), and that the door marker is at the office door.
2. The office: that it loads, where you stand when you come in, the laptop, the bags with money, the way out.
3. Customers' cars: whether they stand well at all 20 places (`/carwash job 1` to `20`). The game's script gives the customer's place; the car is put there.
4. Washing by hand: the animation with the sponge, whether you face the car, whether the dirt goes down on each side.
5. The repair, and that the server sees the repaired car.
6. The pay and the heat numbers.

## 1.0.1
The button to hand over dirty money works on the first press after typing an amount.

## 1.0.2: fixes
- The money of a sale or a refund is no longer lost when the owner leaves the server at that moment. Needs rsg-core 2.24.0.
- Dirty money that could not be put in the machine because of a database error always comes back too.
- Unused styles are gone.

## Owner on the map (1.1.0)
The icon on the map shows who owns the business: Hands On Car Wash (Mia Jones). It changes for everybody online as soon as it is bought, sold or taken back. `Config.BlipOwner` sets how it is written; `false` leaves the owner out. The server sends the name saved with the purchase (`owner_name`). Not tested in game yet.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store
