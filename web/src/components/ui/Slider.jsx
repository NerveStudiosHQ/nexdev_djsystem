import { useCallback, useRef, useState } from 'react';
import { clamp } from '../../lib/format.js';
import { cx } from './cx.js';
import { Icon } from './Icon.jsx';
import { Tooltip } from './Tooltip.jsx';

const SIZES = {
  sm: { track: 'h-1', thumb: 11, pad: 'py-2' },
  md: { track: 'h-1.5', thumb: 13, pad: 'py-2.5' },
  lg: { track: 'h-2', thumb: 15, pad: 'py-3' }
};

function decimalsOf(step) {
  const text = String(step);
  const dot = text.indexOf('.');
  return dot === -1 ? 0 : Math.min(6, text.length - dot - 1);
}

export function Slider({
  value,
  min = 0,
  max = 1,
  step = 0.01,
  onChange,
  onCommit,
  disabled = false,
  reason,
  label,
  icon,
  format,
  valueLabel,
  size = 'md',
  bubble = true,
  fillClassName = '',
  className = '',
  trackClassName = '',
  ariaLabel
}) {
  const dims = SIZES[size] || SIZES.md;
  const trackRef = useRef(null);
  const pointerRef = useRef(0);
  const keyTimer = useRef(0);

  const [dragging, setDragging] = useState(false);
  const [hover, setHover] = useState(false);

  const span = max - min || 1;
  const current = clamp(value, min, max);
  const ratio = clamp((current - min) / span, 0, 1);
  const precision = decimalsOf(step);

  const quantise = useCallback(
    (raw) => {
      const stepped = Math.round((raw - min) / step) * step + min;
      const fixed = Number(stepped.toFixed(precision));
      return clamp(fixed, min, max);
    },
    [max, min, precision, step]
  );

  const valueFromClientX = useCallback(
    (clientX) => {
      const el = trackRef.current;
      if (!el) return current;
      const rect = el.getBoundingClientRect();
      const width = rect.width || 1;
      const pct = clamp((clientX - rect.left) / width, 0, 1);
      return quantise(min + pct * span);
    },
    [current, min, quantise, span]
  );

  const emitChange = useCallback(
    (next) => {
      if (typeof onChange === 'function') onChange(next);
    },
    [onChange]
  );

  const emitCommit = useCallback(
    (next) => {
      if (typeof onCommit === 'function') onCommit(next);
      else if (typeof onChange === 'function') onChange(next);
    },
    [onChange, onCommit]
  );

  const handlePointerDown = (event) => {
    if (disabled || event.button !== 0) return;
    event.preventDefault();

    pointerRef.current = event.pointerId;
    setDragging(true);

    try {
      event.currentTarget.setPointerCapture(event.pointerId);
    } catch (err) {}

    emitChange(valueFromClientX(event.clientX));
  };

  const handlePointerMove = (event) => {
    if (disabled || !dragging || event.pointerId !== pointerRef.current) return;
    emitChange(valueFromClientX(event.clientX));
  };

  const finishDrag = (event) => {
    if (!dragging || event.pointerId !== pointerRef.current) return;

    try {
      event.currentTarget.releasePointerCapture(event.pointerId);
    } catch (err) {}

    setDragging(false);
    emitCommit(valueFromClientX(event.clientX));
  };

  const scheduleKeyCommit = (next) => {
    if (keyTimer.current) clearTimeout(keyTimer.current);
    keyTimer.current = setTimeout(() => {
      keyTimer.current = 0;
      emitCommit(next);
    }, 260);
  };

  const handleKeyDown = (event) => {
    if (disabled) return;

    const big = step * 10;
    let next = null;

    if (event.key === 'ArrowRight' || event.key === 'ArrowUp') next = current + step;
    else if (event.key === 'ArrowLeft' || event.key === 'ArrowDown') next = current - step;
    else if (event.key === 'PageUp') next = current + big;
    else if (event.key === 'PageDown') next = current - big;
    else if (event.key === 'Home') next = min;
    else if (event.key === 'End') next = max;

    if (next === null) return;

    event.preventDefault();
    const clamped = quantise(next);
    emitChange(clamped);
    scheduleKeyCommit(clamped);
  };

  const text =
    valueLabel !== undefined
      ? valueLabel
      : typeof format === 'function'
        ? format(current)
        : String(current);

  const body = (
    <div className={cx('w-full', className)}>
      {label || valueLabel !== undefined || format ? (
        <div className="mb-1.5 flex items-center justify-between gap-2">
          <span
            className={cx(
              'flex min-w-0 items-center gap-1.5 text-xs font-medium',
              disabled ? 'text-text-lo' : 'text-text-mid'
            )}
          >
            {icon ? <Icon name={icon} size={13} /> : null}
            <span className="truncate">{label}</span>
          </span>
          <span
            className={cx(
              'shrink-0 text-xs font-medium tabular-nums',
              disabled ? 'text-text-lo' : 'text-text-hi'
            )}
          >
            {text}
          </span>
        </div>
      ) : null}

      <div
        role="slider"
        tabIndex={disabled ? -1 : 0}
        aria-label={ariaLabel || label || 'Slider'}
        aria-valuemin={min}
        aria-valuemax={max}
        aria-valuenow={current}
        aria-valuetext={text}
        aria-disabled={disabled ? 'true' : undefined}
        onPointerDown={handlePointerDown}
        onPointerMove={handlePointerMove}
        onPointerUp={finishDrag}
        onPointerCancel={finishDrag}
        onKeyDown={handleKeyDown}
        onMouseEnter={() => setHover(true)}
        onMouseLeave={() => setHover(false)}
        className={cx(
          'group relative w-full rounded-full outline-none',
          dims.pad,
          disabled ? 'cursor-not-allowed' : 'cursor-pointer'
        )}
      >
        <div
          ref={trackRef}
          className={cx(
            'relative w-full overflow-hidden rounded-full bg-white/[0.09]',
            dims.track,
            disabled && 'opacity-50',
            trackClassName
          )}
        >
          <div
            className={cx(
              'absolute inset-y-0 left-0 rounded-full',
              fillClassName || 'bg-accent',
              dragging ? '' : 'transition-[width] duration-100 ease-out'
            )}
            style={{ width: `${ratio * 100}%` }}
          />
        </div>

        <span
          className={cx(
            'pointer-events-none absolute top-1/2 rounded-full border-2 bg-white',
            'shadow-[0_2px_8px_rgba(0,0,0,0.75)] transition-transform duration-150 ease-swift',
            disabled ? 'border-white/30' : 'border-accent',
            !disabled && (hover || dragging) ? 'scale-110' : 'scale-100'
          )}
          style={{
            width: dims.thumb,
            height: dims.thumb,
            left: `${ratio * 100}%`,
            marginLeft: -(dims.thumb / 2),
            marginTop: -(dims.thumb / 2)
          }}
        />

        {bubble && !disabled ? (
          <span
            className={cx(
              'pointer-events-none absolute bottom-full mb-1 -translate-x-1/2 rounded-md',
              'border border-white/10 bg-bg-900/95 px-1.5 py-0.5 text-2xs font-medium tabular-nums text-text-hi',
              'transition-opacity duration-150 ease-swift',
              dragging ? 'opacity-100' : 'opacity-0'
            )}
            style={{ left: `${ratio * 100}%` }}
          >
            {text}
          </span>
        ) : null}
      </div>
    </div>
  );

  if (disabled && reason) {
    return (
      <Tooltip label={reason} tone="danger" wrapClassName="w-full">
        {body}
      </Tooltip>
    );
  }

  return body;
}

export default Slider;
