fx_version 'cerulean'
game 'gta5'

author 'MaxStorm03 & Envy'
description 'QBCore Trucking Delivery Job System'
version '1.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'joblist-config.lua'
}

client_scripts {
    'client/main.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'html/img/*'
}

lua54 'yes'