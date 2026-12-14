fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'aq-fishing'
description 'Fishing rod + bait fishing with catch minigame'
version '1.0.0'

ui_page 'html/index.html?v=3'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    'server/main.lua',
}

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
}

dependencies {
    'qb-core',
    'ps-inventory',
    'qb-target',
    'ox_lib',
}
