import ToggleButton from '@mui/material/ToggleButton';
import ToggleButtonGroup from '@mui/material/ToggleButtonGroup';
import { Icon } from './Icon.jsx';
import { Tooltip } from './Tooltip.jsx';
import { cx } from './cx.js';

const SIZES = {
  sm: { height: 26, font: '0.75rem', glyph: 12 },
  md: { height: 32, font: '0.8rem', glyph: 14 },
  lg: { height: 38, font: '0.85rem', glyph: 15 },
};

// MUI ToggleButtonGroup behind the original API. Options keep their original
// shape: { value, label, icon?, disabled?, reason? }.
export function Segmented({
  options,
  value,
  onChange,
  disabled = false,
  reason,
  size = 'md',
  className = '',
  ariaLabel,
  full = true,
}) {
  const list = Array.isArray(options) ? options : [];
  if (list.length === 0) return null;

  const dims = SIZES[size] || SIZES.md;

  const group = (
    <ToggleButtonGroup
      exclusive
      value={value}
      aria-label={ariaLabel}
      disabled={disabled}
      onChange={(_event, next) => {
        if (disabled || next == null || next === value) return;
        if (typeof onChange === 'function') onChange(next);
      }}
      className={cx(full && 'w-full', className)}
      sx={{ display: 'flex', width: full ? '100%' : 'auto' }}
    >
      {list.map((option) => (
        <ToggleButton
          key={option.value}
          value={option.value}
          disabled={disabled || option.disabled}
          aria-label={option.label}
          sx={{
            flex: full ? 1 : '0 0 auto',
            height: dims.height,
            fontSize: dims.font,
            gap: 0.75,
            whiteSpace: 'nowrap',
          }}
        >
          {option.icon ? <Icon name={option.icon} size={dims.glyph} /> : null}
          {option.label}
        </ToggleButton>
      ))}
    </ToggleButtonGroup>
  );

  if (disabled && reason) {
    return (
      <Tooltip label={reason} tone="danger">
        {group}
      </Tooltip>
    );
  }

  return group;
}

export default Segmented;
