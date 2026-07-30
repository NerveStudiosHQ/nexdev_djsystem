import { useEffect, useRef } from 'react';

const stack = [];
let bound = false;

function ensureBound() {
  if (bound) return;
  bound = true;
  window.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape') return;
    const top = stack[stack.length - 1];
    if (top) top.current();
  });
}

export function useEscapeClose(active, onClose) {
  const ref = useRef(onClose);
  ref.current = onClose;
  useEffect(() => {
    if (!active) return;
    ensureBound();
    stack.push(ref);
    return () => {
      const i = stack.indexOf(ref);
      if (i !== -1) stack.splice(i, 1);
    };
  }, [active]);
}
