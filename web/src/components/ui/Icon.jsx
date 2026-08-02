// Single icon registry for the whole UI — every glyph resolves through here,
// so the icon set is swapped in one place.
//
// Lucide: a thin geometric stroke that matches Nexa Book. Stroke width is
// pinned at 1.75 so icons read consistently at every size they render at.
import {
  Activity, AlertTriangle, ArrowDown, ArrowDownToLine, ArrowLeft, ArrowRight, ArrowUp,
  ArrowUpToLine, ArrowUpDown, Ban, Beaker, Bell, Blocks, Brush, Check, CheckCircle2,
  ChevronDown, ChevronLeft, ChevronRight, ChevronUp, Circle, Clipboard, ClipboardCheck,
  Clock, Copy, Disc3, Download, Droplets, Ear, Eye, EyeOff, Flame, Folder, Gauge, Globe,
  GripVertical, Hand, Hash, Headphones, Info, Layers, LayoutGrid, Link2, List, ListMusic,
  Loader2, Lock, MapPin, Maximize2, Megaphone, Menu, Mic, Minimize2, Minus, Monitor,
  MoreHorizontal, Move, Music, Palette, Pause, Pencil, Play, PlayCircle, Plus, PlusCircle,
  Radio, RefreshCw, Repeat, Repeat1, RotateCcw, Save, Search, Settings, Settings2, Shield,
  Shuffle, Siren, SkipBack, SkipForward, SlidersHorizontal, Sparkles, Square, Timer, Trash2,
  TrendingUp, Upload, User, Users, Video, Volume1, Volume2, VolumeX, Waves, Wifi, X, XCircle,
  Zap,
} from 'lucide-react';

const FALLBACK = Circle;

const REGISTRY = {
  // transport
  play: Play,
  pause: Pause,
  stop: Square,
  next: SkipForward,
  prev: SkipBack,
  'skip-forward': SkipForward,
  'skip-back': SkipBack,
  loop: Repeat,
  'loop-one': Repeat1,
  shuffle: Shuffle,
  'play-circle': PlayCircle,
  rewind: RotateCcw,

  // audio
  'volume-high': Volume2,
  'volume-low': Volume1,
  'volume-mute': VolumeX,
  distance: Gauge,
  falloff: TrendingUp,
  headphones: Headphones,
  disc: Disc3,
  waveform: Waves,
  microphone: Mic,
  signal: Activity,
  wifi: Wifi,
  music: Music,
  beat: Activity,

  // library
  queue: ListMusic,
  playlists: ListMusic,
  stack: Layers,
  list: List,
  folder: Folder,
  youtube: Video,
  link: Link2,
  globe: Globe,
  clock: Clock,
  timer: Timer,
  hash: Hash,
  pin: MapPin,
  soundboard: LayoutGrid,
  megaphone: Megaphone,
  siren: Siren,
  hands: Hand,
  cube: Blocks,
  beaker: Beaker,

  // effects
  effects: Sparkles,
  sparkles: Sparkles,
  lights: Zap,
  lasers: Zap,
  smoke: Droplets,
  sparks: Flame,
  strobe: Radio,
  palette: Palette,
  swatch: Palette,
  brush: Brush,
  move: Move,

  // chrome
  close: X,
  settings: Settings,
  sliders: SlidersHorizontal,
  tune: Settings2,
  grid: LayoutGrid,
  grip: GripVertical,
  menu: Menu,
  more: MoreHorizontal,
  expand: Maximize2,
  collapse: Minimize2,
  eye: Eye,
  'eye-off': EyeOff,
  search: Search,
  reset: RefreshCw,
  spinner: Loader2,
  monitor: Monitor,
  ear: Ear,

  // people
  user: User,
  users: Users,
  crowd: Users,
  shield: Shield,

  // actions
  plus: Plus,
  'plus-circle': PlusCircle,
  minus: Minus,
  trash: Trash2,
  edit: Pencil,
  check: Check,
  save: Save,
  load: Download,
  copy: Copy,
  paste: ClipboardCheck,
  clipboard: Clipboard,
  download: Download,
  upload: Upload,
  up: ArrowUp,
  down: ArrowDown,
  left: ArrowLeft,
  right: ArrowRight,
  'arrow-up': ArrowUpToLine,
  'arrow-down': ArrowDownToLine,
  sort: ArrowUpDown,
  lock: Lock,
  blocked: Ban,

  // chevrons
  'chevron-up': ChevronUp,
  'chevron-down': ChevronDown,
  'chevron-left': ChevronLeft,
  'chevron-right': ChevronRight,

  // status
  success: CheckCircle2,
  error: XCircle,
  warning: AlertTriangle,
  alert: Bell,
  info: Info,
};

/** True when `name` resolves to a real glyph rather than the fallback. */
export function hasIcon(name) {
  return Object.prototype.hasOwnProperty.call(REGISTRY, name);
}

export function Icon({ name, size = 16, className = '', title, style }) {
  const Component = Object.prototype.hasOwnProperty.call(REGISTRY, name) ? REGISTRY[name] : FALLBACK;

  return (
    <Component
      size={size}
      strokeWidth={1.75}
      className={className}
      style={style}
      aria-label={title || undefined}
      aria-hidden={title ? undefined : 'true'}
      focusable="false"
    />
  );
}

export default Icon;
