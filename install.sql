-- ---------------------------------------------------------------------------------------------
-- nexdev_djsystem — database schema
--
-- You do NOT have to import this file manually. server/sv_database.lua runs DB.EnsureSchema()
-- on resource start and creates every table below if it is missing. This file is kept for
-- reference, for DBAs who prefer to provision schema out of band, and for backup/restore.
--
-- Engine: MySQL 5.7+ / MariaDB 10.3+ with oxmysql.
-- Charset: utf8mb4 so track titles containing emoji / CJK survive a round trip.
-- ---------------------------------------------------------------------------------------------

-- Locations created or edited in-game with the DJ location creator. Config.DefaultLocations
-- entries are NOT stored here — they stay in config/locations.lua and are merged at runtime.
-- `data` holds the JSON-encoded location table (see the location shape in the build contract).
CREATE TABLE IF NOT EXISTS `nexdev_djsystem_locations` (
  `id` VARCHAR(48) NOT NULL PRIMARY KEY,
  `label` VARCHAR(64) NOT NULL,
  `data` LONGTEXT NOT NULL,
  `created_by` VARCHAR(64) DEFAULT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Player playlists. `owner` is the stable framework identifier (license:... on standalone).
-- `shared` = 1 makes the playlist visible to every player at the same location.
-- `tracks` holds a JSON array of normalised track tables.
CREATE TABLE IF NOT EXISTS `nexdev_djsystem_playlists` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  `owner` VARCHAR(64) NOT NULL,
  `owner_name` VARCHAR(64) NOT NULL DEFAULT '',
  `location_id` VARCHAR(48) DEFAULT NULL,
  `name` VARCHAR(64) NOT NULL,
  `tracks` LONGTEXT NOT NULL,
  `shared` TINYINT(1) NOT NULL DEFAULT 0,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX `idx_owner` (`owner`), INDEX `idx_loc` (`location_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Audit trail. Every privileged or flagged action is written here when
-- Config.Security.logToConsole / webhook logging is enabled.
CREATE TABLE IF NOT EXISTS `nexdev_djsystem_logs` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  `identifier` VARCHAR(64) NOT NULL, `name` VARCHAR(64) NOT NULL DEFAULT '',
  `location_id` VARCHAR(48) DEFAULT NULL, `action` VARCHAR(32) NOT NULL,
  `detail` TEXT, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX `idx_ident` (`identifier`), INDEX `idx_created` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------------------------------
-- Optional maintenance: prune audit rows older than 30 days. Schedule from cron if you want it.
-- DELETE FROM `nexdev_djsystem_logs` WHERE `created_at` < DATE_SUB(NOW(), INTERVAL 30 DAY);
-- ---------------------------------------------------------------------------------------------
