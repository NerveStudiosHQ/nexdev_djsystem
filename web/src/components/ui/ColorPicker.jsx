import { useCallback, useEffect, useRef, useState } from 'react';
import { clamp, hexToRgb, rgbToHex } from '../../lib/format.js';
import { cx } from './cx.js';
import { Icon } from './Icon.jsx';

const SWATCHES = [
  '#7c5cff',
  '#4cc9f0',
  '#3ddc97',
  '#ffd166',
  '#ff8a5b',
  '#ff5c6c',
  '#ff5cf0',
  '#b388ff',
  '#00e5ff',
  '#c8ff5c',
  '#ffffff',
  '#8b93a5'
];

function rgbToHsv(rgb) {
  const r = clamp(rgb && rgb.r, 0, 255) / 255;
  const g = clamp(rgb && rgb.g, 0, 255) / 255;
  const b = clamp(rgb && rgb.b, 0, 255) / 255;

  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  const delta = max - min;

  let h = 0;
  if (delta !== 0) {
    if (max === r) h = ((g - b) / delta) % 6;
    else if (max === g) h = (b - r) / delta + 2;
    else h = (r - g) / delta + 4;

    h *= 60;
    if (h < 0) h += 360;
  }

  return { h, s: max === 0 ? 0 : delta / max, v: max };
}

function hsvToRgb(h, s, v) {
  const hue = ((h % 360) + 360) % 360;
  const sat = clamp(s, 0, 1);
  const val = clamp(v, 0, 1);

  const c = val * sat;
  const hp = hue / 60;
  const x = c * (1 - Math.abs((hp % 2) - 1));

  let r = 0;
  let g = 0;
  let b = 0;

  if (hp < 1) {
    r = c;
    g = x;
  } else if (hp < 2) {
    r = x;
    g = c;
  } else if (hp < 3) {
    g = c;
    b = x;
  } else if (hp < 4) {
    g = x;
    b = c;
  } else if (hp < 5) {
    r = x;
    b = c;
  } else {
    r = c;
    b = x;
  }

  const m = val - c;
  return {
    r: Math.round((r + m) * 255),
    g: Math.round((g + m) * 255),
    b: Math.round((b + m) * 255)
  };
}

function sameRgb(a, b) {
  if (!a || !b) return false;
  return (
    Math.round(a.r) === Math.round(b.r) &&
    Math.round(a.g) === Math.round(b.g) &&
    Math.round(a.b) === Math.round(b.b)
  );
}

function readableOn(rgb) {
  const luma = (0.299 * rgb.r + 0.587 * rgb.g + 0.114 * rgb.b) / 255;
  return luma > 0.62 ? '#07080b' : '#ffffff';
}

export function ColorPicker({
  value,
  onChange,
  onCommit,
  disabled = false,
  compact = false,
  className = '',
  swatches = SWATCHES,
  ariaLabel = 'Colour'
}) {
  const rgb = {
    r: clamp(value && value.r, 0, 255),
    g: clamp(value && value.g, 0, 255),
    b: clamp(value && value.b, 0, 255)
  };

  const [hsv, setHsv] = useState(() => rgbToHsv(rgb));
  const [hexDraft, setHexDraft] = useState(() => rgbToHex(rgb));
  const [hexFocused, setHexFocused] = useState(false);

  const fieldRef = useRef(null);
  const hueRef = useRef(null);
  const dragRef = useRef('');

  useEffect(() => {
    if (sameRgb(hsvToRgb(hsv.h, hsv.s, hsv.v), rgb)) return;
    setHsv(rgbToHsv(rgb));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [rgb.r, rgb.g, rgb.b]);

  useEffect(() => {
    if (hexFocused) return;
    setHexDraft(rgbToHex(rgb));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [rgb.r, rgb.g, rgb.b, hexFocused]);

  const push = useCallback(
    (next, commit) => {
      const out = hsvToRgb(next.h, next.s, next.v);
      if (typeof onChange === 'function') onChange(out);
      if (commit && typeof onCommit === 'function') onCommit(out);
      return out;
    },
    [onChange, onCommit]
  );

  const fieldFromEvent = useCallback((event) => {
    const el = fieldRef.current;
    if (!el) return null;
    const rect = el.getBoundingClientRect();
    return {
      s: clamp((event.clientX - rect.left) / (rect.width || 1), 0, 1),
      v: 1 - clamp((event.clientY - rect.top) / (rect.height || 1), 0, 1)
    };
  }, []);

  const hueFromEvent = useCallback((event) => {
    const el = hueRef.current;
    if (!el) return null;
    const rect = el.getBoundingClientRect();
    return clamp((event.clientX - rect.left) / (rect.width || 1), 0, 1) * 360;
  }, []);

  const startDrag = (kind) => (event) => {
    if (disabled || event.button !== 0) return;
    event.preventDefault();
    dragRef.current = kind;

    try {
      event.currentTarget.setPointerCapture(event.pointerId);
    } catch (err) {}

    move(kind, event, false);
  };

  const move = (kind, event, commit) => {
    if (kind === 'field') {
      const picked = fieldFromEvent(event);
      if (!picked) return;
      const next = { h: hsv.h, s: picked.s, v: picked.v };
      setHsv(next);
      push(next, commit);
      return;
    }

    const hue = hueFromEvent(event);
    if (hue === null) return;
    const next = { h: hue, s: hsv.s, v: hsv.v === 0 ? 1 : hsv.v };
    setHsv(next);
    push(next, commit);
  };

  const onPointerMove = (kind) => (event) => {
    if (disabled || dragRef.current !== kind) return;
    move(kind, event, false);
  };

  const onPointerUp = (kind) => (event) => {
    if (dragRef.current !== kind) return;
    dragRef.current = '';

    try {
      event.currentTarget.releasePointerCapture(event.pointerId);
    } catch (err) {}

    move(kind, event, true);
  };

  const applyHsv = (next) => {
    setHsv(next);
    push(next, true);
  };

  const applyHex = (hex) => {
    const parsed = hexToRgb(hex);
    const next = rgbToHsv(parsed);
    setHsv(next);
    if (typeof onChange === 'function') onChange(parsed);
    if (typeof onCommit === 'function') onCommit(parsed);
  };

  const handleHexChange = (event) => {
    const raw = event.target.value;
    setHexDraft(raw);
    if (/^#?([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/.test(raw.trim())) applyHex(raw.trim());
  };

  const onFieldKeyDown = (event) => {
    if (disabled) return;
    const bump = event.shiftKey ? 0.1 : 0.02;
    let next = null;

    if (event.key === 'ArrowRight') next = { ...hsv, s: clamp(hsv.s + bump, 0, 1) };
    else if (event.key === 'ArrowLeft') next = { ...hsv, s: clamp(hsv.s - bump, 0, 1) };
    else if (event.key === 'ArrowUp') next = { ...hsv, v: clamp(hsv.v + bump, 0, 1) };
    else if (event.key === 'ArrowDown') next = { ...hsv, v: clamp(hsv.v - bump, 0, 1) };

    if (!next) return;
    event.preventDefault();
    applyHsv(next);
  };

  const onHueKeyDown = (event) => {
    if (disabled) return;
    const bump = event.shiftKey ? 15 : 3;
    let next = null;

    if (event.key === 'ArrowRight' || event.key === 'ArrowUp') next = { ...hsv, h: hsv.h + bump };
    else if (event.key === 'ArrowLeft' || event.key === 'ArrowDown') next = { ...hsv, h: hsv.h - bump };
    else if (event.key === 'Home') next = { ...hsv, h: 0 };
    else if (event.key === 'End') next = { ...hsv, h: 359 };

    if (!next) return;
    event.preventDefault();
    next.h = ((next.h % 360) + 360) % 360;
    applyHsv(next);
  };

  const hex = rgbToHex(rgb);
  const pure = `hsl(${Math.round(hsv.h)}, 100%, 50%)`;
  const fieldHeight = compact ? 104 : 132;

  return (
    <div className={cx('w-full', disabled && 'pointer-events-none opacity-[0.45]', className)}>
      <div
        ref={fieldRef}
        role="application"
        aria-label={`${ariaLabel} saturation and brightness`}
        tabIndex={disabled ? -1 : 0}
        onPointerDown={startDrag('field')}
        onPointerMove={onPointerMove('field')}
        onPointerUp={onPointerUp('field')}
        onPointerCancel={onPointerUp('field')}
        onKeyDown={onFieldKeyDown}
        className="relative w-full cursor-crosshair overflow-hidden rounded-lg border border-white/10 outline-none"
        style={{ height: fieldHeight, backgroundColor: pure }}
      >
        <div
          className="absolute inset-0"
          style={{ backgroundImage: 'linear-gradient(to right, #ffffff, rgba(255,255,255,0))' }}
        />
        <div
          className="absolute inset-0"
          style={{ backgroundImage: 'linear-gradient(to top, #000000, rgba(0,0,0,0))' }}
        />
        <span
          className="pointer-events-none absolute h-3.5 w-3.5 rounded-full border-2 border-white shadow-[0_0_0_1px_rgba(0,0,0,0.65)]"
          style={{
            left: `${hsv.s * 100}%`,
            top: `${(1 - hsv.v) * 100}%`,
            marginLeft: -7,
            marginTop: -7,
            backgroundColor: hex
          }}
        />
      </div>

      <div
        ref={hueRef}
        role="slider"
        aria-label={`${ariaLabel} hue`}
        aria-valuemin={0}
        aria-valuemax={360}
        aria-valuenow={Math.round(hsv.h)}
        tabIndex={disabled ? -1 : 0}
        onPointerDown={startDrag('hue')}
        onPointerMove={onPointerMove('hue')}
        onPointerUp={onPointerUp('hue')}
        onPointerCancel={onPointerUp('hue')}
        onKeyDown={onHueKeyDown}
        className="relative mt-2.5 h-3 w-full cursor-pointer rounded-full border border-white/10 outline-none"
        style={{
          backgroundImage:
            'linear-gradient(to right, #ff0000 0%, #ffff00 17%, #00ff00 33%, #00ffff 50%, #0000ff 67%, #ff00ff 83%, #ff0000 100%)'
        }}
      >
        <span
          className="pointer-events-none absolute top-1/2 h-4 w-4 rounded-full border-2 border-white shadow-[0_1px_4px_rgba(0,0,0,0.8)]"
          style={{
            left: `${(hsv.h / 360) * 100}%`,
            marginLeft: -8,
            marginTop: -8,
            backgroundColor: pure
          }}
        />
      </div>

      <div className="mt-2.5 flex items-center gap-2">
        <span
          className="flex h-8 w-8 shrink-0 items-center justify-center rounded-lg border border-white/[0.15]"
          style={{ backgroundColor: hex, color: readableOn(rgb) }}
        >
          <Icon name="check" size={13} />
        </span>

        <label className="relative flex min-w-0 flex-1 items-center">
          <span className="pointer-events-none absolute left-2.5 text-xs text-text-lo">#</span>
          <input
            type="text"
            value={hexDraft.replace(/^#/, '')}
            onChange={(event) =>
              handleHexChange({ target: { value: `#${event.target.value.replace(/^#/, '')}` } })
            }
            onFocus={() => setHexFocused(true)}
            onBlur={() => {
              setHexFocused(false);
              setHexDraft(rgbToHex(rgb));
            }}
            disabled={disabled}
            spellCheck="false"
            autoComplete="off"
            maxLength={6}
            aria-label={`${ariaLabel} hex value`}
            className="h-8 w-full rounded-lg border border-white/10 bg-black/30 pl-5 pr-2 text-xs font-medium text-text-hi outline-none transition-colors focus:border-accent/50"
          />
        </label>
      </div>

      <div className="mt-2.5 grid grid-cols-12 gap-1">
        {swatches.map((swatch) => {
          const selected = hex.toLowerCase() === swatch.toLowerCase();
          return (
            <button
              key={swatch}
              type="button"
              aria-label={`Use ${swatch}`}
              aria-pressed={selected ? 'true' : 'false'}
              onClick={() => applyHex(swatch)}
              className={cx(
                'h-4 w-full rounded border transition-transform duration-150 ease-swift hover:scale-110',
                selected ? 'border-white/80' : 'border-white/10'
              )}
              style={{ backgroundColor: swatch }}
            />
          );
        })}
      </div>
    </div>
  );
}

export default ColorPicker;
