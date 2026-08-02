import { useMemo, useState } from 'react';
import { HIDDEN_LABEL, formatTime, maskTitle, truncate } from '../lib/format.js';
import { actions } from '../lib/store.js';
import { Button } from './ui/Button.jsx';
import { Icon } from './ui/Icon.jsx';
import { Modal } from './ui/Modal.jsx';
import { Tooltip } from './ui/Tooltip.jsx';
import { cx } from './ui/cx.js';

const MAX_URL = 512;
const YT_ID = /^[A-Za-z0-9_-]{11}$/;

const YT_HOSTS = [
  'youtube.com',
  'www.youtube.com',
  'm.youtube.com',
  'music.youtube.com',
  'youtu.be',
  'www.youtube-nocookie.com'
];

const MEDIA_EXTENSIONS = ['.mp3', '.ogg', '.wav', '.m4a', '.aac', '.flac', '.opus', '.webm'];

const PRIVATE_PREFIXES = ['127.', '10.', '0.', '169.254.', '192.168.'];

const NO_PERMISSION = 'You do not have permission to manage the queue at this booth';

function isBlockedHost(host) {
  if (!host) return true;
  if (host === 'localhost' || host === '::1' || host === '[::]' || host === '169.254.169.254') return true;
  if (host.length > 6 && host.endsWith('.local')) return true;
  if (host.length > 9 && host.endsWith('.internal')) return true;
  if (host.charAt(0) === '[') return true;

  for (let i = 0; i < PRIVATE_PREFIXES.length; i += 1) {
    if (host.indexOf(PRIVATE_PREFIXES[i]) === 0) return true;
  }

  if (host.indexOf('fc') === 0 || host.indexOf('fd') === 0 || host.indexOf('fe80') === 0) {
    if (host.indexOf(':') !== -1) return true;
  }

  const octets = host.split('.');
  if (octets.length === 4 && /^\d+$/.test(octets[0]) && /^\d+$/.test(octets[1])) {
    const first = Number(octets[0]);
    const second = Number(octets[1]);
    if (first === 172 && second >= 16 && second <= 31) return true;
    if (first === 100 && second >= 64 && second <= 127) return true;
  }

  return false;
}

function youtubeIdFrom(url) {
  const host = url.hostname.toLowerCase();
  const segments = url.pathname.split('/').filter((part) => part.length > 0);

  if (host === 'youtu.be') {
    return segments.length > 0 && YT_ID.test(segments[0]) ? segments[0] : null;
  }

  const query = url.searchParams.get('v');
  if (query && YT_ID.test(query)) return query;

  if (segments.length >= 2 && ['embed', 'shorts', 'live'].indexOf(segments[0]) !== -1) {
    return YT_ID.test(segments[1]) ? segments[1] : null;
  }

  return null;
}

export function validateUrl(raw) {
  const value = typeof raw === 'string' ? raw.trim() : '';

  if (value.length === 0) return { ok: false, empty: true };
  if (value.length > MAX_URL) {
    return { ok: false, error: `That link is longer than ${MAX_URL} characters` };
  }
  if (/[\s\u0000-\u001F\u007F]/.test(value)) {
    return { ok: false, error: 'A link cannot contain spaces or control characters' };
  }
  if (value.indexOf('@') !== -1 && /^[^/]*@/.test(value.replace(/^https?:\/\//i, ''))) {
    return { ok: false, error: 'Links that carry a username or password are not accepted' };
  }

  let candidate = value;
  if (!/^[a-zA-Z][a-zA-Z0-9+.\-]*:\/\//.test(value)) {
    if (/^[a-zA-Z][a-zA-Z0-9+.\-]*:/.test(value)) {
      return { ok: false, error: 'Only https links are accepted' };
    }
    candidate = `https://${value}`;
  }

  let url;
  try {
    url = new URL(candidate);
  } catch (err) {
    return { ok: false, error: 'That does not look like a link' };
  }

  if (url.protocol !== 'https:') {
    return { ok: false, error: 'Only https links are accepted' };
  }
  if (url.username || url.password) {
    return { ok: false, error: 'Links that carry a username or password are not accepted' };
  }

  const host = url.hostname.toLowerCase();
  if (isBlockedHost(host)) {
    return { ok: false, error: 'That host is not allowed' };
  }

  if (YT_HOSTS.indexOf(host) !== -1) {
    const id = youtubeIdFrom(url);
    if (!id) {
      return { ok: false, error: 'That YouTube link does not contain a video id' };
    }
    return { ok: true, kind: 'youtube', id, url: `https://www.youtube.com/watch?v=${id}` };
  }

  const path = url.pathname.toLowerCase();
  let extension = '';
  for (let i = 0; i < MEDIA_EXTENSIONS.length; i += 1) {
    const suffix = MEDIA_EXTENSIONS[i];
    if (path.length > suffix.length && path.slice(-suffix.length) === suffix) {
      extension = suffix;
      break;
    }
  }

  if (!extension) {
    return {
      ok: false,
      error: 'Use a YouTube link, or a direct https link ending in mp3, ogg, wav, m4a, aac, flac, opus or webm'
    };
  }

  const labels = host.split('.');
  const tld = labels[labels.length - 1];
  if (labels.length < 2 || !/^[a-z]{2,}$/.test(tld)) {
    return { ok: false, error: 'That host is not allowed' };
  }

  return { ok: true, kind: 'direct', id: null, url: url.href };
}

function RowArt({ track, redact }) {
  const [failed, setFailed] = useState(false);

  const source =
    !failed && typeof track.thumbnail === 'string' && /^https?:\/\/|^data:image\//.test(track.thumbnail)
      ? track.thumbnail
      : !failed && track.kind === 'youtube' && YT_ID.test(String(track.id))
        ? `https://i.ytimg.com/vi/${track.id}/default.jpg`
        : null;

  return (
    <span className="relative block h-14 w-14 shrink-0 overflow-hidden rounded-ox border border-white/10 bg-bg-700">
      {source ? (
        <img
          src={source}
          alt=""
          draggable="false"
          onError={() => setFailed(true)}
          className={cx('dj-drag-none h-full w-full object-cover', redact && 'dj-redact')}
        />
      ) : (
        <span
          className="flex h-full w-full items-center justify-center text-white/60"
          style={{
            backgroundImage:
              'linear-gradient(135deg, rgb(var(--accent-rgb) / 0.4) 0%, rgba(13,15,20,0.9) 80%)'
          }}
        >
          <Icon name="music" size={16} />
        </span>
      )}
    </span>
  );
}

function EmptyQueue({ can }) {
  return (
    <div className="flex flex-col items-center justify-center px-6 py-9 text-center">
      <div className="relative mb-4 h-20 w-20">
        <span className="absolute inset-0 rounded-full border border-white/10 bg-bg-700" />
        <span className="absolute inset-2 rounded-full border border-white/[0.07]" />
        <span className="absolute inset-4 rounded-full border border-white/[0.07]" />
        <span
          className="absolute inset-[30%] rounded-full"
          style={{
            backgroundImage:
              'linear-gradient(135deg, rgb(var(--accent-rgb) / 0.9) 0%, rgb(var(--accent-rgb) / 0.35) 100%)'
          }}
        />
        <span className="absolute left-1/2 top-1/2 h-1.5 w-1.5 -translate-x-1/2 -translate-y-1/2 rounded-full bg-bg-900" />
        <span
          className="absolute inset-0 rounded-full"
          style={{
            backgroundImage:
              'linear-gradient(150deg, rgba(255,255,255,0.14) 0%, rgba(255,255,255,0) 42%)'
          }}
        />
      </div>

      <p className="text-lg text-text-hi">The queue is empty</p>
      <p className="mt-1.5 max-w-[300px] text-sm leading-relaxed text-text-mid">
        {can
          ? 'Paste a YouTube link or a direct audio link above and it will drop straight onto the deck.'
          : 'Only the DJ on the decks can add tracks to this booth right now.'}
      </p>
    </div>
  );
}

export function QueuePanel({ state, permissions, settings }) {
  const can = permissions.canManageQueue === true;
  const streamer = settings.streamerMode === true;

  const queue = state && Array.isArray(state.queue) ? state.queue : [];

  const [draft, setDraft] = useState('');
  const [busy, setBusy] = useState(false);
  const [confirmClear, setConfirmClear] = useState(false);

  const check = useMemo(() => validateUrl(draft), [draft]);

  const totals = useMemo(() => {
    let seconds = 0;
    let unknown = 0;
    for (let i = 0; i < queue.length; i += 1) {
      const value = Number(queue[i].duration);
      if (Number.isFinite(value) && value > 0) seconds += value;
      else unknown += 1;
    }
    return { seconds, unknown };
  }, [queue]);

  const submit = async () => {
    if (!can || busy || !check.ok) return;
    setBusy(true);
    const result = await actions.queueAdd(check.url);
    setBusy(false);
    if (result) setDraft('');
  };

  const pasteFromClipboard = async () => {
    if (!can) return;
    try {
      if (!navigator.clipboard || typeof navigator.clipboard.readText !== 'function') {
        throw new Error('unavailable');
      }
      const text = await navigator.clipboard.readText();
      if (typeof text === 'string' && text.trim().length > 0) {
        setDraft(text.trim().slice(0, MAX_URL));
        return;
      }
      actions.pushToast('info', 'The clipboard is empty');
    } catch (err) {
      actions.pushToast('info', 'Press Ctrl and V to paste into the field');
    }
  };

  return (
    <div className="flex min-h-0 flex-1 flex-col">
      <div className="shrink-0 px-3.5 pt-3">
        <div
          className={cx(
            'flex items-center gap-1.5 rounded-xl border bg-black/25 p-1.5 transition-colors duration-150',
            check.error && !check.empty
              ? 'border-danger/40'
              : check.ok
                ? 'border-ok/[0.35]'
                : 'border-white/[0.08] focus-within:border-accent/[0.45]'
          )}
        >
          <span className="pl-1.5 text-text-lo">
            <Icon name="link" size={14} />
          </span>

          <input
            type="text"
            value={draft}
            disabled={!can}
            spellCheck="false"
            autoComplete="off"
            maxLength={MAX_URL}
            placeholder={can ? 'Paste a YouTube or direct audio link' : 'Queueing is locked here'}
            aria-label="Link to add to the queue"
            aria-invalid={check.error ? 'true' : 'false'}
            onChange={(event) => setDraft(event.target.value)}
            onKeyDown={(event) => {
              if (event.key === 'Enter') {
                event.preventDefault();
                submit();
              } else if (event.key === 'Escape' && draft.length > 0) {
                event.preventDefault();
                event.stopPropagation();
                setDraft('');
              }
            }}
            className={cx(
              'min-w-0 flex-1 bg-transparent text-md text-text-hi outline-none placeholder:text-text-lo',
              streamer && draft.length > 0 && 'dj-redact',
              !can && 'cursor-not-allowed'
            )}
          />

          <Button
            variant="ghost"
            size="md"
            iconOnly
            icon="paste"
            label="Paste from the clipboard"
            tooltip="Paste from the clipboard"
            disabled={!can}
            reason={NO_PERMISSION}
            onClick={pasteFromClipboard}
          />

          <Button
            variant={check.ok ? 'primary' : 'soft'}
            size="md"
            icon="plus"
            label="Add to queue"
            disabled={!can || !check.ok}
            loading={busy}
            reason={!can ? NO_PERMISSION : check.empty ? 'Paste a link first' : check.error}
            onClick={submit}
          >
            Add
          </Button>
        </div>

        <div className="mt-2 flex min-h-[18px] items-center gap-1.5 px-1 text-sm">
          {check.error ? (
            <span className="flex items-center gap-1.5 text-danger">
              <Icon name="warning" size={11} className="shrink-0" />
              <span className="leading-snug">{check.error}</span>
            </span>
          ) : check.ok ? (
            <span className="flex items-center gap-1.5 text-ok">
              <Icon name="success" size={11} className="shrink-0" />
              <span className="leading-snug">
                {check.kind === 'youtube'
                  ? `YouTube video ${check.id} — press enter to queue it`
                  : 'Direct audio link — press enter to queue it'}
              </span>
            </span>
          ) : (
            <span className="leading-snug text-text-lo">
              YouTube links, or https links ending in mp3, ogg, wav, m4a, aac, flac, opus or webm.
            </span>
          )}
        </div>
      </div>

      <div className="mt-2.5 flex shrink-0 items-center justify-between gap-2 px-3.5">
        <div className="flex min-w-0 items-center gap-2">
          <span className="text-lg text-text-hi">Up next</span>
          <span className="rounded-ox-sm border border-ox-border-light bg-ox-card px-2 py-0.5 text-sm tabular-nums text-text-mid">
            {queue.length}
          </span>
          {totals.seconds > 0 ? (
            <span className="flex items-center gap-1.5 text-sm tabular-nums text-text-lo">
              <Icon name="timer" size={10} />
              {totals.unknown > 0 ? 'over ' : ''}
              {formatTime(totals.seconds)}
            </span>
          ) : null}
        </div>

        <Button
          variant="ghost"
          size="md"
          icon="trash"
          label="Clear the queue"
          disabled={!can || queue.length === 0}
          reason={!can ? NO_PERMISSION : 'There is nothing in the queue to clear'}
          tooltip="Remove every track from the queue"
          className="hover:text-danger"
          onClick={() => setConfirmClear(true)}
        >
          Clear
        </Button>
      </div>

      <div className="dj-scroll mt-1.5 min-h-0 flex-1 px-2 pb-3">
        {queue.length === 0 ? (
          <EmptyQueue can={can} />
        ) : (
          <ul className="flex flex-col gap-1.5">
            {queue.map((entry, index) => (
              // Same row treatment as an elevator floor: raised card surface,
              // hairline border, accent-tinted border on hover.
              <li
                key={`${entry.uid}-${index}`}
                className={cx(
                  'group relative flex items-center gap-3.5 rounded-ox border border-ox-border-light bg-ox-card px-3 py-2.5',
                  'shadow-[inset_0_1px_0_rgba(255,255,255,0.03)] transition-colors duration-150 ease-swift',
                  'hover:border-accent/40 hover:bg-ox-elevated'
                )}
              >
                <span className="w-6 shrink-0 text-center text-md tabular-nums text-text-lo">
                  {index + 1}
                </span>

                <RowArt track={entry} redact={streamer} />

                <div className="min-w-0 flex-1 overflow-hidden">
                  <Tooltip label={streamer ? HIDDEN_LABEL : truncate(entry.url, 78)}>
                    <span className="block w-full truncate text-md text-text-hi">
                      {maskTitle(entry.title, streamer)}
                    </span>
                  </Tooltip>

                  <span className="mt-1 flex items-center gap-1.5 text-sm text-text-lo">
                    <Icon name={entry.kind === 'direct' ? 'link' : 'youtube'} size={9} />
                    {entry.addedBy ? (
                      <span className={cx('max-w-[110px] truncate', streamer && 'dj-redact')}>
                        {entry.addedBy}
                      </span>
                    ) : (
                      <span>Unknown</span>
                    )}
                    {entry.duration > 0 ? (
                      <span className="tabular-nums">· {formatTime(entry.duration)}</span>
                    ) : null}
                  </span>
                </div>

                <div className="flex shrink-0 items-center gap-0.5 opacity-0 transition-opacity duration-150 group-hover:opacity-100 focus-within:opacity-100">
                  <Button
                    variant="ghost"
                    size="md"
                    iconOnly
                    icon="play-circle"
                    label="Play this track now"
                    tooltip="Play now"
                    disabled={!can}
                    reason={NO_PERMISSION}
                    onClick={() => actions.queueOp('playnow', index)}
                  />
                  <Button
                    variant="ghost"
                    size="md"
                    iconOnly
                    icon="up"
                    label="Move this track up"
                    tooltip="Move up"
                    disabled={!can || index === 0}
                    reason={!can ? NO_PERMISSION : 'This is already the next track'}
                    onClick={() => actions.queueOp('move', index, index - 1)}
                  />
                  <Button
                    variant="ghost"
                    size="md"
                    iconOnly
                    icon="down"
                    label="Move this track down"
                    tooltip="Move down"
                    disabled={!can || index === queue.length - 1}
                    reason={!can ? NO_PERMISSION : 'This is already the last track'}
                    onClick={() => actions.queueOp('move', index, index + 1)}
                  />
                  <Button
                    variant="ghost"
                    size="md"
                    iconOnly
                    icon="trash"
                    label="Remove this track"
                    tooltip="Remove"
                    disabled={!can}
                    reason={NO_PERMISSION}
                    className="hover:text-danger"
                    onClick={() => actions.queueOp('remove', index)}
                  />
                </div>
              </li>
            ))}
          </ul>
        )}
      </div>

      <Modal
        open={confirmClear}
        tone="danger"
        icon="trash"
        title="Clear the whole queue?"
        description={`${queue.length} ${queue.length === 1 ? 'track' : 'tracks'} will be removed. The track on the deck keeps playing.`}
        confirmLabel="Clear the queue"
        cancelLabel="Keep it"
        onClose={() => setConfirmClear(false)}
        onConfirm={() => {
          setConfirmClear(false);
          actions.queueOp('clear');
        }}
      />
    </div>
  );
}

export default QueuePanel;
