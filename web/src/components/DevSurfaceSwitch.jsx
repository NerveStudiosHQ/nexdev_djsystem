import { FiMusic, FiSliders } from 'react-icons/fi';
import { isBrowser } from '../lib/nui.js';
import { devSetAdminOpen, useAdmin } from '../admin/state.js';
import { actions, useDjStore } from '../lib/store.js';

export function DevSurfaceSwitch() {
  if (!isBrowser) return null;

  const admin = useAdmin();
  const { visible } = useDjStore();

  const showConsole = () => {
    devSetAdminOpen(false);
    if (!visible) actions.devSetVisible(true);
  };

  const showAdmin = () => {
    devSetAdminOpen(true);
  };

  const base =
    'flex items-center gap-2 rounded-ox px-3 h-9 text-[13px] font-semibold transition-colors border';
  const on = 'bg-white text-accent-fg border-white';
  const off = 'bg-[#25262b] text-zinc-300 border-[#373a40] hover:bg-[#2c2e33] hover:text-white';

  return (
    <div className="fixed left-4 top-4 z-[200] flex items-center gap-2 rounded-ox-lg border border-[#2c2e33] bg-[#141517] p-2 shadow-panel">
      <span className="px-1 text-[11px] font-semibold text-[#5c5f66]">Dev preview</span>

      <button type="button" onClick={showConsole} className={`${base} ${!admin.open ? on : off}`}>
        <FiMusic className="h-3.5 w-3.5" />
        DJ console
      </button>

      <button type="button" onClick={showAdmin} className={`${base} ${admin.open ? on : off}`}>
        <FiSliders className="h-3.5 w-3.5" />
        Booth manager
      </button>
    </div>
  );
}

export default DevSurfaceSwitch;
