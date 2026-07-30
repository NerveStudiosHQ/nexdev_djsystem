# nexdev_djsystem

A synchronised, server-authoritative DJ and club music system for FiveM. Players hear the same
track at the same position, positioned in the world, with a club lighting rig, a soundboard,
saved playlists and an in-game location builder.

Built on `ox_lib`, `oxmysql`, `ox_target` and `ox_inventory`. Framework agnostic: ESX, QBCore,
Qbox, ox_core and standalone servers are all supported by the same build.

- Resource version: `1.0.0`
- Lua: 5.4 (`lua54 'yes'`)
- Interface: React 18.3 + Tailwind 3.4, built with Vite 5 and targeted at Chromium 103 (the
  browser FiveM's CEF actually runs)

---

## Contents

- [What it is](#what-it-is)
- [Feature list](#feature-list)
- [Requirements](#requirements)
- [Installation](#installation)
- [The database](#the-database)
- [Permissions and ace setup](#permissions-and-ace-setup)
- [Framework support](#framework-support)
- [Adding a location](#adding-a-location)
- [How the permission modes work](#how-the-permission-modes-work)
- [Soundboard setup](#soundboard-setup)
- [Typography](#typography)
- [Streamer mode](#streamer-mode)
- [How playback and positional audio work](#how-playback-and-positional-audio-work)
- [Security](#security)
- [Troubleshooting](#troubleshooting)
- [Commands and integration reference](#commands-and-integration-reference)
- [Configuration reference](#configuration-reference)
- [File layout](#file-layout)

---

## What it is

`nexdev_djsystem` turns any point in the map into a DJ booth. A player walks up to the booth,
opens the panel, queues a YouTube link or a direct audio URL, and everyone standing inside the
booth's sound points hears it — in sync, attenuated by distance, muffled inside a car, boosted
inside an interior.

The important architectural point is that **nothing about playback is decided on a client**.
The server owns the queue, the track, the play position, the volume, the falloff curve, the
lighting rig and who is allowed to touch any of it. Clients receive state snapshots and render
them. A modified client can lie to itself, and only to itself.

Four booths ship configured out of the box: the Vanilla Unicorn, Bahama Mamas West, the After
Hours nightclub interior and a Vespucci Beach festival stage. They are examples — delete the
ones you do not want.

---

## Feature list

**Playback**

- YouTube playback (watch links, `youtu.be`, `/embed/`, `/shorts/`, `/live/`, `music.youtube.com`
  and `youtube-nocookie.com`) plus direct https media (`.mp3 .ogg .wav .m4a .aac .flac .opus
  .webm`).
- Server-side title resolution through the YouTube oEmbed endpoint, so a queued track shows its
  real name and a client cannot rename it.
- Queue of up to 100 tracks per location with remove, reorder, clear and play-now.
- Loop off / one / all, shuffle, seek, skip forward and back, next and previous.
- One authoritative clock. Every client extrapolates its position from the last server stamp
  and hard-seeks only when it drifts past `Config.MaxDriftSeconds`.
- Auto-advance when a track ends, with a quorum check so one lying client cannot skip the room.

**Positional audio**

- Multiple sound points per location, each with its own audible radius. The loudest point a
  listener is inside wins, so a 55 m main stage and a 12 m side bar coexist correctly.
- Three falloff curves: linear, quadratic and exponential.
- Vehicle muffling inside a sealed car, interior boost when the listener shares an interior with
  the emitter, and a personal volume slider on top of everything.
- Optional speaker props streamed in per sound point.
- Volume ramps rather than steps, so walking past a speaker fades.

**Club effects**

- Moving wash lights, sweeping lasers, ground smoke, sparks and a strobe, each individually
  configurable (mode, colour, intensity, range, speed, count).
- Per-emitter placement on the location (`effectPoints`), typed `light`, `laser`, `smoke`,
  `spark` or `any`.
- Beat-reactive pulsing driven by an audio analyser in the interface.
- Eight lighting presets: classic club, rave, chill lounge, festival, strobe storm, smoke and
  lasers, blackout, neon synth.

**Soundboard**

- One-shot SFX layered over the music, twenty entries across four categories, keyed by a short
  id. Clients send keys, never URLs.
- Per-player and per-clip cooldown on top of the rate limiter.

**Playlists**

- Up to 25 saved playlists per player, 100 tracks each, stored in the database.
- Private or shared with a location. Loading appends or replaces the queue.
- Every stored track is re-validated on the way out, so a row edited by hand in the database
  cannot smuggle a blocked host back into playback.

**Location creator**

- `/djcreate` builds a whole booth in game: ghost-prop placement, prop picker, sound point
  placement with live radius rings, effect emitter placement, audio profile, permissions,
  lighting preset and blip.
- `/djedit` opens a facet menu so a single field can be changed without answering ten dialogs.
- `/djdelete` removes a database location. Config locations are not deletable in game.

**Interface**

- Dark glass panel, user-selectable accent colour, scale, anchor, blur and compact mode, all
  persisted per player with `SetResourceKvp`.
- A personal "my volume" slider on the settings tab that scales every booth and every sound point
  for that listener alone. Nobody else's playback changes, and the DJ's own mix is untouched.
- Streamer mode that hides titles, artwork and URLs and mutes the audio locally.
- Sentence case throughout, Google Sans with a documented fallback stack.
- Runs standalone in a browser for development with a mocked Lua side.

**Operations**

- Locations, playlists and an audit trail in MySQL, with the schema created automatically on
  first start.
- Console and Discord webhook logging, batched so a spamming player cannot turn your server
  into a webhook flood source.
- Admin commands to list sessions, force stop a booth, disconnect a player and reload locations
  from the database.

---

## Requirements

| Dependency | Required | Notes |
|---|---|---|
| [`ox_lib`](https://github.com/overextended/ox_lib) | Yes | Callbacks, points, dialogs, notifications, keybinds, locales. Loaded through `@ox_lib/init.lua`. |
| [`oxmysql`](https://github.com/overextended/oxmysql) | Yes | Locations, playlists and the audit log. Loaded through `@oxmysql/lib/MySQL.lua`. |
| MySQL 5.7+ / MariaDB 10.3+ | Yes | `utf8mb4`, so track titles with emoji or CJK survive a round trip. |
| [`ox_target`](https://github.com/overextended/ox_target) | Optional | Booth interaction. Set `Config.UseTarget = false`, or simply do not start it, and the resource falls back to `ox_lib` points with a `lib.showTextUI` prompt on **E**. |
| [`ox_inventory`](https://github.com/overextended/ox_inventory) | Optional | Only used when `Config.Item.enabled = true` (it is `false` by default) to register a usable `dj_controller` item. |
| Node.js 18 or newer | Build only | Needed once, to build the interface. Not needed on the game server at runtime. |

`ox_target` and `ox_inventory` are deliberately **not** listed in the manifest's `dependencies`
block, so a server that disables both integrations still boots cleanly. The runtime bridges check
`GetResourceState` before ever touching their exports.

A framework is **not** required. On a standalone server jobs and gangs simply resolve empty and
access control falls back to ACE principals and identifier lists.

---

## Installation

### 1. Place the resource

Drop the `nexdev_djsystem` folder into your resources directory, for example
`resources/[nexdev]/nexdev_djsystem`.

### 2. Build the interface

The interface is a React app that has to be compiled before the resource can start —
`fxmanifest.lua` declares `ui_page 'web/dist/index.html'`, and that file only exists after a
build.

```bash
cd nexdev_djsystem/web
bun install
bun run build
```

That writes `web/dist/index.html` and `web/dist/assets/*` (one JS file, one CSS file). Vite is
configured with `base: './'`, `outDir: 'dist'` and `emptyOutDir: true`, and the build target is
pinned to `chrome103` so esbuild never emits syntax CEF cannot parse.

Everything the client needs lives in `web/dist/`. `web/src/`, `web/node_modules/` and the tooling
configs are build-time only — they are never streamed to players, because `fxmanifest.lua` lists
only `web/dist/**/*` under `files`. You can safely delete `web/node_modules/` on a production
server after building.

> `emptyOutDir: true` means every rebuild replaces the contents of `web/dist/`. Do not keep
> hand-edited files in there.

For UI development, `bun run dev` serves the panel at `http://127.0.0.1:3000` with a mocked Lua
side, so the whole interface renders in a normal browser without the game running.

> **Why bun.** `bun install` resolves this tree in a few seconds and `bun.lock` is committed so
> everyone builds against the same dependency versions. npm and pnpm also work — the scripts are
> plain `vite` invocations with nothing bun-specific in them — but the committed lockfile is
> bun's.

### 3. Fonts

Nothing to do. The typeface is pulled from a CDN by the stylesheet itself. See
[Typography](#typography) if you want the detail or need to run without outbound network access.

### 4. Configure

Work through, in this order:

1. `config/config.lua` — keybind, command, framework, audio defaults, item integration,
   permissions, security limits, UI defaults.
2. `config/locations.lua` — delete the shipped booths you do not want, add your own.
3. `config/soundboard.lua` — **replace every placeholder URL.** The shipped
   `https://cdn.yourserver.com/...` addresses resolve to nothing.
4. `config/effects.lua` — lighting presets and defaults. Usually fine as shipped.

### 5. Add the ace permissions

See [Permissions and ace setup](#permissions-and-ace-setup). At minimum:

```cfg
add_ace group.admin nexdev_djsystem.admin allow
add_ace group.admin nexdev_djsystem.creator allow
```

### 6. Start it

In `server.cfg`, after its dependencies:

```cfg
ensure oxmysql
ensure ox_lib
ensure ox_target        # optional
ensure ox_inventory     # optional
ensure nexdev_djsystem
```

### 7. Verify

On a healthy start the server console prints:

```
[nexdev_djsystem] info  startup  DJ system ready (framework: qbx)
```

Walk to one of the shipped booths and press **F7** (or run `/dj`). The panel should open with the
booth's name in the header.

---

## The database

**You do not need to import any SQL.** `server/sv_database.lua` calls `DB.EnsureSchema()` on
resource start, which runs `CREATE TABLE IF NOT EXISTS` for all three tables. `install.sql` is
kept in the resource root for reference, for DBAs who prefer to provision schema out of band and
for backup and restore.

| Table | Holds |
|---|---|
| `nexdev_djsystem_locations` | Locations created or edited with the in-game creator. `id`, `label`, JSON `data`, `created_by`, timestamps. Config locations are **not** stored here. |
| `nexdev_djsystem_playlists` | Player playlists. `owner` is the stable framework identifier, `tracks` is a JSON array, `shared = 1` exposes it to everyone at the same location. |
| `nexdev_djsystem_logs` | Audit trail: privileged actions, queue additions, playlist writes, location changes, and every security flag above info level. |

Every query uses `?` placeholders. There is no string concatenation into SQL anywhere in the
resource.

If the database is unreachable, the resource still runs: config locations load, playback works,
and only the persistence features (saved locations, playlists, audit rows) report
"the database is unavailable" and refuse.

Optional housekeeping, if you want the audit table pruned — schedule it yourself, the resource
does not delete rows:

```sql
DELETE FROM `nexdev_djsystem_logs` WHERE `created_at` < DATE_SUB(NOW(), INTERVAL 30 DAY);
```

---

## Permissions and ace setup

Two global ace objects, both named in `Config.Permissions`:

| Ace object | Config key | Grants |
|---|---|---|
| `nexdev_djsystem.admin` | `Config.Permissions.adminAce` | Everything, everywhere. Bypasses every per-location rule, can delete any database location, and is required by `/djstop`, `/djreload` and `/djadmin`. |
| `nexdev_djsystem.creator` | `Config.Permissions.creatorAce` | Access to the in-game location creator and the ability to save locations. Admins have it implicitly. |

Add them to `server.cfg`:

```cfg
## Full control of the DJ system
add_ace group.admin nexdev_djsystem.admin allow

## The in-game location creator (/djcreate, /djedit, /djdelete)
add_ace group.admin nexdev_djsystem.creator allow
```

`group.admin` is just the conventional name — use whatever principal your server already has. If
you run txAdmin, its administrators normally already sit in `group.admin`, so those two lines are
usually all you need.

To give the creator to somebody who is **not** a full admin, make a principal for them:

```cfg
add_ace group.djbuilder nexdev_djsystem.creator allow
add_principal identifier.license:1a2b3c4d5e6f7890abcdef1234567890abcdef12 group.djbuilder
```

### A per-location ace

Every location carries its own ace object in `permissions.ace`. A location whose
`permissions.mode` is `'ace'` (or `'any'`, with the ace populated) admits exactly the holders of
that object. The shipped nightclub is the worked example:

```cfg
## Only the event team may DJ at The Nightclub (id: club_nightclub)
add_ace group.eventteam nexdev_djsystem.club_nightclub allow

## Put people in that group
add_principal identifier.license:1a2b3c4d5e6f7890abcdef1234567890abcdef12 group.eventteam
add_principal identifier.fivem:1234567 group.eventteam
```

The other shipped locations declare `nexdev_djsystem.club_vanilla`, `nexdev_djsystem.club_bahama` and
`nexdev_djsystem.beach_festival` respectively. They are only consulted when the location's mode is
`'ace'` or `'any'`, so declaring them costs nothing until you use them.

The creator pre-fills `nexdev_djsystem.<location id>` as the ace principal for a new location, which
keeps the naming consistent.

### Framework groups and jobs as admin

`Config.Permissions.adminGroups` (default `{ 'admin', 'superadmin' }`) is checked against the
running framework's group or permission system, and `Config.Permissions.adminJobs` (empty by
default) against the player's job. Either one being satisfied is equivalent to holding
`nexdev_djsystem.admin`.

Admin and creator answers are cached for five seconds per player, so the framework lookups do not
run on every single request. The cache is cleared on disconnect.

The server console (`source` 0) always passes every check, so scheduled tasks and console
commands are never blocked.

---

## Framework support

`Config.Framework` accepts `'auto'` (default), `'esx'`, `'qb'`, `'qbx'`, `'ox'` or
`'standalone'`.

Auto detection probes in this order and takes the first resource that is `started` or `starting`:

1. `qbx_core` → `qbx`
2. `ox_core` → `ox`
3. `es_extended` → `esx`
4. `qb-core` → `qb`
5. nothing → `standalone`

`qbx_core` is probed before `qb-core` because Qbox servers frequently ship a qb-core compatibility
shim, and `ox_core` before `es_extended` for the same reason. Forcing a framework whose resource
is not running logs a warning and falls back to standalone rather than erroring out.

The bridge (`shared/sh_framework.lua` for detection, `server/sv_framework.lua` and
`client/cl_framework.lua` for the functional surface) provides:

- `Framework.name`, `Framework.resource`
- Server: `GetPlayer`, `GetIdentifier` (license first, never nil), `GetName` (sanitised),
  `GetJob`, `GetGang`, `HasItem`, `RemoveItem`, `Notify`
- Client: `GetJob`, `GetGang`, `IsLoaded`, `OnReady`, `Notify`

What changes per framework:

- **Jobs** are read for `mode = 'job'` and for `Config.Permissions.adminJobs`. Standalone always
  reports no job, so job rules never pass there.
- **Gangs** are QBCore and Qbox only. On ESX, ox_core and standalone, gang rules never pass.
- **Groups** are read from ESX `getGroup`, QBCore `GetPermission`/`HasPermission`, Qbox
  `HasPermission`, and ox_core `hasGroup`/`getGroups`.
- **Items** always go through `ox_inventory` when `Config.Item.enabled` is true.
- **Identifiers** work everywhere. On standalone the identifier is the player's `license:`.

The client re-runs the bootstrap fetch after `Framework.OnReady` fires, so a character switch or a
job change refreshes the location list and the resolved permissions without a reconnect.

---

## Adding a location

### Via config

Add an entry to `Config.DefaultLocations` in `config/locations.lua`. The file documents every
field inline; the shape is:

```lua
{
    id = 'my_club',                          -- ^[a-z0-9_-]{3,48}$, unique, the sync key
    label = 'My club',                       -- <= 64 characters
    coords = vec3(0.0, 0.0, 70.0),           -- interaction anchor
    heading = 180.0,
    booth = {
        model = 'ex_prop_ex_dj_01',
        offset = vec3(0.0, 0.0, 0.0),        -- added to coords
        heading = 0.0,                       -- added to heading
        spawn = true,                        -- false = interaction only, no prop (MLO booths)
    },
    soundPoints = {                          -- 1 .. Config.Security.maxSoundPoints (12)
        { coords = vec3(0.0, 0.0, 70.0), distance = 24.0 },
    },
    audio = {
        falloff = 'linear',                  -- linear | quadratic | exponential
        distance = 24.0,                     -- default audible radius in metres
        volume = 0.5,                        -- starting master volume
        maxVolume = 1.0,                     -- ceiling a DJ may push the master to
        vehicleMuffle = 0.3,                 -- gain in a sealed vehicle
        indoorBoost = 1.15,                  -- gain when listener and emitter share an interior
    },
    permissions = {
        mode = 'job',                        -- open | job | gang | identifier | ace | any
        jobs = { ['bartender'] = 2 },        -- name = minimum grade
        gangs = {},
        identifiers = {},
        ace = 'nexdev_djsystem.my_club',
        actions = {                          -- open | dj | admin
            control = 'dj',
            queue = 'dj',
            effects = 'dj',
            soundboard = 'dj',
            playlists = 'dj',
        },
    },
    effects = { … },                         -- see config/effects.lua
    effectPoints = {                         -- 0 .. Config.Security.maxEffectPoints (24)
        { x = 0.0, y = 0.0, z = 73.0, heading = 180.0, type = 'light' },
    },
    soundboard = true,
    blip = { enabled = true, sprite = 136, color = 27, scale = 0.7 },
    persistent = false,                      -- always false for config entries
}
```

Config locations are read-only at runtime. A database location with the same `id` overrides the
config entry; deleting that database row restores the config entry on the next reload.

Blip sprite and colour ids: <https://docs.fivem.net/docs/game-references/blips/>.

Booth and speaker props must exist on the client or the prop simply will not spawn — the
interaction still works.

### Via `/djcreate`

Requires `nexdev_djsystem.creator` (or `nexdev_djsystem.admin`). The wizard runs ten steps:

1. **Identity** — location id and display name.
2. **Anchor** — a ghost prop hangs off the gameplay camera.
   **W/S** height · **Q/E** heading · **scroll** reach · **G** ground snap · **left shift** for
   coarse steps · **Enter** confirm · **Backspace** cancel.
3. **Booth prop** — a picker over `Config.BoothModels`; the ghost respawns on every selection so
   you see each prop land. "No prop" keeps the interaction without spawning anything, for MLOs
   that already contain a booth.
4. **Sound points** — **E** adds one where you stand, **Del** removes the nearest, **scroll**
   resizes the highlighted one, **Enter** finishes. Each point is drawn with its audible radius
   as a ground disc.
5. **Effect emitters** — same loop plus **Tab** to switch emitter type (light, laser, smoke,
   spark, any). Each emitter draws a heading indicator so you can see which way a beam sweeps.
6. **Audio** — falloff curve, audible range, starting volume, DJ volume ceiling, in-vehicle
   volume, indoor boost.
7. **Permissions** — access mode, jobs, gangs, ace principal, identifiers, and the five
   per-action tiers.
8. **Lighting** — one of `Config.EffectPresets`, or keep the current rig.
9. **Blip** — enabled, sprite, colour, scale.
10. **Confirm** — a summary dialog, then the save.

Related commands: `/djedit [id]` opens the same steps individually from a facet menu (omit the id
for a picker), `/djdelete [id]` deletes a database location, `/djcreator` opens a root menu with
all three. `ox_target` also offers an "edit location" option on a booth to admins.

Two things worth knowing about the editor:

- Editing a **config** location is allowed. Saving writes a database copy that overrides the file
  entry from then on; the wizard says so when you open it.
- The editor **cannot pre-fill jobs, gangs, identifier lists or the ace principal** for an
  existing location. Those four fields are server-side access control and are stripped from the
  location list before it reaches any client, so the dialog starts blank and anything left blank
  is saved blank. The access mode and the per-action tiers do survive.

Everything the creator does is UX. `nexdev_djsystem:sv:locationSave` and `nexdev_djsystem:sv:locationDelete`
are gated server side by `Perm.CanCreate` / `Perm.CanDelete` and re-validated against the
canonical location validator. A player who bypasses the client-side checks reaches exactly the
same refusal, one rate-limit token poorer.

---

## How the permission modes work

Two independent layers. Both are evaluated on the server, on every request.

### Layer 1 — the action tier

`location.permissions.actions` maps each of the five actions to a tier:

| Tier | Meaning |
|---|---|
| `open` | Anyone standing at the booth. |
| `dj` | Must satisfy the location's access mode (layer 2). |
| `admin` | `nexdev_djsystem.admin`, an admin group or an admin job only. |

The five action keys are `control` (transport, volume, distance, loop, shuffle, seek),
`queue` (add, remove, move, clear, play now), `effects`, `soundboard` and `playlists`.

This is how the shipped beach stage lets anyone add a track and trigger the soundboard while
keeping the transport controls for staff:

```lua
actions = { control = 'dj', queue = 'open', effects = 'dj', soundboard = 'open', playlists = 'dj' }
```

### Layer 2 — the access mode

`location.permissions.mode` decides who counts as a DJ at that booth:

| Mode | Passes when |
|---|---|
| `open` | Always. |
| `job` | The player's job is listed in `jobs` and their grade is **>=** the listed grade. |
| `gang` | Same, against `gangs`. QBCore and Qbox only. |
| `identifier` | Any of the player's identifiers is in `identifiers` (any kind: `license:`, `discord:`, `steam:`, `fivem:`). |
| `ace` | `IsPlayerAceAllowed(src, permissions.ace)`. |
| `any` | Any **populated** rule above passes. If none of the four are populated, `any` behaves exactly like `open`. |
| `mixed` | Alias of `any`. |

An unknown mode fails closed: `Validation.location` **rejects** the whole location with
`bad_permission_mode` rather than downgrading it, so a typo drops the booth loudly instead of
publishing a restricted one to everybody. A global admin passes both layers everywhere. `soundboard = false`
on a location disables the soundboard for everyone including admins — it is a capability of the
booth, not a permission.

### What the client is told

When a session opens, the server sends a resolved permission block —
`canControl`, `canManageQueue`, `canEffects`, `canPlaylists`, `canSoundboard`, `isAdmin`, `isDJ` —
and pushes an update whenever it changes. This is **advisory only**: the interface uses it to grey
out buttons. Every request is re-checked by `Perm.Can` on arrival, so a stale or forged permission
block can only ever hide a button, never grant one.

### The DJ claim

Only one player holds `state.dj` at a location at a time. The claim is taken on the first control
action and released on session close, disconnect, walking out of range, death, an admin
`/djadmin kick`, or `Config.DJIdleTimeout` seconds (default 300) without a control input. Being
eligible to DJ and currently holding the booth are two different things — the first is a
permission, the second is a lock.

---

## Soundboard setup

`config/soundboard.lua` ships twenty entries across four categories (hype, transitions, effects,
voice) — with **placeholder URLs that resolve to nothing**. Replace them before going live.

```lua
{ key = 'airhorn', label = 'Air horn', icon = 'HiSpeakerWave',
  url = 'https://cdn.yourserver.com/nexdev_djsystem/sfx/airhorn.mp3',
  volume = 0.80, category = 'Hype' },
```

| Field | Rules |
|---|---|
| `key` | `^[a-z0-9_]+$`, unique. This is the only thing a client ever sends. |
| `label` | Button text, sentence case. |
| `icon` | A `react-icons/hi2` export name. |
| `url` | Validated exactly like a queued track: **https only**, the path must end in `.mp3 .ogg .wav .m4a .aac .flac .opus` or `.webm`, and the host must be publicly resolvable. |
| `volume` | `0..1`, applied on top of the location's master volume. |
| `category` | Grouping tab in the interface. |

Practical notes:

- Host your own files. Do not hotlink somebody else's, and only use audio you have the right to
  distribute.
- Keep the clips short (under five seconds) and normalised — they play **on top of** the music,
  not instead of it.
- Clients send a key. The server resolves it against this file, checks the location has the
  soundboard enabled, checks the cooldown, then broadcasts the key to everyone in range. The
  interface never receives the URL list at all; the bootstrap payload carries only key, label,
  icon and category.
- `Config.SoundboardCooldown` (default 1500 ms) is enforced **per player and per clip**, on top
  of the `soundboard` rate bucket (2/s, burst 4), so two DJs cannot machine-gun the same sound.
- Streamer mode suppresses soundboard one-shots locally along with the music.
- Set `soundboard = false` on a location to disable it there entirely.

---

## Typography

There is nothing to install. `web/src/index.css` declares the `@font-face` rules and the files
come from a CDN at runtime.

**What actually loads.** Google Sans is proprietary and is not published on any CDN. What is
published is **Product Sans** — the Google brand typeface that Google Sans was drawn from. Same
skeleton, same geometric feel, effectively indistinguishable at UI text sizes. The `Google Sans`
family is pointed at those files, so the font stack resolves for real instead of silently falling
back:

```
weight 300  ProductSans-Light.woff
weight 400  ProductSans-Regular.woff
weight 500  ProductSans-Medium.woff
weight 600  ProductSans-Bold.woff     (Product Sans has no SemiBold)
weight 700  ProductSans-Bold.woff
italic 400  ProductSans-Italic.woff
```

served from `https://fonts.cdnfonts.com/s/14955/`.

Each `@font-face` tries `local('Google Sans')` first, so a machine that already has the genuine
font installed uses it with no download at all. `font-display: swap` means text renders
immediately in the fallback and upgrades when the file arrives.

**Why the rules are written out rather than `@import`ing the CDN's own stylesheet.** That sheet
splits the weights across five separate family names — `Product Sans`, `Product Sans Light`,
`Product Sans Medium`, and so on. Under those names `font-weight: 500` never loads Medium; the
browser just synthesises a fake bold from Regular. Declaring the faces locally puts every weight
under one family, which is the only arrangement in which weight selection works.

**If the CDN is unreachable** — an offline server, a firewalled client — the browser falls through
to:

```
'Google Sans', 'Google Sans Text', 'Product Sans', system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif
```

which resolves to Segoe UI on a Windows client. The layout is identical; only the letterforms
change. Nothing breaks.

**To self-host instead**, put the `.woff2` files in `web/public/fonts/` (Vite copies `web/public/`
into `web/dist/` on every build) and change the `url(...)` in the `@font-face` blocks to
`./fonts/<name>.woff2`. That path is relative to `web/dist/assets/style.css`, so use `../fonts/`
if you keep the default `assetsDir`.

---

## Streamer mode

A per-player, client-side setting for anyone recording or streaming. When it is on:

- Track titles, artwork and URLs are hidden in the panel. The masking happens when the panel
  renders, not in the payload — the real values stay in memory, so saving a playlist while
  streamer mode is on still writes real titles.
- The DJ audio is **muted locally**, so a recording carries no copyrighted audio at all.
- Soundboard one-shots are suppressed locally too.

Everyone else at the booth is unaffected — it changes nothing about the authoritative state.

Toggle it with `/djstreamer`, from the settings tab in the panel, or from the DJ entry in the
`ox_lib` radial menu. The choice is persisted with `SetResourceKvp` under the key
`nexdev_djsystem:settings`, along with the accent colour, scale, anchor, blur, compact mode and the
personal volume slider.

`Config.StreamerModeDefault` (default `false`) is only the initial default for a player who has
never touched the setting.

---

## How playback and positional audio work

Useful background when something sounds wrong.

The interface owns the actual media elements — a hidden YouTube iframe player for `youtube`
tracks and an `<audio>` element for `direct` tracks, one per location, because a player can stand
inside two clubs' audible radii at once. Lua never touches audio directly. It decides two things
and pushes them across the NUI audio channel: **what** should be loaded, and **how loud** it
should be right now.

The gain for a location is recomputed every `Config.Audio.updateInterval` ms (default 150) as:

```
curve(distance to the loudest audible sound point, that point's scaled radius)
  × the DJ's master volume
  × the location's maxVolume ceiling
  × vehicleMuffle   (only inside a sealed vehicle)
  × indoorBoost     (only when listener and emitter share an interior)
  × the player's own volume slider
  × 0 when muted, in streamer mode, in the pause menu, on a loading screen or mid player-switch
```

then clamped to `0..1` and smoothed so it never pops.

Position is authoritative. The server sends `position` plus the `stamp` it was true at, and each
client computes `position + (playing and not paused ? (now + clockDelta - stamp) / 1000 : 0)`.
A light resync tick goes out every `Config.ResyncInterval` ms (default 30 s); the client only
hard-seeks when the drift exceeds `Config.MaxDriftSeconds` (default 1.5), because micro-seeking
every tick is audible.

Beat-reactive lighting reads an energy value from the interface. For direct media it is real
analysis (`AudioContext` → `AnalyserNode`, low-band RMS at ~15 Hz). For YouTube it **cannot** be:
the audio lives in a cross-origin iframe that WebAudio cannot reach, so the energy is synthesised
from a 120 BPM envelope. The lights still pulse, they just are not literally following the track.

---

## Security

The threat model is a fully modified client with injected JavaScript in the NUI page. Everything
below is enforced on the server.

### The authoritative model

The server owns the queue, the current track, the play position, the volume, the distance, the
falloff curve, the loop and shuffle flags, the effects rig, the DJ claim and the session list.
Clients receive snapshots and render them. There is no client-side event anywhere in the resource
that mutates shared state.

Every server handler runs the same guard, in this order, before it acts:

```
rate limit  →  schema validation  →  permission check  →  proximity check  →  act
```

A failure at any stage logs, returns `false` and volunteers nothing — so a probing client cannot
tell **which** stage refused it. No handler ever calls `error` or `assert` on user input. Whether
a failure also raises a *strike* is a separate question, answered by the rule below.

The order is also safe in one specific sense: **no stage can charge a strike for a condition a
later stage, or the handler itself, would have forgiven.** Only the schema stage charges anything
at all, and a malformed payload is malformed regardless of the permissions, position or session
the player turns out to have afterwards, so there is nothing downstream that could excuse it.
That was not always true. Proximity used to charge, and it ran *before* the control-plane
handlers reached their own "do you still hold a session?" check — while `out_of_range` is the
most common reason the server tears a session down, so the exact in-flight click that check
exists to forgive was billed by the proximity stage first.

### The governing rule: the refusal is the security control

> **The refusal is the security control. The strike is only for evidence of forgery.**

Refusing a request already stops the attack completely — a modder gains nothing at all by being
refused. A strike is something else: it is an accusation, it escalates to a kick and then to a
ban, and weights accumulate, so 0.5 × 16 is still a disconnect. It is therefore reserved for
traffic the shipped client **cannot** produce, no matter what the player does or what the server
does to them.

The test is deliberately harsh. If a legitimate player can reach a flag by walking, clicking,
being demoted, being kicked or lagging, that flag is a bug — regardless of how small its weight
is. When in doubt the server refuses in silence and writes a throttled warn-level `Sec.Log` line
instead, so an operator can still see the pattern without the player being punished for it.

This matters because the panel is not always in step with the server, and cannot be. The
`permissions` block it draws from is refreshed when a session opens and on a 30 second loop, and
`Perm.IsAdmin` resolves through the **live** job and group — so an admin retuning a booth, or a
player being demoted mid-set, turns a panel that was correct a second ago into one whose every
click is refused. Rate buckets are shared with the player's own hands, so a double tap or a fast
sequence of legitimate actions empties one. Proximity is measured by the client and the server
from two different copies of the ped position, half a second apart, so they genuinely disagree at
the boundary. The metadata token is single use, but the audio engine honestly raises
`audio:ready` twice for one track. None of that is an attack, and none of it is charged.

The counterpart rule is that the server never invalidates a session quietly. Every
server-initiated teardown — walking out of range, dying, the location being deleted, an admin
kick, the deck being taken over — pushes `nexdev_djsystem:cl:sessionClosed { locationId, reason }`, so
the panel closes itself and says why instead of the player discovering it one refused click at a
time. A client cannot be blamed for acting on state the server discarded without telling it.

If you ever see an ordinary player accumulating strikes, treat it as a bug in this resource
rather than as a reason to raise the thresholds.

### Input validation

- **Schema first.** Payloads go through a table-driven whitelist validator: unknown keys are
  dropped, missing required keys fail, and there is a depth cap of 6 and a total node cap of 2000
  so a nested table bomb cannot be used as a denial of service.
- **URLs.** Only YouTube hosts and https direct media with an audio file extension are accepted.
  Everything else is rejected: `http:`, `javascript:`, `data:`, `blob:`, `file:`, credentials in
  the authority, whitespace and control characters, anything over
  `Config.Security.maxUrlLength` (512 bytes), and — as a literal string match on the host —
  `localhost`, `*.local`, `*.internal`, loopback, private, link-local and carrier-grade NAT IP
  ranges, and cloud metadata endpoints such as `169.254.169.254`. Bare IP hosts are refused
  outright for direct media. `Config.Security.allowedHosts` locks direct media down to your own
  CDN; `Config.Security.blockedHosts` is an extra denylist that applies to YouTube hosts too;
  `Config.Security.allowDirectLinks = false` allows YouTube only.
- **Text.** Every string that reaches the database or another player passes through the shared
  sanitiser: control characters stripped, `< > & " ' \` \\` stripped, whitespace collapsed,
  trimmed, length capped. Track titles cap at 120 characters, names at 48.
- **SQL.** `?` placeholders only. No concatenation, anywhere.
- **The NUI is untrusted.** The CEF page is reachable from injected JavaScript, from a modified
  `web/dist/` folder and from dev tools, so every NUI callback body is re-validated in Lua with the
  same validators the server uses before anything is forwarded. That is belt and braces — the
  server validates it all again — but it means a modified interface cannot spend the player's
  rate-limit buckets or earn them strikes for payloads they never sent.
- **React never uses `dangerouslySetInnerHTML`.** Every string it renders arrived pre-sanitised.

### Rate limits

Token buckets, per player and per bucket, driven by the game timer so a wall-clock change cannot
hand out free requests. `rate` is sustained requests per second, `burst` is how many can be spent
back to back. A request that cannot pay a token is dropped and the caller gets `false`.

Defaults, from `Config.Security.rateLimits`:

| Bucket | Rate | Burst | Strikes? | Covers |
|---|---|---|---|---|
| `control` | 6 | 12 | no | play, pause, resume, stop, next, prev, seek, volume, distance, loop, shuffle, skip, falloff |
| `queueAdd` | 1 | 5 | no | adding a track (does URL parsing and an outbound title lookup) |
| `queueOp` | 6 | 12 | no | remove, move, clear, play now |
| `effects` | 6 | 12 | no | lighting rig updates |
| `soundboard` | 2 | 4 | no | one-shot SFX (`Config.SoundboardCooldown` usually binds first) |
| `playlist` | 2 | 8 | no | playlist create, read, update, delete |
| `session` | 2 | 6 | no | opening and closing a session, including walking in and out of range |
| `meta` | 4 | 10 | no | reporting a track's duration or end |
| `location` | 1 | 4 | no (logged) | creator save and delete |
| `bootstrap` | 0.5 | 3 | no | the location list fetch, once per panel open |

**No bucket charges a strike.** Every one of them is driven either by a hand on the interface or
by the audio engine reporting on itself, so an overflow is an impatient player, not an attacker —
the request is dropped and that is the whole of the consequence.

`location` used to be the exception, on the grounds that it sits behind the admin ace and a
confirmation modal. That reasoning did not survive contact with `Config.Permissions.adminGroups`
and `adminJobs`: an admin demoted while the creator wizard is open gets a silent refusal per Save
click, no feedback explaining why, and a fifth impatient click emptied the bucket and struck them
for it. It now leaves a throttled warn-level log line instead — visible to an operator, free to
the player.

The client cooperates rather than relying on that: every continuous input (volume, distance,
seek, and each effects slider) keeps its value locally while the pointer is down and publishes
once on release, so dragging a fader costs one token, not one per frame.

### Strike escalation

Strikes are added by `Sec.Flag`, and after applying the rule above there is exactly **one**
condition that calls it. Everything else that gets refused is refused for free.

| What raises a strike | Weight | Why it cannot be honest |
|---|---|---|
| A payload that does not fit the handler's schema | 2 | The interface builds every payload from a fixed shape and re-validates it in Lua before it is sent. A malformed body means something other than the shipped client wrote it. |

Five checks in `server/sv_main.lua` are the same condition wearing a different hat, because a
whitelist schema cannot express them, and they are flagged as `schema` at the same weight: a
playlist id below 1 on save, rename, delete or load, and a `location.id` that came out of the
two validators differently. No shipped client can produce any of them either.

Everything below is **refused in silence** and costs the player nothing. This is the list the
code implements, not an aspiration:

| Refused | Logged? |
|---|---|
| Any rate bucket overflow, on every bucket | `location` only, warn, throttled |
| Any permission refusal, on **every** handler including `locationSave` and `locationDelete` | warn, throttled |
| Any proximity failure | warn, throttled |
| A request against a session the server had already torn down | warn, throttled |
| A `reportTrackMeta` whose token is missing, already spent or expired | no |
| A `reportTrackMeta` from a listener who is not entitled to make it | no |
| An end-of-track report that fails the quorum | no |
| A queue, playlist or location operation refused by a tier check inside `State` | no |

"Throttled" means at most one line per player per ten seconds, per kind of refusal, keyed on the
player alone — the action, the bucket and the location all come out of the payload, so keying on
any of them would let a caller vary them to buy itself more log lines. A warn-level `Sec.Log` is
a console line, a Discord embed **and** a database row, so the throttle is what stops a
refusal-storm from becoming a logging storm now that nothing charges the sender.

Two of these are worth calling out because they used to be strikes:

- **Proximity.** The client session watchdog samples at 2 Hz and coalesced faders publish every
  150 ms, so three or four requests are in flight or fire immediately after the moment a player
  crosses the radius — and the two sides measure from different copies of the ped position, so
  they disagree at the boundary under ordinary lag. At 0.5 apiece, sixteen of those was a kick
  for walking out of a booth.
- **A permission refusal on the two creator callbacks.** The justification was "an honest client
  does not send this at all", which is untrue whenever `Config.Permissions.adminJobs` or
  `adminGroups` are configured — and `adminGroups` ships non-empty. `Perm.IsAdmin` resolves
  through the live job and group while the creator wizard stays open across a job change, so a
  demoted admin was charged per Save click for a wizard the server had opened for them.

Strikes decay continuously, one per `Config.Security.strikes.decaySeconds` (default 60).

| Threshold | Default | Action |
|---|---|---|
| `warn` | 3 | Notify the player and log. At most one warning per player per 10 seconds. |
| `kick` | 8 | Drop the player. |
| `ban` | 15 | Ban — **only** when `Config.Security.autoBan` is on **and** a ban adapter has been registered with `Sec.SetBanAdapter`. With no adapter the escalation is capped at a kick and the reason is logged loudly. |

There are two counters. A **session** counter drives the warning and the kick and dies with the
connection; an **identifier ledger** drives the ban and survives a reconnect, because a kick
resets the session counter and a returning offender would otherwise never reach the ban
threshold. Both decay.

Logging goes to the console (`Config.Security.logToConsole`), to a Discord webhook and to
`nexdev_djsystem_logs`. Webhook delivery is queued and batched — at most one request every two seconds,
ten embeds per request, with backoff on 429 and 5xx — so a player spamming rejected requests
cannot turn your server into a flood source.

The webhook URL is **not** a config key. `config/config.lua` is a `shared_script`, so anything in
it is readable by every connected client. Set the URL as a server-only convar in `server.cfg`
instead:

```cfg
set nexdev_djsystem_webhook "https://discord.com/api/webhooks/..."
```

Use `set`, never `setr` — `setr` replicates the value to clients. Leave it unset to disable
webhook logging entirely. `server/sv_security.lua` reads the convar and nothing else, so the URL
never reaches a client.

### Sessions and presence

A player may only control a location while the server holds an open session for them at it. The
session is opened by an explicit callback, and closed on disconnect, on death, on walking further
than the location's radius (a server-side watchdog sweeps every five seconds, and the client
mirrors the rule at 2 Hz so the panel closes immediately), and on resource stop.

Every close the **server** initiates pushes `nexdev_djsystem:cl:sessionClosed { locationId, reason }` to
the player it affects. The client clears its own session pointer, drops NUI focus, closes the
panel and shows a sentence for the reason — `out_of_range`, `died`, `location_removed`, `admin`
and so on, with an unknown reason sentence-cased and shown rather than swallowed, so a reason
added server side later still reads properly on an older client. Nothing is sent back: there is
no session left to close, and a `closeSession` for one the server has already forgotten would
only spend a rate token.

This is what makes the silent-refusal rule fair. A player whose session was torn down is told,
so the requests they send afterwards are their own doing rather than the server's — and even
those are refused without a strike, because the push and the click can always cross in flight.

With `Config.RequirePresence = true` (the default) every state-changing request also passes a
proximity check against the location anchor and all of its sound points, computed server side
from the player's actual ped coordinates, with an absolute ceiling of 250 m on any computed
radius.

### Single-use metadata tokens

Only a client can read a media element's duration, which makes duration reporting an obvious
lever for a modified client. So the server mints a token when a track is queued and when it
starts, bound to `{ source, track uid }`, single use, with a 60 second lifetime and at most eight
outstanding per player. `reportTrackMeta` without a matching token is **refused, and not
flagged**. A captured token cannot be replayed, and one player's token cannot rewrite another
player's track.

The refusal is silent because a missing or already-spent token is something the shipped client
produces on its own. The token travels on the state broadcast and the client keeps it on the
snapshot; any second `audio:ready` for the same track — walking out of audible range and back, a
re-buffer, a track coming round again under `loop = 'all'` — replays a token the server has
already burned. That is the audio engine working correctly, so it costs nothing. The token never
passes through the NUI page at all: `audio:load` carries no token, and `client/cl_main.lua`
spends the one it holds when it forwards the report.

The same applies to entitlement. Duration reports are only accepted from the current DJ, from
anyone the booth lets drive playback, or from the player who queued that very track — but every
page in earshot posts `audio:ready` on every track change, so an unentitled report is dropped
rather than flagged. Flagging it would strike every listener in the club once per track.

A title is only ever taken from a client when the server's own oEmbed lookup came back empty; a
server-resolved title is marked and cannot be overwritten.

### The end-of-track quorum

`trackEnded` is the one report that has to come from a client — for a track whose duration was
never readable it is the only way playback can advance. It is not taken at face value: the
current DJ is trusted alone, anybody else needs a second independent listener to agree, the uid
must be the track that is actually playing, and enough time must have physically passed for the
report to be possible.

### Hard caps

Enforced server side regardless of what a client asks for: 100 tracks per queue, 25 playlists per
player, 100 tracks per playlist, 100 database locations, 12 sound points and 24 effect emitters
per location, 12 lights and 16 lasers per rig, 120 m maximum audible distance, 3 hours maximum
track duration, 512 byte URLs, 120 character titles, 48 character names.

### What a modder cannot do

- Play a track nobody else is playing, or move the playhead for the room. The track, the position
  and the booth gain all come from the server, and other clients never see their local state.
  (Turning their *own* listening volume down is a supported setting — it scales only their own
  output and reaches nobody else.)
- Skip, stop, seek, reorder or clear a queue at a booth they do not have permission for, or from
  across the map, or without an open session.
- Play a blocked, private, loopback or metadata-address URL, or anything that is not YouTube or
  an https audio file. The parser runs on the server and the stored copy is re-validated every
  time a playlist is loaded.
- Inject markup, control characters or SQL into a title, a playlist name, a location label or a
  player name. Every one of those is sanitised before storage and before broadcast.
- Grant themselves permissions by editing the interface. The permission block the panel receives
  is advisory; the server re-checks every request.
- Claim to be a different player. `source` is the only value the server trusts, and identity,
  name and identifier are all re-derived from it.
- Rename a track the server already resolved a title for, or rewrite another player's track
  metadata.
- Force the room to skip by faking an end-of-track report.
- Spend somebody else's rate budget, or bypass their own — the buckets are keyed by source.
- Flood the queue, the database, the Discord webhook or the server console. Everything is
  bucketed, capped and batched.
- Read the job lists, gang lists, identifier lists or ace principals of any location. They are
  stripped from the location list before it is sent.
- Read the soundboard URL table from the interface, or the Discord webhook URL from anywhere.

---

## Troubleshooting

### There is no audio

1. **Is the panel showing a track as playing?** If not, this is a playback problem, not an audio
   problem — see the next section.
2. **Streamer mode.** It mutes the DJ audio locally by design. Run `/djstreamer` to check.
3. **Volume.** Three faders stack: the DJ's master volume (in the panel), the player's own volume
   slider (settings tab) and the location's `audio.maxVolume` ceiling. Any of them at zero is
   silence.
4. **Distance.** You have to be inside a sound point's radius. Set `Config.Debug = true` and
   restart the resource — sound points draw their radius rings in world, which makes it obvious
   whether you are standing inside one.
5. **`audio.distance` versus the sound point radii.** The DJ's audible-range slider scales the
   whole rig proportionally. If someone dragged it to the minimum, the radii shrink with it.
6. **A sealed vehicle** applies `vehicleMuffle` (as low as 0.2 on some shipped locations). Get
   out and check.
7. **The interface never loaded.** If `web/dist/` is missing or stale there is no audio engine at
   all. Rebuild it (`cd web && bun run build`).
8. **Windows audio focus.** FiveM must not be muted in the Windows volume mixer, and the game
   window generally has to have had focus at least once for CEF to start audio.

### YouTube is not loading

1. **The link.** Only `youtube.com`, `www.youtube.com`, `m.youtube.com`, `music.youtube.com`,
   `youtu.be` and `www.youtube-nocookie.com` are accepted, and the 11-character id must be
   readable from `v=`, `/embed/`, `/shorts/`, `/live/` or the `youtu.be` path. Anything else is
   refused with a message.
2. **Check `Config.Security.blockedHosts`.** It applies to YouTube hosts too.
3. **The video itself.** Age-restricted videos, videos with embedding disabled, region-blocked
   videos and private videos cannot play in an embedded player. There is no way around that from
   this side — use a different upload.
4. **The iframe API.** The interface loads `https://www.youtube.com/iframe_api` at runtime. If
   the client's network, DNS, or a firewall blocks it, YouTube tracks fail while direct media
   still works. That is the quickest way to tell the two failure modes apart.
5. **Titles show as `YouTube <id>`.** The oEmbed lookup failed or timed out (10 second cap) on
   the **server**. Playback is unaffected. Check that the server itself can reach
   `https://www.youtube.com/oembed`.
6. **Live streams** report no usable duration. They play, but they never auto-advance — skip them
   manually.

### The interface will not open

1. **Was it built?** `web/dist/index.html` must exist. If it is missing the resource cannot
   even start, because `ui_page` points at it. Run `cd web && bun install && bun run build`.
2. **Are you in range?** With `Config.RequirePresence = true`, `/dj` and the keybind only open the
   nearest booth you are actually standing at. "There is no DJ booth nearby" means exactly that.
3. **Do you have permission?** "You are not allowed to do that here" is the server refusing the
   session. Check the location's mode, and check your ace with `IsPlayerAceAllowed` or by
   temporarily granting yourself `nexdev_djsystem.admin`.
4. **The keybind.** `Config.OpenKey` (default `F7`) is registered through `lib.addKeybind`, so it
   is rebindable — and possibly already rebound — in the FiveM key mapping settings. The `/dj`
   command always works regardless.
5. **Did the bootstrap land?** The client retries the location fetch with a backoff of up to 30
   seconds. Immediately after a server start, give it a moment. `Config.Debug = true` prints the
   attempt count.
6. **F8 console.** A JavaScript error in the page is reported there. If you see one, rebuild —
   a partial or interrupted `bun run build` leaves a broken bundle.
7. **Stuck with a mouse cursor?** Three independent mechanisms release focus: the close button,
   a raw ESC watch that works even while CEF owns input, and a ten second heartbeat watchdog.
   If all three ever failed, `restart nexdev_djsystem` always drops focus.

### The target option does not show

1. **Is `ox_target` started?** With `Config.UseTarget = true` but `ox_target` not running, the
   resource falls back to `ox_lib` points with a `lib.showTextUI` prompt on **E**. If you are
   seeing that prompt instead of a target eye, this is why.
2. **`Config.UseTarget = false`** forces that same fallback deliberately.
3. **Distance.** `Config.TargetDistance` defaults to 2.0 m — you have to be close.
4. **`booth.spawn = false`.** With no prop there is no entity to target, so the resource
   registers a box zone at the anchor instead. If the anchor is inside geometry or a metre off,
   the zone is unreachable. Nudge the anchor with `/djedit`.
5. **The prop failed to stream.** A model name that is not on the client cannot spawn, and
   `addLocalEntity` then has nothing to attach to. Check the model name against
   `Config.BoothModels`, and use `Config.Debug = true` to log the failure.
6. **Permission-gated options.** "Stop the music" only appears when something is playing and you
   may control it; "edit location" only appears for admins. The base "open the DJ panel" option
   is always registered.

### Other things worth checking

- **"The database is unavailable."** oxmysql is not connected. Playback still works; playlists,
  saved locations and audit rows do not. Check your `mysql_connection_string` and that oxmysql
  starts before this resource.
- **No locations at all.** `Config.DefaultLocations` is empty and the database has no rows.
  `/djadmin list` writes the full picture to the server console.
- **A location edit did not appear for players.** It should be immediate — the server pushes a
  fresh location list and re-sends state to everyone holding a session. If it did not, run
  `/djreload` to reload from the database.
- **Being kicked for "security".** The strike escalation fired. The console and the audit table
  record which flag and why. Only one thing raises a strike — a payload that does not fit its
  schema — so an ordinary player collecting them is a bug in this resource, not a threshold to
  raise. Read the flag reasons before touching `Config.Security.strikes`.
- **`permission:refused`, `proximity:refused`, `rate_limit:refused` or `session:stale` in the
  console.** These are traces, not punishments: the request was dropped and the player was
  charged nothing. One line per player per ten seconds per kind. A steady stream of
  `permission:refused` from one player usually means their job or group changed while their panel
  was open; a steady stream of `proximity:refused` means they are sitting right on a booth's
  radius.

---

## Commands and integration reference

### Player commands

| Command | Where | Description |
|---|---|---|
| `/dj` | Client | Open the panel at the nearest booth, or close it if it is open. The command name is `Config.Command`; set it to `false` to register nothing. |
| `F7` | Client | The same toggle, registered with `lib.addKeybind` as `nexdev_djsystem_panel` so players can rebind it. `Config.OpenKey`; set it to `false` to register no keybind. |
| `/djstreamer` | Client | Toggle streamer mode. |
| `/djaudiodebug` | Client | **Debug builds only.** Prints the positional audio solver's state to the player's own console — clock offset, energy, master volume, mute and streamer flags, NUI readiness, and per-booth uid, distance, gain and position. Registered by `client/cl_audio.lua` only when `Config.Debug` is true, so a live server never carries it. |

An `ox_lib` radial submenu also appears while you are standing at a booth you are not known to be
barred from, with entries for opening the panel, skipping the track, stopping the music and
toggling streamer mode.

### Creator commands

All require `nexdev_djsystem.creator` or `nexdev_djsystem.admin` (enforced on the server when the save or
delete callback fires).

| Command | Description |
|---|---|
| `/djcreate` | Build a new location from scratch. |
| `/djedit [id]` | Edit an existing location. Omit the id for a picker. |
| `/djdelete [id]` | Delete a database-backed location. Omit the id for a picker. |
| `/djcreator` | Root menu with all three of the above. |

### Admin commands

Registered through `lib.addCommand` with `restricted = Config.Permissions.adminAce`, so they are
invisible to anyone who does not hold `nexdev_djsystem.admin`. All three also work from the server
console.

| Command | Description |
|---|---|
| `/djstop <locationId>` | Force stop playback at a location and release the DJ claim. |
| `/djreload` | Reload locations from the database. |
| `/djadmin list` | List every location: source (config or database), current DJ, listener count, session count and current track. The full listing goes to the server console; a player gets the headline. |
| `/djadmin stop <locationId>` | Same as `/djstop`. |
| `/djadmin kick <serverId>` | Close every DJ session that player holds and release any claim they hold. |

### The usable item

Off by default. Set `Config.Item.enabled = true` and `ox_inventory` must be running; the resource
then registers `Config.Item.name` (default `dj_controller`) as a usable item that opens the panel
at the nearest booth the player is permitted to use. If `ox_inventory` is not started, the item is
skipped with a console warning rather than erroring.

`Config.Item.boothItem` and `Config.Item.consumeOnPlace` are reserved configuration keys; no
runtime behaviour reads them in 1.0.0.

### Exports

**`nexdev_djsystem` registers no exports.** There is no `exports('…')` call anywhere in the
resource, on either side. That is deliberate: an export is an unauthenticated entry point into
authoritative state, and every operation here has to run through the guard chain with a real
`source` behind it.

Integrate through the net surface below instead, or — if you are extending the resource itself —
through the global tables it publishes internally.

### Server callbacks (`lib.callback`)

Awaited from a client, registered on the server in `server/sv_main.lua`. Each one is guarded by
rate limit → schema → permission → proximity.

| Callback | Payload | Returns |
|---|---|---|
| `nexdev_djsystem:sv:getBootstrap` | `{}` | `{ locations, settings }` |
| `nexdev_djsystem:sv:openSession` | `{ locationId }` | `false` or `{ state, permissions }` |
| `nexdev_djsystem:sv:closeSession` | `{ locationId }` | `true` |
| `nexdev_djsystem:sv:control` | `{ locationId, action, value? }` | `boolean` |
| `nexdev_djsystem:sv:queueAdd` | `{ locationId, url }` | `false` or `{ track, token }` |
| `nexdev_djsystem:sv:queueOp` | `{ locationId, op, index, toIndex? }` | `boolean` |
| `nexdev_djsystem:sv:reportTrackMeta` | `{ locationId, token, duration, title?, uid? }` | `boolean` |
| `nexdev_djsystem:sv:trackEnded` | `{ locationId, uid, reason? }` | `boolean` |
| `nexdev_djsystem:sv:effects` | `{ locationId, effects }` | `boolean` |
| `nexdev_djsystem:sv:soundboard` | `{ locationId, soundKey }` | `boolean` |
| `nexdev_djsystem:sv:playlistList` | `{ locationId }` | `array` — or `false` when the request was refused |
| `nexdev_djsystem:sv:playlistSave` | `{ locationId, name, tracks, shared, id? }` | `false` or `{ id, playlists? }` |
| `nexdev_djsystem:sv:playlistRename` | `{ id, name, locationId? }` | `false` or `{ ok = true, playlists? }` — renames in place, never touches the tracks |
| `nexdev_djsystem:sv:playlistDelete` | `{ id, locationId? }` | `false` or `{ ok = true, playlists? }` |
| `nexdev_djsystem:sv:playlistLoad` | `{ locationId, id, mode }` | `boolean` (`mode` is `replace` or `append`) |
| `nexdev_djsystem:sv:locationSave` | `{ location }` | `false` or `{ id }` — creator only |
| `nexdev_djsystem:sv:locationDelete` | `{ locationId }` | `boolean` — creator or admin only |

`action` is one of `play pause resume stop next prev seek volume distance loop shuffle skipfwd
skipback falloff`. `op` is one of `remove move clear playnow`.

The three mutating playlist callbacks hand the refreshed list back in the same reply, so the
interface does not have to follow every save, rename or delete with a `playlistList` call and
spend a second `playlist` rate token on a quick action. Read the field carefully:

- `playlists` **present** — use it, whether it holds rows or is empty. Empty means this booth has
  none, and Lua serialises that as `{}`, not `[]`.
- `playlists` **absent** — the server could not build the list (no `locationId` was supplied, or
  the database was unavailable). Keep the rows you already have and refresh separately; it never
  means "the list is now empty".

`playlistList` follows the same rule and it matters more there, because it is the call the panel
mounts on. It returns an **array** on success — an empty one honestly means "you have no sets at
this booth" — and `false` when the request was refused outright, by the guard or by an
unavailable database. The two must not be collapsed: returning `{}` for a refusal rendered a
rate-limited or permission-refused refresh as "No saved sets yet" and hid the player's real sets
behind a message that was untrue. A silent refusal means the server does not explain itself; it
does not mean the server may lie. The client bridge passes `false` through and the panel keeps
the rows it already had.

`locationId` on `playlistRename` and `playlistDelete` is optional and purely advisory: supplying
it is what makes the reply carry the list. Ownership is always checked against the database row,
never against the location.

### Server to client events

| Event | Payload |
|---|---|
| `nexdev_djsystem:cl:state` | `{ locationId, state, serverNow, token? }` — full authoritative snapshot |
| `nexdev_djsystem:cl:tick` | `{ locationId, position, serverNow, playing }` — lightweight resync |
| `nexdev_djsystem:cl:locations` | `{ locations }` — the location list changed |
| `nexdev_djsystem:cl:effects` | `{ locationId, effects }` |
| `nexdev_djsystem:cl:soundboard` | `{ locationId, soundKey, coords }` |
| `nexdev_djsystem:cl:permissions` | `{ locationId, permissions }` |
| `nexdev_djsystem:cl:notify` | `{ type, description }` |
| `nexdev_djsystem:cl:sessionClosed` | `{ locationId, reason? }` — the server tore this player's session down; the panel closes itself and explains why |
| `nexdev_djsystem:cl:openNearest` | `{ locationId }` — sent by the usable item handler |

These are one-directional pushes. Nothing the client sends on them is trusted, and the client
handlers only ever write to the local store.

### Internal Lua globals

Available to code inside this resource (they are globals, not exports, and are not reachable from
another resource):

- Shared: `Config`, `Utils`, `Validation`, `Framework`
- Server: `Sec`, `Perm`, `DB`, `State`, `Playlists`
- Client: `DJ` (the state store), `NUI`, `Audio`, `Booth`, `Effects`, `SoundPoints`, `Creator`

One server hook is worth knowing about if you are wiring this into your own admin tooling:
`Sec.SetBanAdapter(fn)` registers the function the strike escalation calls when
`Config.Security.autoBan` is on and the ban threshold is reached. Without an adapter the
escalation stops at a kick.

---

## Configuration reference

Every option is documented inline in the config files. This is the map.

### `config/config.lua`

| Key | Default | Purpose |
|---|---|---|
| `Config.Debug` | `false` | Verbose console output plus in-world debug draw for sound points and emitters. Leave off in production. |
| `Config.Locale` | `'en'` | Language for every string. Must match a file in `locales/`, or `'auto'` to use ox_lib's own language. Falls back to English automatically. |
| `Config.Framework` | `'auto'` | `auto`, `esx`, `qb`, `qbx`, `ox` or `standalone`. |
| `Config.OpenKey` | `'F7'` | `lib.addKeybind` default key, or `false` for none. |
| `Config.Command` | `'dj'` | Chat command, or `false` for none. |
| `Config.RequirePresence` | `true` | Require the player to physically stand at the booth. |
| `Config.SessionRange` | `12.0` | Metres before a session is closed for walking away. |
| `Config.DJIdleTimeout` | `300` | Seconds of no input before the DJ claim is released. |
| `Config.ResyncInterval` | `30000` | Milliseconds between authoritative resync ticks. |
| `Config.MaxDriftSeconds` | `1.5` | Drift tolerated before the client hard-seeks. |
| `Config.UseTarget` | `true` | Use `ox_target`; false falls back to points and text UI. |
| `Config.TargetIcon` | `'fa-solid fa-compact-disc'` | Font Awesome 6 free solid. |
| `Config.TargetDistance` | `2.0` | Interaction distance in metres. |
| `Config.Item` | disabled | `ox_inventory` usable item integration. |
| `Config.StreamerModeDefault` | `false` | Initial default only; the setting is per player. |
| `Config.Audio` | — | Default falloff, distances, volumes, muffle, boost, update interval, fade. |
| `Config.BoothModels` / `Config.SpeakerModels` | 8 each | Props offered by the creator. |
| `Config.Effects` | — | Light and laser caps, draw distance, particle assets, beat reactivity. |
| `Config.Permissions` | — | `adminAce`, `creatorAce`, `adminGroups`, `adminJobs`. |
| `Config.Security` | — | Caps, URL policy, allow and deny lists, auto ban, logging, strikes, rate limits. The Discord webhook URL is **not** here — it is the server-only `nexdev_djsystem_webhook` convar. |
| `Config.UI` | — | Default accent, scale, anchor, blur, compact mode. |

### The other config files

- `config/locations.lua` — `Config.DefaultLocations`, four shipped booths and the full field
  documentation for the location shape.
- `config/effects.lua` — `Config.EffectDefaults` and `Config.EffectPresets` (eight presets), plus
  `Config.GetEffectPreset(key)`.
- `config/soundboard.lua` — `Config.Soundboard`, `Config.SoundboardCooldown` and
  `Config.GetSoundboardEntry(key)`.

### Locales

`locales/en.json` holds every string the resource can display, as flat dotted keys.
`Config.Locale` selects the file: `'fr'` loads `locales/fr.json`.

`shared/sh_locale.lua` resolves the value and loads it on both the client and the server.
This is deliberately **not** the `ox_lib 'locale'` manifest declaration, because that picks a
language from ox_lib's own source — the `ox:locale` convar on the server, each player's ox_lib
setting on the client — and would ignore `Config.Locale` entirely. Set `Config.Locale = 'auto'`
to hand the decision back to ox_lib.

English is always loaded as the base and the selected language is merged over the top, so a
partial translation only falls back for the keys it does not define. To add one, copy
`locales/en.json`, rename it, and translate as much of it as you want.

A missing, unreadable or malformed file logs **one** warning at startup and falls back to
English. Every string also has a hard-coded English fallback in the Lua, so even a completely
absent `locales/` directory degrades labels and never breaks a feature.

> Translate with the global `locale(key, ...)`. `lib.locale(key)` is the *loader* — it treats
> its argument as a language name — so passing a translation key to it makes ox_lib try to read
> `locales/<key>.json`, warn, and wipe the dictionary.

---

## File layout

```
nexdev_djsystem/
  fxmanifest.lua
  install.sql                  reference schema (created automatically at runtime)
  README.md
  config/
    config.lua                 main configuration
    locations.lua              Config.DefaultLocations
    effects.lua                Config.EffectPresets / Config.EffectDefaults
    soundboard.lua             Config.Soundboard
  locales/
    en.json
  shared/
    sh_locale.lua              resolves Config.Locale and loads the locale file
    sh_utils.lua               Utils
    sh_validation.lua          Validation — pure validators shared by client and server
    sh_framework.lua           framework detection
  client/
    cl_framework.lua           client framework bridge
    cl_main.lua                state store, sessions, keybinds, commands, radial
    cl_nui.lua                 every RegisterNUICallback and SendNUIMessage helper
    cl_audio.lua               positional gain solver, sync clock, NUI audio bridge
    cl_booth.lua               booth props, ox_target, ox_lib points fallback
    cl_effects.lua             lights, lasers, smoke, sparks, strobe renderer
    cl_soundpoints.lua         sound point registry, speaker props, debug draw
    cl_creator.lua             in-game location creator and editor
  server/
    sv_framework.lua           server framework bridge
    sv_security.lua            Sec — rate limits, validation, strikes, tokens, logging
    sv_permissions.lua         Perm — every access decision
    sv_database.lua            DB — oxmysql, schema, locations, playlists, audit log
    sv_state.lua               State — authoritative playback state and sync
    sv_main.lua                every callback, command and lifecycle hook
    sv_playlists.lua           Playlists — playlist CRUD
    version_check.lua          update notifier against the public versions repo
  web/
    package.json vite.config.js tailwind.config.js postcss.config.js index.html
    bun.lock                  committed, so every build resolves the same tree
    src/                       React source — build input, never streamed
    dist/                      BUILD OUTPUT — created by `bun run build`
      index.html
      assets/index.js          one JS chunk
      assets/style.css         one CSS file
```

Only `web/dist/` reaches players: `fxmanifest.lua` declares `ui_page 'web/dist/index.html'` and
streams `web/dist/**/*`. `web/src/` and `web/node_modules/` are build-time only and can be
deleted on a production server once the build has run — but keep `web/dist/`, or the resource
starts with no interface.
