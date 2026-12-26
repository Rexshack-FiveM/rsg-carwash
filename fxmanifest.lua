fx_version 'cerulean'
game 'gta5'
name 'rsg-carwash'
author 'RexShack'
version '1.0.1'
repository 'https://github.com/Rexshack-FiveM/rsg-carwash'
description 'RSG car wash for FiveM for GTA V Enhanced: one player owned car wash with staff and pickup jobs, that also washes dirty money, until the police come for it'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua', 'shared/places.lua' }
client_scripts { 'client/main.lua', 'client/page.lua', 'client/inside.lua', 'client/jobs.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', '@rsg-core/shared/economy.lua', 'server/main.lua', 'server/room.lua', 'server/launder.lua', 'server/company.lua', 'server/jobs.lua', 'server/raids.lua' }
ui_page 'html/index.html'
files { 'html/*', 'locales/*.json' }
dependencies { 'rsg-core', 'oxmysql' }
