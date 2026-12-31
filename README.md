# rsg-carwash

One player owned car wash for FiveM for GTA V Enhanced: Hands On Car Wash on Innocence Boulevard, with its office from the game's Money Fronts update. The owner hires staff, customers and players fill the safe, and criminals can have their dirty money washed, until the police come for it.

## How it works
- **Honest work.** Customers come by themselves (more of them when the good name is better), and players who drive through the wash next door (rsg-customs) pay into the safe. The team fetches customers' cars, washes them by hand, repairs them when needed and brings them back. The worker is paid at once, with a tip for a car without dents.
- **Dirty money.** Since rsg-core 2.22.0 every crime pays dirty money. Shops, banks, dealerships and estate agents do not take it.
- **Laundering.** Anybody brings dirty money to the man outside and collects clean cash later. 20% is lost, and half of that goes to the owner. It takes at least 10 minutes, and one more for every $500 above $5,000. The clock also runs while the player is offline.
- **The man works alone** when nobody owns the car wash, when the owner does not take dirty money, or when it is too hot. He keeps 35% and takes twice as long, so criminals are never stuck.
- **Heat.** Every $1,000 of dirty money adds 1%. A pickup job takes 6% away, a player who uses the wash 1%, and time a little. At 100% the car wash takes no dirty money and earns nothing by itself until it is back at 80%.
- **Police.** At 75% the officers on duty get a tip, and one of them can ask for a warrant with `/washwarrant`. They then search the office. All money that is in the wash is lost and goes to the treasury.

## Switch dirty money off
In `rsg-core/shared/config.lua` set `Config.DirtyMoney.Enabled = false`. Crimes pay ordinary cash again, dirty money that players still have turns into cash, and the car wash stays as an honest business. Money that is being washed can still be collected.

## Install
1. Update rsg-core (2.22.0), rsg-inventory (2.19.0) and rsg-economy (1.7.0) together. Needs oxmysql and rsg-ipl (its module `money_fronts` loads the office). rsg-customs 1.2.0, rsg-police, rsg-target, rsg-fuel, rsg-reputation 1.3.3, rsg-admin 1.15.0, rsg-cctv 1.0.2 and rsg-anticheat are used when they run.
2. Add `ensure rsg-carwash` to server.cfg after rsg-inventory and rsg-customs.
3. The tables are created by themselves. By hand: `sql/rsg-carwash.sql`.

Settings: `shared/config.lua`, places: `shared/places.lua`. Language: `setr rsg_locale "en"` (en, de, el, es, fr, ja, nl, pl, pt-br, ro).

To try it (permission `rsg.admin`): `/carwash ready` finishes all money that is being washed, `/carwash heat 80` sets the heat and forgets the last raid, `/carwash job [1-20]` starts a pickup job at that customer for somebody of the team, and `/carwash release` takes the car wash away from its owner. `/washleave` brings you outside when the door does not work.

See DOCS.md for details.

## Discord log
Channel `carwash`: `set rsg_webhook_carwash "https://discord.com/api/webhooks/..."` in server.cfg, or the default `rsg_webhook`. See DOCS.md for what is logged.

## 1.0.1
The button to hand over dirty money works on the first press after typing an amount.

## 1.0.2: fixes
- The money of a sale or a refund is no longer lost when the owner leaves the server at that moment. Needs rsg-core 2.24.0.
- Dirty money that could not be put in the machine because of a database error always comes back too.
- Unused styles are gone.

## 1.1.0: the owner on the map
The icon on the map shows who owns the business: Hands On Car Wash (Mia Jones). It changes for everybody online as soon as it is bought, sold or taken back. `Config.BlipOwner` sets how it is written; `false` leaves the owner out.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store

## License
Copyright (C) 2026 RexShack. Released under the [GNU General Public License v3.0](LICENSE) (GPLv3).
