import Dialog from '@mui/material/Dialog';
import DialogActions from '@mui/material/DialogActions';
import DialogContent from '@mui/material/DialogContent';
import DialogTitle from '@mui/material/DialogTitle';
import { Button } from './Button.jsx';
import { Icon } from './Icon.jsx';

const TONES = {
  default: 'rgb(var(--ox-accent-rgb, 124 92 255))',
  danger: '#f87171',
  warning: '#fbbf24',
};

// MUI Dialog behind the original API. Escape and Enter keep working: Escape via
// Dialog's own onClose, Enter through the form-less keydown handler below.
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
  width = 320,
}) {
  const accent = TONES[tone] || TONES.default;

  const handleKeyDown = (event) => {
    if (event.key !== 'Enter') return;
    if (typeof onConfirm !== 'function' || confirmDisabled || busy) return;
    event.preventDefault();
    onConfirm();
  };

  return (
    <Dialog
      open={!!open}
      onClose={() => { if (typeof onClose === 'function') onClose(); }}
      onKeyDown={handleKeyDown}
      slotProps={{ paper: { sx: { width, maxWidth: '92vw' } } }}
    >
      {(title || icon) && (
        <DialogTitle sx={{ display: 'flex', alignItems: 'center', gap: 1.25, pb: description ? 0.5 : 1 }}>
          {icon ? (
            <span
              className="flex h-7 w-7 shrink-0 items-center justify-center rounded-ox"
              style={{ background: `${accent}22`, color: accent }}
            >
              <Icon name={icon} size={15} />
            </span>
          ) : null}
          <span className="min-w-0 truncate">{title}</span>
        </DialogTitle>
      )}

      <DialogContent sx={{ pt: title ? 0 : 2.5 }}>
        {description ? <p className="text-sm leading-relaxed text-text-mid">{description}</p> : null}
        {children ? <div className={description ? 'mt-3' : ''}>{children}</div> : null}
      </DialogContent>

      {footer !== undefined ? (
        footer ? <DialogActions sx={{ px: 3, pb: 2 }}>{footer}</DialogActions> : null
      ) : (
        <DialogActions sx={{ px: 3, pb: 2, gap: 1 }}>
          {typeof onClose === 'function' ? (
            <Button variant="ghost" size="md" onClick={onClose} disabled={busy} label={cancelLabel} />
          ) : null}
          {typeof onConfirm === 'function' ? (
            <Button
              variant={tone === 'danger' ? 'dangerSolid' : 'primary'}
              size="md"
              onClick={onConfirm}
              disabled={confirmDisabled}
              loading={busy}
              label={confirmLabel}
            />
          ) : null}
        </DialogActions>
      )}
    </Dialog>
  );
}

export default Modal;
