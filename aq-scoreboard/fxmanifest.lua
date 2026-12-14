fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'aq-scoreboard'
description 'Modern tech scoreboard (F12) — players, ping, services & businesses'
version '1.0.0'

shared_scripts {
    'config.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'html/images/logo.webp',
}

dependencies {
    'qb-core',
}
