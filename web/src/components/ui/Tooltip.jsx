import { useCallback, useEffect, useRef, useState } from 'react';
import { cx } from './cx.js';

const PLACEMENTS = {
  top: 'bottom-full left-1/2 -translate-x-1/2 mb-2',
  bottom: 'top-full left-1/2 -translate-x-1/2 mt-2',
  left: 'right-full top-1/2 -translate-y-1/2 mr-2',
  right: 'left-full top-1/2 -translate-y-1/2 ml-2'
};

const ARROWS = {
  top: 'left-1/2 -translate-x-1/2 -bottom-1',
  bottom: 'left-1/2 -translate-x-1/2 -top-1',
  left: 'top-1/2 -translate-y-1/2 -right-1',
  right: 'top-1/2 -translate-y-1/2 -left-1'
};

export function Tooltip({
  label,
  placement = 'top',
  delay = 140,
  disabled = false,
  className = '',
  wrapClassName = '',
  tone = 'default',
  children
}) {
  const [open, setOpen] = useState(false);
  const timer = useRef(0);

  const clear = useCallback(() => {
    if (timer.current) {
      clearTimeout(timer.current);
      timer.current = 0;
    }
  }, []);

  useEffect(() => clear, [clear]);

  const show = useCallback(() => {
    if (disabled || !label) return;
    clear();
    timer.current = setTimeout(() => setOpen(true), Math.max(0, delay));
  }, [clear, delay, disabled, label]);

  const hide = useCallback(() => {
    clear();
    setOpen(false);
  }, [clear]);

  if (!label || disabled) return children;

  const position = PLACEMENTS[placement] || PLACEMENTS.top;
  const arrow = ARROWS[placement] || ARROWS.top;

  return (
    <span
      className={cx('relative inline-flex', wrapClassName)}
      onMouseEnter={show}
      onMouseLeave={hide}
      onFocusCapture={show}
      onBlurCapture={hide}
      onPointerDownCapture={hide}
    >
      {children}
      <span
        role="tooltip"
        className={cx(
          'pointer-events-none absolute z-overlay max-w-[236px] rounded-lg px-2.5 py-1.5',
          'text-xs font-medium leading-snug text-text-hi',
          'border shadow-panel',
          tone === 'danger'
            ? 'border-danger/40 bg-[#2a1218]/95'
            : 'border-white/10 bg-bg-900/95',
          'transition-opacity duration-150 ease-swift',
          position,
          open ? 'opacity-100' : 'opacity-0',
          className
        )}
        style={{
          whiteSpace: label.length > 26 ? 'normal' : 'nowrap',
          backdropFilter: 'blur(10px)',
          WebkitBackdropFilter: 'blur(10px)'
        }}
      >
        {label}
        <span
          className={cx(
            'absolute h-2 w-2 rotate-45 border',
            tone === 'danger'
              ? 'border-danger/40 bg-[#2a1218]'
              : 'border-white/10 bg-bg-900',
            arrow
          )}
        />
      </span>
    </span>
  );
}

export default Tooltip;
