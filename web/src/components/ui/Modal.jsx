import { useEffect, useRef } from 'react';
import { cx } from './cx.js';
import { Button } from './Button.jsx';
import { Icon } from './Icon.jsx';

export function Modal({
  open,
  title,
  description,
  icon,
  tone = 'default',
  children,
  confirmLabel = 'Confirm',
  cancelLabel = 'Cancel',
  onConfirm,
  onClose,
  confirmDisabled = false,
  busy = false,
  footer,
  width = 320
}) {
  const cardRef = useRef(null);

  useEffect(() => {
    if (!open) return undefined;

    const onKeyDown = (event) => {
      if (!event) return;

      if (event.key === 'Escape') {
        event.preventDefault();
        event.stopPropagation();
        if (typeof onClose === 'function') onClose();
        return;
      }

      if (event.key === 'Enter' && typeof onConfirm === 'function' && !confirmDisabled && !busy) {
        const target = event.target;
        const tag = target && target.tagName ? String(target.tagName).toLowerCase() : '';
        if (tag === 'textarea') return;
        event.preventDefault();
        event.stopPropagation();
        onConfirm();
      }
    };

    window.addEventListener('keydown', onKeyDown, true);
    return () => window.removeEventListener('keydown', onKeyDown, true);
  }, [open, onClose, onConfirm, confirmDisabled, busy]);

  useEffect(() => {
    if (!open) return;
    const card = cardRef.current;
    if (!card) return;

    const field = card.querySelector('input:not([type="hidden"]), textarea');
    if (field && typeof field.focus === 'function') {
      field.focus();
      if (typeof field.select === 'function') field.select();
      return;
    }
    if (typeof card.focus === 'function') card.focus();
  }, [open]);

  if (!open) return null;

  return (
    <div className="absolute inset-0 z-overlay flex items-center justify-center rounded-xl2 p-4">
      <div
        role="presentation"
        onPointerDown={() => {
          if (!busy && typeof onClose === 'function') onClose();
        }}
        className="absolute inset-0 rounded-xl2 bg-bg-900/70 backdrop-blur-sm animate-fade-in"
      />

      <div
        ref={cardRef}
        role="dialog"
        aria-modal="true"
        aria-label={title}
        tabIndex={-1}
        className={cx(
          'relative w-full rounded-xl2 border p-4 shadow-glass outline-none animate-scale-in',
          'dj-glass',
          tone === 'danger' ? 'border-danger/25' : 'border-white/10'
        )}
        style={{ maxWidth: width }}
      >
        <div className="flex items-start gap-3">
          {icon ? (
            <span
              className={cx(
                'mt-0.5 flex h-8 w-8 shrink-0 items-center justify-center rounded-lg border',
                tone === 'danger'
                  ? 'border-danger/30 bg-danger/[0.15] text-danger'
                  : 'border-accent/30 bg-accent/[0.15] text-accent'
              )}
            >
              <Icon name={icon} size={16} />
            </span>
          ) : null}

          <div className="min-w-0 flex-1">
            <h2 className="text-md font-semibold leading-snug text-text-hi">{title}</h2>
            {description ? (
              <p className="mt-1 text-sm leading-relaxed text-text-mid">{description}</p>
            ) : null}
          </div>

          <Button
            variant="ghost"
            size="sm"
            icon="close"
            iconOnly
            label="Close this dialog"
            onClick={onClose}
            className="-mt-1 -mr-1"
          />
        </div>

        {children ? <div className="mt-3.5">{children}</div> : null}

        {footer !== undefined ? (
          footer
        ) : (
          <div className="mt-4 flex items-center justify-end gap-2">
            <Button variant="ghost" size="md" onClick={onClose} disabled={busy}>
              {cancelLabel}
            </Button>
            <Button
              variant={tone === 'danger' ? 'dangerSolid' : 'primary'}
              size="md"
              onClick={onConfirm}
              disabled={confirmDisabled}
              loading={busy}
            >
              {confirmLabel}
            </Button>
          </div>
        )}
      </div>
    </div>
  );
}

export default Modal;
