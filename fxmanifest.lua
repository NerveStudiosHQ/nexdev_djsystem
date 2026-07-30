fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'nexdev_djsystem'
author 'NEX.dev (donk)'
description 'Synchronised positional DJ system with YouTube + direct media playback, club effects, soundboard, playlists and an in-game location creator.'
version '1.0.0'

-- The locale module is loaded by shared/sh_locale.lua rather than declared here, because
-- `ox_lib 'locale'` picks the language from ox_lib's own source (the ox:locale convar, the
-- player's ox_lib setting) and would ignore Config.Locale.

ui_page 'web/dist/index.html'

shared_scripts {
    '@ox_lib/init.lua',
    'config/config.lua',
    'config/locations.lua',
    'config/effects.lua',
    'config/soundboard.lua',
    'shared/sh_locale.lua',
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
