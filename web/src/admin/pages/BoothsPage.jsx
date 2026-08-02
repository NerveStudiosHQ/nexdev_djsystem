import { useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { Database, FileText, MapPin, Music, Pencil, Plus, Trash2 } from 'lucide-react';
import { Button, IconButton, EmptyState } from '../../components/ui/Primitives.jsx';
import { ConfirmDelete } from '../../components/ui/Alert.jsx';
import { staggerContainer, fadeUp, rowExit } from '../../lib/motion.js';
import { adminActions, useAdmin } from '../state.js';
import BoothModal from '../modals/BoothModal.jsx';

const MODE_LABELS = {
  open: 'Open to everyone',
  any: 'Any matching rule',
  job: 'Job restricted',
  gang: 'Gang restricted',
  identifier: 'Named players',
  ace: 'Ace restricted',
  mixed: 'Mixed rules'
};

/** Label over value, matching the stat tiles on the elevator admin panel. */
function Stat({ label, value }) {
  return (
    <div className="min-w-0 flex-1 rounded-ox border border-ox-border-light bg-ox-surface px-2.5 py-2">
      <div className="truncate text-sm text-text-lo">{label}</div>
      <div className="mt-1 truncate text-lg tabular-nums text-text-hi">{value}</div>
    </div>
  );
}

export default function BoothsPage() {
  const { booths, busy } = useAdmin();
  const [editing, setEditing] = useState(null);
  const [selectedId, setSelectedId] = useState(null);
  const [confirming, setConfirming] = useState(null);

  const handleDelete = async () => {
    if (!confirming) return;
    await adminActions.remove(confirming.id);
    setConfirming(null);
  };

  const selected = booths.find((b) => b.id === selectedId) || booths[0] || null;

  return (
    // Elevator-admin format: persistent sidebar of booths on the left, a
    // content pane on the right that swaps between detail and the inline form.
    <div className="flex min-h-0 flex-1">
      <aside className="flex w-[330px] shrink-0 flex-col border-r border-line bg-ox-bg">
        <div className="flex items-center justify-between px-4 pb-2 pt-3.5">
          <span className="text-md text-text-lo">Booths</span>
          <span className="flex h-[22px] min-w-[22px] items-center justify-center rounded-full border border-ox-border-light bg-ox-card px-1.5 text-2xs tabular-nums text-text-mid">
            {booths.length}
          </span>
        </div>

        <div className="dj-scroll min-h-0 flex-1 px-3 pb-3">
          {booths.map((booth, i) => {
            const active = selected && booth.id === selected.id && !editing;
            return (
              <button
                key={booth.id}
                type="button"
                onClick={() => { setSelectedId(booth.id); setEditing(null); }}
                className={`mb-1.5 flex w-full items-center gap-2.5 rounded-ox border px-2.5 py-2 text-left transition-colors ${
                  active
                    ? 'border-accent/40 bg-accent/[0.13]'
                    : 'border-line bg-ox-surface hover:border-ox-border-light hover:bg-ox-card'
                }`}
              >
                <span
                  className={`flex h-9 w-9 shrink-0 items-center justify-center rounded-ox border text-sm tabular-nums ${
                    active ? 'border-accent/40 bg-accent/[0.12] text-accent' : 'border-ox-border-light bg-ox-card text-text-lo'
                  }`}
                >
                  {String(i + 1).padStart(2, '0')}
                </span>
                <span className="min-w-0 flex-1">
                  <span className={`block truncate text-md ${active ? 'text-accent' : 'text-text-mid'}`}>
                    {booth.label}
                  </span>
                  <span className="block truncate text-sm text-text-lo">
                    {(booth.soundPoints || []).length} points
                    {booth.persistent ? '' : ' · config'}
                  </span>
                </span>
              </button>
            );
          })}
        </div>

        <div className="flex h-[74px] shrink-0 items-center border-t border-line px-3">
          <Button variant="primary" icon={Plus} className="w-full" onClick={() => setEditing('new')}>
            New booth
          </Button>
        </div>
      </aside>

      <div className="flex min-w-0 flex-1 flex-col">
        {editing ? (
          <BoothModal
            open
            booth={editing !== 'new' ? editing : null}
            onClose={() => setEditing(null)}
          />
        ) : (
          <BoothDetail
            booth={selected}
            onEdit={() => setEditing(selected)}
            onDelete={() => setConfirming(selected)}
            onCreate={() => setEditing('new')}
          />
        )}
      </div>


      <ConfirmDelete
        open={!!confirming}
        busy={busy}
        title="Delete this booth?"
        message={
          confirming
            ? `"${confirming.label}" will be removed from the database and every player currently at it will have their session closed. Any playlists saved against it are kept.`
            : ''
        }
        confirmLabel="Delete booth"
        onConfirm={handleDelete}
        onCancel={() => setConfirming(null)}
      />
    </div>
  );
}

/** Right-hand pane when nothing is being edited — the booth's detail view. */
function BoothDetail({ booth, onEdit, onDelete, onCreate }) {
  if (!booth) {
    return (
      <div className="flex flex-1 items-center justify-center px-6">
        <EmptyState
          icon={Music}
          title="Select a booth"
          hint="Pick one from the list to manage its audio, access and effects, or create a new booth."
          action={
            <Button variant="primary" icon={Plus} onClick={onCreate}>
              New booth
            </Button>
          }
        />
      </div>
    );
  }

  const points = Array.isArray(booth.soundPoints) ? booth.soundPoints.length : 0;
  const emitters = Array.isArray(booth.effectPoints) ? booth.effectPoints.length : 0;
  const mode = (booth.permissions && booth.permissions.mode) || 'open';
  const range = (booth.audio && booth.audio.distance) || 0;

  return (
    <>
      <div className="dj-scroll min-h-0 flex-1 px-5 py-4">
        <div className="truncate text-xl leading-tight text-text-hi">{booth.label}</div>

        <div className="mt-2 flex flex-wrap items-center gap-2">
          <span className="flex h-6 items-center gap-1.5 rounded-ox-sm border border-ox-border-light bg-ox-card px-2 text-xs text-text-mid">
            {booth.persistent ? <Database className="h-3 w-3" /> : <FileText className="h-3 w-3" />}
            {booth.persistent ? 'Database' : 'Config'}
          </span>
          <span className="flex h-6 items-center gap-1.5 rounded-ox-sm border border-ox-border-light bg-ox-card px-2 text-xs text-text-mid">
            {MODE_LABELS[mode] || mode}
          </span>
          <span className="font-mono text-xs text-text-lo">{booth.id}</span>
        </div>

        <div className="mt-4 flex gap-2.5">
          <Stat label="Sound points" value={points} />
          <Stat label="Effect emitters" value={emitters} />
          <Stat label="Range" value={`${Math.round(range)} m`} />
        </div>
      </div>

      <div className="flex h-[74px] shrink-0 items-center justify-between gap-3 border-t border-line bg-ox-bg px-5">
        <Button variant="danger" icon={Trash2} disabled={!booth.persistent} onClick={onDelete}>
          Delete
        </Button>
        <div className="flex items-center gap-2">
          <IconButton
            icon={MapPin}
            label="Teleport to this booth"
            onClick={() => adminActions.teleport(booth.id)}
          />
          <Button variant="primary" icon={Pencil} onClick={onEdit}>
            Edit
          </Button>
        </div>
      </div>
    </>
  );
}
