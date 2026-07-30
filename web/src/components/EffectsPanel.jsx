import { useEffect, useRef, useState } from 'react';
import { clamp, rgbToHex } from '../lib/format.js';
import { actions } from '../lib/store.js';
import { Button } from './ui/Button.jsx';
import { ColorPicker } from './ui/ColorPicker.jsx';
import { Icon } from './ui/Icon.jsx';
import { Segmented } from './ui/Segmented.jsx';
import { Slider } from './ui/Slider.jsx';
import { Switch } from './ui/Switch.jsx';
import { cx } from './ui/cx.js';

const NO_PERMISSION = 'You do not have permission to change the lighting at this booth';
const MASTER_OFF = 'Turn the effects rig on first';

const DEFAULTS = {
  enabled: true,
  lights: {
    enabled: false,
    mode: 'rgb',
    color: { r: 124, g: 92, b: 255 },
    intensity: 0.7,
    range: 20,
    speed: 0.5,
    move: true,
    beat: true,
    count: 6
  },
  lasers: {
    enabled: false,
    mode: 'rgb',
    color: { r: 61, g: 220, b: 151 },
    intensity: 0.6,
    length: 30,
    speed: 0.6,
    sweep: true,
    beat: true,
    count: 8
  },
  smoke: {
    enabled: false,
    density: 0.35,
    color: { r: 220, g: 220, b: 235 }
  },
  sparks: {
    enabled: false,
    intensity: 0.4
  },
  strobe: {
    enabled: false,
    rate: 0.5
  }
};

const LIGHT_MODES = [
  { value: 'rgb', label: 'Colour cycle' },
  { value: 'static', label: 'Single colour' },
  { value: 'strobe', label: 'Strobe' }
];

const LASER_MODES = [
  { value: 'rgb', label: 'Colour cycle' },
  { value: 'static', label: 'Single colour' }
];

function normalizeColor(value, fallback) {
  if (Array.isArray(value) && value.length >= 3) {
    return {
      r: clamp(value[0], 0, 255),
      g: clamp(value[1], 0, 255),
      b: clamp(value[2], 0, 255)
    };
  }
  if (value && typeof value === 'object') {
    return {
      r: clamp(value.r, 0, 255),
      g: clamp(value.g, 0, 255),
      b: clamp(value.b, 0, 255)
    };
  }
  return { ...fallback };
}

function readGroup(effects, name) {
  const base = DEFAULTS[name];
  const raw = effects && typeof effects[name] === 'object' && effects[name] ? effects[name] : {};
  const out = { ...base, ...raw };

  out.enabled = raw.enabled === true;
  if (base.color) out.color = normalizeColor(raw.color, base.color);

  return out;
}

function readPresets(raw) {
  const list = Array.isArray(raw) ? raw : [];
  const out = [];

  for (let i = 0; i < list.length; i += 1) {
    const preset = list[i];
    if (!preset || typeof preset !== 'object') continue;

    const key = typeof preset.key === 'string' ? preset.key : '';
    if (key.length === 0) continue;
    if (!preset.effects || typeof preset.effects !== 'object') continue;

    out.push({
      key,
      label: typeof preset.label === 'string' && preset.label.length > 0 ? preset.label : key,
      effects: preset.effects
    });
  }

  return out;
}

function Preview({ mode, color, animate, className }) {
  const ref = useRef(null);

  useEffect(() => {
    const node = ref.current;
    if (!node) return undefined;

    const solid = rgbToHex(color);

    if (mode === 'static' || !animate) {
      node.style.backgroundColor = solid;
      node.style.opacity = '1';
      return undefined;
    }

    let frame = 0;
    let last = 0;
    let hue = 0;
    let flash = false;

    const loop = (time) => {
      if (mode === 'strobe') {
        if (time - last >= 90) {
          last = time;
          flash = !flash;
          node.style.backgroundColor = solid;
          node.style.opacity = flash ? '1' : '0.18';
        }
      } else if (time - last >= 55) {
        last = time;
        hue = (hue + 5) % 360;
        node.style.backgroundColor = `hsl(${hue}, 92%, 58%)`;
        node.style.opacity = '1';
      }
      frame = requestAnimationFrame(loop);
    };

    frame = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(frame);
  }, [mode, animate, color.r, color.g, color.b]);

  return (
    <span
      ref={ref}
      aria-hidden="true"
      className={cx('block rounded-md border border-white/20', className)}
      style={{ backgroundColor: rgbToHex(color) }}
    />
  );
}

function EffectSlider({ group, field, value, patch, disabled, reason, round, ...rest }) {
  const [draft, setDraft] = useState(null);
  const shown = draft === null ? value : draft;

  return (
    <Slider
      {...rest}
      value={shown}
      disabled={disabled}
      reason={reason}
      onChange={setDraft}
      onCommit={(next) => {
        setDraft(null);
        patch(group, { [field]: round ? Math.round(next) : next });
      }}
    />
  );
}

function ColorRow({ group, color, mode, patch, disabled, open, onToggle, animate }) {
  const [draft, setDraft] = useState(null);
  const shown = draft === null ? color : draft;

  return (
    <div className="rounded-lg border border-white/[0.07] bg-black/20">
      <button
        type="button"
        aria-disabled={disabled ? 'true' : undefined}
        aria-expanded={open ? 'true' : 'false'}
        onClick={() => {
          if (disabled) return;
          onToggle();
        }}
        className={cx(
          'flex w-full items-center gap-2 px-2 py-1.5 text-left',
          disabled ? 'cursor-not-allowed opacity-50' : 'hover:bg-white/[0.04]'
        )}
      >
        <Preview mode={mode} color={shown} animate={animate} className="h-5 w-8 shrink-0" />
        <span className="min-w-0 flex-1 truncate text-xs font-medium text-text-mid">
          {mode === 'rgb' ? 'Cycle base colour' : 'Colour'}
        </span>
        <span className="shrink-0 text-2xs tabular-nums text-text-lo">{rgbToHex(shown)}</span>
        <Icon name={open ? 'chevron-up' : 'chevron-down'} size={13} className="shrink-0 text-text-lo" />
      </button>

      {open && !disabled ? (
        <div className="border-t border-white/[0.06] p-2">
          <ColorPicker
            compact
            value={shown}
            ariaLabel="Effect colour"
            onChange={setDraft}
            onCommit={(next) => {
              setDraft(null);
              patch(group, { color: next });
            }}
          />
        </div>
      ) : null}
    </div>
  );
}

function Card({ icon, title, subtitle, enabled, onToggle, disabled, reason, tint, children }) {
  return (
    <section
      className={cx(
        'overflow-hidden rounded-xl2 border transition-colors duration-200 ease-swift',
        enabled && !disabled
          ? 'border-accent/20 bg-white/[0.045]'
          : 'border-white/[0.07] bg-white/[0.02]'
      )}
    >
      <div className="flex items-center gap-2.5 p-2.5">
        <span
          className={cx(
            'flex h-9 w-9 shrink-0 items-center justify-center rounded-lg border transition-colors duration-200',
            enabled && !disabled
              ? 'border-accent/30 bg-accent/[0.15] text-accent'
              : 'border-white/10 bg-white/[0.04] text-text-lo'
          )}
          style={enabled && !disabled && tint ? { color: tint } : undefined}
        >
          <Icon name={icon} size={16} />
        </span>

        <div className="min-w-0 flex-1">
          <p className={cx('truncate text-xs font-semibold', disabled ? 'text-text-lo' : 'text-text-hi')}>
            {title}
          </p>
          <p className="mt-0.5 truncate text-2xs text-text-lo">{subtitle}</p>
        </div>

        <Switch
          checked={enabled}
          onChange={onToggle}
          disabled={disabled}
          reason={reason}
          tooltip={enabled ? `Turn ${title.toLowerCase()} off` : `Turn ${title.toLowerCase()} on`}
        />
      </div>

      {enabled && !disabled && children ? (
        <div className="flex flex-col gap-2.5 border-t border-white/[0.06] px-2.5 pb-3 pt-2.5">
          {children}
        </div>
      ) : null}
    </section>
  );
}

export function EffectsPanel({ state, permissions, settings }) {
  const can = permissions.canEffects === true;
  const animate = settings.reduceMotion !== true;

  const effects = state && typeof state.effects === 'object' && state.effects ? state.effects : {};
  const master = effects.enabled !== false;

  const lights = readGroup(effects, 'lights');
  const lasers = readGroup(effects, 'lasers');
  const smoke = readGroup(effects, 'smoke');
  const sparks = readGroup(effects, 'sparks');
  const strobe = readGroup(effects, 'strobe');

  const presets = readPresets(state ? state.presets : null);
  const [openColor, setOpenColor] = useState('');

  const patch = (group, values) => {
    if (!can) return;
    if (group === null) {
      actions.setEffects(values);
      return;
    }
    actions.setEffects({ [group]: values });
  };

  const applyPreset = (rig) => {
    if (!can) return;
    actions.setEffects(rig);
  };

  const blocked = !can;
  const groupBlocked = blocked || !master;
  const groupReason = blocked ? NO_PERMISSION : MASTER_OFF;

  const activeCount =
    (lights.enabled ? 1 : 0) +
    (lasers.enabled ? 1 : 0) +
    (smoke.enabled ? 1 : 0) +
    (sparks.enabled ? 1 : 0) +
    (strobe.enabled ? 1 : 0);

  return (
    <div className="dj-scroll min-h-0 flex-1 px-3 pb-3 pt-3">
      <div
        className={cx(
          'mb-2.5 flex items-center gap-2.5 rounded-xl2 border p-2.5',
          master && !blocked ? 'border-accent/25 bg-accent/[0.07]' : 'border-white/[0.07] bg-white/[0.02]'
        )}
      >
        <span
          className={cx(
            'flex h-9 w-9 shrink-0 items-center justify-center rounded-lg border',
            master && !blocked
              ? 'border-accent/[0.35] bg-accent/[0.15] text-accent'
              : 'border-white/10 bg-white/[0.04] text-text-lo'
          )}
        >
          <Icon name="effects" size={16} />
        </span>

        <div className="min-w-0 flex-1">
          <p className={cx('text-xs font-semibold', blocked ? 'text-text-lo' : 'text-text-hi')}>
            Effects rig
          </p>
          <p className="mt-0.5 text-2xs text-text-lo">
            {master
              ? `${activeCount} of 5 ${activeCount === 1 ? 'effect' : 'effects'} running`
              : 'Everything is off — nothing is drawn in the world'}
          </p>
        </div>

        <Switch
          checked={master}
          disabled={blocked}
          reason={NO_PERMISSION}
          tooltip={master ? 'Kill every effect at once' : 'Bring the rig back up'}
          onChange={(next) => patch(null, { enabled: next })}
        />
      </div>

      {presets.length > 0 ? (
        <div className="mb-2.5">
          <p className="mb-1.5 px-0.5 text-2xs font-medium text-text-lo">Presets</p>
          <div className="flex flex-wrap gap-1.5">
            {presets.map((preset) => (
              <Button
                key={preset.key}
                variant="soft"
                size="xs"
                icon="sparkles"
                disabled={groupBlocked}
                reason={groupReason}
                tooltip={`Apply the ${preset.label.toLowerCase()} look`}
                onClick={() => applyPreset(preset.effects)}
              >
                {preset.label}
              </Button>
            ))}
          </div>
        </div>
      ) : null}

      <div className="flex flex-col gap-2">
        <Card
          icon="lights"
          title="Lights"
          subtitle="Moving heads over the dance floor"
          enabled={lights.enabled}
          disabled={groupBlocked}
          reason={groupReason}
          tint={lights.mode === 'static' ? rgbToHex(lights.color) : undefined}
          onToggle={(next) => patch('lights', { enabled: next })}
        >
          <Segmented
            size="sm"
            ariaLabel="Light mode"
            options={LIGHT_MODES}
            value={LIGHT_MODES.some((mode) => mode.value === lights.mode) ? lights.mode : 'rgb'}
            onChange={(value) => patch('lights', { mode: value })}
          />

          <ColorRow
            group="lights"
            color={lights.color}
            mode={lights.mode}
            patch={patch}
            animate={animate}
            open={openColor === 'lights'}
            onToggle={() => setOpenColor(openColor === 'lights' ? '' : 'lights')}
          />

          {
}
          <div className="grid grid-cols-2 gap-x-5 gap-y-2">
            <EffectSlider
              group="lights"
              field="intensity"
              value={clamp(lights.intensity, 0, 1)}
              patch={patch}
              label="Intensity"
              icon="lights"
              min={0}
              max={1}
              step={0.01}
              format={(value) => `${Math.round(value * 100)}%`}
            />

            <EffectSlider
              group="lights"
              field="range"
              value={clamp(lights.range, 0, 50)}
              patch={patch}
              round
              label="Beam reach"
              icon="distance"
              min={0}
              max={50}
              step={1}
              format={(value) => `${Math.round(value)} m`}
            />

            <EffectSlider
              group="lights"
              field="speed"
              value={clamp(lights.speed, 0, 1)}
              patch={patch}
              label="Speed"
              icon="beat"
              min={0}
              max={1}
              step={0.01}
              format={(value) => `${Math.round(value * 100)}%`}
            />

            <EffectSlider
              group="lights"
              field="count"
              value={clamp(lights.count, 1, 12)}
              patch={patch}
              round
              label="Fixtures"
              icon="grid"
              min={1}
              max={12}
              step={1}
              format={(value) => String(Math.round(value))}
            />
          </div>

          <div className="flex flex-col gap-2 rounded-lg border border-white/[0.06] bg-black/20 p-2">
            <Switch
              size="sm"
              checked={lights.move === true}
              onChange={(next) => patch('lights', { move: next })}
              label="Sweep the beams"
              description="Heads pan across the floor instead of holding still."
            />
            <Switch
              size="sm"
              checked={lights.beat === true}
              onChange={(next) => patch('lights', { beat: next })}
              label="React to the beat"
              description="Brightness follows the energy of the track."
            />
          </div>
        </Card>

        <Card
          icon="lasers"
          title="Lasers"
          subtitle="Thin beams cutting across the room"
          enabled={lasers.enabled}
          disabled={groupBlocked}
          reason={groupReason}
          tint={lasers.mode === 'static' ? rgbToHex(lasers.color) : undefined}
          onToggle={(next) => patch('lasers', { enabled: next })}
        >
          <Segmented
            size="sm"
            ariaLabel="Laser mode"
            options={LASER_MODES}
            value={lasers.mode === 'static' ? 'static' : 'rgb'}
            onChange={(value) => patch('lasers', { mode: value })}
          />

          <ColorRow
            group="lasers"
            color={lasers.color}
            mode={lasers.mode}
            patch={patch}
            animate={animate}
            open={openColor === 'lasers'}
            onToggle={() => setOpenColor(openColor === 'lasers' ? '' : 'lasers')}
          />

          <div className="grid grid-cols-2 gap-x-5 gap-y-2">
            <EffectSlider
              group="lasers"
              field="intensity"
              value={clamp(lasers.intensity, 0, 1)}
              patch={patch}
              label="Intensity"
              icon="lasers"
              min={0}
              max={1}
              step={0.01}
              format={(value) => `${Math.round(value * 100)}%`}
            />

            <EffectSlider
              group="lasers"
              field="length"
              value={clamp(lasers.length, 0, 60)}
              patch={patch}
              round
              label="Beam length"
              icon="distance"
              min={0}
              max={60}
              step={1}
              format={(value) => `${Math.round(value)} m`}
            />

            <EffectSlider
              group="lasers"
              field="speed"
              value={clamp(lasers.speed, 0, 1)}
              patch={patch}
              label="Speed"
              icon="beat"
              min={0}
              max={1}
              step={0.01}
              format={(value) => `${Math.round(value * 100)}%`}
            />

            <EffectSlider
              group="lasers"
              field="count"
              value={clamp(lasers.count, 1, 16)}
              patch={patch}
              round
              label="Emitters"
              icon="grid"
              min={1}
              max={16}
              step={1}
              format={(value) => String(Math.round(value))}
            />
          </div>

          <div className="flex flex-col gap-2 rounded-lg border border-white/[0.06] bg-black/20 p-2">
            <Switch
              size="sm"
              checked={lasers.sweep === true}
              onChange={(next) => patch('lasers', { sweep: next })}
              label="Sweep the room"
              description="Beams rotate through the space rather than sitting fixed."
            />
            <Switch
              size="sm"
              checked={lasers.beat === true}
              onChange={(next) => patch('lasers', { beat: next })}
              label="React to the beat"
              description="Beams snap to new angles on the drop."
            />
          </div>
        </Card>

        <Card
          icon="smoke"
          title="Smoke"
          subtitle="Haze so the beams have something to catch"
          enabled={smoke.enabled}
          disabled={groupBlocked}
          reason={groupReason}
          onToggle={(next) => patch('smoke', { enabled: next })}
        >
          <ColorRow
            group="smoke"
            color={smoke.color}
            mode="static"
            patch={patch}
            animate={false}
            open={openColor === 'smoke'}
            onToggle={() => setOpenColor(openColor === 'smoke' ? '' : 'smoke')}
          />

          <div className="grid grid-cols-2 gap-x-5">
          <EffectSlider
            group="smoke"
            field="density"
            value={clamp(smoke.density, 0, 1)}
            patch={patch}
            label="Density"
            icon="smoke"
            min={0}
            max={1}
            step={0.01}
            format={(value) => `${Math.round(value * 100)}%`}
          />
          </div>
        </Card>

        <Card
          icon="sparks"
          title="Sparks"
          subtitle="Cold sparks off the front of the booth"
          enabled={sparks.enabled}
          disabled={groupBlocked}
          reason={groupReason}
          onToggle={(next) => patch('sparks', { enabled: next })}
        >
          <div className="grid grid-cols-2 gap-x-5">
          <EffectSlider
            group="sparks"
            field="intensity"
            value={clamp(sparks.intensity, 0, 1)}
            patch={patch}
            label="Intensity"
            icon="sparks"
            min={0}
            max={1}
            step={0.01}
            format={(value) => `${Math.round(value * 100)}%`}
          />
          </div>
        </Card>

        <Card
          icon="strobe"
          title="Strobe"
          subtitle="Hard white flashes across the whole room"
          enabled={strobe.enabled}
          disabled={groupBlocked}
          reason={groupReason}
          onToggle={(next) => patch('strobe', { enabled: next })}
        >
          <div className="flex items-start gap-2 rounded-lg border border-warn/25 bg-warn/10 p-2">
            <Icon name="alert" size={13} className="mt-0.5 shrink-0 text-warn" />
            <p className="text-2xs leading-relaxed text-text-mid">
              Fast strobing is uncomfortable for some players. Keep the rate low unless the
              room asked for it.
            </p>
          </div>

          <div className="grid grid-cols-2 gap-x-5">
          <EffectSlider
            group="strobe"
            field="rate"
            value={clamp(strobe.rate, 0, 1)}
            patch={patch}
            label="Flash rate"
            icon="strobe"
            min={0}
            max={1}
            step={0.01}
            format={(value) => `${Math.round(value * 100)}%`}
          />
          </div>
        </Card>
      </div>

      {blocked ? (
        <div className="mt-2.5 flex items-start gap-2 rounded-xl border border-white/[0.07] bg-white/[0.02] p-2.5">
          <Icon name="lock" size={14} className="mt-0.5 shrink-0 text-text-lo" />
          <p className="text-2xs leading-relaxed text-text-mid">{NO_PERMISSION}.</p>
        </div>
      ) : null}
    </div>
  );
}

export default EffectsPanel;
