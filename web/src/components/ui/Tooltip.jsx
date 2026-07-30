import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { cx } from './cx.js';
import { getUiPosScale, getUiScale, getUiZoom } from '../../lib/scale.js';

// The tooltip renders into document.body rather than next to its trigger. The panel, the
// deck and several cards are `overflow-hidden`, and an absolutely positioned child cannot
// escape that no matter how high its z-index is -- which is what made tooltips near a
// container edge appear sliced off.
const GAP = 8;
const EDGE = 8;
const ARROW = 8;
const ARROW_INSET = 14;

const OPPOSITE = { top: 'bottom', bottom: 'top', left: 'right', right: 'left' };

// A rotate-45 square shows two of its four edges depending on which way it points. Drawing
// all four is what produced the little boxed-in corner sitting against the tooltip body.
const ARROW_EDGES = {
  top: 'border-r border-b',
  bottom: 'border-l border-t',
  left: 'border-t border-r',
  right: 'border-b border-l'
};

const HIDDEN = { position: 'fixed', left: -9999, top: -9999, zIndex: 9999 };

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
  const [placed, setPlaced] = useState(placement);
  const [style, setStyle] = useState(HIDDEN);
  const [arrowStyle, setArrowStyle] = useState({});
  const [ready, setReady] = useState(false);

  const timer = useRef(0);
  const triggerRef = useRef(null);
  const tipRef = useRef(null);

  const clear = useCallback(() => {
    if (timer.current) {
      clearTimeout(timer.current);
      timer.current = 0;
    }
  }, []);

  const show = useCallback(() => {
    if (disabled || !label) return;
    clear();
    timer.current = setTimeout(() => setOpen(true), Math.max(0, delay));
  }, [clear, delay, disabled, label]);

  const hide = useCallback(() => {
    clear();
    setOpen(false);
    setReady(false);
    setStyle(HIDDEN);
  }, [clear]);

  useEffect(() => clear, [clear]);

  const compute = useCallback(() => {
    const trigger = triggerRef.current;
    const node = tipRef.current;
    if (!trigger || !node) return;

    const scale = getUiScale();
    const posScale = getUiPosScale();
    const zoom = getUiZoom();

    // Everything below is in the same zoomed space getBoundingClientRect reports in.
    const vw = (window.innerWidth * scale) / zoom;
    const vh = (window.innerHeight * scale) / zoom;

    const rect = trigger.getBoundingClientRect();
    const tip = node.getBoundingClientRect();

    const gap = GAP * scale;
    const edge = EDGE * scale;

    const room = {
      top: rect.top - gap - tip.height >= edge,
      bottom: rect.bottom + gap + tip.height <= vh - edge,
      left: rect.left - gap - tip.width >= edge,
      right: rect.right + gap + tip.width <= vw - edge
    };

    // Flip to the other side when the preferred one would run off screen.
    let side = placement;
    if (!room[side] && room[OPPOSITE[side]]) side = OPPOSITE[side];

    let left;
    let top;

    if (side === 'top' || side === 'bottom') {
      left = rect.left + rect.width / 2 - tip.width / 2;
      top = side === 'top' ? rect.top - gap - tip.height : rect.bottom + gap;
    } else {
      top = rect.top + rect.height / 2 - tip.height / 2;
      left = side === 'left' ? rect.left - gap - tip.width : rect.right + gap;
    }

    // Keep the whole box on screen even after flipping.
    const maxLeft = Math.max(edge, vw - tip.width - edge);
    const maxTop = Math.max(edge, vh - tip.height - edge);
    const finalLeft = Math.min(Math.max(left, edge), maxLeft);
    const finalTop = Math.min(Math.max(top, edge), maxTop);

    // The arrow tracks the trigger, not the clamped box, so a tooltip pushed sideways
    // still points at the thing it belongs to.
    const inset = ARROW_INSET * scale;
    let arrow;

    if (side === 'top' || side === 'bottom') {
      const centre = rect.left + rect.width / 2 - finalLeft;
      const bounded = Math.min(Math.max(centre, inset), Math.max(inset, tip.width - inset));
      arrow = { left: bounded / scale, marginLeft: -ARROW / 2 };
    } else {
      const centre = rect.top + rect.height / 2 - finalTop;
      const bounded = Math.min(Math.max(centre, inset), Math.max(inset, tip.height - inset));
      arrow = { top: bounded / scale, marginTop: -ARROW / 2 };
    }

    if (side === 'top') arrow.bottom = -ARROW / 2;
    if (side === 'bottom') arrow.top = -ARROW / 2;
    if (side === 'left') arrow.right = -ARROW / 2;
    if (side === 'right') arrow.left = -ARROW / 2;

    setPlaced(side);
    setArrowStyle(arrow);
    setStyle({
      position: 'fixed',
      left: finalLeft / posScale,
      top: finalTop / posScale,
      zIndex: 9999
    });
    setReady(true);
  }, [placement]);

  useLayoutEffect(() => {
    if (!open) return undefined;

    compute();

    const onMove = () => compute();
    window.addEventListener('scroll', onMove, true);
    window.addEventListener('resize', onMove);

    return () => {
      window.removeEventListener('scroll', onMove, true);
      window.removeEventListener('resize', onMove);
    };
  }, [open, compute, label]);

  if (!label || disabled) return children;

  return (
    <>
      <span
        ref={triggerRef}
        className={cx('relative inline-flex', wrapClassName)}
        onMouseEnter={show}
        onMouseLeave={hide}
        onFocusCapture={show}
        onBlurCapture={hide}
        onPointerDownCapture={hide}
      >
        {children}
      </span>

      {open
        ? createPortal(
            <span
              ref={tipRef}
              role="tooltip"
              style={style}
              className={cx(
                'pointer-events-none block max-w-[236px] rounded-lg px-2.5 py-1.5',
                'text-xs font-medium leading-snug text-text-hi',
                'border shadow-panel',
                // Deliberately opaque. The old surface was 95% opaque with a
                // backdrop-blur behind it, which bought almost nothing visually and
                // cost a composited layer whose square corners showed through the
                // rounded ones in CEF.
                tone === 'danger' ? 'border-danger/40 bg-[#2a1218]' : 'border-white/10 bg-bg-900',
                'transition-opacity duration-150 ease-swift',
                ready ? 'opacity-100' : 'opacity-0',
                className
              )}
            >
              <span
                style={{ whiteSpace: label.length > 26 ? 'normal' : 'nowrap' }}
                className="block"
              >
                {label}
              </span>

              <span
                aria-hidden="true"
                style={{ ...arrowStyle, height: ARROW, width: ARROW }}
                className={cx(
                  'absolute rotate-45',
                  tone === 'danger' ? 'border-danger/40 bg-[#2a1218]' : 'border-white/10 bg-bg-900',
                  ARROW_EDGES[placed] || ARROW_EDGES.top
                )}
              />
            </span>,
            document.body
          )
        : null}
    </>
  );
}

export default Tooltip;
