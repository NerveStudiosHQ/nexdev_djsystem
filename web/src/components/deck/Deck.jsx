import { useEffect, useState } from 'react';
import { actions, useLivePosition } from '../../lib/store.js';
import { clamp, truncate } from '../../lib/format.js';
import { Icon } from '../ui/Icon.jsx';
import { Tooltip } from '../ui/Tooltip.jsx';
import { cx } from '../ui/cx.js';
import { Platter } from './Platter.jsx';
import { Waveform } from './Waveform.jsx';
import { Knob } from './Knob.jsx';

const HIDDEN_TITLE = 'Hidden while streamer mode is on';

function readEnergy(locationId) {
  if (typeof window === 'undefined') return 0.5;

  const api = window.__NEXDEV_DJSYSTEM_AUDIO__;
  if (!api || typeof api.state !== 'function') return 0.5;

  try {
    const list = api.state();
    if (!Array.isArray(list) || list.length === 0) return 0.5;

    for (let i = 0; i < list.length; i += 1) {
      if (list[i] && list[i].locationId === locationId) {
        const value = Number(list[i].energy);
        return Number.isFinite(value) ? Math.min(1, Math.max(0, value)) : 0.5;
      }
    }
  } catch (err) {}

  return 0.5;
}

function DeckButton({ icon, label, tooltip, onClick, disabled, tone = 'default', size = 'md' }) {
  const dims = size === 'lg' ? 'h-[52px] w-[52px]' : 'h-10 w-10';
  const iconSize = size === 'lg' ? 20 : 15;

  const tones = {
    default: 'border-[#41444b] text-[#c1c2c5] hover:border-[#5c5f66] hover:text-white',
    accent: 'border-accent text-accent-fg',
    danger: 'border-[#4a2a2d] text-ox-danger hover:border-[#6e3a3e]'
  };

  const button = (
    <button
      type="button"
      aria-label={label}
      aria-disabled={disabled ? 'true' : undefined}
      onClick={() => !disabled && onClick && onClick()}
      className={cx(
        'relative flex shrink-0 items-center justify-center rounded-ox border transition-all duration-150',
        dims,
        disabled ? 'cursor-not-allowed opacity-40' : 'active:translate-y-px',
        tone === 'accent' ? tones.accent : tones[tone] || tones.default
      )}
      style={{
        backgroundImage:
          tone === 'accent'
            ? 'linear-gradient(160deg, rgb(var(--ox-accent-rgb)) 0%, rgb(var(--ox-accent-rgb) / 0.82) 100%)'
            : 'linear-gradient(160deg, #2e3036 0%, #1c1d21 100%)',
        boxShadow:
          tone === 'accent'
            ? '0 6px 16px -6px rgb(var(--ox-accent-rgb) / 0.8), inset 0 1px 0 rgba(255,255,255,0.22)'
            : '0 3px 8px -4px rgba(0,0,0,0.9), inset 0 1px 0 rgba(255,255,255,0.06)'
      }}
    >
      <Icon name={icon} size={iconSize} />
    </button>
  );

  return tooltip ? <Tooltip label={tooltip}>{button}</Tooltip> : button;
}

export function Deck({ state, permissions, settings }) {
  const livePosition = useLivePosition();
  const [artStep, setArtStep] = useState(0);
  const [energy, setEnergy] = useState(0);

  const track = state && state.track ? state.track : null;
  const playing = !!state && state.playing === true && state.paused !== true;
  const streamer = settings.streamerMode === true;
  const locationId = state ? state.locationId : '';

  const canControl = !!permissions.canControl;
  const canQueue = !!permissions.canManageQueue;
  const noPermission = 'You do not have permission to do that at this booth';

  const duration = track && track.duration > 0 ? track.duration : 0;
  const elapsed = duration > 0 ? clamp(livePosition, 0, duration) : Math.max(0, livePosition);

  const volume = state ? clamp(state.volume, 0, 1) : 0.5;
  const distance = state ? state.distance : 30;
  const falloff = state && state.falloff ? state.falloff : 'linear';
  const loop = state && state.loop ? state.loop : 'off';
  const shuffle = !!state && state.shuffle === true;

  useEffect(() => {
    if (!playing) {
      setEnergy(0);
      return undefined;
    }
    let frame = 0;
    let last = 0;
    const loopFn = (time) => {
      if (time - last >= 120) {
        last = time;
        setEnergy(readEnergy(locationId));
      }
      frame = requestAnimationFrame(loopFn);
    };
    frame = requestAnimationFrame(loopFn);
    return () => cancelAnimationFrame(frame);
  }, [playing, locationId]);

  const artwork = (() => {
    if (!track) return null;
    if (track.thumbnail && artStep === 0) return track.thumbnail;
    if (track.kind === 'youtube' && track.id) {
      const names = ['mqdefault', 'hqdefault', 'default'];
      const name = names[Math.min(artStep, names.length - 1)];
      return `https://i.ytimg.com/vi/${track.id}/${name}.jpg`;
    }
    return null;
  })();

  const title = track
    ? streamer
      ? HIDDEN_TITLE
      : track.title || 'Untitled track'
    : 'Nothing is playing';

  const loopIcon = loop === 'one' ? 'loop-one' : 'loop';

  return (
    <div
      className="relative flex h-full flex-col gap-3.5 overflow-hidden px-4 py-4"
      style={{
        backgroundImage:
          'radial-gradient(120% 62% at 50% 0%, rgb(var(--ox-accent-rgb) / 0.10) 0%, rgba(0,0,0,0) 62%),' +
          'radial-gradient(90% 55% at 50% 108%, rgba(0,0,0,0.55) 0%, rgba(0,0,0,0) 70%),' +
          'linear-gradient(180deg, #232429 0%, #1a1b1e 26%, #151619 100%),' +
          'repeating-linear-gradient(90deg, rgba(255,255,255,0.014) 0px, rgba(255,255,255,0) 2px, rgba(255,255,255,0) 4px)'
      }}
    >
      <span
        aria-hidden="true"
        className="pointer-events-none absolute inset-x-0 top-0 h-px"
        style={{ background: 'linear-gradient(90deg, transparent, rgba(255,255,255,0.18), transparent)' }}
      />

      <span
        aria-hidden="true"
        className="pointer-events-none absolute inset-0"
        style={{
          backgroundImage:
            'radial-gradient(140% 90% at 50% 42%, rgba(0,0,0,0) 52%, rgba(0,0,0,0.35) 100%)'
        }}
      />

      <div className="flex justify-center pt-1">
        <Platter
          size={196}
          artwork={artwork}
          playing={playing}
          streamer={streamer}
          energy={energy}
          onArtError={() => setArtStep((s) => s + 1)}
        />
      </div>

      <div className="min-w-0 text-center">
        <p
          className={cx(
            'truncate text-[15px] font-semibold leading-snug',
            track ? 'text-[#e4e5e8]' : 'text-[#909296]',
            streamer && track && 'dj-redact'
          )}
          title={track && !streamer ? track.title : undefined}
        >
          {truncate(title, 46)}
        </p>

        <div className="mt-1 flex items-center justify-center gap-2 text-[12px] text-[#909296]">
          {track ? (
            <>
              <span
                className={cx(
                  'flex items-center gap-1 rounded-ox-sm border px-1.5 py-0.5 text-[11px] font-medium',
                  track.kind === 'direct'
                    ? 'border-[#373a40] bg-[#25262b] text-[#c1c2c5]'
                    : 'border-[#4a2a2d] bg-[#2b1d1f] text-ox-danger'
                )}
              >
                <Icon name={track.kind === 'direct' ? 'link' : 'youtube'} size={10} />
                {track.kind === 'direct' ? 'Direct link' : 'YouTube'}
              </span>
              {track.addedBy ? (
                <span className={cx('truncate', streamer && 'dj-redact')}>{truncate(track.addedBy, 20)}</span>
              ) : null}
            </>
          ) : (
            <span>Queue a link to start the night</span>
          )}
        </div>
      </div>

      <Waveform
        uid={track ? track.uid : ''}
        position={elapsed}
        duration={duration}
        playing={playing}
        disabled={!canControl || !track}
        onSeek={(seconds) => actions.control('seek', seconds)}
      />

      <div className="flex items-center justify-center gap-2">
        <DeckButton
          icon="shuffle"
          label="Shuffle"
          tooltip={canQueue ? (shuffle ? 'Shuffle is on' : 'Shuffle the queue') : noPermission}
          disabled={!canQueue}
          tone={shuffle ? 'accent' : 'default'}
          onClick={() => actions.control('shuffle', !shuffle)}
        />
        <DeckButton
          icon="prev"
          label="Previous"
          tooltip={canControl ? 'Previous track' : noPermission}
          disabled={!canControl}
          onClick={() => actions.control('prev')}
        />
        <DeckButton
          icon="skip-back"
          label="Back 10 seconds"
          tooltip={canControl ? 'Back 10 seconds' : noPermission}
          disabled={!canControl || !track}
          onClick={() => actions.control('skipback', 10)}
        />

        <DeckButton
          icon={playing ? 'pause' : 'play'}
          label={playing ? 'Pause' : 'Play'}
          tooltip={canControl ? (playing ? 'Pause' : 'Play') : noPermission}
          disabled={!canControl}
          tone="accent"
          size="lg"
          onClick={() => actions.control(playing ? 'pause' : 'resume')}
        />

        <DeckButton
          icon="skip-forward"
          label="Forward 10 seconds"
          tooltip={canControl ? 'Forward 10 seconds' : noPermission}
          disabled={!canControl || !track}
          onClick={() => actions.control('skipfwd', 10)}
        />
        <DeckButton
          icon="next"
          label="Next"
          tooltip={canControl ? 'Next track' : noPermission}
          disabled={!canControl}
          onClick={() => actions.control('next')}
        />
        <DeckButton
          icon={loopIcon}
          label="Loop"
          tooltip={
            canControl
              ? loop === 'off'
                ? 'Loop is off'
                : loop === 'one'
                  ? 'Repeating this track'
                  : 'Repeating the queue'
              : noPermission
          }
          disabled={!canControl}
          tone={loop === 'off' ? 'default' : 'accent'}
          onClick={() =>
            actions.control('loop', loop === 'off' ? 'all' : loop === 'all' ? 'one' : 'off')
          }
        />
      </div>

      <div
        className="mt-auto rounded-ox border border-[#2c2e33] px-4 py-3"
        style={{
          backgroundImage: 'linear-gradient(180deg, #1c1d21 0%, #141517 100%)',
          boxShadow: 'inset 0 1px 0 rgba(255,255,255,0.05)'
        }}
      >
        <div className="flex items-start justify-around">
          <Knob
            label="Volume"
            value={volume}
            min={0}
            max={1}
            step={0.01}
            disabled={!canControl}
            reason={noPermission}
            format={(v) => `${Math.round(v * 100)}%`}
            onChange={(v) => actions.control('volume', v)}
            onCommit={(v) => actions.control('volume', v)}
          />

          <Knob
            label="Range"
            value={distance}
            min={2}
            max={120}
            step={1}
            disabled={!canControl}
            reason={noPermission}
            format={(v) => `${Math.round(v)} m`}
            onChange={(v) => actions.control('distance', Math.round(v))}
            onCommit={(v) => actions.control('distance', Math.round(v))}
          />

          <div className="flex flex-col items-center gap-1.5 pt-1">
            <div className="flex flex-col gap-1">
              {['linear', 'quadratic', 'exponential'].map((mode) => (
                <button
                  key={mode}
                  type="button"
                  aria-label={`${mode} falloff`}
                  disabled={!canControl}
                  onClick={() => actions.control('falloff', mode)}
                  className={cx(
                    'h-[26px] w-[92px] rounded-ox-sm border text-[11px] font-semibold capitalize transition-colors',
                    falloff === mode
                      ? 'border-accent bg-accent text-accent-fg'
                      : 'border-[#373a40] bg-[#25262b] text-[#909296] hover:text-[#c1c2c5]',
                    !canControl && 'cursor-not-allowed opacity-45'
                  )}
                >
                  {mode}
                </button>
              ))}
            </div>
            <div className="text-[11px] text-[#909296]">Falloff</div>
          </div>
        </div>
      </div>
    </div>
  );
}

export default Deck;
