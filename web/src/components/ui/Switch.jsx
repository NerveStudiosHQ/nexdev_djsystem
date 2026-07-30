import { cx } from './cx.js';
import { Tooltip } from './Tooltip.jsx';

const SIZES = {
  sm: { track: 'h-4 w-7', knob: 'h-3 w-3', travel: 12 },
  md: { track: 'h-5 w-9', knob: 'h-4 w-4', travel: 16 }
};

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
  tone = 'accent'
}) {
  const dims = SIZES[size] || SIZES.md;

  const toggle = () => {
    if (disabled) return;
    if (typeof onChange === 'function') onChange(!checked);
  };

  const onTrack =
    tone === 'ok'
      ? 'bg-ok/[0.85] border-ok/50'
      : tone === 'danger'
        ? 'bg-danger/[0.85] border-danger/50'
        : 'bg-accent border-accent/60';

  const control = (
    <button
      type="button"
      role="switch"
      aria-checked={checked ? 'true' : 'false'}
      aria-disabled={disabled ? 'true' : undefined}
      aria-label={label || tooltip || undefined}
      onClick={toggle}
      className={cx(
        'relative shrink-0 rounded-full border transition-colors duration-200 ease-swift',
        dims.track,
        checked ? onTrack : 'border-white/10 bg-white/[0.09]',
        checked && !disabled && tone === 'accent' && 'shadow-accent',
        disabled && 'cursor-not-allowed opacity-40'
      )}
    >
      <span
        className={cx(
          'absolute top-1/2 left-0.5 rounded-full bg-white shadow-[0_1px_3px_rgba(0,0,0,0.6)]',
          'transition-transform duration-200 ease-swift',
          dims.knob
        )}
        style={{ transform: `translateY(-50%) translateX(${checked ? dims.travel : 0}px)` }}
      />
    </button>
  );

  const wrapped =
    disabled && reason ? (
      <Tooltip label={reason} tone="danger">
        {control}
      </Tooltip>
    ) : tooltip ? (
      <Tooltip label={tooltip}>{control}</Tooltip>
    ) : (
      control
    );

  if (!label && !description) return wrapped;

  return (
    <div className={cx('flex items-center justify-between gap-3', className)}>
      <span className="min-w-0">
        <span
          className={cx(
            'block truncate text-sm font-medium',
            disabled ? 'text-text-lo' : 'text-text-hi'
          )}
        >
          {label}
        </span>
        {description ? (
          <span className="mt-0.5 block text-xs leading-snug text-text-lo">{description}</span>
        ) : null}
      </span>
      {wrapped}
    </div>
  );
}

export default Switch;
