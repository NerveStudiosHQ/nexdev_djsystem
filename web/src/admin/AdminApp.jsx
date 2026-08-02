import { useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { FiGrid, FiMusic, FiShield, FiX, FiCrosshair } from 'react-icons/fi';
import { spring } from '../lib/motion.js';
import { useEscapeClose } from '../lib/escape.js';
import { useModalDepth } from '../lib/layers.js';
import { adminActions, useAdmin } from './state.js';
import OverviewPage from './pages/OverviewPage.jsx';
import BoothsPage from './pages/BoothsPage.jsx';

const PAGES = [
  { id: 'overview', icon: FiGrid, label: 'Overview' },
  { id: 'booths', icon: FiMusic, label: 'Booths' }
];

function TopNav({ current, onSwitch }) {
  const idx = Math.max(0, PAGES.findIndex((p) => p.id === current));

  return (
    <nav className="relative flex h-12 rounded-ox border border-[#2c2e33] bg-[#1a1b1e] p-1">
      <span
        className="absolute bottom-1 left-1 top-1 rounded-[6px] bg-[#373a40] shadow-[0_1px_3px_rgba(0,0,0,0.35)] transition-transform duration-200 ease-out"
        style={{ width: `calc((100% - 8px) / ${PAGES.length})`, transform: `translateX(${idx * 100}%)` }}
      />
      {PAGES.map((page) => {
        const Icon = page.icon;
        const active = current === page.id;
        return (
          <button
            key={page.id}
            type="button"
            onClick={() => onSwitch(page.id)}
            className={`relative z-10 flex w-[150px] items-center justify-center gap-2 rounded-[6px] text-[14px] font-semibold transition-colors ${
              active ? 'text-white' : 'text-[#909296] hover:text-[#c1c2c5]'
            }`}
          >
            <Icon className="h-4 w-4" />
            <span className="whitespace-nowrap">{page.label}</span>
          </button>
        );
      })}
    </nav>
  );
}

export default function AdminApp() {
  const [current, setCurrent] = useState('overview');
  const { placing } = useAdmin();
  const modalDepth = useModalDepth();

  useEscapeClose(!placing && modalDepth === 0, () => adminActions.close());

  const hidden = placing || modalDepth > 0;

  return (
    <motion.div
      initial={{ opacity: 0, scale: 0.96, y: 12 }}
      animate={{ opacity: hidden ? 0 : 1, scale: hidden ? 0.98 : 1, y: 0 }}
      exit={{ opacity: 0, scale: 0.97, y: 8 }}
      transition={{ duration: 0.22, ease: [0.16, 1, 0.3, 1] }}
      style={{ pointerEvents: hidden ? 'none' : 'auto' }}
      className="ox-panel relative flex h-[840px] w-[1460px] flex-col overflow-hidden shadow-panel"
    >
      {/* Chrome band matching the elevator panel header: gradient accent tile,
          title over a caption, hairline underneath. */}
      <header className="flex h-[72px] shrink-0 items-center justify-between gap-5 rounded-t-[10px] border-b border-[#2c2e33] bg-[#141517] px-5">
        <div className="flex min-w-0 items-center gap-3.5">
          <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-ox border border-ox-border-light bg-ox-card text-accent">
            <FiMusic className="h-5 w-5" />
          </div>
          <div className="min-w-0">
            <div className="whitespace-nowrap text-lg leading-tight text-text-hi">Booth manager</div>
            <div className="mt-0.5 whitespace-nowrap text-sm text-text-lo">DJ system administration</div>
          </div>
        </div>

        <TopNav current={current} onSwitch={setCurrent} />

        <div className="flex shrink-0 items-center gap-2.5">
          <div className="flex h-11 items-center gap-2 rounded-ox border border-[#373a40] bg-[#25262b] px-3">
            <FiShield className="h-3.5 w-3.5 text-white" />
            <span className="text-[13px] font-semibold text-white">Admin</span>
          </div>
          <motion.button
            type="button"
            whileTap={{ scale: 0.9 }}
            transition={spring}
            onClick={() => adminActions.close()}
            aria-label="Close the booth manager"
            className="flex h-11 w-11 items-center justify-center rounded-ox border border-[#373a40] bg-[#25262b] text-zinc-300 transition-colors hover:border-[#5c5f66] hover:bg-[#2c2e33] hover:text-white"
          >
            <FiX className="h-4 w-4" />
          </motion.button>
        </div>
      </header>

      <div className="relative flex flex-1 flex-col overflow-hidden">
        <AnimatePresence mode="wait">
          <motion.div
            key={current}
            initial={{ opacity: 0, y: 8 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -6 }}
            transition={{ duration: 0.18, ease: [0.16, 1, 0.3, 1] }}
            className="flex h-full flex-1 flex-col overflow-hidden"
          >
            {current === 'overview' && <OverviewPage onGoTo={setCurrent} />}
            {current === 'booths' && <BoothsPage />}
          </motion.div>
        </AnimatePresence>
      </div>
    </motion.div>
  );
}

export function PlacerHint() {
  const { placing } = useAdmin();
  if (!placing) return null;

  return (
    <motion.div
      initial={{ opacity: 0, y: 12 }}
      animate={{ opacity: 1, y: 0 }}
      exit={{ opacity: 0, y: 8 }}
      className="ox-panel pointer-events-none fixed bottom-12 left-1/2 -translate-x-1/2 px-5 py-3.5"
    >
      <div className="flex items-center gap-3">
        <div className="flex h-9 w-9 items-center justify-center rounded-ox border border-[#373a40] bg-[#25262b]">
          <FiCrosshair className="h-4 w-4 text-white" />
        </div>
        <div>
          <p className="text-[14px] font-semibold text-white">Placing in the world</p>
          <p className="text-[12px] text-zinc-400">
            Move to position it, then confirm. The panel comes back when you are done.
          </p>
        </div>
      </div>
    </motion.div>
  );
}
