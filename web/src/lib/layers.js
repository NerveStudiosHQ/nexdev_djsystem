import { useEffect, useState, useSyncExternalStore } from 'react';

let stack = [];
const listeners = new Set();
let nextId = 1;

function subscribe(cb) {
  listeners.add(cb);
  return () => listeners.delete(cb);
}
function emit() {
  listeners.forEach((cb) => cb());
}

export function useModalLayer(open) {
  const [id] = useState(() => nextId++);
  useEffect(() => {
    if (!open) return;
    stack = [...stack, id];
    emit();
    return () => {
      stack = stack.filter((x) => x !== id);
      emit();
    };
  }, [open, id]);
  const top = useSyncExternalStore(subscribe, () => (stack.length ? stack[stack.length - 1] : null));
  return { isTop: top === id };
}

export function useModalDepth() {
  return useSyncExternalStore(subscribe, () => stack.length);
}
