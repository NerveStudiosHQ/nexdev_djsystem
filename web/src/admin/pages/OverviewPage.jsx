import { motion } from 'framer-motion';
import { FiMusic, FiVolume2, FiZap, FiShield, FiPlus, FiArrowRight } from 'react-icons/fi';
import { StatCard, Button, SectionHeader, Card, Row } from '../../components/ui/Primitives.jsx';
import { staggerContainer } from '../../lib/motion.js';
import { useAdmin } from '../state.js';

export default function OverviewPage({ onGoTo }) {
  const { booths, config } = useAdmin();

  const totals = booths.reduce(
    (acc, booth) => {
      acc.points += Array.isArray(booth.soundPoints) ? booth.soundPoints.length : 0;
      acc.emitters += Array.isArray(booth.effectPoints) ? booth.effectPoints.length : 0;
      const mode = (booth.permissions && booth.permissions.mode) || 'open';
      if (mode !== 'open' && mode !== 'any') acc.restricted += 1;
      if (booth.persistent) acc.database += 1;
      return acc;
    },
    { points: 0, emitters: 0, restricted: 0, database: 0 }
  );

  const limits = (config && config.limits) || {};

  return (
    <div className="dj-scroll flex-1 px-7 py-6">
      <motion.div
        variants={staggerContainer(0.06)}
        initial="hidden"
        animate="show"
        className="grid grid-cols-4 gap-3"
      >
        <StatCard icon={FiMusic} title="Booths" value={booths.length} hint={`${totals.database} in the database`} />
        <StatCard icon={FiVolume2} title="Sound points" value={totals.points} hint="Across every booth" />
        <StatCard icon={FiZap} title="Effect emitters" value={totals.emitters} hint="Lights, lasers, smoke" />
        <StatCard icon={FiShield} title="Restricted" value={totals.restricted} hint="Job, gang or ace gated" />
      </motion.div>

      <div className="mt-7">
        <SectionHeader>Get started</SectionHeader>
        <Card>
          <Row
            label="Create a dj booth"
            hint="Place it in the world, add sound points, then decide who may use it."
          >
            <Button variant="primary" icon={FiPlus} onClick={() => onGoTo && onGoTo('booths')}>
              New booth
            </Button>
          </Row>
          <Row label="Manage existing booths" hint="Edit audio, access, effects or remove a booth.">
            <Button icon={FiArrowRight} onClick={() => onGoTo && onGoTo('booths')}>
              Open booths
            </Button>
          </Row>
        </Card>
      </div>

      <div className="mt-6">
        <SectionHeader>Limits</SectionHeader>
        <Card>
          <Row label="Booths" hint="Server-side cap on how many locations can exist.">
            <span className="text-[15px] font-semibold tabular-nums text-white">
              {booths.length} / {limits.maxLocations || 100}
            </span>
          </Row>
          <Row label="Sound points per booth" hint="Audio plays from the nearest one.">
            <span className="text-[15px] font-semibold tabular-nums text-white">
              {limits.maxSoundPoints || 12}
            </span>
          </Row>
          <Row label="Effect emitters per booth" hint="Each renders only within draw distance.">
            <span className="text-[15px] font-semibold tabular-nums text-white">
              {limits.maxEffectPoints || 24}
            </span>
          </Row>
        </Card>
      </div>
    </div>
  );
}
