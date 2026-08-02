import { createTheme, alpha } from '@mui/material/styles';

// ─────────────────────────────────────────────────────────────
// MUI theme for the DJ NUI.
//
// The accent is written to `--ox-accent-rgb` at runtime (see lib/store.js), so
// the palette reads it back through a CSS variable and every MUI surface —
// buttons, ripples, switches, sliders, focus rings — follows the same colour
// the Tailwind tokens already use.
//
// Typography is Nexa Book, a single light weight: every fontWeight is pinned to
// 400 so the browser never fakes a bold (which smears a geometric face), and
// weight comes from the inherited text stroke set in index.css. No uppercase
// and no letter-spacing anywhere — MUI's own variant defaults ship both, so
// each variant overrides them explicitly rather than omitting them.
// ─────────────────────────────────────────────────────────────

export const FONT = "'Nexa Book', system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif";

export const SURFACE = {
  bg: '#141517',
  surface: '#1a1b1e',
  card: '#25262b',
  elevated: '#2c2e33',
  border: '#373a40',
  line: '#2c2e33',
};

const ACCENT = 'rgb(var(--ox-accent-rgb, 124 92 255))';
const accentA = (a) => `rgb(var(--ox-accent-rgb, 124 92 255) / ${a})`;

const noCaps = { letterSpacing: 'normal', textTransform: 'none' };

export const theme = createTheme({
  palette: {
    mode: 'dark',
    primary: { main: ACCENT, contrastText: 'rgb(var(--ox-accent-fg, 255 255 255))' },
    error: { main: '#f87171' },
    success: { main: '#4ade80' },
    warning: { main: '#fbbf24' },
    background: { default: SURFACE.bg, paper: SURFACE.surface },
    text: { primary: '#f2f4f7', secondary: '#d3d6db', disabled: alpha('#adb2ba', 0.62) },
    divider: SURFACE.line,
    action: { hover: alpha('#ffffff', 0.05), selected: accentA(0.14), disabledOpacity: 0.4 },
  },

  shape: { borderRadius: 5 },

  typography: {
    fontFamily: FONT,
    fontWeightLight: 400,
    fontWeightRegular: 400,
    fontWeightMedium: 400,
    fontWeightBold: 400,
    h4: { ...noCaps, fontSize: '1.34rem', lineHeight: 1.3 },
    h5: { ...noCaps, fontSize: '1.14rem', lineHeight: 1.32 },
    h6: { ...noCaps, fontSize: '1rem', lineHeight: 1.35 },
    subtitle1: { ...noCaps, fontSize: '0.92rem', lineHeight: 1.4 },
    subtitle2: { ...noCaps, fontSize: '0.84rem', lineHeight: 1.4 },
    button: { ...noCaps, fontSize: '0.85rem' },
    overline: { ...noCaps, fontSize: '0.76rem', lineHeight: 1.5 },
    body1: { ...noCaps, fontSize: '0.87rem', lineHeight: 1.55 },
    body2: { ...noCaps, fontSize: '0.81rem', lineHeight: 1.5 },
    caption: { ...noCaps, fontSize: '0.775rem', lineHeight: 1.45 },
  },

  components: {
    // #root carries the resolution scale (lib/scale.js), so anything portalled
    // to document.body would escape it and render at the wrong size.
    MuiPopper: { defaultProps: { container: () => document.getElementById('root') } },
    MuiPopover: { defaultProps: { container: () => document.getElementById('root') } },
    MuiModal: { defaultProps: { container: () => document.getElementById('root') } },

    MuiPaper: { styleOverrides: { root: { backgroundImage: 'none' } } },

    MuiButton: {
      defaultProps: { disableElevation: true },
      styleOverrides: {
        root: { borderRadius: 5, minWidth: 0, paddingInline: 12 },
        contained: { boxShadow: 'none', '&:hover': { boxShadow: 'none' } },
        outlined: {
          borderColor: SURFACE.border,
          backgroundColor: SURFACE.card,
          color: '#d3d6db',
          '&:hover': { borderColor: accentA(0.5), backgroundColor: SURFACE.elevated, color: '#f2f4f7' },
        },
        text: { color: '#adb2ba', '&:hover': { color: '#f2f4f7', backgroundColor: SURFACE.card } },
      },
    },

    MuiIconButton: {
      styleOverrides: {
        root: {
          borderRadius: 5,
          color: '#adb2ba',
          '&:hover': { color: ACCENT, backgroundColor: alpha('#ffffff', 0.06) },
        },
      },
    },

    MuiTooltip: {
      defaultProps: { arrow: true, enterDelay: 140 },
      styleOverrides: {
        tooltip: {
          fontFamily: FONT,
          fontSize: '0.745rem',
          letterSpacing: 'normal',
          backgroundColor: '#0e0f11',
          border: `1px solid ${SURFACE.border}`,
          borderRadius: 4,
          padding: '5px 9px',
        },
        arrow: { color: '#0e0f11', '&::before': { border: `1px solid ${SURFACE.border}` } },
      },
    },

    MuiSwitch: {
      styleOverrides: {
        root: { width: 38, height: 22, padding: 0, display: 'flex' },
        switchBase: {
          padding: 3,
          '&.Mui-checked': {
            transform: 'translateX(16px)',
            color: '#fff',
            '& + .MuiSwitch-track': { opacity: 1, backgroundColor: ACCENT, borderColor: accentA(0.6) },
          },
        },
        thumb: { width: 16, height: 16, boxShadow: '0 1px 3px rgba(0,0,0,.6)' },
        track: {
          borderRadius: 99,
          opacity: 1,
          border: `1px solid ${alpha('#ffffff', 0.1)}`,
          backgroundColor: alpha('#ffffff', 0.09),
        },
      },
    },

    MuiSlider: {
      styleOverrides: {
        root: { color: ACCENT, height: 4, padding: '11px 0' },
        rail: { opacity: 1, backgroundColor: alpha('#ffffff', 0.1), borderRadius: 99 },
        track: { border: 'none', borderRadius: 99 },
        thumb: {
          width: 13,
          height: 13,
          backgroundColor: '#fff',
          boxShadow: '0 1px 4px rgba(0,0,0,.6)',
          '&:hover, &.Mui-focusVisible': { boxShadow: `0 0 0 6px ${accentA(0.16)}` },
          '&.Mui-active': { boxShadow: `0 0 0 9px ${accentA(0.2)}` },
        },
        valueLabel: {
          fontFamily: FONT,
          fontSize: '0.72rem',
          letterSpacing: 'normal',
          backgroundColor: '#0e0f11',
          border: `1px solid ${SURFACE.border}`,
          borderRadius: 4,
        },
      },
    },

    MuiToggleButtonGroup: {
      styleOverrides: {
        root: { backgroundColor: '#0e0f11', border: `1px solid ${SURFACE.line}`, borderRadius: 5, padding: 2, gap: 2 },
        grouped: { border: 'none !important', borderRadius: '4px !important' },
      },
    },

    MuiToggleButton: {
      styleOverrides: {
        root: {
          ...noCaps,
          fontFamily: FONT,
          fontSize: '0.8rem',
          color: '#adb2ba',
          padding: '4px 12px',
          '&:hover': { backgroundColor: alpha('#ffffff', 0.05), color: '#f2f4f7' },
          '&.Mui-selected': {
            backgroundColor: accentA(0.16),
            color: ACCENT,
            '&:hover': { backgroundColor: accentA(0.24) },
          },
        },
      },
    },

    MuiDialog: {
      defaultProps: { container: () => document.getElementById('root') },
      styleOverrides: {
        paper: {
          backgroundColor: SURFACE.surface,
          backgroundImage: 'none',
          border: `1px solid ${SURFACE.border}`,
          borderRadius: 10,
          boxShadow: '0 24px 70px rgba(0,0,0,.7)',
        },
      },
    },

    MuiDialogTitle: { styleOverrides: { root: { fontFamily: FONT, fontSize: '1.06rem', letterSpacing: 'normal' } } },

    MuiOutlinedInput: {
      styleOverrides: {
        root: {
          borderRadius: 5,
          backgroundColor: SURFACE.card,
          fontFamily: FONT,
          fontSize: '0.86rem',
          letterSpacing: 'normal',
          '& .MuiOutlinedInput-notchedOutline': { borderColor: SURFACE.border },
          '&:hover .MuiOutlinedInput-notchedOutline': { borderColor: accentA(0.4) },
          '&.Mui-focused .MuiOutlinedInput-notchedOutline': { borderWidth: 1, borderColor: ACCENT },
        },
      },
    },

    MuiAlert: {
      styleOverrides: {
        root: { fontFamily: FONT, fontSize: '0.83rem', letterSpacing: 'normal', borderRadius: 5, alignItems: 'center' },
        standardSuccess: { backgroundColor: '#12261a', border: '1px solid #2b5133', color: '#8ce99a' },
        standardError: { backgroundColor: '#2a1416', border: '1px solid #5c2b2f', color: '#ffa8a8' },
      },
    },

    MuiTouchRipple: { styleOverrides: { child: { backgroundColor: accentA(0.5) } } },
  },
});

export default theme;
