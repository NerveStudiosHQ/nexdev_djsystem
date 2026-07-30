import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { actions } from '../lib/store.js';
import { Icon, hasIcon } from './ui/Icon.jsx';
import { Tooltip } from './ui/Tooltip.jsx';
import { cx } from './ui/cx.js';

const NO_PERMISSION = 'You do not have permission to use the soundboard at this booth';

const PAD_COOLDOWN_MS = 1500;

const ICON_ALIASES = {
  horn: 'megaphone',
  airhorn: 'megaphone',
  drop: 'down',
  riser: 'up',
  scratch: 'disc',
  applause: 'hands',
  laser: 'lasers',
  kick: 'beat',
  snare: 'waveform',
  vinyl: 'disc',
  bell: 'siren',
  clap: 'hands',
  sweep: 'waveform',
  fx: 'sparkles',

  HiSpeakerWave: 'volume-high',
  HiSpeakerXMark: 'volume-mute',
  HiMegaphone: 'megaphone',
  HiHandRaised: 'hands',
  HiHandThumbUp: 'hands',
  HiUserGroup: 'crowd',
  HiSparkles: 'sparkles',
  HiArrowTrendingUp: 'up',
  HiArrowTrendingDown: 'down',
  HiBolt: 'lasers',
  HiArrowUturnLeft: 'rewind',
  HiStop: 'stop',
  HiBackward: 'skip-back',
  HiBellAlert: 'siren',
  HiSignal: 'signal',
  HiArrowPath: 'reset',
  HiBeaker: 'beaker',
  HiMicrophone: 'microphone'
};

function padIcon(entry) {
  const name = typeof entry.icon === 'string' ? entry.icon : '';
  if (hasIcon(name)) return name;
  if (Object.prototype.hasOwnProperty.call(ICON_ALIASES, name)) return ICON_ALIASES[name];
  return 'waveform';
}

const RING_RADIUS = 14;
const RING_LENGTH = 2 * Math.PI * RING_RADIUS;

function CooldownRing({ ms }) {
  const [running, setRunning] = useState(false);

  useEffect(() => {
    const frame = requestAnimationFrame(() => setRunning(true));
    return () => cancelAnimationFrame(frame);
  }, []);

  return (
    <svg
      viewBox="0 0 32 32"
      aria-hidden="true"
      className="pointer-events-none absolute inset-0 h-full w-full -rotate-90"
    >
      <circle
        cx="16"
        cy="16"
        r={RING_RADIUS}
        fill="none"
        stroke="rgb(var(--accent-rgb) / 0.9)"
        strokeWidth="2"
        strokeLinecap="round"
        style={{
          strokeDasharray: RING_LENGTH,
          strokeDashoffset: running ? RING_LENGTH : 0,
          transition: `stroke-dashoffset ${ms}ms linear`
        }}
      />
    </svg>
  );
}

function Ripple({ x, y }) {
  const [open, setOpen] = useState(false);

  useEffect(() => {
    const frame = requestAnimationFrame(() => setOpen(true));
    return () => cancelAnimationFrame(frame);
  }, []);

  return (
    <span
      aria-hidden="true"
      className="pointer-events-none absolute rounded-full bg-white/25"
      style={{
        left: x,
        top: y,
        width: 12,
        height: 12,
        marginLeft: -6,
        marginTop: -6,
        opacity: open ? 0 : 0.8,
        transform: `scale(${open ? 16 : 0.2})`,
        transition: 'transform 520ms cubic-bezier(0.2, 0.9, 0.3, 1), opacity 520ms ease-out'
      }}
    />
  );
}

export function SoundboardPanel({ state, permissions, active }) {
  const can = permissions.canSoundboard === true;
  const enabled = !(state && state.soundboardEnabled === false);
  const pads = useMemo(() => {
    const list = state && Array.isArray(state.soundboard) ? state.soundboard : [];
    const out = [];

    for (let i = 0; i < list.length && out.length < 48; i += 1) {
      const entry = list[i];
      if (!entry || typeof entry !== 'object') continue;

      const key = typeof entry.key === 'string' ? entry.key.trim() : '';
      if (key.length === 0 || key.length > 64) continue;

      out.push({
        key,
        label: typeof entry.label === 'string' && entry.label.length > 0 ? entry.label : key,
        category:
          typeof entry.category === 'string' && entry.category.length > 0
            ? entry.category
            : 'Pads',
        icon: padIcon(entry)
      });
    }

    return out;
  }, [state]);

  const groups = useMemo(() => {
    const order = [];
    const buckets = {};

    for (let i = 0; i < pads.length; i += 1) {
      const pad = pads[i];
      if (!Object.prototype.hasOwnProperty.call(buckets, pad.category)) {
        buckets[pad.category] = [];
        order.push(pad.category);
      }
      buckets[pad.category].push(pad);
    }

    return order.map((name) => ({ name, pads: buckets[name] }));
  }, [pads]);

  const [cooling, setCooling] = useState({});
  const [ripples, setRipples] = useState({});
  const timers = useRef({});
  const rippleSeq = useRef(0);

  useEffect(() => {
    const owned = timers.current;
    return () => {
      const keys = Object.keys(owned);
      for (let i = 0; i < keys.length; i += 1) clearTimeout(owned[keys[i]]);
    };
  }, []);

  const trigger = useCallback(
    (pad, point) => {
      if (!can || !enabled || !pad) return;
      if (Object.prototype.hasOwnProperty.call(cooling, pad.key)) return;

      actions.soundboard(pad.key);

      setCooling((prev) => ({ ...prev, [pad.key]: PAD_COOLDOWN_MS }));

      if (timers.current[pad.key]) clearTimeout(timers.current[pad.key]);
      timers.current[pad.key] = setTimeout(() => {
        delete timers.current[pad.key];
        setCooling((prev) => {
          if (!Object.prototype.hasOwnProperty.call(prev, pad.key)) return prev;
          const next = { ...prev };
          delete next[pad.key];
          return next;
        });
      }, PAD_COOLDOWN_MS);

      if (point) {
        rippleSeq.current += 1;
        const id = rippleSeq.current;
        setRipples((prev) => ({ ...prev, [pad.key]: { id, x: point.x, y: point.y } }));
        setTimeout(() => {
          setRipples((prev) => {
            if (!prev[pad.key] || prev[pad.key].id !== id) return prev;
            const next = { ...prev };
            delete next[pad.key];
            return next;
          });
        }, 560);
      }
    },
    [can, enabled, cooling]
  );

  useEffect(() => {
    if (!active || !can || !enabled || pads.length === 0) return undefined;

    const onKeyDown = (event) => {
      if (!event || event.ctrlKey || event.altKey || event.metaKey) return;

      const target = event.target;
      const tag = target && target.tagName ? String(target.tagName).toLowerCase() : '';
      if (tag === 'input' || tag === 'textarea' || tag === 'select') return;
      if (target && target.isContentEditable) return;

      const index = '123456789'.indexOf(event.key);
      if (index === -1 || index >= pads.length) return;

      event.preventDefault();
      trigger(pads[index], null);
    };

    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [active, can, enabled, pads, trigger]);

  if (!enabled) {
    return (
      <div className="flex min-h-0 flex-1 flex-col items-center justify-center px-6 py-10 text-center">
        <span className="mb-3 flex h-12 w-12 items-center justify-center rounded-xl2 border border-white/10 bg-white/[0.04] text-text-lo">
          <Icon name="blocked" size={20} />
        </span>
        <p className="text-sm font-medium text-text-hi">The soundboard is off here</p>
        <p className="mt-1 max-w-[254px] text-xs leading-relaxed text-text-mid">
          This booth has no soundboard configured.
        </p>
      </div>
    );
  }

  if (pads.length === 0) {
    return (
      <div className="flex min-h-0 flex-1 flex-col items-center justify-center px-6 py-10 text-center">
        <span className="mb-3 flex h-12 w-12 items-center justify-center rounded-xl2 border border-white/10 bg-white/[0.04] text-text-lo">
          <Icon name="soundboard" size={20} />
        </span>
        <p className="text-sm font-medium text-text-hi">No pads at this booth</p>
        <p className="mt-1 max-w-[254px] text-xs leading-relaxed text-text-mid">
          The soundboard is on for this location, but no sounds have been configured for it
          yet.
        </p>
      </div>
    );
  }

  let shortcut = 0;

  return (
    <div className="dj-scroll min-h-0 flex-1 px-3 pb-3 pt-3">
      {!can ? (
        <div className="mb-3 flex items-start gap-2 rounded-xl border border-warn/25 bg-warn/10 p-2.5">
          <Icon name="lock" size={14} className="mt-0.5 shrink-0 text-warn" />
          <p className="text-2xs leading-relaxed text-text-mid">{NO_PERMISSION}.</p>
        </div>
      ) : (
        <p className="mb-2 px-0.5 text-2xs text-text-lo">
          Press a pad, or use the number keys 1 to 9 while this tab is open.
        </p>
      )}

      <div className="flex flex-col gap-3.5">
        {groups.map((group) => (
          <section key={group.name}>
            {groups.length > 1 ? (
              <p className="mb-1.5 px-0.5 text-2xs font-medium text-text-lo">{group.name}</p>
            ) : null}

            <div className="grid grid-cols-4 gap-1.5">
              {group.pads.map((pad) => {
                shortcut += 1;
                const key = shortcut <= 9 ? String(shortcut) : '';
                const cooldown = cooling[pad.key];
                const ripple = ripples[pad.key];
                const busy = cooldown !== undefined;

                const button = (
                  <button
                    type="button"
                    aria-disabled={!can || busy ? 'true' : undefined}
                    aria-label={pad.label}
                    onPointerDown={(event) => {
                      if (!can || busy || event.button !== 0) return;
                      const rect = event.currentTarget.getBoundingClientRect();
                      trigger(pad, {
                        x: event.clientX - rect.left,
                        y: event.clientY - rect.top
                      });
                    }}
                    onKeyDown={(event) => {
                      if (event.key !== 'Enter' && event.key !== ' ') return;
                      event.preventDefault();
                      if (!can || busy) return;
                      trigger(pad, null);
                    }}
                    className={cx(
                      'group relative flex h-[70px] w-full flex-col items-center justify-center gap-1',
                      'overflow-hidden rounded-xl border px-1.5 text-center',
                      'transition-[transform,background-color,border-color] duration-150 ease-swift',
                      !can
                        ? 'cursor-not-allowed border-white/[0.06] bg-white/[0.02] opacity-[0.45]'
                        : busy
                          ? 'cursor-wait border-accent/25 bg-accent/[0.08]'
                          : 'border-white/[0.08] bg-white/[0.035] hover:border-accent/[0.35] hover:bg-accent/[0.1] active:scale-[0.97]'
                    )}
                  >
                    <span
                      aria-hidden="true"
                      className="pointer-events-none absolute inset-0 opacity-0 transition-opacity duration-200 group-hover:opacity-100"
                      style={{
                        backgroundImage:
                          'radial-gradient(70% 70% at 50% 120%, rgb(var(--accent-rgb) / 0.22) 0%, rgba(0,0,0,0) 70%)'
                      }}
                    />

                    {ripple ? <Ripple key={ripple.id} x={ripple.x} y={ripple.y} /> : null}

                    <span className="relative flex h-8 w-8 items-center justify-center">
                      <span
                        className={cx(
                          'flex h-7 w-7 items-center justify-center rounded-full border transition-colors duration-150',
                          busy
                            ? 'border-accent/40 bg-accent/20 text-accent'
                            : 'border-white/10 bg-white/[0.06] text-text-mid group-hover:text-text-hi'
                        )}
                      >
                        <Icon name={pad.icon} size={14} />
                      </span>
                      {busy ? <CooldownRing ms={cooldown} /> : null}
                    </span>

                    <span className="relative w-full truncate text-2xs font-medium text-text-hi">
                      {pad.label}
                    </span>

                    {key ? (
                      <span
                        className={cx(
                          'absolute left-1.5 top-1.5 flex h-3.5 w-3.5 items-center justify-center rounded',
                          'border border-white/10 bg-black/40 text-[9px] font-semibold leading-none text-text-lo'
                        )}
                      >
                        {key}
                      </span>
                    ) : null}
                  </button>
                );

                if (!can) {
                  return (
                    <Tooltip key={pad.key} label={NO_PERMISSION} tone="danger" wrapClassName="w-full">
                      {button}
                    </Tooltip>
                  );
                }

                return (
                  <span key={pad.key} className="flex w-full">
                    {button}
                  </span>
                );
              })}
            </div>
          </section>
        ))}
      </div>
    </div>
  );
}

export default SoundboardPanel;
