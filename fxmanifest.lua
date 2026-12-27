fx_version 'cerulean'
game 'gta5'
name 'rsg-hunting'
author 'RexShack'
version '1.2.0'
repository 'https://github.com/Rexshack-FiveM/rsg-hunting'
description 'RSG hunting for FiveM for GTA V Enhanced: stalk elk, boar, coyotes and mountain lions with the wind in mind, skin them and sell the catch'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua', 'shared/locations.lua' }
client_scripts { 'client/main.lua', 'client/animals.lua', 'client/tracks.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', '@rsg-core/shared/economy.lua', 'server/main.lua', 'server/animals.lua' }
ui_page 'html/index.html'
files { 'html/*', 'locales/*.json' }
dependencies { 'rsg-core', 'rsg-inventory', 'oxmysql' }
