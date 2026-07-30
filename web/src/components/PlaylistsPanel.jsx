import { useCallback, useEffect, useState } from 'react';
import { truncate } from '../lib/format.js';
import { actions } from '../lib/store.js';
import { Button } from './ui/Button.jsx';
import { Icon } from './ui/Icon.jsx';
import { Modal } from './ui/Modal.jsx';
import { Switch } from './ui/Switch.jsx';
import { Tooltip } from './ui/Tooltip.jsx';
import { cx } from './ui/cx.js';

const NO_PERMISSION = 'You do not have permission to use playlists at this booth';

const MAX_NAME_BYTES = 64;
const NAME_ENCODER = new TextEncoder();

function byteLength(value) {
  return NAME_ENCODER.encode(value).length;
}

function clipToBytes(value, max) {
  if (byteLength(value) <= max) return value;

  const chars = Array.from(value);
  let out = '';
  let used = 0;

  for (let i = 0; i < chars.length; i += 1) {
    const size = byteLength(chars[i]);
    if (used + size > max) break;
    out += chars[i];
    used += size;
  }

  return out;
}

function asRowList(value) {
  if (Array.isArray(value)) return value;
  if (!value || typeof value !== 'object') return null;
  return Object.keys(value).length === 0 ? [] : null;
}

function listFromReply(result) {
  if (!result || typeof result !== 'object') return null;
  return asRowList(result.playlists);
}

function normalizeRow(raw) {
  if (!raw || typeof raw !== 'object') return null;

  const id = Number(raw.id);
  if (!Number.isFinite(id)) return null;

  const declared = Number(raw.count);

  return {
    id,
    name: typeof raw.name === 'string' && raw.name.length > 0 ? raw.name : 'Untitled set',
    owner: typeof raw.owner_name === 'string' ? raw.owner_name : '',
    shared: raw.shared === true || raw.shared === 1 || raw.shared === '1',
    mine: raw.mine === true,
    count: Number.isFinite(declared) && declared > 0 ? declared : 0
  };
}

function mapRows(list) {
  const mapped = [];

  for (let i = 0; i < list.length; i += 1) {
    const row = normalizeRow(list[i]);
    if (row) mapped.push(row);
  }

  mapped.sort((a, b) => {
    if (a.mine !== b.mine) return a.mine ? -1 : 1;
    return a.name.localeCompare(b.name);
  });

  return mapped;
}

function trimTrack(track) {
  return {
    kind: track.kind === 'direct' ? 'direct' : 'youtube',
    id: typeof track.id === 'string' ? track.id : null,
    url: typeof track.url === 'string' ? track.url : '',
    title: typeof track.title === 'string' ? track.title : 'Untitled track',
    thumbnail: typeof track.thumbnail === 'string' ? track.thumbnail : null,
    duration: Number.isFinite(Number(track.duration)) ? Number(track.duration) : 0
  };
}

function collectQueue(state) {
  const out = [];
  if (!state) return out;
  if (state.track) out.push(trimTrack(state.track));
  if (Array.isArray(state.queue)) {
    for (let i = 0; i < state.queue.length; i += 1) out.push(trimTrack(state.queue[i]));
  }
  return out;
}

export function PlaylistsPanel({ state, permissions, settings }) {
  const can = permissions.canPlaylists === true;
  const streamer = settings.streamerMode === true;

  const [status, setStatus] = useState('loading');
  const [rows, setRows] = useState([]);
  const [busyId, setBusyId] = useState(0);

  const [editor, setEditor] = useState(null);
  const [confirmDelete, setConfirmDelete] = useState(null);
  const [saving, setSaving] = useState(false);

  const applyList = useCallback((list) => {
    if (!Array.isArray(list)) return false;
    setRows(mapRows(list));
    setStatus('ready');
    return true;
  }, []);

  const refresh = useCallback(async () => {
    if (!can) {
      setStatus('ready');
      setRows([]);
      return;
    }

    setStatus('loading');
    const result = await actions.playlist('list', {});

    if (!applyList(asRowList(result))) {
      setRows([]);
      setStatus('error');
    }
  }, [can, applyList]);

  useEffect(() => {
    refresh();
  }, [refresh]);

  const queueTracks = collectQueue(state);

  const openCreate = () => {
    setEditor({
      mode: 'create',
      id: 0,
      name: clipToBytes(
        state && state.label ? `${truncate(state.label, 28)} set` : 'New set',
        MAX_NAME_BYTES
      ),
      shared: false,
      count: queueTracks.length
    });
  };

  const openRename = (row) => {
    setEditor({ mode: 'rename', id: row.id, name: row.name, shared: row.shared, count: row.count });
  };

  const openUpdate = (row) => {
    setEditor({ mode: 'update', id: row.id, name: row.name, shared: row.shared, count: row.count });
  };

  const submitEditor = async () => {
    if (!editor || saving) return;

    const name = clipToBytes(editor.name.trim(), MAX_NAME_BYTES);
    if (name.length === 0) return;

    setSaving(true);

    let result;
    if (editor.mode === 'rename') {
      result = await actions.playlist('rename', { id: editor.id, name });
    } else if (editor.mode === 'update') {
      result = await actions.playlist('save', {
        id: editor.id,
        name,
        shared: editor.shared,
        tracks: queueTracks
      });
    } else {
      result = await actions.playlist('save', {
        name,
        shared: editor.shared,
        tracks: queueTracks
      });
    }

    setSaving(false);

    if (!result) {
      actions.pushToast(
        'error',
        editor.mode === 'rename'
          ? 'That set could not be renamed'
          : editor.mode === 'update'
            ? 'That set could not be updated'
            : 'That set could not be saved'
      );
      return;
    }

    setEditor(null);

    if (!applyList(listFromReply(result))) refresh();
  };

  const remove = async (row) => {
    setConfirmDelete(null);
    setBusyId(row.id);
    const result = await actions.playlist('delete', { id: row.id });
    setBusyId(0);
    if (!result) {
      actions.pushToast('error', 'That set could not be deleted');
      return;
    }
    if (!applyList(listFromReply(result))) refresh();
  };

  const load = async (row, mode) => {
    setBusyId(row.id);
    await actions.playlist('load', { id: row.id, mode });
    setBusyId(0);
  };

  const editorMode = editor ? editor.mode : '';
  const nameBytes = editor ? byteLength(editor.name) : 0;
  const mine = rows.filter((row) => row.mine);
  const shared = rows.filter((row) => !row.mine);

  const renderRow = (row) => (
    <li
      key={row.id}
      className={cx(
        'group rounded-xl border border-white/[0.07] bg-white/[0.025] p-2.5',
        'transition-colors duration-150 ease-swift hover:border-white/[0.12] hover:bg-white/[0.05]'
      )}
    >
      <div className="flex items-start gap-2.5">
        <span
          className={cx(
            'flex h-9 w-9 shrink-0 items-center justify-center rounded-lg border',
            row.shared
              ? 'border-accent/30 bg-accent/[0.12] text-accent'
              : 'border-white/10 bg-white/[0.05] text-text-mid'
          )}
        >
          <Icon name={row.shared ? 'crowd' : 'playlists'} size={15} />
        </span>

        <div className="min-w-0 flex-1">
          <p className="truncate text-xs font-semibold text-text-hi">{row.name}</p>

          <p className="mt-0.5 flex flex-wrap items-center gap-x-2 gap-y-0.5 text-2xs text-text-lo">
            <span className="flex items-center gap-1">
              <Icon name="music" size={9} />
              <span className="tabular-nums">
                {row.count} {row.count === 1 ? 'track' : 'tracks'}
              </span>
            </span>

            {row.owner ? (
              <span className="flex min-w-0 items-center gap-1">
                <Icon name="user" size={9} className="shrink-0" />
                <span className={cx('truncate', streamer && 'dj-redact')}>
                  {truncate(row.owner, 20)}
                </span>
              </span>
            ) : null}

            {row.shared ? (
              <span className="rounded border border-accent/25 bg-accent/10 px-1 text-accent">
                Shared
              </span>
            ) : null}
          </p>
        </div>

        {row.mine ? (
          <div className="flex shrink-0 items-center gap-0.5">
            <Button
              variant="ghost"
              size="xs"
              iconOnly
              icon="save"
              label="Update this set"
              tooltip="Update this set with the queue"
              disabled={!can || queueTracks.length === 0}
              reason={!can ? NO_PERMISSION : 'Queue at least one track before updating a set'}
              onClick={() => openUpdate(row)}
            />
            <Button
              variant="ghost"
              size="xs"
              iconOnly
              icon="edit"
              label="Rename this set"
              tooltip="Rename"
              disabled={!can}
              reason={NO_PERMISSION}
              onClick={() => openRename(row)}
            />
            <Button
              variant="ghost"
              size="xs"
              iconOnly
              icon="trash"
              label="Delete this set"
              tooltip="Delete"
              disabled={!can}
              reason={NO_PERMISSION}
              className="hover:text-danger"
              onClick={() => setConfirmDelete(row)}
            />
          </div>
        ) : (
          <Tooltip label="This set belongs to someone else, so it is read only">
            <span className="flex h-6 w-6 items-center justify-center text-text-lo">
              <Icon name="lock" size={12} />
            </span>
          </Tooltip>
        )}
      </div>

      <div className="mt-2 flex items-center gap-1.5">
        <Button
          variant="soft"
          size="xs"
          icon="load"
          disabled={!can || row.count === 0}
          loading={busyId === row.id}
          reason={!can ? NO_PERMISSION : 'This set has no tracks in it'}
          tooltip="Replace the queue with this set"
          onClick={() => load(row, 'replace')}
        >
          Play this set
        </Button>

        <Button
          variant="ghost"
          size="xs"
          icon="plus"
          disabled={!can || row.count === 0}
          reason={!can ? NO_PERMISSION : 'This set has no tracks in it'}
          tooltip="Add this set to the end of the queue"
          onClick={() => load(row, 'append')}
        >
          Append
        </Button>
      </div>
    </li>
  );

  return (
    <div className="flex min-h-0 flex-1 flex-col">
      <div className="flex shrink-0 items-center justify-between gap-2 px-3.5 pt-3">
        <div className="min-w-0">
          <p className="text-xs font-semibold text-text-hi">Saved sets</p>
          <p className="mt-0.5 text-2xs text-text-lo">
            {queueTracks.length > 0
              ? `${queueTracks.length} ${queueTracks.length === 1 ? 'track' : 'tracks'} on the deck right now`
              : 'Nothing on the deck to save yet'}
          </p>
        </div>

        <div className="flex shrink-0 items-center gap-1.5">
          <Button
            variant="ghost"
            size="sm"
            iconOnly
            icon="reset"
            label="Refresh the list"
            tooltip="Refresh"
            loading={status === 'loading'}
            disabled={!can}
            reason={NO_PERMISSION}
            onClick={refresh}
          />
          <Button
            variant="primary"
            size="sm"
            icon="save"
            disabled={!can || queueTracks.length === 0}
            reason={!can ? NO_PERMISSION : 'Queue at least one track before saving a set'}
            tooltip="Save what is on the deck as a new set"
            onClick={openCreate}
          >
            Save queue
          </Button>
        </div>
      </div>

      <div className="dj-scroll mt-2.5 min-h-0 flex-1 px-3 pb-3">
        {!can ? (
          <div className="flex flex-col items-center justify-center px-6 py-10 text-center">
            <span className="mb-3 flex h-12 w-12 items-center justify-center rounded-xl2 border border-white/10 bg-white/[0.04] text-text-lo">
              <Icon name="lock" size={20} />
            </span>
            <p className="text-sm font-medium text-text-hi">Playlists are locked here</p>
            <p className="mt-1 max-w-[250px] text-xs leading-relaxed text-text-mid">
              {NO_PERMISSION}.
            </p>
          </div>
        ) : status === 'loading' ? (
          <ul className="flex flex-col gap-1.5">
            {[0, 1, 2].map((row) => (
              <li key={row} className="rounded-xl border border-white/[0.06] p-2.5">
                <div className="flex items-center gap-2.5">
                  <span className="dj-skeleton h-9 w-9 shrink-0 rounded-lg" />
                  <span className="flex-1">
                    <span className="dj-skeleton block h-3 w-2/5 rounded" />
                    <span className="dj-skeleton mt-1.5 block h-2.5 w-3/5 rounded" />
                  </span>
                </div>
              </li>
            ))}
          </ul>
        ) : status === 'error' ? (
          <div className="flex flex-col items-center justify-center px-6 py-10 text-center">
            <span className="mb-3 flex h-12 w-12 items-center justify-center rounded-xl2 border border-danger/25 bg-danger/10 text-danger">
              <Icon name="warning" size={20} />
            </span>
            <p className="text-sm font-medium text-text-hi">The list did not come back</p>
            <p className="mt-1 max-w-[250px] text-xs leading-relaxed text-text-mid">
              The server did not answer in time. Try again in a moment.
            </p>
            <Button variant="soft" size="sm" icon="reset" className="mt-3" onClick={refresh}>
              Try again
            </Button>
          </div>
        ) : rows.length === 0 ? (
          <div className="flex flex-col items-center justify-center px-6 py-10 text-center">
            <div className="relative mb-4 h-16 w-20">
              <span className="absolute left-0 top-2 h-12 w-14 rounded-lg border border-white/10 bg-white/[0.03]" />
              <span className="absolute left-2.5 top-1 h-12 w-14 rounded-lg border border-white/[0.12] bg-white/[0.05]" />
              <span className="absolute left-5 top-0 flex h-12 w-14 items-center justify-center rounded-lg border border-accent/25 bg-accent/10 text-accent">
                <Icon name="playlists" size={18} />
              </span>
            </div>
            <p className="text-sm font-medium text-text-hi">No saved sets yet</p>
            <p className="mt-1 max-w-[254px] text-xs leading-relaxed text-text-mid">
              Build a queue you like, then save it here so you can drop it back in with one
              click on your next shift.
            </p>
          </div>
        ) : (
          <div className="flex flex-col gap-4">
            {mine.length > 0 ? (
              <section>
                <p className="mb-1.5 px-0.5 text-2xs font-medium text-text-lo">Your sets</p>
                <ul className="flex flex-col gap-1.5">{mine.map(renderRow)}</ul>
              </section>
            ) : null}

            {shared.length > 0 ? (
              <section>
                <p className="mb-1.5 px-0.5 text-2xs font-medium text-text-lo">Shared with you</p>
                <ul className="flex flex-col gap-1.5">{shared.map(renderRow)}</ul>
              </section>
            ) : null}
          </div>
        )}
      </div>

      <Modal
        open={!!editor}
        icon={editorMode === 'rename' ? 'edit' : 'save'}
        title={
          editorMode === 'rename'
            ? 'Rename this set'
            : editorMode === 'update'
              ? 'Update this set?'
              : 'Save the current queue'
        }
        description={
          editorMode === 'rename'
            ? 'Give the set a name your future self will recognise.'
            : editorMode === 'update'
              ? `"${truncate(editor ? editor.name : '', 40)}" will be replaced by the ${queueTracks.length} ${queueTracks.length === 1 ? 'track' : 'tracks'} on the deck. Its old contents are not kept.`
              : `${queueTracks.length} ${queueTracks.length === 1 ? 'track' : 'tracks'} will be stored, in the order they are queued.`
        }
        confirmLabel={
          editorMode === 'rename'
            ? 'Save changes'
            : editorMode === 'update'
              ? 'Update it'
              : 'Save set'
        }
        confirmDisabled={
          !editor ||
          editor.name.trim().length === 0 ||
          (editorMode !== 'rename' && queueTracks.length === 0)
        }
        busy={saving}
        onClose={() => setEditor(null)}
        onConfirm={submitEditor}
      >
        {editor ? (
          <div className="flex flex-col gap-3">
            {
}
            {editor.mode === 'update' ? null : (
              <label className="block">
                <span className="mb-1 flex items-baseline justify-between gap-2 text-xs font-medium text-text-mid">
                  <span>Name</span>
                  <span
                    className={cx(
                      'tabular-nums text-2xs font-normal',
                      nameBytes >= MAX_NAME_BYTES ? 'text-warn' : 'text-text-lo'
                    )}
                  >
                    {nameBytes} of {MAX_NAME_BYTES}
                  </span>
                </span>
                <input
                  type="text"
                  value={editor.name}
                  spellCheck="false"
                  autoComplete="off"
                  onChange={(event) =>
                    setEditor({ ...editor, name: clipToBytes(event.target.value, MAX_NAME_BYTES) })
                  }
                  className="h-9 w-full rounded-lg border border-white/10 bg-black/30 px-2.5 text-sm text-text-hi outline-none transition-colors focus:border-accent/50"
                />
              </label>
            )}

            {editor.mode === 'rename' ? null : (
              <Switch
                checked={editor.shared}
                onChange={(next) => setEditor({ ...editor, shared: next })}
                label="Share with other djs"
                description="Anyone who can use this booth will be able to load it, but not change it."
              />
            )}
          </div>
        ) : null}
      </Modal>

      <Modal
        open={!!confirmDelete}
        tone="danger"
        icon="trash"
        title="Delete this set?"
        description={
          confirmDelete
            ? `"${truncate(confirmDelete.name, 40)}" will be removed for good. Tracks already queued are not affected.`
            : ''
        }
        confirmLabel="Delete it"
        cancelLabel="Keep it"
        onClose={() => setConfirmDelete(null)}
        onConfirm={() => {
          if (confirmDelete) remove(confirmDelete);
        }}
      />
    </div>
  );
}

export default PlaylistsPanel;
