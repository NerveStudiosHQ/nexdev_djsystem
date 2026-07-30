const BASE_W = 1920;
const BASE_H = 1080;

let intendedZoom = 1;
let sizeFactor = 1;
let posFactor = 1;

export function getUiZoom() {
  return intendedZoom;
}
export function getUiScale() {
  return sizeFactor;
}
export function getUiPosScale() {
  return posFactor;
}

function apply() {
  const vw = window.innerWidth;
  const vh = window.innerHeight;
  if (!vw || !vh) return;

  const scale = Math.max(0.5, Math.min(vw / BASE_W, vh / BASE_H));
  intendedZoom = scale;
  const b = document.body.style;
  b.transform = '';
  b.transformOrigin = '';
  b.width = '';
  b.height = '';
  b.zoom = String(scale);

  const zoomSupported = String(b.zoom || '') !== '';

  if (!zoomSupported) {
    b.zoom = '';
    b.transformOrigin = '0 0';
    b.transform = `scale(${scale})`;
    b.width = `${vw / scale}px`;
    b.height = `${vh / scale}px`;
    sizeFactor = scale;
    posFactor = scale;
    document.documentElement.style.setProperty('--ui-scale', String(scale));
    return;
  }

  b.width = `${vw / scale}px`;
  b.height = `${vh / scale}px`;
  document.documentElement.style.setProperty('--ui-scale', String(scale));

  const probe = document.createElement('div');
  probe.style.cssText = 'position:fixed;left:100px;top:0;width:100px;height:10px;visibility:hidden;pointer-events:none';
  document.body.appendChild(probe);
  const r = probe.getBoundingClientRect();
  sizeFactor = r.width / 100 || 1;
  posFactor = r.left / 100 || 1;
  document.body.removeChild(probe);
}

export function initUiScale() {
  let lastW = -1;
  let lastH = -1;
  const tick = () => {
    if (window.innerWidth === lastW && window.innerHeight === lastH) return;
    lastW = window.innerWidth;
    lastH = window.innerHeight;
    apply();
  };
  tick();
  window.addEventListener('resize', tick);
  window.setInterval(tick, 500);
}
