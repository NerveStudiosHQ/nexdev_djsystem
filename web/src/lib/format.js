const HEX_RE = /^#?([0-9a-f]{3}|[0-9a-f]{6})$/i;

const FALLBACK_RGB = { r: 255, g: 255, b: 255 };

function pad2(n) {
  return n < 10 ? `0${n}` : String(n);
}

function toNumber(value) {
  if (typeof value === 'number') return value;
  if (typeof value === 'string' && value.trim() !== '') {
    const parsed = Number(value);
    return Number.isFinite(parsed) ? parsed : Number.NaN;
  }
  return Number.NaN;
}

export function clamp(n, min, max) {
  const value = toNumber(n);
  if (!Number.isFinite(value)) return min;
  if (value < min) return min;
  if (value > max) return max;
  return value;
}

export function formatTime(seconds) {
  const value = toNumber(seconds);
  const total = Number.isFinite(value) && value > 0 ? Math.floor(value) : 0;

  const hours = Math.floor(total / 3600);
  const minutes = Math.floor((total % 3600) / 60);
  const secs = total % 60;

  if (hours > 0) return `${hours}:${pad2(minutes)}:${pad2(secs)}`;
  return `${minutes}:${pad2(secs)}`;
}

export function hexToRgb(hex) {
  if (typeof hex !== 'string') return { ...FALLBACK_RGB };

  const match = hex.trim().match(HEX_RE);
  if (!match) return { ...FALLBACK_RGB };

  let body = match[1];
  if (body.length === 3) {
    body = body[0] + body[0] + body[1] + body[1] + body[2] + body[2];
  }

  return {
    r: parseInt(body.slice(0, 2), 16),
    g: parseInt(body.slice(2, 4), 16),
    b: parseInt(body.slice(4, 6), 16)
  };
}

export function rgbToHex(r, g, b) {
  let red = r;
  let green = g;
  let blue = b;

  if (Array.isArray(r)) {
    red = r[0];
    green = r[1];
    blue = r[2];
  } else if (r && typeof r === 'object') {
    red = r.r;
    green = r.g;
    blue = r.b;
  }

  const channel = (value) => {
    const clamped = Math.round(clamp(value, 0, 255));
    const hex = clamped.toString(16);
    return hex.length === 1 ? `0${hex}` : hex;
  };

  return `#${channel(red)}${channel(green)}${channel(blue)}`;
}

export function truncate(str, n) {
  if (typeof str !== 'string') return '';

  const limit = Math.max(1, Math.floor(clamp(n, 1, 4096)));
  const value = str.trim();

  if (value.length <= limit) return value;
  return `${value.slice(0, Math.max(1, limit - 1)).trimEnd()}…`;
}

export const HIDDEN_LABEL = 'Hidden while streamer mode is on';

export function maskTitle(title, hidden) {
  if (!hidden) return typeof title === 'string' ? title : '';
  return HIDDEN_LABEL;
}
