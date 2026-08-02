import { Icon } from './ui/Icon.jsx';
import { Tooltip } from './ui/Tooltip.jsx';
import { cx } from './ui/cx.js';

const SLOT = 66;

export function NavRail({ tabs, value, onChange }) {
  const list = Array.isArray(tabs) ? tabs : [];
  if (list.length === 0) return null;

  let index = -1;
  for (let i = 0; i < list.length; i += 1) {
    if (list[i].key === value) {
      index = i;
      break;
    }
  }

  const move = (delta) => {
    if (index < 0) return;
    for (let step = 1; step <= list.length; step += 1) {
      const candidate = list[(index + delta * step + list.length * step) % list.length];
      if (candidate && !candidate.disabled) {
        onChange(candidate.key);
        return;
      }
    }
  };

  return (
    <div
      role="tablist"
      aria-orientation="vertical"
      aria-label="Console sections"
      className="relative flex w-[98px] shrink-0 flex-col items-center gap-0.5 border-r border-white/[0.07] bg-black/20 py-3"
      onKeyDown={(event) => {
        if (event.key === 'ArrowDown') {
          event.preventDefault();
          move(1);
        } else if (event.key === 'ArrowUp') {
          event.preventDefault();
          move(-1);
        }
      }}
    >
      {index >= 0 ? (
        <span
          aria-hidden="true"
          className="pointer-events-none absolute left-0 w-0.5 rounded-r-full bg-accent transition-[top] duration-200 ease-swift"
          style={{
            top: 12 + index * SLOT + 10,
            height: SLOT - 20,
            boxShadow: '0 0 12px 0 rgb(var(--accent-rgb) / 0.8)'
          }}
        />
      ) : null}

      {list.map((tab) => {
        const selected = tab.key === value;
        const off = tab.disabled === true;
        const badge = typeof tab.badge === 'number' && tab.badge > 0 ? tab.badge : 0;

        const button = (
          <button
            type="button"
            role="tab"
            aria-selected={selected ? 'true' : 'false'}
            aria-disabled={off ? 'true' : undefined}
            tabIndex={selected ? 0 : -1}
            onClick={() => {
              if (off || selected) return;
              onChange(tab.key);
            }}
            style={{ height: SLOT }}
            className={cx(
              'group flex w-[84px] flex-col items-center justify-center gap-1.5 rounded-xl',
              'transition-colors duration-150 ease-swift',
              off
                ? 'cursor-not-allowed text-text-lo opacity-45'
                : selected
                  ? 'bg-white/[0.07] text-text-hi'
                  : 'text-text-mid hover:bg-white/[0.04] hover:text-text-hi'
            )}
          >
            <span className="relative flex items-center justify-center">
              <Icon name={tab.icon} size={21} />
              {badge > 0 ? (
                <span
                  className={cx(
                    'absolute -right-3.5 -top-2.5 flex h-[17px] min-w-[17px] items-center justify-center',
                    'rounded-full px-1 text-[10px] font-semibold leading-none tabular-nums',
                    'ring-2 ring-[#141517]',
                    selected ? 'bg-accent text-accent-fg' : 'bg-white/[0.16] text-text-hi'
                  )}
                >
                  {badge > 99 ? '99+' : badge}
                </span>
              ) : null}
            </span>
            <span className="max-w-full truncate px-0.5 text-[10.5px] font-medium leading-none">
              {tab.label}
            </span>
          </button>
        );

        return (
          <span key={tab.key} className="relative flex shrink-0">
            {off && tab.reason ? (
              <Tooltip label={tab.reason} tone="danger" placement="right">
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
}

export default NavRail;
