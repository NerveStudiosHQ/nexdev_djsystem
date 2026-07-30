fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'nexdev_djsystem'
author 'NEX.dev (donk)'
description 'Synchronised positional DJ system with YouTube + direct media playback, club effects, soundboard, playlists and an in-game location creator.'
version '1.0.0'

-- Loads ox_lib's locale module and reads locales/<lang>.json on both sides before any of
-- our scripts run, so the global `locale()` is always there when a string is translated.
ox_lib 'locale'

ui_page 'web/dist/index.html'

shared_scripts {
    '@ox_lib/init.lua',
    'config/config.lua',
    'config/locations.lua',
    'config/effects.lua',
    'config/soundboard.lua',
    'shared/sh_utils.lua',
    'shared/sh_validation.lua',
    'shared/sh_framework.lua',
}

client_scripts {
    'client/cl_framework.lua',
    'client/cl_main.lua',
    'client/cl_nui.lua',
    'client/cl_xsound.lua',
    'client/cl_audio.lua',
    'client/cl_booth.lua',
    'client/cl_effects.lua',
    'client/cl_soundpoints.lua',
    'client/cl_creator.lua',
    'client/cl_admin.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/sv_framework.lua',
    'server/sv_security.lua',
    'server/sv_permissions.lua',
    'server/sv_database.lua',
    'server/sv_state.lua',
    'server/sv_main.lua',
    'server/sv_playlists.lua',
    'server/version_check.lua',
}

files {
    'web/dist/index.html',
    'web/dist/**/*',
    'locales/*.json',
}

dependencies {
    'ox_lib',
    'oxmysql',
}
