import { forwardRef } from 'react';
import MuiButton from '@mui/material/Button';
import MuiIconButton from '@mui/material/IconButton';
import CircularProgress from '@mui/material/CircularProgress';
import { Icon } from './Icon.jsx';
import { Tooltip } from './Tooltip.jsx';
import { cx } from './cx.js';

// Original variant names mapped onto MUI variants plus the sx that carries the
// house colours. Keeping the names means no consumer had to change.
const ACCENT = 'rgb(var(--ox-accent-rgb, 124 92 255))';
const accentA = (a) => `rgb(var(--ox-accent-rgb, 124 92 255) / ${a})`;

const VARIANTS = {
  primary: {
    variant: 'contained',
    sx: {
      bgcolor: accentA(0.14),
      border: `1px solid ${accentA(0.45)}`,
      color: ACCENT,
      boxShadow: 'none',
      '&:hover': { bgcolor: accentA(0.22), borderColor: accentA(0.6), boxShadow: 'none' },
    },
  },
  soft: {
    variant: 'outlined',
    sx: { bgcolor: '#25262b', borderColor: '#373a40', color: '#d3d6db', '&:hover': { bgcolor: '#2c2e33', color: '#f2f4f7' } },
  },
  ghost: {
    variant: 'text',
    sx: {
      bgcolor: '#1f2024',
      border: '1px solid #373a40',
      color: '#dde0e5',
      '&:hover': { bgcolor: '#2c2e33', borderColor: '#5c5f66', color: '#f5f7fa' },
    },
  },
  outline: {
    variant: 'outlined',
    sx: { bgcolor: 'transparent', borderColor: '#373a40', color: '#d3d6db', '&:hover': { borderColor: '#5c5f66', bgcolor: '#25262b', color: '#f2f4f7' } },
  },
  accentSoft: {
    variant: 'outlined',
    sx: { bgcolor: accentA(0.15), borderColor: accentA(0.4), color: ACCENT, '&:hover': { bgcolor: accentA(0.25), borderColor: accentA(0.5) } },
  },
  danger: {
    variant: 'outlined',
    sx: { bgcolor: '#2b1d1f', borderColor: '#4a2a2d', color: '#f87171', '&:hover': { bgcolor: '#3a2528', borderColor: '#6e3a3e' } },
  },
  dangerSolid: {
    variant: 'contained',
    sx: {
      bgcolor: 'rgb(248 113 113 / 0.14)',
      border: '1px solid rgb(248 113 113 / 0.45)',
      color: '#f87171',
      boxShadow: 'none',
      '&:hover': { bgcolor: 'rgb(248 113 113 / 0.22)', borderColor: 'rgb(248 113 113 / 0.6)' },
    },
  },
};

const SIZES = {
  xs: { height: 32, px: 1, font: '0.8rem', radius: 5 },
  sm: { height: 36, px: 1.5, font: '0.85rem', radius: 5 },
  md: { height: 42, px: 2, font: '0.92rem', radius: 5 },
  lg: { height: 48, px: 2.5, font: '1rem', radius: 10 },
};

const GLYPH = { xs: 15, sm: 17, md: 19, lg: 21 };

export const Button = forwardRef(function Button(
  {
    variant = 'soft',
    size = 'md',
    icon,
    iconRight,
    iconSize,
    iconOnly = false,
    label,
    active = false,
    loading = false,
    disabled = false,
    reason,
    tooltip,
    tooltipPlacement = 'top',
    onClick,
    className = '',
    children,
    ...rest
  },
  ref
) {
  const blocked = disabled || loading;
  const glyph = iconSize || GLYPH[size] || 15;
  const bare = iconOnly || (!children && !label);
  const dims = SIZES[size] || SIZES.md;
  const spec = VARIANTS[variant] || VARIANTS.soft;

  const handleClick = (event) => {
    if (blocked) {
      event.preventDefault();
      event.stopPropagation();
      return;
    }
    if (typeof onClick === 'function') onClick(event);
  };

  // `active` reads as a pressed state on every non-primary variant.
  const activeSx =
    active && variant !== 'primary'
      ? { bgcolor: accentA(0.15), borderColor: accentA(0.4), color: ACCENT }
      : null;

  const common = {
    ref,
    type: 'button',
    disabled: blocked,
    'aria-pressed': active ? 'true' : undefined,
    onClick: handleClick,
    className: cx(className),
    ...rest,
  };

  const glyphNode = loading ? (
    <CircularProgress size={glyph} thickness={5} sx={{ color: 'inherit' }} />
  ) : icon ? (
    <Icon name={icon} size={glyph} />
  ) : null;

  const node = bare ? (
    <MuiIconButton
      {...common}
      aria-label={label || tooltip || reason || undefined}
      sx={{
        width: dims.height,
        height: dims.height,
        borderRadius: `${dims.radius}px`,
        ...spec.sx,
        ...activeSx,
        '&.Mui-disabled': { opacity: 0.55, color: 'inherit' },
      }}
    >
      {glyphNode}
    </MuiIconButton>
  ) : (
    <MuiButton
      {...common}
      variant={spec.variant}
      startIcon={glyphNode}
      endIcon={!loading && iconRight ? <Icon name={iconRight} size={glyph} /> : null}
      sx={{
        minHeight: dims.height,
        height: dims.height,
        px: dims.px,
        fontSize: dims.font,
        borderRadius: `${dims.radius}px`,
        '& .MuiButton-startIcon': { mr: 0.75, ml: 0 },
        '& .MuiButton-endIcon': { ml: 0.75, mr: 0 },
        ...spec.sx,
        ...activeSx,
        '&.Mui-disabled': { opacity: 0.55, color: 'inherit' },
      }}
    >
      <span className="truncate">{children || label}</span>
    </MuiButton>
  );

  const hint = blocked && reason ? reason : tooltip;
  if (!hint) return node;

  return (
    <Tooltip label={hint} placement={tooltipPlacement} tone={blocked && reason ? 'danger' : 'default'}>
      {node}
    </Tooltip>
  );
});

export default Button;
