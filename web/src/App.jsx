import { useEffect, useMemo, useRef, useState } from 'react';
import { actions, useDjStore } from './lib/store.js';
import { fetchNui } from './lib/nui.js';
import { Panel } from './components/Panel.jsx';
import { Header } from './components/Header.jsx';
import { NavRail } from './components/NavRail.jsx';
import { Deck } from './components/deck/Deck.jsx';
import { QueuePanel } from './components/QueuePanel.jsx';
import { PlaylistsPanel } from './components/PlaylistsPanel.jsx';
import { SoundboardPanel } from './components/SoundboardPanel.jsx';
import { EffectsPanel } from './components/EffectsPanel.jsx';
import { Toasts } from './components/Toasts.jsx';
import { Icon } from './components/ui/Icon.jsx';
import AdminApp, { PlacerHint } from './admin/AdminApp.jsx';
import { useAdmin } from './admin/state.js';
import { DevSurfaceSwitch } from './components/DevSurfaceSwitch.jsx';

const EXIT_MS = 150;

const HEARTBEAT_MS = 3000;

const TAB_KEYS = ['queue', 'playlists', 'soundboard', 'effects'];

function countActiveEffects(state) {
  if (!state || !state.effects || typeof state.effects !== 'object') return 0;
  if (state.effects.enabled === false) return 0;

  const groups = ['lights', 'lasers', 'smoke', 'sparks', 'strobe'];
  let total = 0;

  for (let i = 0; i < groups.length; i += 1) {
    const group = state.effects[groups[i]];
    if (group && typeof group === 'object' && group.enabled === true) total += 1;
  }

  return total;
}

function Connecting() {
  return (
    <div className="flex min-h-[220px] flex-col items-center justify-center px-6 py-10 text-center">
      <span className="mb-3 flex h-12 w-12 items-center justify-center rounded-xl2 border border-white/10 bg-white/[0.04] text-accent">
        <Icon name="spinner" size={20} className="animate-spin" />
      </span>
      <p className="text-sm font-medium text-text-hi">Opening the booth</p>
      <p className="mt-1 max-w-[250px] text-xs leading-relaxed text-text-mid">
        Waiting for the server to hand over the state of this location.
      </p>
    </div>
  );
}

export function App() {
  const { visible, state, permissions, settings, toasts } = useDjStore();
  const admin = useAdmin();

  const [tab, setTab] = useState('queue');
  const [mounted, setMounted] = useState(visible);
  const [closing, setClosing] = useState(false);
  const exitTimer = useRef(0);

  useEffect(() => {
    if (visible) {
      if (exitTimer.current) {
        clearTimeout(exitTimer.current);
        exitTimer.current = 0;
      }
      setClosing(false);
      setMounted(true);
      return undefined;
    }

    if (!mounted) return undefined;

    setClosing(true);
    exitTimer.current = setTimeout(() => {
      exitTimer.current = 0;
      setMounted(false);
      setClosing(false);
    }, settings.reduceMotion ? 0 : EXIT_MS);

    return () => {
      if (exitTimer.current) {
        clearTimeout(exitTimer.current);
        exitTimer.current = 0;
      }
    };
  }, [visible, mounted, settings.reduceMotion]);

  useEffect(() => {
    if (!visible) return undefined;

    fetchNui('ui:heartbeat', {});
    const id = setInterval(() => {
      fetchNui('ui:heartbeat', {});
    }, HEARTBEAT_MS);

    return () => clearInterval(id);
  }, [visible]);

  useEffect(() => {
    if (!visible) return undefined;

    const onKeyDown = (event) => {
      if (!event || event.key !== 'Escape') return;

      const target = event.target;
      const tag = target && target.tagName ? String(target.tagName).toLowerCase() : '';
      if (tag === 'input' || tag === 'textarea' || tag === 'select') return;
      if (target && target.isContentEditable) return;

      event.preventDefault();
      actions.close();
    };

    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [visible]);

  const tabs = useMemo(() => {
    const queue = state && Array.isArray(state.queue) ? state.queue.length : 0;
    const pads = state && Array.isArray(state.soundboard) ? state.soundboard.length : 0;

    const boardOff = !!state && state.soundboardEnabled === false;

    return [
      {
        key: 'queue',
        label: 'Queue',
        icon: 'queue',
        badge: queue
      },
      {
        key: 'playlists',
        label: 'Playlists',
        icon: 'playlists',
        disabled: !permissions.canPlaylists,
        reason: 'Playlists are not available to you at this booth'
      },
      {
        key: 'soundboard',
        label: 'Soundboard',
        icon: 'soundboard',
        badge: boardOff ? 0 : pads,
        disabled: boardOff || pads === 0,
        reason: 'This booth has no soundboard configured'
      },
      {
        key: 'effects',
        label: 'Effects',
        icon: 'effects',
        badge: countActiveEffects(state)
      }
    ];
  }, [state, permissions]);

  useEffect(() => {
    if (TAB_KEYS.indexOf(tab) === -1) {
      setTab('queue');
      return;
    }
    for (let i = 0; i < tabs.length; i += 1) {
      if (tabs[i].key === tab && tabs[i].disabled) {
        setTab('queue');
        return;
      }
    }
  }, [tab, tabs]);

  if (admin.open) {
    return (
      <>
        <AdminApp />
        <PlacerHint />
        <Toasts toasts={toasts} />
        <DevSurfaceSwitch />
      </>
    );
  }

  if (!mounted) {
    return <DevSurfaceSwitch />;
  }

  const ready = !!state;

  return (
    <>
      <Panel settings={settings} closing={closing}>
        <Header state={state} permissions={permissions} settings={settings} />

        {ready ? (
          <div className="flex min-h-0 flex-1">
            <NavRail tabs={tabs} value={tab} onChange={setTab} />

            <div className="flex min-h-0 w-[452px] shrink-0 flex-col border-r border-[#2c2e33]">
              <Deck state={state} permissions={permissions} settings={settings} />
            </div>

            <div className="flex min-h-0 min-w-0 flex-1 flex-col">
              {tab === 'queue' ? (
                <QueuePanel state={state} permissions={permissions} settings={settings} />
              ) : null}

              {tab === 'playlists' ? (
                <PlaylistsPanel state={state} permissions={permissions} settings={settings} />
              ) : null}

              {tab === 'soundboard' ? (
                <SoundboardPanel
                  state={state}
                  permissions={permissions}
                  active={tab === 'soundboard'}
                />
              ) : null}

              {tab === 'effects' ? (
                <EffectsPanel state={state} permissions={permissions} settings={settings} />
              ) : null}
            </div>
          </div>
        ) : (
          <Connecting />
        )}
      </Panel>

      <Toasts toasts={toasts} />
      <DevSurfaceSwitch />
    </>
  );
}

export default App;
