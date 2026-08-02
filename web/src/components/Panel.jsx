import { createContext, useContext } from 'react';
import { motion } from 'framer-motion';
import { cx } from './ui/cx.js';

const PanelDragContext = createContext({ dragging: false, free: false, handleProps: {}, reset: () => {} });

export function usePanelDrag() {
  return useContext(PanelDragContext);
}

const WIDTH = 1300;
const HEIGHT = 748;

export function Panel({ closing = false, children }) {
  return (
    <PanelDragContext.Provider value={{ dragging: false, free: false, handleProps: {}, reset: () => {} }}>
      <motion.div
        initial={{ opacity: 0, scale: 0.96, y: 12 }}
        animate={closing ? { opacity: 0, scale: 0.98, y: 8 } : { opacity: 1, scale: 1, y: 0 }}
        transition={{ duration: 0.22, ease: [0.16, 1, 0.3, 1] }}
        className={cx('ox-panel relative flex flex-col overflow-hidden shadow-panel')}
        style={{ width: WIDTH, height: HEIGHT }}
      >
        {children}
      </motion.div>
    </PanelDragContext.Provider>
  );
}

export default Panel;
