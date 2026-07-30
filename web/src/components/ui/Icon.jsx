import {
  HiBackward,
  HiForward,
  HiOutlineAdjustmentsHorizontal,
  HiOutlineArrowDown,
  HiOutlineArrowDownTray,
  HiOutlineArrowPath,
  HiOutlineArrowUp,
  HiOutlineArrowUpTray,
  HiOutlineArrowUturnLeft,
  HiOutlineArrowsPointingIn,
  HiOutlineArrowsPointingOut,
  HiOutlineArrowsUpDown,
  HiOutlineBars3,
  HiOutlineBeaker,
  HiOutlineBellAlert,
  HiOutlineBolt,
  HiOutlineCheck,
  HiOutlineCheckCircle,
  HiOutlineChevronDown,
  HiOutlineChevronLeft,
  HiOutlineChevronRight,
  HiOutlineChevronUp,
  HiOutlineClipboard,
  HiOutlineClipboardDocument,
  HiOutlineClock,
  HiOutlineCloud,
  HiOutlineCog6Tooth,
  HiOutlineCube,
  HiOutlineEllipsisHorizontal,
  HiOutlineExclamationCircle,
  HiOutlineExclamationTriangle,
  HiOutlineEye,
  HiOutlineEyeSlash,
  HiOutlineFire,
  HiOutlineFolderOpen,
  HiOutlineGlobeAlt,
  HiOutlineHandRaised,
  HiOutlineHashtag,
  HiOutlineInformationCircle,
  HiOutlineLightBulb,
  HiOutlineLink,
  HiOutlineListBullet,
  HiOutlineLockClosed,
  HiOutlineMagnifyingGlass,
  HiOutlineMapPin,
  HiOutlineMegaphone,
  HiOutlineMicrophone,
  HiOutlineMinus,
  HiOutlineMusicalNote,
  HiOutlineNoSymbol,
  HiOutlinePaintBrush,
  HiOutlinePencilSquare,
  HiOutlinePlayCircle,
  HiOutlinePlus,
  HiOutlinePlusCircle,
  HiOutlineQueueList,
  HiOutlineRectangleStack,
  HiOutlineShieldCheck,
  HiOutlineSignal,
  HiOutlineSparkles,
  HiOutlineSpeakerWave,
  HiOutlineSpeakerXMark,
  HiOutlineSquares2X2,
  HiOutlineSun,
  HiOutlineSwatch,
  HiOutlineTrash,
  HiOutlineUser,
  HiOutlineUserGroup,
  HiOutlineUsers,
  HiOutlineVideoCamera,
  HiOutlineViewfinderCircle,
  HiOutlineWifi,
  HiOutlineXCircle,
  HiOutlineXMark,
  HiPause,
  HiPlay,
  HiStop
} from 'react-icons/hi2';

import {
  LuActivity,
  LuDisc3,
  LuGripVertical,
  LuHeadphones,
  LuLayoutGrid,
  LuListMusic,
  LuLoader,
  LuMove,
  LuPalette,
  LuRepeat,
  LuRepeat1,
  LuShuffle,
  LuSkipBack,
  LuSkipForward,
  LuSlidersHorizontal,
  LuTimer,
  LuWaves
} from 'react-icons/lu';

const REGISTRY = {
  play: HiPlay,
  pause: HiPause,
  stop: HiStop,
  next: LuSkipForward,
  prev: LuSkipBack,
  'skip-forward': HiForward,
  'skip-back': HiBackward,
  loop: LuRepeat,
  'loop-one': LuRepeat1,
  shuffle: LuShuffle,
  'play-circle': HiOutlinePlayCircle,

  'volume-high': HiOutlineSpeakerWave,
  'volume-low': LuWaves,
  'volume-mute': HiOutlineSpeakerXMark,
  distance: HiOutlineViewfinderCircle,
  falloff: LuActivity,
  headphones: LuHeadphones,
  disc: LuDisc3,
  waveform: LuWaves,
  microphone: HiOutlineMicrophone,
  signal: HiOutlineSignal,
  wifi: HiOutlineWifi,

  music: HiOutlineMusicalNote,
  queue: HiOutlineQueueList,
  playlists: LuListMusic,
  stack: HiOutlineRectangleStack,
  list: HiOutlineListBullet,
  folder: HiOutlineFolderOpen,
  youtube: HiOutlineVideoCamera,
  link: HiOutlineLink,
  globe: HiOutlineGlobeAlt,
  clock: HiOutlineClock,
  timer: LuTimer,
  hash: HiOutlineHashtag,
  pin: HiOutlineMapPin,

  soundboard: HiOutlineSquares2X2,
  megaphone: HiOutlineMegaphone,
  siren: HiOutlineBellAlert,
  hands: HiOutlineHandRaised,
  rewind: HiOutlineArrowUturnLeft,
  cube: HiOutlineCube,
  beaker: HiOutlineBeaker,

  effects: HiOutlineSparkles,
  sparkles: HiOutlineSparkles,
  lights: HiOutlineLightBulb,
  lasers: HiOutlineBolt,
  smoke: HiOutlineCloud,
  sparks: HiOutlineFire,
  strobe: HiOutlineSun,
  palette: LuPalette,
  swatch: HiOutlineSwatch,
  brush: HiOutlinePaintBrush,
  move: LuMove,
  beat: LuActivity,

  close: HiOutlineXMark,
  settings: HiOutlineCog6Tooth,
  sliders: LuSlidersHorizontal,
  tune: HiOutlineAdjustmentsHorizontal,
  grid: LuLayoutGrid,
  grip: LuGripVertical,
  menu: HiOutlineBars3,
  more: HiOutlineEllipsisHorizontal,
  expand: HiOutlineArrowsPointingOut,
  collapse: HiOutlineArrowsPointingIn,
  eye: HiOutlineEye,
  'eye-off': HiOutlineEyeSlash,
  search: HiOutlineMagnifyingGlass,
  reset: HiOutlineArrowPath,
  spinner: LuLoader,

  user: HiOutlineUser,
  users: HiOutlineUsers,
  crowd: HiOutlineUserGroup,
  shield: HiOutlineShieldCheck,

  plus: HiOutlinePlus,
  'plus-circle': HiOutlinePlusCircle,
  minus: HiOutlineMinus,
  trash: HiOutlineTrash,
  edit: HiOutlinePencilSquare,
  check: HiOutlineCheck,
  save: HiOutlineArrowDownTray,
  load: HiOutlineArrowUpTray,
  copy: HiOutlineClipboardDocument,
  paste: HiOutlineClipboard,
  up: HiOutlineArrowUp,
  down: HiOutlineArrowDown,
  sort: HiOutlineArrowsUpDown,
  lock: HiOutlineLockClosed,
  blocked: HiOutlineNoSymbol,

  'chevron-up': HiOutlineChevronUp,
  'chevron-down': HiOutlineChevronDown,
  'chevron-left': HiOutlineChevronLeft,
  'chevron-right': HiOutlineChevronRight,

  success: HiOutlineCheckCircle,
  error: HiOutlineXCircle,
  warning: HiOutlineExclamationTriangle,
  alert: HiOutlineExclamationCircle,
  info: HiOutlineInformationCircle
};

const FALLBACK = HiOutlineMusicalNote;

export function Icon({ name, size = 16, className = '', title, style }) {
  const Component = Object.prototype.hasOwnProperty.call(REGISTRY, name)
    ? REGISTRY[name]
    : FALLBACK;

  return (
    <Component
      size={size}
      className={className}
      style={style}
      title={title}
      aria-hidden={title ? undefined : 'true'}
      focusable="false"
    />
  );
}

export const ICON_NAMES = Object.keys(REGISTRY);

export function hasIcon(name) {
  return typeof name === 'string' && Object.prototype.hasOwnProperty.call(REGISTRY, name);
}

export default Icon;
