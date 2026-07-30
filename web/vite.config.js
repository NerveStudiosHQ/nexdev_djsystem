import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

export default defineConfig({
  plugins: [react()],

  base: './',

  esbuild: {
    target: 'chrome103',
    legalComments: 'none'
  },

  build: {
    outDir: 'dist',
    emptyOutDir: true,
    target: ['chrome103'],
    assetsDir: 'assets',
    cssCodeSplit: false,
    sourcemap: false,
    minify: 'esbuild',
    reportCompressedSize: false,
    chunkSizeWarningLimit: 4096,
    rollupOptions: {
      output: {
        manualChunks: undefined,
        inlineDynamicImports: true,
        entryFileNames: 'assets/[name].js',
        chunkFileNames: 'assets/[name].js',
        assetFileNames: 'assets/[name][extname]'
      }
    }
  },

  server: {
    host: '127.0.0.1',
    port: 3000,
    strictPort: false,
    open: false
  },

  preview: {
    host: '127.0.0.1',
    port: 3001
  }
});
