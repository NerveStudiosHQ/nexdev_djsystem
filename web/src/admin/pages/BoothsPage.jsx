import { useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import {
  FiPlus,
  FiEdit2,
  FiTrash2,
  FiMusic,
  FiMapPin,
  FiVolume2,
  FiZap,
  FiDatabase,
  FiFileText
} from 'react-icons/fi';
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

function Dot() {
  return <span className="h-1 w-1 shrink-0 rounded-full bg-zinc-600" />;
}

export default function BoothsPage() {
  const { booths, busy } = useAdmin();
  const [editing, setEditing] = useState(null);
  const [confirming, setConfirming] = useState(null);

  const handleDelete = async () => {
    if (!confirming) return;
    await adminActions.remove(confirming.id);
    setConfirming(null);
  };

  return (
    <>
      <div className="flex items-center justify-between border-b border-[#2c2e33] px-7 py-5">
        <div className="flex items-center gap-3">
          <div className="flex h-11 w-11 items-center justify-center rounded-ox border border-[#373a40] bg-[#25262b]">
            <FiMusic className="h-5 w-5 text-white" />
          </div>
          <div>
            <h2 className="text-[22px] font-bold leading-tight text-white">Dj booths</h2>
            <span className="text-[14px] text-zinc-400">
              {booths.length} {booths.length === 1 ? 'booth' : 'booths'}
            </span>
          </div>
        </div>

        <Button variant="primary" icon={FiPlus} onClick={() => setEditing('new')}>
          Create booth
        </Button>
      </div>

      <div className="dj-scroll flex-1 px-7 py-6">
        {booths.length === 0 ? (
          <EmptyState
            icon={FiMusic}
            title="No booths yet"
            hint="Create one and place it where you want players to dj. Booths created here are saved to the database and survive a restart."
            action={
              <Button variant="primary" icon={FiPlus} onClick={() => setEditing('new')}>
                Create the first booth
              </Button>
            }
          />
        ) : (
          <motion.div variants={staggerContainer(0.05)} initial="hidden" animate="show" className="space-y-2">
            <AnimatePresence>
              {booths.map((booth) => {
                const points = Array.isArray(booth.soundPoints) ? booth.soundPoints.length : 0;
                const emitters = Array.isArray(booth.effectPoints) ? booth.effectPoints.length : 0;
                const mode = (booth.permissions && booth.permissions.mode) || 'open';
                const range = (booth.audio && booth.audio.distance) || 0;

                return (
                  <motion.div
                    key={booth.id}
                    layout
                    variants={fadeUp}
                    exit={rowExit}
                    className="ox-card ox-card-hover flex items-center justify-between px-4 py-3.5"
                  >
                    <div className="flex min-w-0 items-center gap-3.5">
                      <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-ox border border-[#373a40] bg-[#2c2e33]">
                        <FiMusic className="h-5 w-5 text-white" />
                      </div>

                      <div className="min-w-0">
                        <div className="flex items-center gap-2">
                          <span className="truncate text-[16px] font-semibold text-white">{booth.label}</span>

                          <span
                            className="flex shrink-0 items-center gap-1 rounded-ox-sm border border-[#373a40] bg-[#2c2e33] px-1.5 py-0.5 text-[11px] font-medium text-zinc-400"
                            title={
                              booth.persistent
                                ? 'Stored in the database — editable and deletable here'
                                : 'Defined in config/locations.lua — edit the file to change it'
                            }
                          >
                            {booth.persistent ? (
                              <FiDatabase className="h-3 w-3" />
                            ) : (
                              <FiFileText className="h-3 w-3" />
                            )}
                            {booth.persistent ? 'Database' : 'Config'}
                          </span>
                        </div>

                        <div className="mt-1 flex flex-wrap items-center gap-2 text-[13px] text-zinc-400">
                          <span className="font-mono text-[12px]">{booth.id}</span>
                          <Dot />
                          <span>{MODE_LABELS[mode] || mode}</span>
                          <Dot />
                          <span className="flex items-center gap-1">
                            <FiVolume2 className="h-3 w-3" />
                            <span className="tabular-nums">{points}</span>
                          </span>
                          <Dot />
                          <span className="flex items-center gap-1">
                            <FiZap className="h-3 w-3" />
                            <span className="tabular-nums">{emitters}</span>
                          </span>
                          <Dot />
                          <span className="tabular-nums">{Math.round(range)} m</span>
                        </div>
                      </div>
                    </div>

                    <div className="flex shrink-0 items-center gap-2">
                      <IconButton
                        icon={FiMapPin}
                        label="Teleport to this booth"
                        onClick={() => adminActions.teleport(booth.id)}
                      />
                      <Button icon={FiEdit2} onClick={() => setEditing(booth)}>
                        Edit
                      </Button>
                      <IconButton
                        icon={FiTrash2}
                        tone="danger"
                        label={
                          booth.persistent
                            ? 'Delete this booth'
                            : 'Config booths cannot be deleted here'
                        }
                        disabled={!booth.persistent}
                        onClick={() => setConfirming(booth)}
                      />
                    </div>
                  </motion.div>
                );
              })}
            </AnimatePresence>
          </motion.div>
        )}
      </div>

      <BoothModal
        open={!!editing}
        booth={editing && editing !== 'new' ? editing : null}
        onClose={() => setEditing(null)}
      />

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
    </>
  );
}
