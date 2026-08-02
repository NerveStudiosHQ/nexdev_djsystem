import { useEffect, useMemo, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import {
  FiMusic,
  FiMapPin,
  FiVolume2,
  FiShield,
  FiZap,
  FiPlus,
  FiTrash2,
  FiCrosshair,
  FiBox,
  FiFlag,
  FiChevronLeft
} from 'react-icons/fi';
import {
  Modal,
  ModalHeader,
  ModalFooter,
  Button,
  IconButton,
  Input,
  Toggle,
  Dropdown,
  Segmented,
  Slider,
  Card,
  Row,
  SectionHeader,
  EmptyState,
  Tag
} from '../../components/ui/Primitives.jsx';
import { adminActions, useAdmin } from '../state.js';

const TABS = [
  { value: 'identity', label: 'Identity', icon: FiMusic },
  { value: 'audio', label: 'Audio', icon: FiVolume2 },
  { value: 'access', label: 'Access', icon: FiShield },
  { value: 'effects', label: 'Effects', icon: FiZap }
];

const SECTIONS = [
  { value: 'identity', label: 'Identity', icon: FiMusic, hint: 'Name, position and the physical booth' },
  { value: 'audio', label: 'Audio', icon: FiVolume2, hint: 'Volume, range, falloff and sound points' },
  { value: 'access', label: 'Access', icon: FiShield, hint: 'Who is allowed to DJ at this booth' },
  { value: 'effects', label: 'Effects', icon: FiZap, hint: 'Lights, lasers, smoke and the soundboard' }
];

const ID_PATTERN = /^[a-z0-9_-]{3,48}$/;

function blankBooth() {
  return {
    id: '',
    label: '',
    coords: null,
    heading: 0,
    booth: { model: '', spawn: true, heading: 0 },
    soundPoints: [],
    audio: {
      falloff: 'linear',
      distance: 30,
      volume: 0.5,
      maxVolume: 1,
      vehicleMuffle: 0.4,
      indoorBoost: 1.15
    },
    permissions: { mode: 'open', jobs: {}, gangs: {}, identifiers: [], ace: '' },
    effectPoints: [],
    soundboard: true,
    blip: { enabled: false, sprite: 136, color: 27, scale: 0.7 }
  };
}

function cloneBooth(source) {
  const base = blankBooth();
  if (!source || typeof source !== 'object') return base;

  return {
    ...base,
    ...source,
    booth: { ...base.booth, ...(source.booth || {}) },
    audio: { ...base.audio, ...(source.audio || {}) },
    permissions: {
      ...base.permissions,
      ...(source.permissions || {}),
      jobs: { ...((source.permissions && source.permissions.jobs) || {}) },
      gangs: { ...((source.permissions && source.permissions.gangs) || {}) },
      identifiers: [...(((source.permissions && source.permissions.identifiers) || []))]
    },
    blip: { ...base.blip, ...(source.blip || {}) },
    soundPoints: (source.soundPoints || []).map((p) => ({ ...p, coords: { ...(p.coords || {}) } })),
    effectPoints: (source.effectPoints || []).map((p) => ({ ...p }))
  };
}

function fmtCoords(c) {
  if (!c || typeof c !== 'object') return 'Not set';
  const n = (v) => (typeof v === 'number' ? v.toFixed(1) : '?');
  return `${n(c.x)}, ${n(c.y)}, ${n(c.z)}`;
}

function GradeMap({ label, hint, value, onChange, placeholder }) {
  const [name, setName] = useState('');
  const [grade, setGrade] = useState('0');
  const entries = Object.keys(value || {});

  const add = () => {
    const key = name.trim().toLowerCase();
    if (!key) return;
    const g = Number.parseInt(grade, 10);
    onChange({ ...value, [key]: Number.isFinite(g) ? Math.max(0, g) : 0 });
    setName('');
    setGrade('0');
  };

  const remove = (key) => {
    const next = { ...value };
    delete next[key];
    onChange(next);
  };

  return (
    <div>
      <label className="ox-label">{label}</label>
      {hint ? <p className="-mt-1 mb-2 text-[12px] text-[#909296]">{hint}</p> : null}

      <div className="flex gap-2">
        <input
          className="ox-input flex-1"
          placeholder={placeholder}
          value={name}
          maxLength={40}
          onChange={(e) => setName(e.target.value)}
          onKeyDown={(e) => e.key === 'Enter' && add()}
        />
        <input
          className="ox-input w-[110px]"
          type="number"
          min={0}
          max={100}
          placeholder="Grade"
          value={grade}
          onChange={(e) => setGrade(e.target.value)}
          onKeyDown={(e) => e.key === 'Enter' && add()}
        />
        <IconButton icon={FiPlus} label="Add" onClick={add} />
      </div>

      {entries.length > 0 ? (
        <div className="mt-2.5 flex flex-wrap gap-1.5">
          {entries.map((key) => (
            <Tag key={key} onRemove={() => remove(key)}>
              {key}
              <span className="font-normal text-zinc-400">grade {value[key]}+</span>
            </Tag>
          ))}
        </div>
      ) : (
        <p className="mt-2 text-[12px] text-[#5c5f66]">Nothing added — this rule is inactive.</p>
      )}
    </div>
  );
}

export default function BoothModal({ open, booth, onClose }) {
  // Rendered inline in the booth manager's right pane (elevator-admin format):
  // no dialog, no tab strip — every group is stacked as a section.
  const { config, busy, pick } = useAdmin();
  const [section, setSection] = useState('identity');
  const activeSection = SECTIONS.find((s) => s.value === section) || SECTIONS[0];
  const [draft, setDraft] = useState(blankBooth);
  const [error, setError] = useState('');

  const isNew = !booth;
  const limits = (config && config.limits) || {};
  const audioBounds = (config && config.audio) || {};
  const maxSoundPoints = limits.maxSoundPoints || 12;
  const maxEffectPoints = limits.maxEffectPoints || 24;
  const minDistance = typeof audioBounds.minDistance === 'number' ? audioBounds.minDistance : 2;
  const maxDistance = typeof audioBounds.maxDistance === 'number' ? audioBounds.maxDistance : 120;

  useEffect(() => {
    if (!open) return;
    setDraft(cloneBooth(booth));
    setSection('identity');
    setError('');
  }, [open, booth]);

  useEffect(() => {
    if (!open || !pick || !pick.field) return;

    const { field, value } = pick;
    if (field === 'anchor' && value) {
      setDraft((d) => ({
        ...d,
        coords: { x: value.x, y: value.y, z: value.z },
        heading: typeof value.heading === 'number' ? value.heading : d.heading
      }));
    } else if (field === 'booth' && value) {
      setDraft((d) => ({
        ...d,
        coords: { x: value.x, y: value.y, z: value.z },
        heading: typeof value.heading === 'number' ? value.heading : d.heading,
        booth: {
          ...d.booth,
          model: value.model || d.booth.model,
          heading: typeof value.heading === 'number' ? value.heading : d.booth.heading
        }
      }));
    } else if (field === 'soundpoint' && value) {
      setDraft((d) =>
        d.soundPoints.length >= maxSoundPoints
          ? d
          : {
              ...d,
              soundPoints: [
                ...d.soundPoints,
                { coords: { x: value.x, y: value.y, z: value.z }, distance: d.audio.distance || 30 }
              ]
            }
      );
    } else if (field === 'effectpoint' && value) {
      setDraft((d) =>
        d.effectPoints.length >= maxEffectPoints
          ? d
          : {
              ...d,
              effectPoints: [
                ...d.effectPoints,
                {
                  x: value.x,
                  y: value.y,
                  z: value.z,
                  heading: typeof value.heading === 'number' ? value.heading : 0,
                  type: (value.opts && value.opts.type) || 'light'
                }
              ]
            }
      );
    }

    adminActions.clearPick();
  }, [open, pick, maxSoundPoints, maxEffectPoints]);

  const boothModels = useMemo(() => {
    const list = (config && config.boothModels) || [];
    return list.map((m) => ({ value: m.model, label: m.label || m.model }));
  }, [config]);

  const falloffOptions = useMemo(() => {
    const list = (config && config.falloffs) || ['linear', 'quadratic', 'exponential'];
    return list.map((f) => ({ value: f, label: f.charAt(0).toUpperCase() + f.slice(1) }));
  }, [config]);

  const modeOptions = useMemo(() => {
    const list = (config && config.permissionModes) || [
      'open',
      'any',
      'job',
      'gang',
      'identifier',
      'ace',
      'mixed'
    ];
    const labels = {
      open: 'Open — anybody may DJ here',
      any: 'Any — any rule below that is filled in',
      job: 'Job — only the listed jobs',
      gang: 'Gang — only the listed gangs',
      identifier: 'Identifier — only the listed players',
      ace: 'Ace — only holders of the ace below',
      mixed: 'Mixed — pass any populated rule'
    };
    return list.map((m) => ({ value: m, label: labels[m] || m }));
  }, [config]);

  const patch = (part) => setDraft((d) => ({ ...d, ...part }));
  const patchAudio = (part) => setDraft((d) => ({ ...d, audio: { ...d.audio, ...part } }));
  const patchPerms = (part) => setDraft((d) => ({ ...d, permissions: { ...d.permissions, ...part } }));
  const patchBooth = (part) => setDraft((d) => ({ ...d, booth: { ...d.booth, ...part } }));
  const patchBlip = (part) => setDraft((d) => ({ ...d, blip: { ...d.blip, ...part } }));

  const validate = () => {
    if (!ID_PATTERN.test(draft.id)) {
      setSection('identity');
      return 'The id must be 3 to 48 characters, lowercase letters, numbers, hyphen or underscore.';
    }
    if (!draft.label || draft.label.trim().length < 2) {
      setSection('identity');
      return 'Give the booth a name players will recognise.';
    }
    if (!draft.coords) {
      setSection('identity');
      return 'Set the booth position — use "Place in world" to stand where it should go.';
    }
    if (draft.permissions.mode === 'ace' && !String(draft.permissions.ace || '').trim()) {
      setTab('access');
      return 'Ace mode needs an ace name, or nobody will be able to DJ here.';
    }
    return '';
  };

  const submit = async () => {
    const problem = validate();
    if (problem) {
      setError(problem);
      return;
    }
    setError('');

    const ok = await adminActions.save({
      ...draft,
      id: draft.id.trim().toLowerCase(),
      label: draft.label.trim()
    });
    if (ok) onClose();
    else setError('The server refused the save. Check the console for the reason.');
  };

  if (!open) return null;

  return (
    <div className="flex h-full min-h-0 flex-1 flex-col">
      {/* Back arrow + title over caption — the elevator admin form header. */}
      <div className="flex shrink-0 items-center gap-3 border-b border-line px-5 py-3.5">
        <IconButton icon={FiChevronLeft} label="Back" onClick={busy ? undefined : onClose} />
        <div className="min-w-0">
          <div className="truncate text-lg leading-tight text-text-hi">
            {isNew ? 'New DJ booth' : draft.label || draft.id}
          </div>
          <div className="truncate text-sm text-text-lo">
            {isNew ? 'Create a location players can DJ at' : `Editing ${draft.id}`}
          </div>
        </div>
      </div>

      <div className="flex min-h-0 flex-1">
        {/* One feature per pane: the rail picks the section, the pane shows
            only that section, full width. Nothing competes for space. */}
        <nav className="flex w-[210px] shrink-0 flex-col gap-1 border-r border-line bg-ox-bg p-3">
          {SECTIONS.map((s) => {
            const on = section === s.value;
            return (
              <button
                key={s.value}
                type="button"
                onClick={() => setSection(s.value)}
                className={`flex items-center gap-2.5 rounded-ox border px-3 py-2.5 text-left text-md transition-colors ${
                  on
                    ? 'border-accent/40 bg-accent/[0.12] text-accent'
                    : 'border-transparent text-text-lo hover:border-ox-border-light hover:bg-ox-card hover:text-text-mid'
                }`}
              >
                <s.icon className="h-4 w-4 shrink-0" />
                {s.label}
              </button>
            );
          })}
        </nav>

        <div className="dj-scroll min-h-0 flex-1 px-6 py-5">
          <div className="mb-4">
            <div className="text-lg leading-tight text-text-hi">{activeSection.label}</div>
            <div className="mt-0.5 text-sm text-text-lo">{activeSection.hint}</div>
          </div>
          <AnimatePresence mode="wait">
          <motion.div
            key={section}
            initial={{ opacity: 0, y: 8 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ duration: 0.16, ease: [0.16, 1, 0.3, 1] }}
            className="flex flex-col gap-6"
          >
            {section === 'identity' && (
              <>
                <div className="grid grid-cols-2 gap-4">
                  <Input
                    label="Booth id"
                    placeholder="club_vanilla"
                    value={draft.id}
                    maxLength={48}
                    disabled={!isNew}
                    hint={isNew ? 'Permanent. Lowercase, no spaces.' : 'The id cannot be changed after creation.'}
                    onChange={(e) => patch({ id: e.target.value.toLowerCase().replace(/[^a-z0-9_-]/g, '') })}
                  />
                  <Input
                    label="Display name"
                    placeholder="Vanilla Unicorn"
                    value={draft.label}
                    maxLength={64}
                    hint="Shown in the console header and on the blip."
                    onChange={(e) => patch({ label: e.target.value })}
                  />
                </div>

                <div>
                  <SectionHeader>Position</SectionHeader>
                  <Card>
                    <Row label="Booth anchor" hint={fmtCoords(draft.coords)}>
                      <Button icon={FiCrosshair} onClick={() => adminActions.pick('anchor', 'coords')}>
                        Use my position
                      </Button>
                    </Row>
                    <Row label="Heading" hint="Which way the booth faces.">
                      <input
                        className="ox-input w-[120px]"
                        type="number"
                        min={0}
                        max={360}
                        value={Math.round(draft.heading || 0)}
                        onChange={(e) => patch({ heading: Number(e.target.value) || 0 })}
                      />
                    </Row>
                  </Card>
                </div>

                <div>
                  <SectionHeader>Physical booth</SectionHeader>
                  <Card>
                    <Row label="Spawn a prop" hint="Turn off if the venue already has a booth modelled.">
                      <Toggle value={draft.booth.spawn !== false} onChange={(v) => patchBooth({ spawn: v })} />
                    </Row>
                    <Row label="Model" hint="The prop players will third eye.">
                      <div className="w-[280px]">
                        <Dropdown
                          value={draft.booth.model}
                          options={boothModels}
                          placeholder="Pick a booth model"
                          disabled={draft.booth.spawn === false}
                          onChange={(v) => patchBooth({ model: v })}
                        />
                      </div>
                    </Row>
                    <Row label="Place it in the world" hint="Move a ghost prop, then confirm where it sits.">
                      <Button
                        icon={FiBox}
                        disabled={draft.booth.spawn === false}
                        onClick={() => adminActions.pick('booth', 'booth', { model: draft.booth.model })}
                      >
                        Place in world
                      </Button>
                    </Row>
                  </Card>
                </div>

                <div>
                  <SectionHeader>Map blip</SectionHeader>
                  <Card>
                    <Row label="Show a blip" hint="Puts the booth on the map for everyone.">
                      <Toggle value={draft.blip.enabled === true} onChange={(v) => patchBlip({ enabled: v })} />
                    </Row>
                    {draft.blip.enabled ? (
                      <Row label="Sprite and colour" hint="Standard GTA blip ids.">
                        <input
                          className="ox-input w-[100px]"
                          type="number"
                          min={1}
                          max={800}
                          value={draft.blip.sprite}
                          onChange={(e) => patchBlip({ sprite: Number(e.target.value) || 136 })}
                        />
                        <input
                          className="ox-input w-[100px]"
                          type="number"
                          min={0}
                          max={85}
                          value={draft.blip.color}
                          onChange={(e) => patchBlip({ color: Number(e.target.value) || 27 })}
                        />
                      </Row>
                    ) : null}
                  </Card>
                </div>
              </>
            )}

            {section === 'audio' && (
              <>
                <div>
                  <SectionHeader>Falloff</SectionHeader>
                  <Card>
                    <Row
                      label="Curve"
                      hint="Linear fades evenly. Quadratic suits indoor rooms. Exponential drops off sharply for tight spaces."
                    >
                      <div className="w-[260px]">
                        <Dropdown
                          value={draft.audio.falloff}
                          options={falloffOptions}
                          onChange={(v) => patchAudio({ falloff: v })}
                        />
                      </div>
                    </Row>
                  </Card>
                </div>

                <div className="grid grid-cols-2 gap-5">
                  <Slider
                    label="Audible range"
                    icon={FiVolume2}
                    value={draft.audio.distance}
                    min={minDistance}
                    max={maxDistance}
                    step={1}
                    format={(v) => `${Math.round(v)} m`}
                    onChange={(v) => patchAudio({ distance: v })}
                  />
                  <Slider
                    label="Default volume"
                    icon={FiVolume2}
                    value={draft.audio.volume}
                    min={0}
                    max={1}
                    step={0.01}
                    format={(v) => `${Math.round(v * 100)}%`}
                    onChange={(v) => patchAudio({ volume: v })}
                  />
                  <Slider
                    label="Volume ceiling"
                    icon={FiVolume2}
                    value={draft.audio.maxVolume}
                    min={0}
                    max={1}
                    step={0.01}
                    format={(v) => `${Math.round(v * 100)}%`}
                    onChange={(v) => patchAudio({ maxVolume: v })}
                  />
                  <Slider
                    label="In a vehicle"
                    icon={FiVolume2}
                    value={draft.audio.vehicleMuffle}
                    min={0}
                    max={1}
                    step={0.01}
                    format={(v) => `${Math.round(v * 100)}%`}
                    onChange={(v) => patchAudio({ vehicleMuffle: v })}
                  />
                  <Slider
                    label="Indoor boost"
                    icon={FiVolume2}
                    value={draft.audio.indoorBoost}
                    min={0.5}
                    max={2}
                    step={0.01}
                    format={(v) => `${v.toFixed(2)}x`}
                    onChange={(v) => patchAudio({ indoorBoost: v })}
                  />
                </div>

                <div>
                  <SectionHeader
                    right={
                      <Button
                        variant="plain"
                        icon={FiPlus}
                        disabled={draft.soundPoints.length >= maxSoundPoints}
                        onClick={() => adminActions.pick('soundpoint', 'soundpoint')}
                      >
                        Add from my position
                      </Button>
                    }
                  >
                    {`Sound points (${draft.soundPoints.length} of ${maxSoundPoints})`}
                  </SectionHeader>

                  {draft.soundPoints.length === 0 ? (
                    <div className="ox-card">
                      <EmptyState
                        icon={FiMapPin}
                        title="No sound points yet"
                        hint="Audio plays from the nearest sound point, not from the booth. Add one per speaker stack for realistic placement — with none, the booth anchor is used."
                      />
                    </div>
                  ) : (
                    <div className="space-y-2">
                      {draft.soundPoints.map((point, index) => (
                        <div
                          key={`sp-${index}`}
                          className="ox-card flex items-center justify-between gap-3 px-4 py-3"
                        >
                          <div className="flex min-w-0 items-center gap-3">
                            <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-ox border border-[#373a40] bg-[#2c2e33]">
                              <FiVolume2 className="h-4 w-4 text-white" />
                            </div>
                            <div className="min-w-0">
                              <div className="text-[14px] font-semibold text-[#e4e5e8]">
                                Point {index + 1}
                              </div>
                              <div className="text-[12px] tabular-nums text-[#909296]">
                                {fmtCoords(point.coords)}
                              </div>
                            </div>
                          </div>

                          <div className="flex items-center gap-2">
                            <input
                              className="ox-input w-[110px]"
                              type="number"
                              min={minDistance}
                              max={maxDistance}
                              value={Math.round(point.distance || 0)}
                              onChange={(e) => {
                                const next = [...draft.soundPoints];
                                next[index] = { ...point, distance: Number(e.target.value) || 0 };
                                patch({ soundPoints: next });
                              }}
                            />
                            <IconButton
                              icon={FiTrash2}
                              tone="danger"
                              label="Remove this sound point"
                              onClick={() =>
                                patch({ soundPoints: draft.soundPoints.filter((_, i) => i !== index) })
                              }
                            />
                          </div>
                        </div>
                      ))}
                    </div>
                  )}
                </div>
              </>
            )}

            {section === 'access' && (
              <>
                <div>
                  <SectionHeader>Who may DJ here</SectionHeader>
                  <Dropdown
                    value={draft.permissions.mode}
                    options={modeOptions}
                    onChange={(v) => patchPerms({ mode: v })}
                  />
                  <p className="mt-2 text-[12px] leading-relaxed text-[#909296]">
                    The server enforces this on every action. Admins holding the admin ace always pass,
                    whatever is set here.
                  </p>
                </div>

                {(draft.permissions.mode === 'job' ||
                  draft.permissions.mode === 'any' ||
                  draft.permissions.mode === 'mixed') && (
                  <GradeMap
                    label="Allowed jobs"
                    hint="Minimum grade per job. Grade 0 allows everyone in that job."
                    placeholder="unicorn"
                    value={draft.permissions.jobs}
                    onChange={(v) => patchPerms({ jobs: v })}
                  />
                )}

                {(draft.permissions.mode === 'gang' ||
                  draft.permissions.mode === 'any' ||
                  draft.permissions.mode === 'mixed') && (
                  <GradeMap
                    label="Allowed gangs"
                    hint="Minimum grade per gang."
                    placeholder="ballas"
                    value={draft.permissions.gangs}
                    onChange={(v) => patchPerms({ gangs: v })}
                  />
                )}

                {(draft.permissions.mode === 'ace' ||
                  draft.permissions.mode === 'any' ||
                  draft.permissions.mode === 'mixed') && (
                  <Input
                    label="Ace permission"
                    placeholder="nexdev_djsystem.club_vanilla"
                    value={draft.permissions.ace || ''}
                    maxLength={64}
                    hint="Grant it with: add_ace group.yourgroup <ace> allow"
                    onChange={(e) => patchPerms({ ace: e.target.value })}
                  />
                )}

                <div>
                  <SectionHeader>Features</SectionHeader>
                  <Card>
                    <Row label="Soundboard" hint="Lets DJs fire one-shot clips at this booth.">
                      <Toggle value={draft.soundboard !== false} onChange={(v) => patch({ soundboard: v })} />
                    </Row>
                  </Card>
                </div>
              </>
            )}

            {section === 'effects' && (
              <div>
                <SectionHeader
                  right={
                    <Button
                      variant="plain"
                      icon={FiPlus}
                      disabled={draft.effectPoints.length >= maxEffectPoints}
                      onClick={() => adminActions.pick('effectpoint', 'effectpoint', { type: 'light' })}
                    >
                      Add from my position
                    </Button>
                  }
                >
                  {`Effect emitters (${draft.effectPoints.length} of ${maxEffectPoints})`}
                </SectionHeader>

                {draft.effectPoints.length === 0 ? (
                  <div className="ox-card">
                    <EmptyState
                      icon={FiZap}
                      title="No emitters placed"
                      hint="Lights, lasers, smoke and sparks render from these points. Place them on the ceiling and truss where the real fixtures would hang — DJs control colour and intensity from the console."
                    />
                  </div>
                ) : (
                  <div className="space-y-2">
                    {draft.effectPoints.map((point, index) => (
                      <div key={`ep-${index}`} className="ox-card flex items-center justify-between gap-3 px-4 py-3">
                        <div className="flex min-w-0 items-center gap-3">
                          <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-ox border border-[#373a40] bg-[#2c2e33]">
                            <FiZap className="h-4 w-4 text-white" />
                          </div>
                          <div className="min-w-0">
                            <div className="text-[14px] font-semibold text-[#e4e5e8]">Emitter {index + 1}</div>
                            <div className="text-[12px] tabular-nums text-[#909296]">{fmtCoords(point)}</div>
                          </div>
                        </div>

                        <div className="flex items-center gap-2">
                          <div className="w-[150px]">
                            <Dropdown
                              value={point.type || 'light'}
                              options={[
                                { value: 'light', label: 'Light' },
                                { value: 'laser', label: 'Laser' },
                                { value: 'smoke', label: 'Smoke' },
                                { value: 'sparks', label: 'Sparks' }
                              ]}
                              onChange={(v) => {
                                const next = [...draft.effectPoints];
                                next[index] = { ...point, type: v };
                                patch({ effectPoints: next });
                              }}
                            />
                          </div>
                          <IconButton
                            icon={FiTrash2}
                            tone="danger"
                            label="Remove this emitter"
                            onClick={() =>
                              patch({ effectPoints: draft.effectPoints.filter((_, i) => i !== index) })
                            }
                          />
                        </div>
                      </div>
                    ))}
                  </div>
                )}
              </div>
            )}
          </motion.div>
        </AnimatePresence>
        </div>
      </div>

      {error ? (
        <div className="border-t border-[#4a2a2d] bg-[#2b1d1f] px-5 py-3">
          <p className="text-[13px] font-medium text-ox-danger">{error}</p>
        </div>
      ) : null}

      <div className="flex h-[74px] shrink-0 items-center justify-end gap-2.5 border-t border-line bg-[#141517] px-5">
        <Button onClick={onClose} disabled={busy}>
          Cancel
        </Button>
        <Button variant="primary" icon={FiFlag} onClick={submit} disabled={busy}>
          {busy ? 'Saving' : isNew ? 'Create booth' : 'Save changes'}
        </Button>
      </div>
    </div>
  );
}
