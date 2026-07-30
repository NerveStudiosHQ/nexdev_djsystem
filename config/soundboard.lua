--[[
    nexdev_djsystem — config/soundboard.lua

    ###########################################################################################
    #                                                                                         #
    #   REPLACE EVERY URL BELOW BEFORE GOING LIVE.                                            #
    #                                                                                         #
    #   The https://cdn.yourserver.com/... addresses are placeholders and resolve to nothing. #
    #   Host your own audio files and point these entries at them. Requirements:              #
    #     * https only (http, data:, blob: and file: are rejected by the validator)           #
    #     * the path must end in .mp3 .ogg .wav .m4a .aac .flac .opus or .webm                #
    #     * the host must be publicly resolvable — private, loopback, .local, .internal and   #
    #       cloud metadata addresses are rejected                                             #
    #     * keep the clips short (< 5 s) and normalised; they play on top of the music        #
    #                                                                                         #
    #   Do not hotlink other people's files. Use audio you have the right to distribute.      #
    #                                                                                         #
    ###########################################################################################

    Entry shape:
        key       ^[a-z0-9_]+$, unique — this is what the client sends to the server
        label     button text, sentence case
        icon      react-icons/hi2 export name rendered on the button
        url       https direct media URL (validated exactly like a queued track)
        volume    0..1 one-shot gain, applied on top of the location master volume
        category  grouping tab in the UI: 'Hype' | 'Transitions' | 'Effects' | 'Voice'

    Order matters: the UI renders the array in this order, grouped by category.
]]

Config.Soundboard = {
    -- ---------------------------------------------------------------------------------------
    -- Hype
    -- ---------------------------------------------------------------------------------------
    { key = 'airhorn',      label = 'Air horn',       icon = 'HiSpeakerWave',    url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/airhorn.mp3',      volume = 0.80, category = 'Hype' },
    { key = 'airhorn_trio', label = 'Triple horn',    icon = 'HiMegaphone',      url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/airhorn_trio.mp3', volume = 0.75, category = 'Hype' },
    { key = 'crowd_cheer',  label = 'Crowd cheer',    icon = 'HiHandRaised',     url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/crowd_cheer.mp3',  volume = 0.65, category = 'Hype' },
    { key = 'crowd_hey',    label = 'Crowd hey',      icon = 'HiUserGroup',      url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/crowd_hey.mp3',    volume = 0.70, category = 'Hype' },
    { key = 'applause',     label = 'Applause',       icon = 'HiHandThumbUp',    url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/applause.mp3',     volume = 0.60, category = 'Hype' },
    { key = 'fireworks',    label = 'Fireworks',      icon = 'HiSparkles',       url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/fireworks.mp3',    volume = 0.70, category = 'Hype' },

    -- ---------------------------------------------------------------------------------------
    -- Transitions
    -- ---------------------------------------------------------------------------------------
    { key = 'riser',        label = 'Riser',          icon = 'HiArrowTrendingUp', url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/riser.mp3',       volume = 0.65, category = 'Transitions' },
    { key = 'downlifter',   label = 'Downlifter',     icon = 'HiArrowTrendingDown', url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/downlifter.mp3', volume = 0.65, category = 'Transitions' },
    { key = 'impact',       label = 'Impact hit',     icon = 'HiBolt',           url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/impact.mp3',       volume = 0.75, category = 'Transitions' },
    { key = 'reverse_cymbal', label = 'Reverse cymbal', icon = 'HiArrowUturnLeft', url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/reverse_cymbal.mp3', volume = 0.60, category = 'Transitions' },
    { key = 'record_stop',  label = 'Record stop',    icon = 'HiStop',           url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/record_stop.mp3',  volume = 0.70, category = 'Transitions' },
    { key = 'rewind',       label = 'Tape rewind',    icon = 'HiBackward',       url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/rewind.mp3',       volume = 0.65, category = 'Transitions' },

    -- ---------------------------------------------------------------------------------------
    -- Effects
    -- ---------------------------------------------------------------------------------------
    { key = 'siren',        label = 'Rave siren',     icon = 'HiBellAlert',      url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/siren.mp3',        volume = 0.65, category = 'Effects' },
    { key = 'laser_zap',    label = 'Laser zap',      icon = 'HiSignal',         url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/laser_zap.mp3',    volume = 0.55, category = 'Effects' },
    { key = 'vinyl_scratch', label = 'Vinyl scratch', icon = 'HiArrowPath',      url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/vinyl_scratch.mp3', volume = 0.70, category = 'Effects' },
    { key = 'sub_drop',     label = 'Sub drop',       icon = 'HiSpeakerXMark',   url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/sub_drop.mp3',     volume = 0.80, category = 'Effects' },
    { key = 'glass_break',  label = 'Glass break',    icon = 'HiBeaker',         url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/glass_break.mp3',  volume = 0.60, category = 'Effects' },
    { key = 'camera_flash', label = 'Camera flash',   icon = 'HiCamera',         url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/camera_flash.mp3', volume = 0.50, category = 'Effects' },

    -- ---------------------------------------------------------------------------------------
    -- Voice
    -- ---------------------------------------------------------------------------------------
    { key = 'drop_it',      label = 'Drop it',        icon = 'HiMicrophone',     url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/drop_it.mp3',      volume = 0.70, category = 'Voice' },
    { key = 'here_we_go',   label = 'Here we go',     icon = 'HiChatBubbleLeftRight', url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/here_we_go.mp3', volume = 0.70, category = 'Voice' },
}

-- Milliseconds a player must wait between soundboard triggers, on top of the
-- Config.Security.rateLimits.soundboard token bucket. Enforced server-side per player and
-- per location so two DJs cannot machine-gun the same clip.
Config.SoundboardCooldown = 1500

-- Returns the soundboard entry for `key`, or nil. The server uses this to resolve a key into
-- a URL — clients never send URLs for soundboard playback, only keys.
function Config.GetSoundboardEntry(key)
    if type(key) ~= 'string' then return nil end
    for i = 1, #Config.Soundboard do
        local entry = Config.Soundboard[i]
        if entry.key == key then return entry end
    end
    return nil
end
