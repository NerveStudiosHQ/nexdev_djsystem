import { useMemo, useRef, useState } from 'react';
import { cx } from '../ui/cx.js';
import { formatTime } from '../../lib/format.js';

const BARS = 84;

function shapeFor(seed, count) {
  let h = 2166136261;
  const key = String(seed || 'nexdev');

  for (let i = 0; i < key.length; i += 1) {
    h ^= key.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }

  const bars = new Array(count);
  for (let i = 0; i < count; i += 1) {
    h ^= h << 13;
    h ^= h >>> 17;
    h ^= h << 5;
    h |= 0;

    const noise = ((h >>> 0) % 1000) / 1000;
    const envelope = 0.45 + 0.34 * Math.sin((i / count) * Math.PI) + 0.12 * Math.sin(i / 5.5);
    bars[i] = Math.max(0.14, Math.min(1, envelope * (0.62 + noise * 0.6)));
  }
  return bars;
}

export function Waveform({ uid, position, duration, playing, disabled, onSeek }) {
  const trackRef = useRef(null);
  const dragRef = useRef(null);
  const [scrub, setScrub] = useState(null);
  const [hover, setHover] = useState(null);

  const bars = useMemo(() => shapeFor(uid, BARS), [uid]);

  const known = typeof duration === 'number' && duration > 0;
  const ratio = known ? Math.min(1, Math.max(0, position / duration)) : 0;
  const shown = scrub !== null ? scrub : ratio;

  const ratioFromEvent = (event) => {
    const node = trackRef.current;
    if (!node) return 0;
    const rect = node.getBoundingClientRect();
    if (rect.width <= 0) return 0;
    return Math.min(1, Math.max(0, (event.clientX - rect.left) / rect.width));
  };

  const onPointerDown = (event) => {
    if (disabled || !known || event.button !== 0) return;
    event.preventDefault();

    try {
      event.currentTarget.setPointerCapture(event.pointerId);
    } catch (err) {}

    dragRef.current = event.pointerId;
    setScrub(ratioFromEvent(event));
  };

  const onPointerMove = (event) => {
    const at = ratioFromEvent(event);
    if (dragRef.current !== null && event.pointerId === dragRef.current) setScrub(at);
    else if (!disabled && known) setHover(at);
  };

  const finish = (event) => {
    if (dragRef.current === null || event.pointerId !== dragRef.current) return;

    const at = ratioFromEvent(event);
    dragRef.current = null;
    setScrub(null);

    try {
      event.currentTarget.releasePointerCapture(event.pointerId);
    } catch (err) {}

    if (onSeek && known) onSeek(at * duration);
  };

  const elapsed = known ? shown * duration : position;
  const remaining = known ? Math.max(0, duration - elapsed) : 0;
  const preview = hover !== null && known ? hover * duration : null;

  return (
    <div className="select-none">
      <div
        ref={trackRef}
        role="slider"
        tabIndex={disabled || !known ? -1 : 0}
        aria-label="Seek"
        aria-valuemin={0}
        aria-valuemax={known ? Math.round(duration) : 0}
        aria-valuenow={Math.round(elapsed)}
        aria-valuetext={formatTime(elapsed)}
        aria-disabled={disabled || !known ? 'true' : undefined}
        onPointerDown={onPointerDown}
        onPointerMove={onPointerMove}
        onPointerUp={finish}
        onPointerLeave={() => setHover(null)}
        onKeyDown={(event) => {
          if (disabled || !known) return;
          let next = null;
          if (event.key === 'ArrowRight') next = Math.min(duration, elapsed + 5);
          else if (event.key === 'ArrowLeft') next = Math.max(0, elapsed - 5);
          if (next === null) return;
          event.preventDefault();
          if (onSeek) onSeek(next);
        }}
        className={cx(
          'relative flex h-14 items-center gap-[2px] overflow-hidden rounded-ox border border-[#2c2e33] px-2',
          'bg-[#141517] outline-none',
          disabled || !known ? 'cursor-default' : 'cursor-pointer focus-visible:ring-2 focus-visible:ring-accent/60'
        )}
      >
        {bars.map((height, index) => {
          const at = index / BARS;
          const played = at <= shown;
          return (
            <span
              key={index}
              aria-hidden="true"
              className={cx(
                'flex-1 rounded-[1px] transition-colors duration-100',
                played ? 'bg-accent' : 'bg-[#33363c]'
              )}
              style={{
                height: `${Math.round(height * 100)}%`,
                opacity: played ? (playing ? 1 : 0.75) : 1
              }}
            />
          );
        })}

        {known ? (
          <span
            aria-hidden="true"
            className="pointer-events-none absolute bottom-0 top-0 w-px bg-white"
            style={{ left: `${shown * 100}%`, boxShadow: '0 0 8px 1px rgb(var(--ox-accent-rgb) / 0.9)' }}
          />
        ) : null}

        {preview !== null && dragRef.current === null ? (
          <span
            aria-hidden="true"
            className="pointer-events-none absolute top-1 rounded-ox-sm border border-[#373a40] bg-[#25262b] px-1.5 py-0.5 text-[11px] font-semibold tabular-nums text-white"
            style={{ left: `calc(${hover * 100}% + 6px)` }}
          >
            {formatTime(preview)}
          </span>
        ) : null}
      </div>

      <div className="mt-1.5 flex items-center justify-between px-0.5 text-[12px] font-medium tabular-nums text-[#909296]">
        <span className="text-white">{formatTime(elapsed)}</span>
        <span>{known ? `-${formatTime(remaining)}` : 'Live'}</span>
      </div>
    </div>
  );
}

export default Waveform;
