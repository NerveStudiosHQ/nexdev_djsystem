import MuiSwitch from '@mui/material/Switch';
import { Tooltip } from './Tooltip.jsx';
import { cx } from './cx.js';

const SIZES = {
  sm: { width: 30, height: 18, thumb: 13, travel: 12 },
  md: { width: 38, height: 22, thumb: 16, travel: 16 },
};

const TONES = {
  accent: 'rgb(var(--ox-accent-rgb, 124 92 255))',
  ok: '#4ade80',
  danger: '#f87171',
};

// MUI Switch behind the original API (checked / onChange / tone / reason).
export function Switch({
  checked = false,
  onChange,
  disabled = false,
  reason,
  tooltip,
  size = 'md',
  label,
  description,
  className = '',
  tone = 'accent',
}) {
  const dims = SIZES[size] || SIZES.md;
  const color = TONES[tone] || TONES.accent;

  const control = (
    <MuiSwitch
      checked={!!checked}
      disabled={disabled}
      disableRipple
      slotProps={{ input: { 'aria-label': label || tooltip || undefined } }}
      onChange={(event) => {
        if (disabled) return;
        if (typeof onChange === 'function') onChange(event.target.checked);
      }}
      sx={{
        width: dims.width,
        height: dims.height,
        '& .MuiSwitch-thumb': { width: dims.thumb, height: dims.thumb },
        '& .MuiSwitch-switchBase': {
          padding: `${(dims.height - dims.thumb) / 2}px`,
          '&.Mui-checked': {
            transform: `translateX(${dims.travel}px)`,
            '& + .MuiSwitch-track': { backgroundColor: color, borderColor: color },
          },
        },
      }}
    />
  );

  const hint = disabled && reason ? reason : tooltip;
  const wrapped = hint ? (
    <Tooltip label={hint} tone={disabled && reason ? 'danger' : 'default'}>
      {control}
    </Tooltip>
  ) : (
    control
  );

  if (!label && !description) return <span className={className}>{wrapped}</span>;

  return (
    <label className={cx('flex items-center justify-between gap-3', className)}>
      <span className="flex min-w-0 flex-col">
        {label ? <span className="truncate text-sm text-text-mid">{label}</span> : null}
        {description ? <span className="truncate text-xs text-text-lo">{description}</span> : null}
      </span>
      {wrapped}
    </label>
  );
}

export default Switch;
