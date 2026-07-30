import { fetchNui, onNui, isBrowser } from './nui.js';
import { clamp } from './format.js';

const AUDIO_ROOT_ID = 'dj-audio-root';
const YT_API_ID = 'dj-youtube-iframe-api';
const YT_API_SRC = 'https://www.youtube.com/iframe_api';
const YT_API_TIMEOUT_MS = 15000;

const ENERGY_INTERVAL_MS = 66;
const ENERGY_EPSILON = 0.02;
const ENERGY_KEEPALIVE_TICKS = 5;

const DURATION_POLL_MS = 250;
const DURATION_POLL_MAX = 48;

const PLAY_RETRY_MS = 900;
const PLAY_RETRY_MAX = 4;

const SFX_POOL_MAX = 6;

const YT_UNSTARTED = -1;
const YT_ENDED = 0;
const YT_PLAYING = 1;
const YT_PAUSED = 2;
const YT_BUFFERING = 3;
const YT_CUED = 5;

const YT_ID_RE = /^[A-Za-z0-9_-]{11}$/;

const YT_ID_PATTERNS = [
  /[?&]v=([A-Za-z0-9_-]{11})/,
  /youtu\.be\/([A-Za-z0-9_-]{11})/,
  /\/embed\/([A-Za-z0-9_-]{11})/,
  /\/shorts\/([A-Za-z0-9_-]{11})/,
  /\/live\/([A-Za-z0-9_-]{11})/,
  /\/v\/([A-Za-z0-9_-]{11})/
];

const MEDIA_ERROR_TEXT = {
  1: 'aborted',
  2: 'network_error',
  3: 'decode_error',
  4: 'source_not_supported'
};

const YT_ERROR_TEXT = {
  2: 'invalid_parameter',
  5: 'html5_player_error',
  100: 'video_not_found',
  101: 'embedding_disabled',
  150: 'embedding_disabled'
};

const players = new Map();

const sfxPool = [];

let sharedContext = null;
let sharedContextFailed = false;

let ytApiPromise = null;

function log(...args) {
  console.log('[nexdev_djsystem:audio]', ...args);
}

function warn(...args) {
  console.warn('[nexdev_djsystem:audio]', ...args);
}

function nowMs() {
  if (typeof performance !== 'undefined' && typeof performance.now === 'function') {
    return performance.now();
  }
  return Date.now();
}

function isObject(value) {
  return !!value && typeof value === 'object';
}

function asString(value) {
  return typeof value === 'string' ? value : '';
}

function asNumber(value, fallback, min, max) {
  const parsed = typeof value === 'number' ? value : Number(value);
  if (!Number.isFinite(parsed)) return fallback;
  return clamp(parsed, min, max);
}

function asGain(value) {
  return asNumber(value, 0.5, 0, 1);
}

function cssSafe(value) {
  return String(value).replace(/[^A-Za-z0-9_-]/g, '_');
}

function strictKey(data) {
  const id = asString(data.locationId);
  return id.length > 0 ? id : 'default';
}

function resolveKey(data) {
  const id = asString(data.locationId);
  if (id.length > 0) return id;
  if (players.size === 1) {
    const iterator = players.keys().next();
    if (!iterator.done) return iterator.value;
  }
  return 'default';
}

function extractYouTubeId(id, url) {
  const direct = asString(id);
  if (YT_ID_RE.test(direct)) return direct;

  const source = asString(url);
  if (source.length === 0) return null;

  for (let i = 0; i < YT_ID_PATTERNS.length; i += 1) {
    const match = source.match(YT_ID_PATTERNS[i]);
    if (match && match[1]) return match[1];
  }
  return null;
}

function getAudioRoot() {
  if (typeof document === 'undefined') return null;

  let root = document.getElementById(AUDIO_ROOT_ID);
  if (!root) {
    root = document.createElement('div');
    root.id = AUDIO_ROOT_ID;
    root.setAttribute('aria-hidden', 'true');
    (document.body || document.documentElement).appendChild(root);
  }

  const style = root.style;
  style.position = 'fixed';
  style.left = '-20000px';
  style.top = '-20000px';
  style.width = '4px';
  style.height = '4px';
  style.opacity = '0';
  style.overflow = 'hidden';
  style.pointerEvents = 'none';
  style.zIndex = '-1';

  return root;
}

function post(action, data) {
  try {
    fetchNui(action, data);
  } catch (err) {
    warn('post failed', action, err);
  }
}

function postReady(rec, duration, title) {
  if (!rec || rec.destroyed || rec.metaReported) return;
  rec.metaReported = true;

  post('audio:ready', {
    locationId: rec.locationId,
    uid: rec.uid,
    duration: Math.max(0, Math.floor(asNumber(duration, 0, 0, 86400))),
    title: asString(title).slice(0, 200)
  });
}

function postEnded(rec) {
  if (!rec || rec.destroyed) return;
  if (rec.endedUid === rec.uid) return;
  rec.endedUid = rec.uid;

  post('audio:ended', { locationId: rec.locationId, uid: rec.uid });
}

function postError(locationId, uid, message) {
  post('audio:error', {
    locationId: locationId || 'default',
    uid: asString(uid),
    message: asString(message).slice(0, 120) || 'unknown_error'
  });
}

function postEnergy(rec, value) {
  const clamped = clamp(value, 0, 1);
  rec.energyTicks += 1;

  const moved = Math.abs(clamped - rec.lastEnergy) > ENERGY_EPSILON;
  const keepalive = rec.energyTicks % ENERGY_KEEPALIVE_TICKS === 0;
  if (!moved && !keepalive) return;

  rec.lastEnergy = clamped;
  post('audio:energy', {
    locationId: rec.locationId,
    value: Math.round(clamped * 1000) / 1000
  });
}

function loadYouTubeApi() {
  if (ytApiPromise) return ytApiPromise;

  ytApiPromise = new Promise((resolve) => {
    if (typeof window === 'undefined' || typeof document === 'undefined') {
      resolve(null);
      return;
    }

    if (window.YT && typeof window.YT.Player === 'function') {
      resolve(window.YT);
      return;
    }

    let settled = false;
    const finish = (value) => {
      if (settled) return;
      settled = true;
      resolve(value);
    };

    const previous = window.onYouTubeIframeAPIReady;
    window.onYouTubeIframeAPIReady = function onYouTubeIframeAPIReady() {
      if (typeof previous === 'function') {
        try {
          previous();
        } catch (err) {
          warn('previous onYouTubeIframeAPIReady threw', err);
        }
      }
      finish(window.YT && typeof window.YT.Player === 'function' ? window.YT : null);
    };

    let tag = document.getElementById(YT_API_ID);
    if (!tag) {
      tag = document.createElement('script');
      tag.id = YT_API_ID;
      tag.src = YT_API_SRC;
      tag.async = true;
      tag.onerror = () => {
        warn('the YouTube iframe API failed to load');
        finish(null);
      };
      (document.head || document.documentElement).appendChild(tag);
    }

    setTimeout(() => {
      finish(window.YT && typeof window.YT.Player === 'function' ? window.YT : null);
    }, YT_API_TIMEOUT_MS);
  });

  return ytApiPromise;
}

function getAudioContext() {
  if (sharedContext) return sharedContext;
  if (sharedContextFailed) return null;

  try {
    const Ctor =
      typeof window !== 'undefined'
        ? window.AudioContext || window.webkitAudioContext
        : null;
    if (typeof Ctor !== 'function') {
      sharedContextFailed = true;
      return null;
    }
    sharedContext = new Ctor();
    return sharedContext;
  } catch (err) {
    sharedContextFailed = true;
    warn('AudioContext unavailable, falling back to synthetic energy', err);
    return null;
  }
}

function resumeContext() {
  if (!sharedContext) return;
  if (sharedContext.state !== 'suspended') return;
  try {
    const result = sharedContext.resume();
    if (result && typeof result.catch === 'function') result.catch(() => {});
  } catch (err) {}
}

function syntheticEnergy(rec) {
  const elapsed = nowMs() - rec.energyStart;
  const beat = (elapsed % 500) / 500;
  const bar = (elapsed % 2000) / 2000;
  const attack = Math.pow(1 - beat, 2.4);
  const swell = 0.5 + 0.5 * Math.sin(bar * Math.PI * 2);
  const value = 0.16 + 0.62 * attack + 0.14 * swell;
  return clamp(value * (0.35 + 0.65 * rec.gain), 0, 1);
}

function analyserEnergy(rec) {
  const analyser = rec.analyser;
  const bins = rec.freq;
  if (!analyser || !bins) return null;

  analyser.getByteFrequencyData(bins);

  const context = rec.ctx;
  const sampleRate = context && context.sampleRate ? context.sampleRate : 44100;
  const binHz = sampleRate / 2 / bins.length;
  const lastBin = Math.max(2, Math.min(bins.length - 1, Math.floor(260 / binHz)));

  let sum = 0;
  let count = 0;
  for (let i = 1; i <= lastBin; i += 1) {
    const v = bins[i] / 255;
    sum += v * v;
    count += 1;
  }
  if (count === 0) return null;

  const rms = Math.sqrt(sum / count);
  const scaled = clamp(rms * 1.75, 0, 1);
  rec.energySmooth = rec.energySmooth * 0.55 + scaled * 0.45;
  return clamp(rec.energySmooth, 0, 1);
}

function energyTick(rec) {
  if (rec.destroyed) {
    stopEnergy(rec);
    return;
  }

  if (rec.paused) {
    postEnergy(rec, 0);
    return;
  }

  if (rec.kind === 'direct' && !rec.analyser && !rec.analyserTried) {
    maybeAttachAnalyser(rec);
  }

  let value = null;
  if (rec.analyser) {
    try {
      value = analyserEnergy(rec);
    } catch (err) {
      rec.analyser = null;
      rec.freq = null;
      value = null;
    }
  }

  if (value === null) value = syntheticEnergy(rec);
  postEnergy(rec, value);
}

function startEnergy(rec) {
  stopEnergy(rec);
  if (rec.destroyed) return;

  rec.energyStart = nowMs();
  rec.energyTicks = 0;
  rec.energyTimer = setInterval(() => {
    try {
      energyTick(rec);
    } catch (err) {
      warn('energy tick failed', err);
      stopEnergy(rec);
    }
  }, ENERGY_INTERVAL_MS);
}

function stopEnergy(rec) {
  if (rec && rec.energyTimer) {
    clearInterval(rec.energyTimer);
    rec.energyTimer = null;
  }
}

function stopDurationPoll(rec) {
  if (rec && rec.durationTimer) {
    clearInterval(rec.durationTimer);
    rec.durationTimer = null;
  }
}

function startDurationPoll(rec) {
  stopDurationPoll(rec);
  if (rec.destroyed || rec.metaReported) return;

  let attempts = 0;
  rec.durationTimer = setInterval(() => {
    attempts += 1;

    if (rec.destroyed || rec.metaReported) {
      stopDurationPoll(rec);
      return;
    }

    let duration = 0;
    let title = '';

    try {
      if (rec.yt && typeof rec.yt.getDuration === 'function') {
        duration = Number(rec.yt.getDuration()) || 0;
      }
    } catch (err) {
      duration = 0;
    }

    try {
      if (rec.yt && typeof rec.yt.getVideoData === 'function') {
        const data = rec.yt.getVideoData();
        if (data && typeof data.title === 'string') title = data.title;
      }
    } catch (err) {
      title = '';
    }

    if (duration > 0) {
      stopDurationPoll(rec);
      postReady(rec, duration, title);
      return;
    }

    if (attempts >= DURATION_POLL_MAX) {
      stopDurationPoll(rec);
      warn('no duration reported for', rec.uid, 'at', rec.locationId);
    }
  }, DURATION_POLL_MS);
}

function createRecord(locationId, kind, data) {
  return {
    locationId,
    kind,
    uid: asString(data.uid),
    url: asString(data.url),
    title: asString(data.title),
    ytId: null,
    constructedId: null,
    gain: asGain(data.volume),
    startAt: asNumber(data.startAt, 0, 0, 86400),
    paused: data.paused === true,

    yt: null,
    host: null,
    iframe: null,
    ready: false,
    forcedMute: false,
    playRetry: null,

    audio: null,
    noCors: false,
    corsRetried: false,
    analyserTried: false,
    pendingSeek: null,

    ctx: null,
    source: null,
    analyser: null,
    freq: null,
    energySmooth: 0,

    metaReported: false,
    endedUid: null,
    destroyed: false,
    energyTimer: null,
    energyStart: nowMs(),
    energyTicks: 0,
    lastEnergy: -1,
    durationTimer: null
  };
}

function destroyPlayer(locationId) {
  const rec = players.get(locationId);
  if (!rec) return;

  rec.destroyed = true;
  players.delete(locationId);

  stopEnergy(rec);
  stopDurationPoll(rec);

  if (rec.playRetry) {
    clearTimeout(rec.playRetry);
    rec.playRetry = null;
  }

  if (rec.yt) {
    try {
      if (typeof rec.yt.stopVideo === 'function') rec.yt.stopVideo();
    } catch (err) {}
    try {
      if (typeof rec.yt.destroy === 'function') rec.yt.destroy();
    } catch (err) {}
    rec.yt = null;
  }

  [rec.iframe, rec.host].forEach((node) => {
    if (node && node.parentNode) {
      try {
        node.parentNode.removeChild(node);
      } catch (err) {}
    }
  });
  rec.iframe = null;
  rec.host = null;

  if (rec.source) {
    try {
      rec.source.disconnect();
    } catch (err) {}
    rec.source = null;
  }

  if (rec.analyser) {
    try {
      rec.analyser.disconnect();
    } catch (err) {}
    rec.analyser = null;
  }
  rec.freq = null;
  rec.ctx = null;

  if (rec.audio) {
    const el = rec.audio;
    try {
      el.pause();
      el.removeAttribute('src');
      el.load();
    } catch (err) {}
    if (el.parentNode) {
      try {
        el.parentNode.removeChild(el);
      } catch (err) {}
    }
    rec.audio = null;
  }
}

function destroyAllPlayers() {
  const keys = [];
  players.forEach((value, key) => keys.push(key));
  keys.forEach((key) => destroyPlayer(key));
}

function ytVolume(rec) {
  return Math.round(clamp(rec.gain, 0, 1) * 100);
}

function applyYtVolume(rec) {
  if (!rec.yt) return;
  try {
    if (typeof rec.yt.unMute === 'function' && !rec.forcedMute) rec.yt.unMute();
    if (typeof rec.yt.setVolume === 'function') rec.yt.setVolume(ytVolume(rec));
  } catch (err) {}
}

function ensurePlayback(rec, attempt) {
  if (rec.destroyed || rec.paused || !rec.yt) return;

  if (rec.playRetry) {
    clearTimeout(rec.playRetry);
    rec.playRetry = null;
  }

  let state = YT_UNSTARTED;
  try {
    if (typeof rec.yt.getPlayerState === 'function') state = rec.yt.getPlayerState();
  } catch (err) {
    return;
  }

  if (state === YT_PLAYING || state === YT_BUFFERING) {
    if (rec.forcedMute) {
      rec.forcedMute = false;
      applyYtVolume(rec);
    }
    return;
  }

  const tries = typeof attempt === 'number' ? attempt : 0;
  if (tries >= PLAY_RETRY_MAX) {
    warn('gave up trying to autoplay', rec.uid, 'at', rec.locationId);
    return;
  }

  try {
    if (tries >= 1 && typeof rec.yt.mute === 'function') {
      rec.yt.mute();
      rec.forcedMute = true;
    }
    if (typeof rec.yt.playVideo === 'function') rec.yt.playVideo();
  } catch (err) {}

  rec.playRetry = setTimeout(() => ensurePlayback(rec, tries + 1), PLAY_RETRY_MS);
}

function onYtReady(rec, event) {
  if (rec.destroyed) {
    try {
      if (event && event.target && typeof event.target.destroy === 'function') {
        event.target.destroy();
      }
    } catch (err) {}
    return;
  }

  rec.ready = true;

  try {
    if (event && event.target && typeof event.target.getIframe === 'function') {
      rec.iframe = event.target.getIframe();
    }
  } catch (err) {}

  applyYtVolume(rec);

  try {
    if (rec.ytId && rec.ytId !== rec.constructedId && typeof rec.yt.loadVideoById === 'function') {
      rec.constructedId = rec.ytId;
      rec.yt.loadVideoById({ videoId: rec.ytId, startSeconds: rec.startAt });
    } else if (rec.startAt > 0 && typeof rec.yt.seekTo === 'function') {
      rec.yt.seekTo(rec.startAt, true);
    }
  } catch (err) {}

  try {
    if (rec.paused) {
      if (typeof rec.yt.pauseVideo === 'function') rec.yt.pauseVideo();
    } else if (typeof rec.yt.playVideo === 'function') {
      rec.yt.playVideo();
    }
  } catch (err) {}

  if (!rec.paused) rec.playRetry = setTimeout(() => ensurePlayback(rec, 1), PLAY_RETRY_MS);

  startDurationPoll(rec);
  startEnergy(rec);
}

function onYtStateChange(rec, event) {
  if (rec.destroyed) return;

  const state = event && typeof event.data === 'number' ? event.data : YT_UNSTARTED;

  if (state === YT_ENDED) {
    postEnergy(rec, 0);
    postEnded(rec);
    return;
  }

  if (state === YT_PLAYING) {
    rec.paused = false;
    if (rec.forcedMute) {
      rec.forcedMute = false;
      applyYtVolume(rec);
    } else {
      try {
        if (typeof rec.yt.isMuted === 'function' && rec.yt.isMuted()) applyYtVolume(rec);
      } catch (err) {}
    }
    if (!rec.metaReported) startDurationPoll(rec);
    startEnergy(rec);
    return;
  }

  if (state === YT_PAUSED) {
    rec.paused = true;
    return;
  }

  if (state === YT_CUED && !rec.paused) {
    ensurePlayback(rec, 1);
  }
}

function onYtError(rec, event) {
  const code = event && typeof event.data === 'number' ? event.data : 0;
  const message = YT_ERROR_TEXT[code] || `youtube_error_${code}`;
  warn('youtube error', code, 'for', rec.uid, 'at', rec.locationId);
  postError(rec.locationId, rec.uid, message);
}

async function createYoutubePlayer(rec) {
  const YT = await loadYouTubeApi();

  if (rec.destroyed) return;

  if (!YT || typeof YT.Player !== 'function') {
    postError(rec.locationId, rec.uid, 'youtube_api_unavailable');
    return;
  }

  const root = getAudioRoot();
  if (!root) {
    postError(rec.locationId, rec.uid, 'no_audio_root');
    return;
  }

  const host = document.createElement('div');
  host.id = `dj-yt-${cssSafe(rec.locationId)}-${Math.floor(Math.random() * 100000)}`;
  host.className = 'dj-yt-host';
  root.appendChild(host);
  rec.host = host;
  rec.constructedId = rec.ytId;

  try {
    rec.yt = new YT.Player(host, {
      width: '320',
      height: '180',
      videoId: rec.ytId,
      playerVars: {
        autoplay: 1,
        controls: 0,
        disablekb: 1,
        fs: 0,
        modestbranding: 1,
        rel: 0,
        playsinline: 1,
        iv_load_policy: 3,
        enablejsapi: 1,
        origin: typeof window !== 'undefined' ? window.location.origin : undefined
      },
      events: {
        onReady: (event) => {
          try {
            onYtReady(rec, event);
          } catch (err) {
            warn('onReady failed', err);
          }
        },
        onStateChange: (event) => {
          try {
            onYtStateChange(rec, event);
          } catch (err) {
            warn('onStateChange failed', err);
          }
        },
        onError: (event) => {
          try {
            onYtError(rec, event);
          } catch (err) {
            warn('onError failed', err);
          }
        }
      }
    });
  } catch (err) {
    warn('could not construct the YouTube player', err);
    postError(rec.locationId, rec.uid, 'youtube_construct_failed');
    destroyPlayer(rec.locationId);
  }
}

function loadYoutube(locationId, data) {
  const videoId = extractYouTubeId(data.id, data.url);
  if (!videoId) {
    postError(locationId, asString(data.uid), 'invalid_video_id');
    return;
  }

  const existing = players.get(locationId);

  if (existing && existing.kind === 'youtube' && !existing.destroyed) {
    existing.uid = asString(data.uid);
    existing.url = asString(data.url);
    existing.title = asString(data.title);
    existing.gain = asGain(data.volume);
    existing.startAt = asNumber(data.startAt, 0, 0, 86400);
    existing.paused = data.paused === true;
    existing.metaReported = false;
    existing.endedUid = null;
    existing.lastEnergy = -1;

    if (!existing.yt || !existing.ready) {
      existing.ytId = videoId;
      return;
    }

    try {
      if (existing.ytId === videoId) {
        if (typeof existing.yt.seekTo === 'function') existing.yt.seekTo(existing.startAt, true);
      } else {
        existing.ytId = videoId;
        if (typeof existing.yt.loadVideoById === 'function') {
          existing.yt.loadVideoById({ videoId, startSeconds: existing.startAt });
        }
      }

      applyYtVolume(existing);

      if (existing.paused) {
        if (typeof existing.yt.pauseVideo === 'function') existing.yt.pauseVideo();
      } else {
        if (typeof existing.yt.playVideo === 'function') existing.yt.playVideo();
        ensurePlayback(existing, 0);
      }

      startDurationPoll(existing);
      startEnergy(existing);
      return;
    } catch (err) {
      warn('could not reuse the player, rebuilding', err);
      destroyPlayer(locationId);
    }
  } else if (existing) {
    destroyPlayer(locationId);
  }

  const rec = createRecord(locationId, 'youtube', data);
  rec.ytId = videoId;
  players.set(locationId, rec);
  startEnergy(rec);
  createYoutubePlayer(rec);
}

function maybeAttachAnalyser(rec) {
  if (rec.destroyed || rec.analyserTried || rec.analyser) return;

  if (rec.noCors || !rec.audio) return;

  const context = getAudioContext();
  if (!context) {
    rec.analyserTried = true;
    return;
  }

  if (context.state !== 'running') {
    resumeContext();
    return;
  }

  rec.analyserTried = true;

  try {
    const source = context.createMediaElementSource(rec.audio);
    const analyser = context.createAnalyser();
    analyser.fftSize = 512;
    analyser.smoothingTimeConstant = 0.55;

    source.connect(analyser);
    analyser.connect(context.destination);

    rec.ctx = context;
    rec.source = source;
    rec.analyser = analyser;
    rec.freq = new Uint8Array(analyser.frequencyBinCount);

    resumeContext();
  } catch (err) {
    warn('analyser unavailable, using synthetic energy', err);
    rec.ctx = null;
    rec.source = null;
    rec.analyser = null;
    rec.freq = null;
  }
}

function seekDirect(rec, seconds) {
  if (!rec.audio) return;
  const target = asNumber(seconds, 0, 0, 86400);
  try {
    if (Math.abs(Number(rec.audio.currentTime) - target) > 0.35) {
      rec.audio.currentTime = target;
    }
  } catch (err) {
    rec.pendingSeek = target;
  }
}

function playDirect(rec) {
  if (!rec.audio || rec.paused) return;

  resumeContext();

  let result;
  try {
    result = rec.audio.play();
  } catch (err) {
    postError(rec.locationId, rec.uid, 'play_failed');
    return;
  }

  if (result && typeof result.catch === 'function') {
    result.catch(() => {
      if (rec.destroyed || rec.paused || !rec.audio) return;
      try {
        rec.audio.muted = true;
        const retry = rec.audio.play();
        if (retry && typeof retry.catch === 'function') {
          retry.catch(() => postError(rec.locationId, rec.uid, 'autoplay_blocked'));
        }
      } catch (err) {
        postError(rec.locationId, rec.uid, 'autoplay_blocked');
      }
    });
  }
}

function handleDirectError(rec) {
  if (rec.destroyed || !rec.audio) return;

  const error = rec.audio.error;
  const code = error && typeof error.code === 'number' ? error.code : 0;

  if (!rec.noCors && !rec.corsRetried) {
    rec.corsRetried = true;
    rec.noCors = true;
    log('retrying', rec.uid, 'without CORS');
    rebuildDirectElement(rec);
    return;
  }

  postError(rec.locationId, rec.uid, MEDIA_ERROR_TEXT[code] || 'media_error');
}

function bindDirectEvents(rec) {
  const el = rec.audio;
  if (!el) return;

  el.addEventListener('loadedmetadata', () => {
    if (rec.destroyed) return;

    if (typeof rec.pendingSeek === 'number') {
      const target = rec.pendingSeek;
      rec.pendingSeek = null;
      try {
        el.currentTime = target;
      } catch (err) {}
    } else if (rec.startAt > 0) {
      seekDirect(rec, rec.startAt);
    }

    const duration = Number(el.duration);
    if (Number.isFinite(duration) && duration > 0) {
      postReady(rec, duration, rec.title || '');
    }

    if (!rec.paused) playDirect(rec);
  });

  el.addEventListener('playing', () => {
    if (rec.destroyed) return;
    rec.paused = false;
    if (el.muted) {
      try {
        el.muted = false;
      } catch (err) {}
    }
    resumeContext();
    maybeAttachAnalyser(rec);
    startEnergy(rec);
  });

  el.addEventListener('ended', () => {
    if (rec.destroyed) return;
    postEnergy(rec, 0);
    postEnded(rec);
  });

  el.addEventListener('error', () => {
    try {
      handleDirectError(rec);
    } catch (err) {
      warn('direct error handler failed', err);
    }
  });
}

function rebuildDirectElement(rec) {
  if (rec.source) {
    try {
      rec.source.disconnect();
    } catch (err) {}
    rec.source = null;
  }
  if (rec.analyser) {
    try {
      rec.analyser.disconnect();
    } catch (err) {}
    rec.analyser = null;
  }
  rec.freq = null;
  rec.analyserTried = false;

  if (rec.audio) {
    const old = rec.audio;
    try {
      old.pause();
      old.removeAttribute('src');
      old.load();
    } catch (err) {}
    if (old.parentNode) {
      try {
        old.parentNode.removeChild(old);
      } catch (err) {}
    }
    rec.audio = null;
  }

  buildDirectElement(rec);
}

function buildDirectElement(rec) {
  const root = getAudioRoot();
  if (!root) {
    postError(rec.locationId, rec.uid, 'no_audio_root');
    return;
  }

  const el = document.createElement('audio');
  el.id = `dj-direct-${cssSafe(rec.locationId)}`;
  el.preload = 'auto';
  el.autoplay = false;
  el.loop = false;
  el.controls = false;
  if (!rec.noCors) el.crossOrigin = 'anonymous';
  el.volume = clamp(rec.gain, 0, 1);

  root.appendChild(el);
  rec.audio = el;

  bindDirectEvents(rec);
  getAudioContext();
  resumeContext();

  try {
    el.src = rec.url;
    el.load();
  } catch (err) {
    postError(rec.locationId, rec.uid, 'invalid_source');
    return;
  }

  if (rec.startAt > 0) seekDirect(rec, rec.startAt);

  if (rec.paused) {
    try {
      el.pause();
    } catch (err) {}
  } else {
    playDirect(rec);
  }

  startEnergy(rec);
}

function loadDirect(locationId, data) {
  const url = asString(data.url);
  if (url.length === 0) {
    postError(locationId, asString(data.uid), 'missing_url');
    return;
  }

  const existing = players.get(locationId);

  if (existing && existing.kind === 'direct' && existing.audio && !existing.destroyed) {
    const sameSource = existing.url === url;

    existing.uid = asString(data.uid);
    existing.title = asString(data.title);
    existing.gain = asGain(data.volume);
    existing.startAt = asNumber(data.startAt, 0, 0, 86400);
    existing.paused = data.paused === true;
    existing.metaReported = false;
    existing.endedUid = null;
    existing.lastEnergy = -1;
    existing.url = url;

    try {
      existing.audio.volume = clamp(existing.gain, 0, 1);

      if (!sameSource) {
        existing.audio.src = url;
        existing.audio.load();
      }

      seekDirect(existing, existing.startAt);

      if (existing.paused) {
        existing.audio.pause();
      } else {
        playDirect(existing);
      }

      startEnergy(existing);
      return;
    } catch (err) {
      warn('could not reuse the direct element, rebuilding', err);
      destroyPlayer(locationId);
    }
  } else if (existing) {
    destroyPlayer(locationId);
  }

  const rec = createRecord(locationId, 'direct', data);
  rec.url = url;
  players.set(locationId, rec);
  buildDirectElement(rec);
}

function handleLoad(data) {
  const locationId = strictKey(data);
  const kind = asString(data.kind) === 'direct' ? 'direct' : 'youtube';

  if (kind === 'direct') {
    loadDirect(locationId, data);
  } else {
    loadYoutube(locationId, data);
  }
}

function handleVolume(data) {
  const rec = players.get(resolveKey(data));
  if (!rec || rec.destroyed) return;

  rec.gain = asGain(data.volume);

  if (rec.kind === 'youtube') {
    applyYtVolume(rec);
    return;
  }

  if (rec.audio) {
    try {
      rec.audio.volume = clamp(rec.gain, 0, 1);
    } catch (err) {}
  }
}

function handleSeek(data) {
  const rec = players.get(resolveKey(data));
  if (!rec || rec.destroyed) return;

  const position = asNumber(
    data.position !== undefined ? data.position : data.value,
    0,
    0,
    86400
  );

  if (rec.kind === 'youtube') {
    try {
      if (rec.yt && typeof rec.yt.seekTo === 'function') {
        rec.yt.seekTo(position, true);
        if (!rec.paused && typeof rec.yt.playVideo === 'function') rec.yt.playVideo();
      } else {
        rec.startAt = position;
      }
    } catch (err) {}
    return;
  }

  rec.startAt = position;
  seekDirect(rec, position);
}

function handlePause(data) {
  const rec = players.get(resolveKey(data));
  if (!rec || rec.destroyed) return;

  rec.paused = true;

  if (rec.playRetry) {
    clearTimeout(rec.playRetry);
    rec.playRetry = null;
  }

  if (rec.kind === 'youtube') {
    try {
      if (rec.yt && typeof rec.yt.pauseVideo === 'function') rec.yt.pauseVideo();
    } catch (err) {}
  } else if (rec.audio) {
    try {
      rec.audio.pause();
    } catch (err) {}
  }

  postEnergy(rec, 0);
  stopEnergy(rec);
}

function handleResume(data) {
  const rec = players.get(resolveKey(data));
  if (!rec || rec.destroyed) return;

  rec.paused = false;

  if (rec.kind === 'youtube') {
    try {
      if (rec.yt && typeof rec.yt.playVideo === 'function') rec.yt.playVideo();
    } catch (err) {}
    ensurePlayback(rec, 0);
  } else {
    playDirect(rec);
  }

  startEnergy(rec);
}

function handleStop(data) {
  if (data && data.all === true) {
    destroyAllPlayers();
    return;
  }

  const key = resolveKey(data);
  const rec = players.get(key);
  if (rec) postEnergy(rec, 0);
  destroyPlayer(key);
}

function isPlayableSfxUrl(url) {
  if (typeof url !== 'string' || url.length === 0 || url.length > 512) return false;
  for (let i = 0; i < url.length; i += 1) {
    const code = url.charCodeAt(i);
    if (code <= 32 || code === 127) return false;
  }
  if (/^https:\/\//i.test(url)) return true;
  return !/^[a-z][a-z0-9+.-]*:/i.test(url);
}

function releaseSfx(el) {
  const index = sfxPool.indexOf(el);
  if (index !== -1) sfxPool.splice(index, 1);

  try {
    el.pause();
    el.removeAttribute('src');
    el.load();
  } catch (err) {}

  if (el.parentNode) {
    try {
      el.parentNode.removeChild(el);
    } catch (err) {}
  }
}

function handleSfx(data) {
  const url = asString(data.url);
  if (!isPlayableSfxUrl(url)) {
    warn('rejected sfx url');
    return;
  }

  const root = getAudioRoot();
  if (!root) return;

  while (sfxPool.length >= SFX_POOL_MAX) {
    releaseSfx(sfxPool[0]);
  }

  const el = document.createElement('audio');
  el.preload = 'auto';
  el.autoplay = false;
  el.volume = asNumber(data.volume, 0.8, 0, 1);
  el.src = url;

  el.addEventListener('ended', () => releaseSfx(el));
  el.addEventListener('error', () => releaseSfx(el));

  root.appendChild(el);
  sfxPool.push(el);

  try {
    const result = el.play();
    if (result && typeof result.catch === 'function') {
      result.catch(() => {
        try {
          el.muted = true;
          const retry = el.play();
          if (retry && typeof retry.catch === 'function') retry.catch(() => releaseSfx(el));
        } catch (err) {
          releaseSfx(el);
        }
      });
    }
  } catch (err) {
    releaseSfx(el);
  }
}

function safe(name, fn) {
  return (data) => {
    try {
      fn(isObject(data) ? data : {});
    } catch (err) {
      console.error('[nexdev_djsystem:audio] handler failed for', name, err);
    }
  };
}

onNui('audio:load', safe('audio:load', handleLoad));
onNui('audio:volume', safe('audio:volume', handleVolume));
onNui('audio:seek', safe('audio:seek', handleSeek));
onNui('audio:pause', safe('audio:pause', handlePause));
onNui('audio:resume', safe('audio:resume', handleResume));
onNui('audio:stop', safe('audio:stop', handleStop));
onNui('audio:sfx', safe('audio:sfx', handleSfx));

if (typeof window !== 'undefined') {
  window.addEventListener('pagehide', () => {
    try {
      destroyAllPlayers();
      while (sfxPool.length > 0) releaseSfx(sfxPool[0]);
    } catch (err) {}
  });

  window.__NEXDEV_DJSYSTEM_AUDIO__ = {
    state() {
      const out = [];
      players.forEach((rec, key) => {
        out.push({
          locationId: key,
          kind: rec.kind,
          uid: rec.uid,
          videoId: rec.ytId,
          url: rec.url,
          gain: rec.gain,
          paused: rec.paused,
          ready: rec.ready,
          analyser: !!rec.analyser,
          energy: rec.lastEnergy
        });
      });
      return out;
    },
    stopAll: destroyAllPlayers,
    sfxCount() {
      return sfxPool.length;
    }
  };
}

if (isBrowser) {
  log('running outside FiveM — the engine is live, NUI posts go to the dev mock');
}

export function stopAllAudio() {
  destroyAllPlayers();
}

export function getAudioDebugState() {
  return typeof window !== 'undefined' && window.__NEXDEV_DJSYSTEM_AUDIO__
    ? window.__NEXDEV_DJSYSTEM_AUDIO__.state()
    : [];
}
