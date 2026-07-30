import { actions } from '../lib/store.js';
import { Icon } from './ui/Icon.jsx';
import { cx } from './ui/cx.js';

const TONES = {
  success: {
    icon: 'success',
    ring: 'border-ok/30',
    glow: 'rgba(61, 220, 151, 0.22)',
    text: 'text-ok'
  },
  error: {
    icon: 'error',
    ring: 'border-danger/[0.35]',
    glow: 'rgba(255, 92, 108, 0.22)',
    text: 'text-danger'
  },
  warning: {
    icon: 'warning',
    ring: 'border-warn/[0.35]',
    glow: 'rgba(255, 180, 84, 0.22)',
    text: 'text-warn'
  },
  info: {
    icon: 'info',
    ring: 'border-white/[0.12]',
    glow: 'rgba(255, 255, 255, 0.12)',
    text: 'text-text-mid'
  }
};

export function Toasts({ toasts }) {
  const list = Array.isArray(toasts) ? toasts : [];
  if (list.length === 0) return null;

  return (
    <div
      className="fixed right-5 top-5 z-toast flex w-[300px] flex-col gap-2"
      style={{ pointerEvents: 'none' }}
      role="status"
      aria-live="polite"
    >
      {list.map((toast) => {
        const tone = TONES[toast.type] || TONES.info;

        return (
          <div
            key={toast.id}
            style={{ pointerEvents: 'auto', boxShadow: `0 18px 40px -20px ${tone.glow}` }}
            className={cx(
              'dj-glass flex items-start gap-2.5 rounded-xl border p-2.5 animate-slide-in-right',
              tone.ring
            )}
          >
            <span className={cx('mt-px shrink-0', tone.text)}>
              <Icon name={tone.icon} size={15} />
            </span>

            <p className="min-w-0 flex-1 text-xs leading-relaxed text-text-hi">{toast.message}</p>

            <button
              type="button"
              aria-label="Dismiss this message"
              onClick={() => actions.dismissToast(toast.id)}
              className="-mr-0.5 -mt-0.5 shrink-0 rounded p-0.5 text-text-lo transition-colors duration-150 hover:text-text-hi"
            >
              <Icon name="close" size={13} />
            </button>
          </div>
        );
      })}
    </div>
  );
}

export default Toasts;
