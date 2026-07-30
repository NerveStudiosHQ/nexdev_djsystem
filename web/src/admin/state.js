import { useSyncExternalStore } from 'react';
import { fetchNui, onNui } from '../lib/nui.js';

const EMPTY = {
  open: false,
  booths: [],
  config: {},
  busy: false,
  placing: false,
  pick: null
};

let snapshot = EMPTY;
const listeners = new Set();

function emit() {
  listeners.forEach((fn) => fn());
}

function setSnapshot(patch) {
  snapshot = { ...snapshot, ...patch };
  emit();
}

function subscribe(fn) {
  listeners.add(fn);
  return () => listeners.delete(fn);
}

function getSnapshot() {
  return snapshot;
}

export function useAdmin() {
  return useSyncExternalStore(subscribe, getSnapshot, getSnapshot);
}

function isObject(v) {
  return !!v && typeof v === 'object' && !Array.isArray(v);
}

function asArray(v) {
  return Array.isArray(v) ? v : [];
}

onNui('setAdmin', (data) => {
  if (!isObject(data)) return;
  setSnapshot({
    open: data.open === true,
    booths: asArray(data.booths),
    config: isObject(data.config) ? data.config : snapshot.config,
    busy: false,
    placing: false,
    pick: null
  });
});

onNui('adminBooths', (data) => {
  if (!isObject(data)) return;
  setSnapshot({ booths: asArray(data.booths), busy: false });
});

onNui('adminPlacing', (data) => {
  setSnapshot({ placing: isObject(data) ? data.active === true : false });
});

onNui('adminPick', (data) => {
  if (!isObject(data)) return;
  setSnapshot({
    placing: false,
    pick: data.cancelled === true ? null : { field: String(data.field || ''), value: data.value, at: data.at }
  });
});

onNui('adminBusy', (data) => {
  setSnapshot({ busy: isObject(data) ? data.busy === true : false });
});

export const adminActions = {
  close() {
    setSnapshot({ open: false, placing: false });
    fetchNui('admin:close', {});
  },

  async save(booth) {
    setSnapshot({ busy: true });
    const result = await fetchNui('admin:save', { booth });
    if (result && Array.isArray(result.booths)) {
      setSnapshot({ booths: result.booths, busy: false });
    } else {
      setSnapshot({ busy: false });
    }
    return !!(result && result.ok);
  },

  async remove(id) {
    setSnapshot({ busy: true });
    const result = await fetchNui('admin:delete', { id });
    if (result && Array.isArray(result.booths)) {
      setSnapshot({ booths: result.booths, busy: false });
    } else {
      setSnapshot({ busy: false });
    }
    return !!(result && result.ok);
  },

  teleport(id) {
    fetchNui('admin:teleport', { id });
  },

  pick(field, kind, opts) {
    setSnapshot({ placing: true, pick: null });
    fetchNui('admin:pick', { field, kind, opts: opts || {} });
  },

  clearPick() {
    if (snapshot.pick) setSnapshot({ pick: null });
  }
};

export function devSetAdminOpen(open) {
  setSnapshot({ open: open === true, placing: false, pick: null });
}

if (typeof window !== 'undefined' && !window.GetParentResourceName) {
  setSnapshot({
    open: false,
    booths: [
      {
        id: 'club_vanilla',
        label: 'Vanilla Unicorn',
        coords: { x: 127.4, y: -1298.3, z: 29.2 },
        heading: 30.0,
        persistent: true,
        booth: { model: 'ex_prop_ex_dj_01', spawn: true, heading: 30.0 },
        soundPoints: [
          { coords: { x: 127.4, y: -1298.3, z: 29.2 }, distance: 30 },
          { coords: { x: 119.8, y: -1287.1, z: 29.2 }, distance: 22 }
        ],
        audio: { falloff: 'linear', distance: 30, volume: 0.5, maxVolume: 1 },
        permissions: { mode: 'job', jobs: { unicorn: 0 }, gangs: {}, identifiers: [], ace: '' },
        effectPoints: [{ x: 127.0, y: -1299.0, z: 31.0, heading: 0, type: 'light' }],
        soundboard: true,
        blip: { enabled: true, sprite: 136, color: 27, scale: 0.7 }
      },
      {
        id: 'beach_festival',
        label: 'Vespucci beach stage',
        coords: { x: -1183.2, y: -1508.9, z: 4.6 },
        heading: 215.0,
        persistent: false,
        booth: { model: 'ba_prop_battle_dj_deck_01a', spawn: true, heading: 215.0 },
        soundPoints: [{ coords: { x: -1183.2, y: -1508.9, z: 4.6 }, distance: 55 }],
        audio: { falloff: 'exponential', distance: 55, volume: 0.6, maxVolume: 1 },
        permissions: { mode: 'open', jobs: {}, gangs: {}, identifiers: [], ace: '' },
        effectPoints: [],
        soundboard: true,
        blip: { enabled: false, sprite: 136, color: 27, scale: 0.7 }
      }
    ],
    config: {
      accent: '#7c5cff',
      boothModels: [
        { model: 'ex_prop_ex_dj_01', label: 'Nightclub dj booth' },
        { model: 'ba_prop_battle_dj_deck_01a', label: 'Battle dj deck' },
        { model: 'ba_prop_battle_dj_desk_01a', label: 'Battle dj desk' }
      ],
      speakerModels: [
        { model: 'prop_speaker_01', label: 'Speaker stack' },
        { model: 'sf_prop_sf_speaker_l_01a', label: 'Large speaker' }
      ],
      falloffs: ['linear', 'quadratic', 'exponential'],
      permissionModes: ['open', 'any', 'job', 'gang', 'identifier', 'ace', 'mixed'],
      limits: { maxSoundPoints: 12, maxEffectPoints: 24, maxLocations: 100 },
      audio: { minDistance: 2, maxDistance: 120 }
    }
  });
}
