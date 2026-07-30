import { forwardRef } from 'react';
import { cx } from './cx.js';
import { Icon } from './Icon.jsx';
import { Tooltip } from './Tooltip.jsx';

const VARIANTS = {
  primary:
    'bg-accent text-accent-fg border border-accent hover:brightness-[0.85] active:brightness-95',
  soft:
    'bg-[#25262b] text-text-mid border border-[#373a40] hover:bg-[#2c2e33] hover:text-text-hi active:bg-[#2c2e33]',
  ghost:
    'bg-transparent text-text-lo border border-transparent hover:bg-[#25262b] hover:text-text-mid active:bg-[#2c2e33]',
  outline:
    'bg-transparent text-text-mid border border-[#373a40] hover:border-[#5c5f66] hover:bg-[#25262b] hover:text-text-hi',
  accentSoft:
    'bg-accent/[0.15] text-accent border border-accent/40 hover:bg-accent/25 active:bg-accent/20',
  danger:
    'bg-[#2b1d1f] text-danger border border-[#4a2a2d] hover:bg-[#3a2528] hover:border-[#6e3a3e]',
  dangerSolid:
    'bg-danger text-[#141517] border border-danger hover:brightness-110 active:brightness-95'
};

const SIZES = {
  xs: 'h-6 gap-1 rounded-md px-1.5 text-2xs',
  sm: 'h-7 gap-1.5 rounded-lg px-2.5 text-xs',
  md: 'h-9 gap-2 rounded-lg px-3 text-sm',
  lg: 'h-11 gap-2 rounded-xl px-4 text-base'
};

const ICON_SIZES = {
  xs: 'h-6 w-6 rounded-md',
  sm: 'h-7 w-7 rounded-lg',
  md: 'h-9 w-9 rounded-lg',
  lg: 'h-11 w-11 rounded-xl'
};

const GLYPH = { xs: 11, sm: 13, md: 15, lg: 17 };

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

  const handleClick = (event) => {
    if (blocked) {
      event.preventDefault();
      event.stopPropagation();
      return;
    }
    if (typeof onClick === 'function') onClick(event);
  };

  const node = (
    <button
      ref={ref}
      type="button"
      aria-disabled={blocked ? 'true' : undefined}
      aria-pressed={active ? 'true' : undefined}
      aria-label={bare ? label || tooltip || reason : undefined}
      onClick={handleClick}
      className={cx(
        'relative inline-flex select-none items-center justify-center font-medium',
        'transition-[background-color,color,border-color,filter,transform,box-shadow] duration-150 ease-swift',
        'focus-visible:z-base active:translate-y-px',
        bare ? ICON_SIZES[size] || ICON_SIZES.md : SIZES[size] || SIZES.md,
        VARIANTS[variant] || VARIANTS.soft,
        active && variant !== 'primary' && 'border-accent/40 bg-accent/[0.15] text-accent',
        blocked && 'cursor-not-allowed opacity-40 hover:brightness-100 active:translate-y-0',
        className
      )}
      {...rest}
    >
      {loading ? (
        <Icon name="spinner" size={glyph} className="animate-spin" />
      ) : icon ? (
        <Icon name={icon} size={glyph} />
      ) : null}

      {!bare && (children || label) ? (
        <span className="truncate">{children || label}</span>
      ) : null}

      {!loading && iconRight ? <Icon name={iconRight} size={glyph} /> : null}
    </button>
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
