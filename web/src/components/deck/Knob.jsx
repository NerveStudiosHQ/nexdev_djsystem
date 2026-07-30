import { useCallback, useEffect, useRef, useState } from 'react';
import { cx } from '../ui/cx.js';

const SWEEP = 270;
const START = 135;
const DRAG_RANGE = 150;

export function Knob({
  label,
  value,
  min = 0,
  max = 1,
  step = 0.01,
  size = 62,
  format,
  disabled = false,
  reason,
  onChange,
  onCommit
}) {
  const ref = useRef(null);
  const dragRef = useRef(null);
  const [dragging, setDragging] = useState(false);

  const span = max - min || 1;
  const ratio = Math.min(1, Math.max(0, (value - min) / span));
  const angle = START + ratio * SWEEP;

  const radius = size / 2 - 5;
  const circumference = 2 * Math.PI * radius;
  const arcLength = (SWEEP / 360) * circumference;

  const quantise = useCallback(
    (raw) => {
      const clamped = Math.min(max, Math.max(min, raw));
      if (!step) return clamped;
      const snapped = Math.round((clamped - min) / step) * step + min;
      return Math.min(max, Math.max(min, Number(snapped.toFixed(6))));
    },
    [min, max, step]
  );

  const onPointerDown = (event) => {
    if (disabled || event.button !== 0) return;
    event.preventDefault();

    try {
      event.currentTarget.setPointerCapture(event.pointerId);
    } catch (err) {}

    dragRef.current = { id: event.pointerId, y: event.clientY, start: value };
    setDragging(true);
  };

  const onPointerMove = (event) => {
    const drag = dragRef.current;
    if (!drag || event.pointerId !== drag.id) return;

    const delta = (drag.y - event.clientY) / DRAG_RANGE;
    const next = quantise(drag.start + delta * span);
    if (next !== value && onChange) onChange(next);
  };

  const endDrag = (event) => {
    const drag = dragRef.current;
    if (!drag || (event && event.pointerId !== drag.id)) return;

    dragRef.current = null;
    setDragging(false);

    try {
      if (event && event.currentTarget.releasePointerCapture) {
        event.currentTarget.releasePointerCapture(event.pointerId);
      }
    } catch (err) {}

    if (onCommit) onCommit(value);
  };

  useEffect(() => {
    if (!dragging) return undefined;
    const cancel = () => {
      if (!dragRef.current) return;
      dragRef.current = null;
      setDragging(false);
      if (onCommit) onCommit(value);
    };
    window.addEventListener('pointercancel', cancel);
    window.addEventListener('blur', cancel);
    return () => {
      window.removeEventListener('pointercancel', cancel);
      window.removeEventListener('blur', cancel);
    };
  }, [dragging, onCommit, value]);

  const onKeyDown = (event) => {
    if (disabled) return;
    const big = step * 10;
    let next = null;

    if (event.key === 'ArrowUp' || event.key === 'ArrowRight') next = quantise(value + step);
    else if (event.key === 'ArrowDown' || event.key === 'ArrowLeft') next = quantise(value - step);
    else if (event.key === 'PageUp') next = quantise(value + big);
    else if (event.key === 'PageDown') next = quantise(value - big);
    else if (event.key === 'Home') next = min;
    else if (event.key === 'End') next = max;

    if (next === null) return;
    event.preventDefault();
    if (onChange) onChange(next);
    if (onCommit) onCommit(next);
  };

  const shown = typeof format === 'function' ? format(value) : String(value);

  return (
    <div className={cx('flex flex-col items-center gap-1.5', disabled && 'opacity-45')}>
      <div
        ref={ref}
        role="slider"
        tabIndex={disabled ? -1 : 0}
        aria-label={label}
        aria-valuemin={min}
        aria-valuemax={max}
        aria-valuenow={value}
        aria-valuetext={shown}
        aria-disabled={disabled ? 'true' : undefined}
        title={disabled && reason ? reason : label}
        onPointerDown={onPointerDown}
        onPointerMove={onPointerMove}
        onPointerUp={endDrag}
        onKeyDown={onKeyDown}
        className={cx(
          'relative touch-none select-none rounded-full outline-none',
          disabled ? 'cursor-not-allowed' : dragging ? 'cursor-grabbing' : 'cursor-grab',
          !disabled && 'focus-visible:ring-2 focus-visible:ring-accent/60'
        )}
        style={{ width: size, height: size }}
      >
        <svg width={size} height={size} className="absolute inset-0 -rotate-90">
          <circle
            cx={size / 2}
            cy={size / 2}
            r={radius}
            fill="none"
            stroke="#2c2e33"
            strokeWidth="3"
            strokeLinecap="round"
            strokeDasharray={`${arcLength} ${circumference}`}
            transform={`rotate(${START} ${size / 2} ${size / 2})`}
          />
          <circle
            cx={size / 2}
            cy={size / 2}
            r={radius}
            fill="none"
            stroke="rgb(var(--ox-accent-rgb))"
            strokeWidth="3"
            strokeLinecap="round"
            strokeDasharray={`${arcLength * ratio} ${circumference}`}
            transform={`rotate(${START} ${size / 2} ${size / 2})`}
          />
        </svg>

        <div
          className="absolute rounded-full border border-[#41444b]"
          style={{
            inset: 9,
            backgroundImage: 'linear-gradient(155deg, #34363c 0%, #202126 55%, #17181b 100%)',
            boxShadow: '0 4px 10px -4px rgba(0,0,0,0.9), inset 0 1px 0 rgba(255,255,255,0.07)',
            transform: `rotate(${angle}deg)`
          }}
        >
          <span
            aria-hidden="true"
            className="absolute left-1/2 rounded-full bg-white"
            style={{ width: 2, height: '30%', top: 4, marginLeft: -1 }}
          />
        </div>
      </div>

      <div className="text-center leading-tight">
        <div className="text-[12px] font-semibold tabular-nums text-white">{shown}</div>
        <div className="text-[11px] text-[#909296]">{label}</div>
      </div>
    </div>
  );
}

export default Knob;
