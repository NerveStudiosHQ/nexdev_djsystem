import { useEffect, useState, useSyncExternalStore } from 'react';
import { fetchNui, onNui, isBrowser } from './nui.js';
import { clamp, hexToRgb, rgbToHex } from './format.js';
import { installDevMock } from './mock.js';

export const DEFAULT_PERMISSIONS = {
  canControl: false,
  canManageQueue: false,
  canEffects: false,
  canPlaylists: false,
  canSoundboard: false,
  isAdmin: false
};

export const DEFAULT_SETTINGS = {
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

const FALLOFFS = ['linear', 'quadratic', 'exponential'];
const LOOPS = ['off', 'one', 'all'];
const ANCHORS = [
  'top-left',
  'top',
  'top-right',
  'left',
  'center',
  'right',
  'bottom-left',
  'bottom',
  'bottom-right'
];

const POS_LIMIT = 2000;

const TOAST_TTL_MS = 4200;
const TOAST_MAX = 5;

const CLOSE_DEBOUNCE_MS = 250;

function isObject(value) {
  return !!value && typeof value === 'object' && !Array.isArray(value);
}

function str(value) {
  return typeof value === 'string' ? value : '';
}

function num(value, fallback, min, max) {
  const parsed = typeof value === 'number' ? value : Number(value);
  if (!Number.isFinite(parsed)) return fallback;
  return clamp(parsed, min, max);
}

function oneOf(value, allowed, fallback) {
  return allowed.indexOf(value) !== -1 ? value : fallback;
}

function normalizeHex(value) {
  if (typeof value !== 'string') return DEFAULT_SETTINGS.accent;
  if (!/^#?([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/.test(value.trim())) return DEFAULT_SETTINGS.accent;
  return rgbToHex(hexToRgb(value));
}

function normalizeTrack(raw) {
  if (!isObject(raw)) return null;
  return {
    ...raw,
    uid: str(raw.uid),
    kind: raw.kind === 'direct' ? 'direct' : 'youtube',
    id: str(raw.id) || null,
    url: str(raw.url),
    title: str(raw.title) || 'Untitled track',
    thumbnail: str(raw.thumbnail) || null,
    duration: num(raw.duration, 0, 0, 86400),
    addedBy: str(raw.addedBy)
  };
}

let serverConfig = {};

let serverLocations = [];

function resolveLabel(locationId, fallback) {
  for (let i = 0; i < serverLocations.length; i += 1) {
    if (serverLocations[i].id === locationId && serverLocations[i].label) {
      return serverLocations[i].label;
    }
  }
  return fallback;
}

function normalizeState(raw) {
  if (!isObject(raw)) return null;

  const queue = Array.isArray(raw.queue)
    ? raw.queue.map(normalizeTrack).filter(Boolean).slice(0, 200)
    : [];

  const locationId = str(raw.locationId);

  return {
    ...raw,
    locationId,
    label: resolveLabel(locationId, str(raw.label) || locationId),
    playing: raw.playing === true,
    paused: raw.paused === true,
    track: normalizeTrack(raw.track),
    position: num(raw.position, 0, 0, 86400),
    stamp: num(raw.stamp, 0, 0, 9007199254740991),
    volume: num(raw.volume, 0.5, 0, 1),
    distance: num(raw.distance, 30, 0, 500),
    falloff: oneOf(raw.falloff, FALLOFFS, 'linear'),
    loop: oneOf(raw.loop, LOOPS, 'off'),
    shuffle: raw.shuffle === true,
    queue,
    dj: isObject(raw.dj)
      ? { ...raw.dj, serverId: num(raw.dj.serverId, 0, 0, 4096), name: str(raw.dj.name) }
      : null,
    effects: isObject(raw.effects) ? raw.effects : {},
    listeners: num(raw.listeners, 0, 0, 4096),
    soundboard:
      Array.isArray(raw.soundboard) && raw.soundboard.length > 0
        ? raw.soundboard
        : Array.isArray(serverConfig.soundboard)
          ? serverConfig.soundboard
          : [],
    presets:
      Array.isArray(raw.presets) && raw.presets.length > 0
        ? raw.presets
        : Array.isArray(serverConfig.presets)
          ? serverConfig.presets
          : []
  };
}

function normalizePermissions(raw) {
  const source = isObject(raw) ? raw : {};
  return {
    ...source,
    canControl: source.canControl === true,
    canManageQueue: source.canManageQueue === true,
    canEffects: source.canEffects === true,
    canPlaylists: source.canPlaylists === true,
    canSoundboard: source.canSoundboard === true,
    isAdmin: source.isAdmin === true
  };
}

function normalizePos(raw) {
  const source = isObject(raw) ? raw : {};
  return {
    x: Math.round(num(source.x, 0, -POS_LIMIT, POS_LIMIT)),
    y: Math.round(num(source.y, 0, -POS_LIMIT, POS_LIMIT))
  };
}

function normalizeSettings(raw) {
  const base = { ...DEFAULT_SETTINGS, ...(isObject(raw) ? raw : {}) };
  return {
    ...base,
    accent: normalizeHex(base.accent),
    scale: num(base.scale, DEFAULT_SETTINGS.scale, 0.7, 1.4),
    anchor: oneOf(base.anchor, ANCHORS, 'center'),
    pos: normalizePos(base.pos),
    blur: num(base.blur, DEFAULT_SETTINGS.blur, 0, 40),
    compact: base.compact === true,
    streamerMode: base.streamerMode === true,
    reduceMotion: base.reduceMotion === true,
    visualizer: base.visualizer !== false,
    localVolume: num(base.localVolume, DEFAULT_SETTINGS.localVolume, 0, 1)
  };
}

function normalizeLocations(raw) {
  if (!Array.isArray(raw)) return [];
  const out = [];
  for (let i = 0; i < raw.length && out.length < 200; i += 1) {
    const item = raw[i];
    if (!isObject(item)) continue;
    const id = str(item.id);
    if (id.length === 0) continue;
    out.push({
      ...item,
      id,
      label: str(item.label) || id,
      distance: num(item.distance, -1, -1, 100000),
      listeners: num(item.listeners, 0, 0, 4096),
      playing: item.playing === true
    });
  }
  return out;
}

function deepMerge(base, patch) {
  if (!isObject(patch)) return isObject(base) ? { ...base } : {};
  const out = isObject(base) ? { ...base } : {};
  const keys = Object.keys(patch);
  for (let i = 0; i < keys.length; i += 1) {
    const key = keys[i];
    const value = patch[key];
    out[key] = isObject(value) ? deepMerge(out[key], value) : value;
  }
  return out;
}

let snapshot = {
  visible: false,
  state: null,
  permissions: DEFAULT_PERMISSIONS,
  localPosition: 0,
  settings: DEFAULT_SETTINGS,
  locations: [],
  config: serverConfig,
  toasts: []
};

const listeners = new Set();

function getSnapshot() {
  return snapshot;
}

function subscribe(listener) {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

function emit() {
  listeners.forEach((listener) => {
    try {
      listener();
    } catch (err) {
      console.error('[nexdev_djsystem] store listener threw', err);
    }
  });
}

function setSnapshot(patch) {
  snapshot = { ...snapshot, ...patch };
  emit();
}

function patchState(patch) {
  if (!snapshot.state) return;
  setSnapshot({ state: { ...snapshot.state, ...patch } });
}

export function getStoreSnapshot() {
  return snapshot;
}

export function subscribeStore(listener) {
  return subscribe(listener);
}

let posBase = 0;
let posAt = 0;
let posAdvancing = false;
let posDuration = 0;

function monotonic() {
  if (typeof performance !== 'undefined' && typeof performance.now === 'function') {
    return performance.now();
  }
  return Date.now();
}

function setPositionBase(seconds, advancing, duration) {
  posBase = num(seconds, 0, 0, 86400);
  posAt = monotonic();
  posAdvancing = advancing === true;
  posDuration = num(duration, 0, 0, 86400);
}

export function getLivePosition() {
  if (!posAdvancing) return posBase;
  const value = posBase + (monotonic() - posAt) / 1000;
  if (posDuration > 0 && value > posDuration) return posDuration;
  return value > 0 ? value : 0;
}

export function applySettingsToDom(settings) {
  if (typeof document === 'undefined') return;

  const root = document.documentElement;
  if (!root) return;

  const clean = normalizeSettings(settings);

  const accent =
    serverConfig && typeof serverConfig.accent === 'string' && serverConfig.accent
      ? serverConfig.accent
      : clean.accent;

  const rgb = hexToRgb(accent);

  root.style.setProperty('--ox-accent-rgb', `${rgb.r} ${rgb.g} ${rgb.b}`);
  root.style.setProperty('--ox-accent-fg', onAccentForeground(rgb));

  root.style.setProperty('--accent', accent);
  root.style.setProperty('--accent-rgb', `${rgb.r} ${rgb.g} ${rgb.b}`);

  root.setAttribute('data-streamer', clean.streamerMode ? 'true' : 'false');
}

function onAccentForeground(rgb) {
  const channel = (v) => {
    const c = v / 255;
    return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
  };
  const luminance = 0.2126 * channel(rgb.r) + 0.7152 * channel(rgb.g) + 0.0722 * channel(rgb.b);
  return luminance > 0.45 ? '9 9 11' : '255 255 255';
}

let toastSeq = 0;
const toastTimers = new Map();

function removeToast(id) {
  const timer = toastTimers.get(id);
  if (timer) {
    clearTimeout(timer);
    toastTimers.delete(id);
  }

  const next = snapshot.toasts.filter((toast) => toast.id !== id);
  if (next.length !== snapshot.toasts.length) setSnapshot({ toasts: next });
}

function addToast(type, message) {
  const text = str(message).slice(0, 240);
  if (text.length === 0) return null;

  toastSeq += 1;
  const id = toastSeq;
  const toast = {
    id,
    type: oneOf(str(type), ['success', 'error', 'info', 'warning'], 'info'),
    message: text,
    at: Date.now()
  };

  const next = snapshot.toasts.concat([toast]);
  while (next.length > TOAST_MAX) {
    const dropped = next.shift();
    const timer = toastTimers.get(dropped.id);
    if (timer) {
      clearTimeout(timer);
      toastTimers.delete(dropped.id);
    }
  }

  setSnapshot({ toasts: next });
  toastTimers.set(
    id,
    setTimeout(() => removeToast(id), TOAST_TTL_MS)
  );

  return id;
}

function applyVisible(data) {
  const visible = data.visible === true;
  setSnapshot({ visible });

  if (typeof document !== 'undefined' && document.body) {
    document.body.setAttribute('data-dj-visible', visible ? 'true' : 'false');
  }

  if (!visible && typeof document !== 'undefined' && document.activeElement) {
    const active = document.activeElement;
    if (active && typeof active.blur === 'function') active.blur();
  }
}

function applyState(data) {
  const state = normalizeState(data.state);
  const permissions = normalizePermissions(data.permissions);

  const localPosition = Number.isFinite(Number(data.localPosition))
    ? num(data.localPosition, 0, 0, 86400)
    : state
      ? state.position
      : 0;

  setPositionBase(
    localPosition,
    !!(state && state.playing && !state.paused),
    state && state.track ? state.track.duration : 0
  );

  setSnapshot({ state, permissions, localPosition });
}

function applySettings(data) {
  const settings = normalizeSettings(data.settings !== undefined ? data.settings : data);
  applySettingsToDom(settings);
  setSnapshot({ settings });
}

function applyLocations(data) {
  if (isObject(data.config)) {
    serverConfig = data.config;
    applySettingsToDom(snapshot.settings);
  }
  serverLocations = normalizeLocations(data.locations);

  setSnapshot({
    locations: serverLocations,
    config: serverConfig,
    state: snapshot.state ? normalizeState(snapshot.state) : snapshot.state
  });
}

function applyToast(data) {
  addToast(data.type, data.message !== undefined ? data.message : data.description);
}

onNui('setVisible', applyVisible);
onNui('setState', applyState);
onNui('setLocalSettings', applySettings);
onNui('setLocations', applyLocations);
onNui('toast', applyToast);

let lastCloseAt = 0;

export const actions = {
  devSetVisible(next) {
    if (!isBrowser) return;
    setSnapshot({ visible: next === true });
    if (typeof document !== 'undefined' && document.body) {
      document.body.setAttribute('data-dj-visible', next === true ? 'true' : 'false');
    }
  },

  close() {
    const stamp = monotonic();
    if (stamp - lastCloseAt < CLOSE_DEBOUNCE_MS) return Promise.resolve(null);
    lastCloseAt = stamp;

    setSnapshot({ visible: false });
    if (typeof document !== 'undefined' && document.body) {
      document.body.setAttribute('data-dj-visible', 'false');
    }
    return fetchNui('ui:close', {});
  },

  control(action, value) {
    const name = str(action);
    if (name.length === 0) return Promise.resolve(null);

    const current = snapshot.state;
    if (current) {
      if (name === 'volume') {
        patchState({ volume: num(value, current.volume, 0, 1) });
      } else if (name === 'distance') {
        patchState({ distance: num(value, current.distance, 0, 500) });
      } else if (name === 'falloff') {
        patchState({ falloff: oneOf(str(value), FALLOFFS, current.falloff) });
      } else if (name === 'loop') {
        patchState({ loop: oneOf(str(value), LOOPS, current.loop) });
      } else if (name === 'shuffle') {
        patchState({ shuffle: value === undefined ? !current.shuffle : value === true });
      } else if (name === 'seek') {
        const target = num(value, 0, 0, 86400);
        setPositionBase(target, current.playing && !current.paused, current.track ? current.track.duration : 0);
        patchState({ position: target });
        setSnapshot({ localPosition: target });
      } else if (name === 'pause') {
        setPositionBase(getLivePosition(), false, current.track ? current.track.duration : 0);
        patchState({ paused: true });
      } else if (name === 'resume' || name === 'play') {
        setPositionBase(getLivePosition(), true, current.track ? current.track.duration : 0);
        patchState({ paused: false, playing: true });
      } else if (name === 'stop') {
        setPositionBase(0, false, 0);
        patchState({ playing: false, paused: false, position: 0 });
      }
    }

    const payload = { action: name };
    if (value !== undefined && value !== null) payload.value = value;
    return fetchNui('ui:control', payload);
  },

  queueAdd(url) {
    const clean = str(url).trim();
    if (clean.length === 0) {
      addToast('error', 'Paste a link first');
      return Promise.resolve(null);
    }
    if (clean.length > 512) {
      addToast('error', 'That link is too long');
      return Promise.resolve(null);
    }
    return fetchNui('ui:queueAdd', { url: clean });
  },

  queueOp(op, index, toIndex) {
    const name = oneOf(str(op), ['remove', 'move', 'clear', 'playnow'], '');
    if (name.length === 0) return Promise.resolve(null);

    const payload = { op: name };

    if (name !== 'clear') {
      const from = Math.floor(num(index, -1, -1, 1000));
      if (from < 0) return Promise.resolve(null);
      payload.index = from + 1;

      if (name === 'move') {
        const to = Math.floor(num(toIndex, -1, -1, 1000));
        if (to < 0) return Promise.resolve(null);
        payload.toIndex = to + 1;
      }
    }

    return fetchNui('ui:queueOp', payload);
  },

  setEffects(effects) {
    if (!isObject(effects)) return Promise.resolve(null);

    const current = snapshot.state && isObject(snapshot.state.effects) ? snapshot.state.effects : {};
    const merged = deepMerge(current, effects);

    patchState({ effects: merged });
    return fetchNui('ui:effects', { effects: merged });
  },

  soundboard(key) {
    const soundKey = str(key).trim();
    if (soundKey.length === 0 || soundKey.length > 64) return Promise.resolve(null);
    return fetchNui('ui:soundboard', { soundKey });
  },

  playlist(op, payload) {
    const name = oneOf(str(op), ['list', 'save', 'rename', 'delete', 'load'], '');
    if (name.length === 0) return Promise.resolve(null);
    return fetchNui('ui:playlist', { op: name, ...(isObject(payload) ? payload : {}) });
  },

  setSettings(patch) {
    if (!isObject(patch)) return Promise.resolve(null);

    const settings = normalizeSettings({ ...snapshot.settings, ...patch });
    applySettingsToDom(settings);
    setSnapshot({ settings });

    return fetchNui('ui:settings', { settings });
  },

  dismissToast(id) {
    removeToast(num(id, -1, -1, Number.MAX_SAFE_INTEGER));
  },

  pushToast(type, message) {
    return addToast(type, message);
  }
};

if (typeof window !== 'undefined') {
  window.addEventListener('keydown', (event) => {
    if (!event || event.key !== 'Escape') return;
    if (!snapshot.visible) return;

    const target = event.target;
    const tag = target && target.tagName ? String(target.tagName).toLowerCase() : '';
    if (tag === 'input' || tag === 'textarea' || tag === 'select') return;
    if (target && target.isContentEditable) return;

    event.preventDefault();
    actions.close();
  });
}

export function useDjStore() {
  return useSyncExternalStore(subscribe, getSnapshot, getSnapshot);
}

export function useLivePosition() {
  const [position, setPosition] = useState(getLivePosition);

  useEffect(() => {
    let frame = 0;
    let last = 0;
    let alive = true;

    const commit = () => {
      const next = getLivePosition();
      setPosition((prev) => (Math.abs(prev - next) < 0.05 ? prev : next));
    };

    const loop = (time) => {
      if (!alive) return;
      if (time - last >= 250) {
        last = time;
        commit();
      }
      frame = requestAnimationFrame(loop);
    };

    commit();
    frame = requestAnimationFrame(loop);

    return () => {
      alive = false;
      cancelAnimationFrame(frame);
    };
  }, []);

  return position;
}

if (isBrowser) {
  installDevMock();
}

applySettingsToDom(snapshot.settings);
