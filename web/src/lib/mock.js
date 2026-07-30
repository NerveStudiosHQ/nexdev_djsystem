import { isBrowser } from './nui.js';

function thumb(label, from, to) {
  const svg =
    '<svg xmlns="http://www.w3.org/2000/svg" width="320" height="180" viewBox="0 0 320 180">' +
    '<defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1">' +
    '<stop offset="0%" stop-color="' +
    from +
    '"/><stop offset="100%" stop-color="' +
    to +
    '"/></linearGradient></defs>' +
    '<rect width="320" height="180" fill="url(#g)"/>' +
    '<circle cx="256" cy="46" r="52" fill="rgba(255,255,255,0.10)"/>' +
    '<circle cx="46" cy="150" r="70" fill="rgba(0,0,0,0.18)"/>' +
    '<text x="18" y="164" font-family="sans-serif" font-size="17" fill="rgba(255,255,255,0.92)">' +
    label +
    '</text></svg>';
  return 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(svg);
}

export const MOCK_PERMISSIONS = {
  canControl: true,
  canManageQueue: true,
  canEffects: true,
  canPlaylists: true,
  canSoundboard: true,
  isAdmin: true
};

export const MOCK_SETTINGS = {
  accent: '#7c5cff',
  scale: 1,
  anchor: 'center',
  pos: { x: 0, y: 0 },
  blur: 18,
  compact: false,
  streamerMode: false,
  reduceMotion: false,
  visualizer: true,
  localVolume: 1
};

export const MOCK_SOUNDBOARD = [
  { key: 'airhorn', label: 'Air horn', icon: 'horn', category: 'Stingers', volume: 0.8 },
  { key: 'rewind', label: 'Rewind', icon: 'rewind', category: 'Stingers', volume: 0.7 },
  { key: 'drop', label: 'Bass drop', icon: 'drop', category: 'Stingers', volume: 0.9 },
  { key: 'riser', label: 'Riser', icon: 'riser', category: 'Builds', volume: 0.7 },
  { key: 'scratch', label: 'Vinyl scratch', icon: 'disc', category: 'Builds', volume: 0.6 },
  { key: 'applause', label: 'Applause', icon: 'hands', category: 'Crowd', volume: 0.65 },
  { key: 'crowd', label: 'Crowd cheer', icon: 'crowd', category: 'Crowd', volume: 0.65 },
  { key: 'siren', label: 'Club siren', icon: 'siren', category: 'Stingers', volume: 0.75 },
  { key: 'laser', label: 'Laser sweep', icon: 'laser', category: 'Builds', volume: 0.6 },
  { key: 'kick', label: 'Kick roll', icon: 'kick', category: 'Builds', volume: 0.8 },
  { key: 'snare', label: 'Snare build', icon: 'snare', category: 'Builds', volume: 0.8 },
  { key: 'vinyl_stop', label: 'Tape stop', icon: 'stop', category: 'Stingers', volume: 0.7 }
];

export const MOCK_PRESETS = [
  { key: 'club', label: 'Club', effects: { lights: { enabled: true, mode: 'rgb' } } },
  { key: 'concert', label: 'Concert', effects: { lasers: { enabled: true, sweep: true } } },
  { key: 'chill', label: 'Chill', effects: { strobe: { enabled: false }, smoke: { enabled: true } } },
  { key: 'rave', label: 'Rave', effects: { strobe: { enabled: true, rate: 0.8 } } }
];

export const MOCK_EFFECTS = {
  enabled: true,
  lights: {
    enabled: true,
    mode: 'rgb',
    color: { r: 124, g: 92, b: 255 },
    intensity: 0.75,
    range: 22,
    speed: 0.55,
    move: true,
    beat: true,
    count: 6
  },
  lasers: {
    enabled: true,
    mode: 'rgb',
    color: { r: 61, g: 220, b: 151 },
    intensity: 0.6,
    length: 34,
    speed: 0.7,
    sweep: true,
    beat: true,
    count: 8
  },
  smoke: {
    enabled: true,
    density: 0.35,
    color: { r: 220, g: 220, b: 235 }
  },
  sparks: {
    enabled: false,
    intensity: 0.4
  },
  strobe: {
    enabled: false,
    rate: 0.5
  }
};

export const MOCK_TRACKS = [
  {
    uid: 'a1b2c3d4',
    kind: 'youtube',
    id: 'dQw4w9WgXcQ',
    url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
    title: 'Neon corridor (extended club mix)',
    thumbnail: thumb('Neon corridor', '#7c5cff', '#1b1145'),
    duration: 254,
    addedBy: 'Mika Ferrer'
  },
  {
    uid: 'b2c3d4e5',
    kind: 'youtube',
    id: 'kJQP7kiw5Fk',
    url: 'https://www.youtube.com/watch?v=kJQP7kiw5Fk',
    title: 'Midnight drive',
    thumbnail: thumb('Midnight drive', '#3ddc97', '#0b3b2c'),
    duration: 198,
    addedBy: 'Mika Ferrer'
  },
  {
    uid: 'c3d4e5f6',
    kind: 'direct',
    id: null,
    url: 'https://cdn.example.com/sets/vaulted-room.mp3',
    title: 'Vaulted room (live cut)',
    thumbnail: thumb('Vaulted room', '#ffb454', '#4a2606'),
    duration: 412,
    addedBy: 'Dee Okonkwo'
  },
  {
    uid: 'd4e5f6a7',
    kind: 'youtube',
    id: '9bZkp7q19f0',
    url: 'https://www.youtube.com/watch?v=9bZkp7q19f0',
    title: 'Static bloom',
    thumbnail: thumb('Static bloom', '#ff5c6c', '#3d0a17'),
    duration: 227,
    addedBy: 'Rowan Vale'
  },
  {
    uid: 'e5f6a7b8',
    kind: 'youtube',
    id: 'JGwWNGJdvx8',
    url: 'https://www.youtube.com/watch?v=JGwWNGJdvx8',
    title: 'Harbour lights at 3am',
    thumbnail: thumb('Harbour lights', '#4cc9f0', '#08283d'),
    duration: 301,
    addedBy: 'Rowan Vale'
  },
  {
    uid: 'f6a7b8c9',
    kind: 'youtube',
    id: 'fJ9rUzIMcZQ',
    url: 'https://www.youtube.com/watch?v=fJ9rUzIMcZQ',
    title: 'Concrete garden',
    thumbnail: thumb('Concrete garden', '#c77dff', '#2a0f45'),
    duration: 189,
    addedBy: 'Sami Kaur'
  }
];

export const MOCK_LOCATIONS = [
  {
    id: 'club_vanilla',
    label: 'Vanilla Unicorn',
    coords: { x: 127.0, y: -1298.0, z: 29.2 },
    distance: 8.4,
    listeners: 6,
    playing: true,
    soundboard: true,
    persistent: false
  },
  {
    id: 'galaxy_rooftop',
    label: 'Galaxy rooftop',
    coords: { x: -1388.0, y: -586.0, z: 30.3 },
    distance: 1420.5,
    listeners: 0,
    playing: false,
    soundboard: true,
    persistent: true
  },
  {
    id: 'pier_stage',
    label: 'Del Perro pier stage',
    coords: { x: -1850.0, y: -1240.0, z: 8.6 },
    distance: 2860.1,
    listeners: 2,
    playing: true,
    soundboard: false,
    persistent: true
  }
];

export const MOCK_CONFIG = {
  soundboard: MOCK_SOUNDBOARD,
  presets: MOCK_PRESETS,
  audio: {
    maxDistance: 120,
    minDistance: 2,
    falloffs: ['linear', 'quadratic', 'exponential']
  },
  limits: {
    maxQueue: 100,
    maxPlaylists: 25,
    maxPlaylistTracks: 100,
    maxUrlLength: 512,
    maxTitle: 140
  }
};

export const MOCK_PLAYLISTS = [
  {
    id: 1,
    name: 'Friday peak hour',
    owner_name: 'Mika Ferrer',
    shared: 1,
    location_id: 'club_vanilla',
    tracks: [MOCK_TRACKS[0], MOCK_TRACKS[1], MOCK_TRACKS[3]]
  },
  {
    id: 2,
    name: 'Warm up / slow build',
    owner_name: 'Mika Ferrer',
    shared: 0,
    location_id: null,
    tracks: [MOCK_TRACKS[4], MOCK_TRACKS[5]]
  },
  {
    id: 3,
    name: 'Rooftop sunset',
    owner_name: 'Rowan Vale',
    shared: 1,
    location_id: 'galaxy_rooftop',
    tracks: [MOCK_TRACKS[2], MOCK_TRACKS[4]]
  }
];

export const MOCK_STATE = {
  locationId: 'club_vanilla',
  label: '',
  playing: true,
  paused: false,
  track: MOCK_TRACKS[0],
  position: 68,
  stamp: 0,
  volume: 0.62,
  distance: 30,
  falloff: 'linear',
  loop: 'all',
  shuffle: false,
  queue: [MOCK_TRACKS[1], MOCK_TRACKS[2], MOCK_TRACKS[3], MOCK_TRACKS[4], MOCK_TRACKS[5]],
  dj: { serverId: 3, name: 'Mika Ferrer' },
  effects: MOCK_EFFECTS,
  listeners: 6
};

function clone(value) {
  try {
    return JSON.parse(JSON.stringify(value));
  } catch (err) {
    return value;
  }
}

let state = clone(MOCK_STATE);
let settings = clone(MOCK_SETTINGS);
let playlists = clone(MOCK_PLAYLISTS);
let visible = true;
let installed = false;
let uidSeq = 0;

function nextUid() {
  uidSeq += 1;
  return `mock${String(uidSeq).padStart(4, '0')}`;
}

function send(message) {
  if (typeof window === 'undefined') return;
  window.postMessage(message, '*');
}

function soundboardEnabledFor(locationId) {
  for (let i = 0; i < MOCK_LOCATIONS.length; i += 1) {
    if (MOCK_LOCATIONS[i].id === locationId) return MOCK_LOCATIONS[i].soundboard !== false;
  }
  return true;
}

function broadcastState() {
  const payload = clone(state);
  payload.soundboardEnabled = soundboardEnabledFor(state.locationId);

  send({
    action: 'setState',
    state: payload,
    permissions: MOCK_PERMISSIONS,
    localPosition: state.position
  });
}

function broadcastVisible() {
  send({ action: 'setVisible', visible });
}

function toast(type, message) {
  send({ action: 'toast', type, message });
}

function pushAudio() {
  if (typeof window === 'undefined') return;
  if (!/[?&]audio=1/.test(window.location.search)) return;

  if (!state.track) {
    send({ action: 'audio:stop', locationId: state.locationId });
    return;
  }

  send({
    action: 'audio:load',
    locationId: state.locationId,
    uid: state.track.uid,
    kind: state.track.kind,
    id: state.track.id,
    url: state.track.url,
    startAt: state.position,
    volume: state.volume,
    paused: state.paused
  });
}

function currentDuration() {
  return state.track && state.track.duration > 0 ? state.track.duration : 0;
}

function advance(direction) {
  const queue = state.queue;

  if (direction === 'prev') {
    if (state.position > 5) {
      state.position = 0;
      pushAudio();
      return;
    }
    if (state.track) queue.push(state.track);
    state.track = queue.length > 0 ? queue.shift() : null;
  } else {
    if (state.loop === 'one' && state.track) {
      state.position = 0;
      pushAudio();
      return;
    }
    if (state.loop === 'all' && state.track) queue.push(state.track);
    state.track = queue.length > 0 ? queue.shift() : null;
  }

  state.position = 0;
  state.playing = !!state.track;
  state.paused = false;
  pushAudio();
}

function handleControl(data) {
  const action = typeof data.action === 'string' ? data.action : '';
  const value = data.value;

  switch (action) {
    case 'play':
    case 'resume':
      state.playing = !!state.track;
      state.paused = false;
      send({ action: 'audio:resume', locationId: state.locationId });
      break;
    case 'pause':
      state.paused = true;
      send({ action: 'audio:pause', locationId: state.locationId });
      break;
    case 'stop':
      state.playing = false;
      state.paused = false;
      state.position = 0;
      send({ action: 'audio:stop', locationId: state.locationId });
      break;
    case 'next':
      advance('next');
      break;
    case 'prev':
      advance('prev');
      break;
    case 'skipfwd':
      state.position = Math.min(currentDuration() || 1e9, state.position + 15);
      send({ action: 'audio:seek', locationId: state.locationId, position: state.position });
      break;
    case 'skipback':
      state.position = Math.max(0, state.position - 15);
      send({ action: 'audio:seek', locationId: state.locationId, position: state.position });
      break;
    case 'seek':
      state.position = Math.max(0, Math.min(currentDuration() || 1e9, Number(value) || 0));
      send({ action: 'audio:seek', locationId: state.locationId, position: state.position });
      break;
    case 'volume':
      state.volume = Math.max(0, Math.min(1, Number(value) || 0));
      send({ action: 'audio:volume', locationId: state.locationId, volume: state.volume });
      break;
    case 'distance':
      state.distance = Math.max(1, Math.min(500, Number(value) || 30));
      break;
    case 'falloff':
      state.falloff = typeof value === 'string' ? value : state.falloff;
      break;
    case 'loop':
      state.loop = typeof value === 'string' ? value : state.loop;
      break;
    case 'shuffle':
      state.shuffle = value === undefined ? !state.shuffle : value === true;
      break;
    default:
      return false;
  }

  broadcastState();
  return true;
}

function handleQueueAdd(data) {
  const url = typeof data.url === 'string' ? data.url : '';
  const match = url.match(/[A-Za-z0-9_-]{11}/);
  const id = match ? match[0] : null;
  const direct = !/youtu/i.test(url);

  const track = {
    uid: nextUid(),
    kind: direct ? 'direct' : 'youtube',
    id: direct ? null : id,
    url,
    title: direct ? 'Direct stream' : 'Queued from a link',
    thumbnail: thumb('Queued', '#7c5cff', '#141826'),
    duration: 0,
    addedBy: 'You'
  };

  if (state.queue.length >= 100) {
    toast('error', 'The queue is full');
    return false;
  }

  state.queue.push(track);

  if (!state.track) {
    state.track = state.queue.shift();
    state.position = 0;
    state.playing = true;
    state.paused = false;
    pushAudio();
  }

  broadcastState();
  toast('success', 'Added to the queue');
  return { track };
}

function handleQueueOp(data) {
  const op = typeof data.op === 'string' ? data.op : '';
  const index = Math.floor(Number(data.index)) - 1;
  const toIndex = Math.floor(Number(data.toIndex)) - 1;

  if (op === 'clear') {
    state.queue = [];
  } else if (op === 'remove') {
    if (index < 0 || index >= state.queue.length) return false;
    state.queue.splice(index, 1);
  } else if (op === 'move') {
    if (index < 0 || index >= state.queue.length) return false;
    if (toIndex < 0 || toIndex >= state.queue.length) return false;
    const moved = state.queue.splice(index, 1)[0];
    state.queue.splice(toIndex, 0, moved);
  } else if (op === 'playnow') {
    if (index < 0 || index >= state.queue.length) return false;
    const picked = state.queue.splice(index, 1)[0];
    if (state.track && state.loop === 'all') state.queue.push(state.track);
    state.track = picked;
    state.position = 0;
    state.playing = true;
    state.paused = false;
    pushAudio();
  } else {
    return false;
  }

  broadcastState();
  return true;
}

function playlistRow(item) {
  const mine = item.owner_name === 'You' || item.owner_name === 'Mika Ferrer';

  return {
    id: item.id,
    name: item.name,
    count: Array.isArray(item.tracks) ? item.tracks.length : 0,
    shared: item.shared,
    owner_name: mine ? '' : item.owner_name,
    mine
  };
}

function playlistList() {
  return playlists.map(playlistRow);
}

function handlePlaylist(data) {
  const op = typeof data.op === 'string' ? data.op : '';

  if (op === 'list') return playlistList();

  if (op === 'rename') {
    const found = playlists.find((item) => item.id === data.id);
    if (!found) return false;

    const name = typeof data.name === 'string' && data.name.trim() ? data.name.trim() : '';
    if (name.length === 0) return false;

    found.name = name;
    toast('success', 'Playlist renamed');
    return { ok: true, playlists: playlistList() };
  }

  if (op === 'save') {
    const name = typeof data.name === 'string' && data.name.trim() ? data.name.trim() : 'Untitled set';

    const tracks = Array.isArray(data.tracks) ? clone(data.tracks) : [];
    if (tracks.length === 0) return false;

    const existing = playlists.find((item) => item.id === data.id);

    if (existing) {
      existing.name = name;
      existing.shared = data.shared ? 1 : 0;
      existing.tracks = tracks;
      toast('success', 'Playlist updated');
      return { id: existing.id, playlists: playlistList() };
    }

    const id = playlists.reduce((max, item) => Math.max(max, item.id), 0) + 1;
    playlists.push({
      id,
      name,
      owner_name: 'You',
      shared: data.shared ? 1 : 0,
      location_id: state.locationId,
      tracks
    });
    toast('success', 'Playlist saved');
    return { id, playlists: playlistList() };
  }

  if (op === 'delete') {
    const before = playlists.length;
    playlists = playlists.filter((item) => item.id !== data.id);
    if (playlists.length === before) return false;
    toast('success', 'Playlist deleted');
    return { ok: true, playlists: playlistList() };
  }

  if (op === 'load') {
    const found = playlists.find((item) => item.id === data.id);
    if (!found) return false;

    const tracks = clone(found.tracks || []);
    if (data.mode === 'append') {
      state.queue = state.queue.concat(tracks);
    } else {
      state.queue = tracks;
      state.track = state.queue.length > 0 ? state.queue.shift() : null;
      state.position = 0;
      state.playing = !!state.track;
      state.paused = false;
      pushAudio();
    }

    broadcastState();
    toast('success', `Loaded ${found.name}`);
    return true;
  }

  return false;
}

function devFetch(name, data) {
  const payload = data && typeof data === 'object' ? data : {};

  return new Promise((resolve) => {
    setTimeout(() => {
      let result = null;

      switch (name) {
        case 'ui:close':
          visible = false;
          broadcastVisible();
          result = true;
          break;

        case 'ui:control':
          result = handleControl(payload);
          break;

        case 'ui:queueAdd':
          result = handleQueueAdd(payload);
          break;

        case 'ui:queueOp':
          result = handleQueueOp(payload);
          break;

        case 'ui:effects':
          if (payload.effects && typeof payload.effects === 'object') {
            state.effects = clone(payload.effects);
            broadcastState();
          }
          result = true;
          break;

        case 'ui:soundboard':
          toast('info', `Soundboard: ${payload.soundKey}`);
          result = true;
          break;

        case 'ui:playlist':
          result = handlePlaylist(payload);
          break;

        case 'ui:settings':
          settings = { ...settings, ...(payload.settings || {}) };
          send({ action: 'setLocalSettings', settings: clone(settings) });
          result = true;
          break;

        case 'ui:heartbeat':
          result = true;
          break;

        case 'audio:ready':
          if (state.track && state.track.uid === payload.uid) {
            if (payload.duration > 0) state.track.duration = payload.duration;
            if (payload.title) state.track.title = payload.title;
            broadcastState();
          }
          result = true;
          break;

        case 'audio:ended':
          advance('next');
          broadcastState();
          result = true;
          break;

        case 'audio:error':
          toast('error', `Playback failed: ${payload.message}`);
          result = true;
          break;

        case 'audio:energy':
          result = true;
          break;

        default:
          result = null;
          break;
      }

      resolve(result);
    }, 40);
  });
}

export function installDevMock() {
  if (!isBrowser || installed || typeof window === 'undefined') return;
  installed = true;

  window.__DJ_DEV_NUI__ = devFetch;

  setTimeout(() => {
    send({ action: 'setLocalSettings', settings: clone(settings) });
    send({
      action: 'setLocations',
      locations: clone(MOCK_LOCATIONS),
      config: clone(MOCK_CONFIG)
    });
    broadcastState();
    broadcastVisible();
    pushAudio();
    toast('info', 'Browser dev mode — the Lua side is mocked');
  }, 0);

  setInterval(() => {
    if (!state.playing || state.paused || !state.track) return;

    state.position += 1;

    const duration = currentDuration();
    if (duration > 0 && state.position >= duration) {
      advance('next');
    }

    broadcastState();
  }, 1000);

  window.__DJ_MOCK__ = {
    show() {
      visible = true;
      broadcastVisible();
    },
    hide() {
      visible = false;
      broadcastVisible();
    },
    toggle() {
      visible = !visible;
      broadcastVisible();
    },
    booth(id) {
      const found = MOCK_LOCATIONS.find((item) => item.id === id);
      if (!found) return false;
      state.locationId = found.id;
      broadcastState();
      return true;
    },
    state() {
      return clone(state);
    }
  };

  window.addEventListener('keydown', (event) => {
    if (event && event.key === 'F2') {
      event.preventDefault();
      visible = !visible;
      broadcastVisible();
    }
  });
}
