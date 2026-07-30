import { actions } from '../lib/store.js';
import { truncate } from '../lib/format.js';
import { usePanelDrag } from './Panel.jsx';
import { Button } from './ui/Button.jsx';
import { Icon } from './ui/Icon.jsx';
import { Tooltip } from './ui/Tooltip.jsx';
import { cx } from './ui/cx.js';

function statusOf(state) {
  if (!state || !state.track) {
    return { label: 'Idle', tone: 'idle' };
  }
  if (state.playing && !state.paused) {
    return { label: 'On air', tone: 'live' };
  }
  if (state.paused) {
    return { label: 'Paused', tone: 'paused' };
  }
  return { label: 'Ready', tone: 'idle' };
}

export function Header({ state, permissions, settings }) {
  const drag = usePanelDrag();
  const status = statusOf(state);
  const streamer = settings.streamerMode === true;

  const label = state && state.label ? state.label : 'DJ console';
  const djName = state && state.dj && state.dj.name ? state.dj.name : '';
  const listeners = state ? state.listeners : 0;

  return (
    <header
      {...drag.handleProps}
      className="relative flex shrink-0 select-none items-center gap-2.5 px-3.5 pt-3.5 pb-3"
    >
      <span
        className={cx(
          'relative flex h-9 w-9 shrink-0 items-center justify-center rounded-xl border',
          status.tone === 'live'
            ? 'border-accent/40 bg-accent/[0.15] text-accent'
            : 'border-white/10 bg-white/[0.05] text-text-mid'
        )}
      >
        <Icon name="disc" size={17} className={status.tone === 'live' ? 'animate-spin-slow' : ''} />
        {status.tone === 'live' ? (
          <span className="absolute -inset-0.5 rounded-xl border border-accent/30 animate-pulse-soft" />
        ) : null}
      </span>

      <div className="min-w-0 flex-1">
        <div className="flex items-center gap-2">
          <h1 className="min-w-0 truncate text-md font-semibold leading-tight text-text-hi">
            {truncate(label, 34)}
          </h1>

          <span
            className={cx(
              'flex shrink-0 items-center gap-1 rounded-full border px-1.5 py-0.5 text-2xs font-medium',
              status.tone === 'live'
                ? 'border-ok/30 bg-ok/10 text-ok'
                : status.tone === 'paused'
                  ? 'border-warn/30 bg-warn/10 text-warn'
                  : 'border-white/10 bg-white/[0.05] text-text-lo'
            )}
          >
            <span
              className={cx(
                'block h-1.5 w-1.5 rounded-full',
                status.tone === 'live'
                  ? 'bg-ok animate-pulse-soft'
                  : status.tone === 'paused'
                    ? 'bg-warn'
                    : 'bg-text-lo'
              )}
            />
            {status.label}
          </span>
        </div>

        <div className="mt-0.5 flex items-center gap-2 text-xs text-text-lo">
          {djName ? (
            <span className="flex min-w-0 items-center gap-1">
              <Icon name="headphones" size={12} className="shrink-0" />
              <span className={cx('truncate', streamer && 'dj-redact')}>{truncate(djName, 24)}</span>
            </span>
          ) : (
            <span className="flex items-center gap-1">
              <Icon name="microphone" size={12} />
              No dj on the decks
            </span>
          )}

          {permissions.isAdmin ? (
            <Tooltip label="You have admin rights at this booth">
              <span className="flex items-center gap-1 rounded-full border border-accent/25 bg-accent/10 px-1.5 text-2xs font-medium text-accent">
                <Icon name="shield" size={10} />
                Admin
              </span>
            </Tooltip>
          ) : null}
        </div>
      </div>

      <div className="flex shrink-0 items-center gap-1">
        <Tooltip label={`${listeners} ${listeners === 1 ? 'person is' : 'people are'} listening nearby`}>
          <span className="flex h-7 items-center gap-1.5 rounded-full border border-white/10 bg-white/[0.05] px-2 text-xs font-medium text-text-mid">
            <Icon name="users" size={12} />
            <span className="tabular-nums">{listeners}</span>
          </span>
        </Tooltip>

        <Button
          variant="ghost"
          size="sm"
          iconOnly
          icon={streamer ? 'eye-off' : 'eye'}
          active={streamer}
          label="Streamer mode"
          tooltip={
            streamer
              ? 'Streamer mode is on — names and links are blurred until you hover them'
              : 'Streamer mode — blur names and links so they do not end up on stream'
          }
          onClick={() => actions.setSettings({ streamerMode: !streamer })}
        />

        <Button
          variant="ghost"
          size="sm"
          iconOnly
          icon="close"
          label="Close the console"
          tooltip="Close (Escape)"
          className="hover:border-danger/30 hover:bg-danger/[0.15] hover:text-danger"
          onClick={() => actions.close()}
        />
      </div>

      <span
        aria-hidden="true"
        className={cx(
          'pointer-events-none absolute left-1/2 top-1 -translate-x-1/2 text-text-lo transition-opacity duration-200',
          drag.dragging ? 'opacity-70' : 'opacity-0'
        )}
      >
        <Icon name="grip" size={12} />
      </span>
    </header>
  );
}

export default Header;
