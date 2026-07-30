import { useEffect, useRef } from 'react';
import { Icon } from '../ui/Icon.jsx';
import { cx } from '../ui/cx.js';

const RPM_DEG = 200;

export function Platter({ size = 210, artwork, playing, streamer, onArtError, energy = 0 }) {
  const ringRef = useRef(null);
  const angleRef = useRef(0);
  const lastRef = useRef(0);

  useEffect(() => {
    let frame = 0;

    const loop = (time) => {
      const last = lastRef.current || time;
      const dt = Math.min(64, time - last) / 1000;
      lastRef.current = time;

      if (playing) {
        angleRef.current = (angleRef.current + RPM_DEG * dt) % 360;
        const node = ringRef.current;
        if (node) node.style.setProperty('--platter-angle', `${angleRef.current}deg`);
      }

      frame = requestAnimationFrame(loop);
    };

    frame = requestAnimationFrame(loop);
    return () => {
      lastRef.current = 0;
      cancelAnimationFrame(frame);
    };
  }, [playing]);

  const label = Math.round(size * 0.52);

  return (
    <div className="relative shrink-0" style={{ width: size, height: size }}>
      <span
        aria-hidden="true"
        className="pointer-events-none absolute -inset-5 rounded-full blur-2xl transition-opacity duration-300"
        style={{
          opacity: playing ? 0.35 + energy * 0.35 : 0.12,
          backgroundImage:
            'radial-gradient(circle at 50% 50%, rgb(var(--ox-accent-rgb) / 0.55) 0%, rgba(0,0,0,0) 70%)'
        }}
      />

      <div
        className="absolute inset-0 rounded-full border border-[#373a40]"
        style={{
          backgroundImage:
            'linear-gradient(155deg, #35373d 0%, #212227 38%, #17181b 72%, #26272c 100%)',
          boxShadow: '0 18px 40px -14px rgba(0,0,0,0.9), inset 0 1px 0 rgba(255,255,255,0.06)'
        }}
      />

      <div
        ref={ringRef}
        aria-hidden="true"
        className="absolute inset-[6px] rounded-full"
        style={{
          transform: 'rotate(var(--platter-angle, 0deg))',
          backgroundImage:
            'repeating-conic-gradient(from 0deg, rgba(255,255,255,0.075) 0deg 1.4deg, rgba(0,0,0,0) 1.4deg 3.6deg)',
          maskImage: 'radial-gradient(circle, transparent 62%, #000 63%, #000 100%)',
          WebkitMaskImage: 'radial-gradient(circle, transparent 62%, #000 63%, #000 100%)'
        }}
      />

      <div
        className="absolute rounded-full border border-[#2c2e33]"
        style={{
          inset: Math.round(size * 0.14),
          backgroundImage: 'linear-gradient(160deg, #1d1e22 0%, #131417 100%)',
          boxShadow: 'inset 0 2px 10px rgba(0,0,0,0.75)'
        }}
      />

      <div
        className="absolute overflow-hidden rounded-full border border-[#373a40]"
        style={{
          left: '50%',
          top: '50%',
          width: label,
          height: label,
          marginLeft: -label / 2,
          marginTop: -label / 2,
          transform: 'rotate(var(--platter-angle, 0deg))',
          transformOrigin: '50% 50%'
        }}
      >
        {artwork ? (
          <img
            key={artwork}
            src={artwork}
            alt=""
            draggable="false"
            onError={onArtError}
            className={cx('dj-drag-none h-full w-full object-cover', streamer && 'dj-redact')}
          />
        ) : (
          <div
            className="flex h-full w-full items-center justify-center"
            style={{
              backgroundImage:
                'linear-gradient(135deg, rgb(var(--ox-accent-rgb) / 0.5) 0%, #16171a 78%)'
            }}
          >
            <Icon name="music" size={Math.round(label * 0.3)} className="text-white/70" />
          </div>
        )}

        <span
          aria-hidden="true"
          className="pointer-events-none absolute inset-0"
          style={{
            backgroundImage:
              'linear-gradient(200deg, rgba(255,255,255,0.22) 0%, rgba(255,255,255,0) 42%, rgba(0,0,0,0.28) 100%)'
          }}
        />
      </div>

      <span
        aria-hidden="true"
        className="absolute left-1/2 top-1/2 rounded-full border border-[#4a4d54]"
        style={{
          width: 12,
          height: 12,
          marginLeft: -6,
          marginTop: -6,
          backgroundImage: 'linear-gradient(150deg, #6a6d75, #2a2c31)'
        }}
      />

      <span
        aria-hidden="true"
        className={cx(
          'absolute left-1/2 -translate-x-1/2 rounded-full transition-all duration-300',
          playing ? 'bg-accent' : 'bg-[#3a3d44]'
        )}
        style={{
          top: 8,
          width: 6,
          height: 6,
          boxShadow: playing ? '0 0 10px 2px rgb(var(--ox-accent-rgb) / 0.85)' : 'none'
        }}
      />
    </div>
  );
}

export default Platter;
