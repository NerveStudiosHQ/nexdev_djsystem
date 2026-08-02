import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { AnimatePresence, motion } from 'framer-motion';
import { FiChevronDown, FiCheck, FiX } from 'react-icons/fi';
import { spring, fadeUp, useCountUp } from '../../lib/motion.js';
import { useEscapeClose } from '../../lib/escape.js';
import { useModalLayer } from '../../lib/layers.js';
import { getUiScale, getUiPosScale, getUiZoom } from '../../lib/scale.js';

export function Modal({ open, onClose, children, zIndex = 50, width = 540, closeOnBackdrop = true }) {
  useEscapeClose(open, () => onClose && onClose());
  const { isTop } = useModalLayer(open);

  return createPortal(
    <AnimatePresence>
      {open && (
        <motion.div
          initial={{ opacity: 0 }}
          animate={{ opacity: isTop ? 1 : 0 }}
          exit={{ opacity: 0 }}
          transition={{ duration: 0.2, ease: 'easeOut' }}
          className="fixed inset-0 flex items-center justify-center bg-black/75"
          style={{ zIndex, pointerEvents: isTop ? 'auto' : 'none' }}
          onMouseDown={(e) => closeOnBackdrop && e.target === e.currentTarget && onClose && onClose()}
        >
          <motion.div
            initial={{ opacity: 0, scale: 0.95, y: 10 }}
            animate={{ opacity: 1, scale: 1, y: 0 }}
            exit={{ opacity: 0, scale: 0.97, y: 6 }}
            transition={{ duration: 0.22, ease: [0.16, 1, 0.3, 1] }}
            className="ox-panel flex max-h-[calc(90vh/var(--ui-scale))] flex-col overflow-visible"
            style={{ width }}
          >
            {children}
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>,
    document.body
  );
}

export function ModalHeader({ icon: Icon, title, subtitle, right }) {
  return (
    // Same chrome band as the elevator admin form: gradient accent tile,
    // title over a caption, hairline underneath.
    <div className="flex h-[72px] shrink-0 items-center justify-between gap-4 rounded-t-[10px] border-b border-[#2c2e33] bg-[#141517] px-5">
      <div className="flex min-w-0 items-center gap-3.5">
        {Icon && (
          <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-ox border border-ox-border-light bg-ox-card text-accent">
            <Icon className="h-5 w-5" />
          </div>
        )}
        <div className="min-w-0">
          <h3 className="truncate text-lg leading-tight text-text-hi">{title}</h3>
          {subtitle && <p className="mt-0.5 truncate text-sm text-text-lo">{subtitle}</p>}
        </div>
      </div>
      {right}
    </div>
  );
}

export function ModalBody({ className = '', children }) {
  return <div className={`dj-scroll min-h-0 flex-1 px-5 py-4 ${className}`}>{children}</div>;
}

export function ModalFooter({ children }) {
  return (
    <div className="flex shrink-0 items-center justify-end gap-2.5 rounded-b-[10px] border-t border-[#2c2e33] bg-[#141517] px-5 py-3.5">
      {children}
    </div>
  );
}

export function Card({ className = '', children }) {
  return (
    <div className={`ox-card px-4 ${className}`}>
      <div className="divide-y divide-[#2c2e33]">{children}</div>
    </div>
  );
}

export function Row({ label, hint, children, className = '' }) {
  return (
    <div className={`flex min-h-[62px] items-center justify-between gap-5 py-3 ${className}`}>
      <div className="flex min-w-0 flex-[1_1_58%] flex-col">
        <span className="text-md leading-snug text-text-mid">{label}</span>
        {hint ? <span className="mt-1 text-sm leading-snug text-text-mid">{hint}</span> : null}
      </div>
      <div className="flex flex-shrink-0 items-center justify-end gap-2">{children}</div>
    </div>
  );
}

export function SectionHeader({ children, right }) {
  return (
    <div className="mb-2 flex min-h-[24px] items-center justify-between px-1">
      <span className="text-md text-text-lo">{children}</span>
      {right}
    </div>
  );
}

export function SectionTitle({ children }) {
  return (
    <div className="mb-3 flex items-center gap-2 text-[15px] font-semibold text-zinc-300">
      <span className="h-3.5 w-1 rounded-full bg-[#5c5f66]" />
      {children}
    </div>
  );
}

export function Button({ variant = 'ghost', className = '', icon: Icon, children, ...props }) {
  const variants = {
    primary: 'ox-btn-primary',
    ghost: 'ox-btn',
    danger: 'ox-btn-danger',
    plain: 'ox-btn-ghost'
  };
  const disabled = props.disabled;

  return (
    <motion.button
      type="button"
      whileTap={disabled ? undefined : { scale: 0.95 }}
      transition={spring}
      className={`${variants[variant] || variants.ghost} ${className}`}
      {...props}
    >
      {Icon && <Icon className="h-4 w-4" />}
      {children}
    </motion.button>
  );
}

export function IconButton({ icon: Icon, label, className = '', tone = 'default', ...props }) {
  const tones = {
    default:
      'border-[#373a40] bg-[#25262b] text-zinc-300 hover:border-[#5c5f66] hover:bg-[#2c2e33] hover:text-white',
    danger: 'border-[#4a2a2d] bg-[#2b1d1f] text-ox-danger hover:border-[#6e3a3e] hover:bg-[#3a2528]'
  };

  return (
    <motion.button
      type="button"
      aria-label={label}
      title={label}
      whileTap={props.disabled ? undefined : { scale: 0.9 }}
      transition={spring}
      className={`flex h-[42px] w-[42px] shrink-0 items-center justify-center rounded-ox border transition-colors
        disabled:pointer-events-none disabled:opacity-50 ${tones[tone] || tones.default} ${className}`}
      {...props}
    >
      <Icon className="h-[19px] w-[19px]" />
    </motion.button>
  );
}

export function Input({ label, hint, className = '', ...props }) {
  return (
    <div>
      {label && <label className="ox-label">{label}</label>}
      <input className={`ox-input ${className}`} {...props} />
      {hint && <p className="mt-1.5 text-sm text-text-lo">{hint}</p>}
    </div>
  );
}

export function Toggle({ value, onChange, disabled = false }) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={value}
      disabled={disabled}
      onClick={() => !disabled && onChange && onChange(!value)}
      className={`relative inline-flex h-[26px] w-[46px] shrink-0 items-center rounded-full transition-colors duration-200
        disabled:cursor-not-allowed disabled:opacity-50 ${
          value ? 'bg-white' : 'border border-[#373a40] bg-[#25262b] hover:bg-[#2c2e33]'
        }`}
    >
      <motion.span
        initial={false}
        animate={{ x: value ? 22 : 2 }}
        transition={{ type: 'spring', stiffness: 600, damping: 32 }}
        className={`absolute flex h-[20px] w-[20px] items-center justify-center rounded-full shadow-[0_1px_3px_rgba(0,0,0,0.4)] ${
          value ? 'bg-accent-fg' : 'bg-zinc-400'
        }`}
        style={{ top: 2, left: 0 }}
      />
    </button>
  );
}

export function Segmented({ value, options, onChange, disabled = false, className = '' }) {
  const list = Array.isArray(options) ? options : [];
  if (list.length === 0) return null;

  const idx = Math.max(0, list.findIndex((o) => o.value === value));

  return (
    <div
      className={`relative flex h-11 rounded-ox border border-[#2c2e33] bg-[#1a1b1e] p-1 ${
        disabled ? 'pointer-events-none opacity-50' : ''
      } ${className}`}
    >
      <span
        className="absolute bottom-1 left-1 top-1 rounded-[6px] bg-[#373a40] shadow-[0_1px_3px_rgba(0,0,0,0.35)] transition-transform duration-200 ease-out"
        style={{ width: `calc((100% - 8px) / ${list.length})`, transform: `translateX(${idx * 100}%)` }}
      />
      {list.map((opt) => {
        const active = opt.value === value;
        const Icon = opt.icon;
        return (
          <button
            key={opt.value}
            type="button"
            onClick={() => onChange && onChange(opt.value)}
            className={`relative z-10 flex flex-1 items-center justify-center gap-1.5 rounded-[6px] text-[13px] font-semibold transition-colors ${
              active ? 'text-white' : 'text-[#909296] hover:text-[#c1c2c5]'
            }`}
          >
            {Icon && <Icon className="h-3.5 w-3.5" />}
            <span className="whitespace-nowrap">{opt.label}</span>
          </button>
        );
      })}
    </div>
  );
}

export function Dropdown({ value, options, onChange, placeholder, disabled = false, fullWidth = true }) {
  const [open, setOpen] = useState(false);
  const [menuStyle, setMenuStyle] = useState({});
  const [openUpward, setOpenUpward] = useState(false);
  const triggerRef = useRef(null);
  const menuRef = useRef(null);
  const list = Array.isArray(options) ? options : [];
  const selected = list.find((o) => o.value === value) || null;

  useEscapeClose(open, () => setOpen(false));

  const computePosition = () => {
    if (!triggerRef.current) return;
    const scale = getUiScale();
    const posScale = getUiPosScale();
    const vwRect = (window.innerWidth * scale) / getUiZoom();
    const vhRect = (window.innerHeight * scale) / getUiZoom();
    const rect = triggerRef.current.getBoundingClientRect();
    const gap = 6 * scale;
    const maxMenuHeight = 256 * scale;
    const spaceBelow = vhRect - rect.bottom - gap;
    const spaceAbove = rect.top - gap;
    const upward = spaceBelow < 160 * scale && spaceAbove > spaceBelow;
    setOpenUpward(upward);

    const style = {
      position: 'fixed',
      left: Math.max(8 * scale, rect.left) / posScale,
      minWidth: rect.width / scale,
      width: 'max-content',
      maxWidth: (vwRect - Math.max(8 * scale, rect.left) - 8 * scale) / scale,
      zIndex: 9999
    };
    if (upward) {
      style.bottom = (vhRect - rect.top + gap) / posScale;
      style.maxHeight = Math.min(maxMenuHeight, spaceAbove) / scale;
    } else {
      style.top = (rect.bottom + gap) / posScale;
      style.maxHeight = Math.min(maxMenuHeight, spaceBelow) / scale;
    }
    setMenuStyle(style);
  };

  useLayoutEffect(() => {
    if (!open) return undefined;
    computePosition();
    const onScrollOrResize = () => computePosition();
    window.addEventListener('scroll', onScrollOrResize, true);
    window.addEventListener('resize', onScrollOrResize);
    return () => {
      window.removeEventListener('scroll', onScrollOrResize, true);
      window.removeEventListener('resize', onScrollOrResize);
    };
  }, [open]);

  useEffect(() => {
    if (!open) return undefined;
    function onClickOutside(e) {
      if (
        triggerRef.current &&
        !triggerRef.current.contains(e.target) &&
        menuRef.current &&
        !menuRef.current.contains(e.target)
      ) {
        setOpen(false);
      }
    }
    document.addEventListener('mousedown', onClickOutside);
    return () => document.removeEventListener('mousedown', onClickOutside);
  }, [open]);

  return (
    <div className={`relative ${fullWidth ? 'w-full' : ''}`}>
      <button
        ref={triggerRef}
        type="button"
        disabled={disabled}
        onClick={() => setOpen((s) => !s)}
        className="ox-input flex cursor-pointer items-center justify-between"
      >
        <span className="flex items-center gap-2 truncate text-white">
          {selected && selected.icon && <selected.icon className="h-4 w-4" />}
          <span className={selected ? '' : 'text-zinc-500'}>
            {(selected && selected.label) || placeholder || 'Select'}
          </span>
        </span>
        <FiChevronDown
          className={`h-4 w-4 text-zinc-400 transition-transform ${open ? 'rotate-180' : ''}`}
        />
      </button>

      {createPortal(
        <AnimatePresence>
          {open && (
            <motion.div
              ref={menuRef}
              initial={{ opacity: 0, y: openUpward ? 4 : -4, scale: 0.98 }}
              animate={{ opacity: 1, y: 0, scale: 1 }}
              exit={{ opacity: 0, y: openUpward ? 4 : -4, scale: 0.98 }}
              transition={{ duration: 0.15, ease: [0.16, 1, 0.3, 1] }}
              style={menuStyle}
              className="overflow-y-auto rounded-ox border border-[#373a40] bg-[#25262b] shadow-modal"
            >
              {list.map((opt) => (
                <button
                  type="button"
                  key={opt.value}
                  onClick={() => {
                    if (onChange) onChange(opt.value);
                    setOpen(false);
                  }}
                  className={`flex w-full items-center gap-2 px-3.5 py-2.5 text-left text-[15px] font-medium transition-colors ${
                    opt.value === value
                      ? 'bg-[#2c2e33] text-white'
                      : 'text-zinc-300 hover:bg-[#2c2e33] hover:text-white'
                  }`}
                >
                  {opt.value === value ? (
                    <FiCheck className="h-4 w-4 shrink-0" />
                  ) : (
                    <span className="w-4 shrink-0" />
                  )}
                  {opt.icon && <opt.icon className="h-4 w-4 shrink-0" />}
                  <span className="whitespace-nowrap">{opt.label}</span>
                </button>
              ))}
            </motion.div>
          )}
        </AnimatePresence>,
        document.body
      )}
    </div>
  );
}

export function Slider({
  label,
  icon: Icon,
  value,
  min = 0,
  max = 1,
  step = 0.01,
  format,
  disabled = false,
  onChange,
  onCommit
}) {
  const shown = typeof format === 'function' ? format(value) : String(value);

  return (
    <div className={disabled ? 'opacity-50' : ''}>
      <div className="mb-1.5 flex items-center justify-between gap-3">
        <span className="flex items-center gap-1.5 text-[13px] font-medium text-[#c1c2c5]">
          {Icon && <Icon className="h-3.5 w-3.5 text-[#909296]" />}
          {label}
        </span>
        <span className="text-[13px] font-semibold tabular-nums text-white">{shown}</span>
      </div>
      <input
        type="range"
        min={min}
        max={max}
        step={step}
        value={value}
        disabled={disabled}
        onChange={(e) => onChange && onChange(Number(e.target.value))}
        onMouseUp={(e) => onCommit && onCommit(Number(e.target.value))}
        onTouchEnd={(e) => onCommit && onCommit(Number(e.target.value))}
        onKeyUp={(e) => onCommit && onCommit(Number(e.target.value))}
      />
    </div>
  );
}

export function Tag({ children, onRemove }) {
  return (
    <span className="inline-flex items-center gap-1.5 rounded-ox-sm border border-[#373a40] bg-[#2c2e33] px-2.5 py-1 text-[13px] font-semibold text-white">
      {children}
      {onRemove && (
        <button type="button" onClick={onRemove} className="text-zinc-400 hover:text-white">
          <FiX className="h-3.5 w-3.5" />
        </button>
      )}
    </span>
  );
}

export function StatCard({ icon: Icon, title, value, hint }) {
  const shown = useCountUp(value);
  return (
    <motion.div variants={fadeUp} transition={spring} className="ox-card ox-card-hover relative overflow-hidden px-3.5">
      <div className="divide-y divide-[#2c2e33]">
        <div className="flex items-center justify-between py-2.5">
          <h3 className="text-md text-text-mid">{title}</h3>
          {Icon && (
            <div className="flex h-7 w-7 items-center justify-center rounded-ox border border-ox-border-light bg-ox-surface text-accent">
              <Icon className="h-3.5 w-3.5" />
            </div>
          )}
        </div>
        <div className="py-3">
          <div className="text-2xl leading-none tabular-nums text-text-hi">{shown}</div>
          {hint && <div className="mt-1.5 text-sm text-text-lo">{hint}</div>}
        </div>
      </div>
    </motion.div>
  );
}

export function EmptyState({ icon: Icon, title, hint, action }) {
  return (
    <div className="flex flex-col items-center justify-center px-6 py-12 text-center">
      {Icon && (
        <div className="mb-3 flex h-14 w-14 items-center justify-center rounded-ox-lg border border-[#373a40] bg-[#25262b]">
          <Icon className="h-6 w-6 text-[#5c5f66]" />
        </div>
      )}
      <p className="text-[15px] font-semibold text-[#c1c2c5]">{title}</p>
      {hint && <p className="mt-1 max-w-[320px] text-[13px] leading-relaxed text-[#909296]">{hint}</p>}
      {action && <div className="mt-4">{action}</div>}
    </div>
  );
}
