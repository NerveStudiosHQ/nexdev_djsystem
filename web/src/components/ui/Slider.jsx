import MuiSlider from '@mui/material/Slider';
import { clamp } from '../../lib/format.js';
import { Icon } from './Icon.jsx';
import { Tooltip } from './Tooltip.jsx';
import { cx } from './cx.js';

const SIZES = {
  sm: { track: 3, thumb: 11 },
  md: { track: 4, thumb: 13 },
  lg: { track: 6, thumb: 16 },
};

// MUI Slider behind the original API. `onChange` fires while dragging and
// `onCommit` on release, matching the previous pointer-driven implementation.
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
  ariaLabel,
}) {
  const dims = SIZES[size] || SIZES.md;
  const current = clamp(value, min, max);

  const text =
    valueLabel != null
      ? valueLabel
      : typeof format === 'function'
        ? format(current)
        : null;

  const control = (
    <MuiSlider
      value={current}
      min={min}
      max={max}
      step={step}
      disabled={disabled}
      aria-label={ariaLabel || label || undefined}
      valueLabelDisplay={bubble && !disabled ? 'auto' : 'off'}
      valueLabelFormat={(v) => (typeof format === 'function' ? format(v) : v)}
      onChange={(_e, next) => {
        if (disabled) return;
        if (typeof onChange === 'function') onChange(Array.isArray(next) ? next[0] : next);
      }}
      onChangeCommitted={(_e, next) => {
        if (disabled) return;
        if (typeof onCommit === 'function') onCommit(Array.isArray(next) ? next[0] : next);
      }}
      className={trackClassName}
      sx={{
        height: dims.track,
        '& .MuiSlider-thumb': { width: dims.thumb, height: dims.thumb },
        '&.Mui-disabled': { opacity: 0.4 },
      }}
    />
  );

  const wrapped =
    disabled && reason ? (
      <Tooltip label={reason} tone="danger">
        <span className="block w-full">{control}</span>
      </Tooltip>
    ) : (
      control
    );

  if (!label && !icon && text == null) {
    return <div className={cx('w-full', className)}>{wrapped}</div>;
  }

  return (
    <div className={cx('w-full', className)}>
      {(label || icon || text != null) && (
        <div className="mb-1 flex items-center justify-between gap-2">
          <span className="flex min-w-0 items-center gap-1.5 text-xs text-text-lo">
            {icon ? <Icon name={icon} size={12} /> : null}
            {label ? <span className="truncate">{label}</span> : null}
          </span>
          {text != null ? (
            <span className={cx('shrink-0 text-xs tabular-nums text-text-mid', fillClassName)}>{text}</span>
          ) : null}
        </div>
      )}
      {wrapped}
    </div>
  );
}

export default Slider;
