export function cx(...parts) {
  let out = '';

  for (let i = 0; i < parts.length; i += 1) {
    const part = parts[i];
    if (!part) continue;

    let chunk = '';

    if (typeof part === 'string') {
      chunk = part;
    } else if (Array.isArray(part)) {
      chunk = cx.apply(null, part);
    } else if (typeof part === 'object') {
      const keys = Object.keys(part);
      for (let k = 0; k < keys.length; k += 1) {
        if (!part[keys[k]]) continue;
        chunk = chunk ? `${chunk} ${keys[k]}` : keys[k];
      }
    }

    if (!chunk) continue;
    out = out ? `${out} ${chunk}` : chunk;
  }

  return out;
}

export default cx;
