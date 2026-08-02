import MuiTooltip from '@mui/material/Tooltip';

// MUI Tooltip behind the original API. The theme pins MuiPopper's container to
// #root, so the tooltip stays inside the UI scale instead of escaping to body.
export function Tooltip({
  label,
  placement = 'top',
  delay = 140,
  disabled = false,
  className = '',
  wrapClassName = '',
  tone = 'default',
  children,
}) {
  if (disabled || !label) return children;

  return (
    <MuiTooltip
      title={label}
      placement={placement}
      enterDelay={delay}
      enterNextDelay={delay}
      classes={className ? { tooltip: className } : undefined}
      slotProps={
        tone === 'danger'
          ? {
              tooltip: { sx: { borderColor: '#5c2b2f', color: '#ffa8a8' } },
              arrow: { sx: { '&::before': { borderColor: '#5c2b2f' } } },
            }
          : undefined
      }
    >
      {/* Never wrap in `display: contents` — it generates no layout box, so the
          popper measures a zero-sized anchor and lands in the top-left corner.
          MUI forwards its ref to the child, so pass it straight through. */}
      {wrapClassName ? (
        <span className={`inline-flex ${wrapClassName}`}>{children}</span>
      ) : (
        children
      )}
    </MuiTooltip>
  );
}

export default Tooltip;
