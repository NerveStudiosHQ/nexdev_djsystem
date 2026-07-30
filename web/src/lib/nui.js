import { useEffect, useRef } from 'react';

const FALLBACK_RESOURCE = 'nexdev_djsystem';

function detectResource() {
  if (typeof window === 'undefined') return FALLBACK_RESOURCE;
  if (typeof window.GetParentResourceName !== 'function') return FALLBACK_RESOURCE;
  try {
    const name = window.GetParentResourceName();
    return typeof name === 'string' && name.length > 0 ? name : FALLBACK_RESOURCE;
  } catch (err) {
    return FALLBACK_RESOURCE;
  }
}

export const RESOURCE = detectResource();

export const isBrowser =
  typeof window === 'undefined' || typeof window.GetParentResourceName !== 'function';

const FETCH_TIMEOUT_MS = 10000;

export async function fetchNui(name, data) {
  if (typeof name !== 'string' || name.length === 0) return null;

  const payload = data && typeof data === 'object' ? data : {};

  if (isBrowser) {
    const dev = typeof window !== 'undefined' ? window.__DJ_DEV_NUI__ : null;
    if (typeof dev === 'function') {
      try {
        return await dev(name, payload);
      } catch (err) {
        console.warn('[nexdev_djsystem] dev nui handler failed for', name, err);
        return null;
      }
    }
    return null;
  }

  let body;
  try {
    body = JSON.stringify(payload);
  } catch (err) {
    console.error('[nexdev_djsystem] could not serialise payload for', name, err);
    return null;
  }

  const controller = typeof AbortController === 'function' ? new AbortController() : null;
  const timer = controller
    ? setTimeout(() => {
        try {
          controller.abort();
        } catch (err) {}
      }, FETCH_TIMEOUT_MS)
    : null;

  try {
    const response = await fetch(`https://${RESOURCE}/${name}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body,
      signal: controller ? controller.signal : undefined
    });

    if (!response || !response.ok) return null;

    const text = await response.text();
    if (!text) return null;

    try {
      return JSON.parse(text);
    } catch (err) {
      return null;
    }
  } catch (err) {
    return null;
  } finally {
    if (timer !== null) clearTimeout(timer);
  }
}

function unwrap(message) {
  if (!message || typeof message !== 'object') return null;
  if (message.data && typeof message.data === 'object' && !Array.isArray(message.data)) {
    return message.data;
  }
  return message;
}

export function onNui(action, handler) {
  if (typeof window === 'undefined' || typeof handler !== 'function') {
    return () => {};
  }

  const listener = (event) => {
    const message = event ? event.data : null;
    if (!message || typeof message !== 'object') return;
    if (message.action !== action) return;

    const payload = unwrap(message);
    try {
      handler(payload || {});
    } catch (err) {
      console.error('[nexdev_djsystem] nui handler threw for', action, err);
    }
  };

  window.addEventListener('message', listener);
  return () => window.removeEventListener('message', listener);
}

export function useNuiEvent(action, handler) {
  const saved = useRef(handler);

  useEffect(() => {
    saved.current = handler;
  }, [handler]);

  useEffect(() => {
    return onNui(action, (data) => {
      const fn = saved.current;
      if (typeof fn === 'function') fn(data);
    });
  }, [action]);
}
