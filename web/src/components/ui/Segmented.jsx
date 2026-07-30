import { cx } from './cx.js';
import { Icon } from './Icon.jsx';
import { Tooltip } from './Tooltip.jsx';

const SIZES = {
  sm: { wrap: 'h-7 p-0.5', item: 'text-2xs gap-1', glyph: 11 },
  md: { wrap: 'h-8 p-0.5', item: 'text-xs gap-1.5', glyph: 12 },
  lg: { wrap: 'h-9 p-1', item: 'text-sm gap-1.5', glyph: 14 }
};

export function Segmented({
  options,
  value,
  onChange,
  disabled = false,
  reason,
  size = 'md',
  className = '',
  ariaLabel,
  full = true
}) {
  const list = Array.isArray(options) ? options : [];
  if (list.length === 0) return null;

  const dims = SIZES[size] || SIZES.md;

  let index = -1;
  for (let i = 0; i < list.length; i += 1) {
    if (list[i].value === value) {
      index = i;
      break;
    }
  }

  const share = 100 / list.length;

  const control = (
    <div
      role="radiogroup"
      aria-label={ariaLabel}
      aria-disabled={disabled ? 'true' : undefined}
      className={cx(
        'relative flex rounded-lg border border-white/[0.07] bg-black/25',
        dims.wrap,
        full ? 'w-full' : 'inline-flex',
        disabled && 'opacity-[0.45]',
        className
      )}
    >
      {index >= 0 ? (
        <span
          aria-hidden="true"
          className={cx(
            'pointer-events-none absolute top-0.5 bottom-0.5 rounded-[7px]',
            'border border-accent/[0.35] bg-accent/20 shadow-[inset_0_1px_0_rgba(255,255,255,0.08)]',
            'transition-[left,width] duration-200 ease-swift'
          )}
          style={{
            left: `calc(${index * share}% + 2px)`,
            width: `calc(${share}% - 4px)`
          }}
        />
      ) : null}

      {list.map((option) => {
        const off = disabled || option.disabled === true;
        const selected = option.value === value;
        const hint = off ? option.reason || reason : option.tooltip;

        const button = (
          <button
            type="button"
            role="radio"
            aria-checked={selected ? 'true' : 'false'}
            aria-disabled={off ? 'true' : undefined}
            onClick={() => {
              if (off) return;
              if (typeof onChange === 'function' && !selected) onChange(option.value);
            }}
            className={cx(
              'flex w-full items-center justify-center rounded-[7px] px-1 font-medium',
              'transition-colors duration-150 ease-swift',
              dims.item,
              off
                ? 'cursor-not-allowed text-text-lo'
                : selected
                  ? 'text-text-hi'
                  : 'text-text-mid hover:text-text-hi'
            )}
          >
            {option.icon ? <Icon name={option.icon} size={dims.glyph} /> : null}
            <span className="truncate">{option.label}</span>
          </button>
        );

        return (
          <span
            key={option.value}
            className="relative z-base flex shrink-0"
            style={{ width: `${share}%` }}
          >
            {hint ? (
              <Tooltip label={hint} tone={off ? 'danger' : 'default'} wrapClassName="w-full">
                {button}
              </Tooltip>
            ) : (
              button
            )}
          </span>
        );
      })}
    </div>
  );

  if (disabled && reason) {
    return (
      <Tooltip label={reason} tone="danger" wrapClassName={full ? 'w-full' : ''}>
        {control}
      </Tooltip>
    );
  }

  return control;
}

export default Segmented;
