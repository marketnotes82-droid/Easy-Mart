import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

// GitHub Pages project sites live at https://<user>.github.io/<repo>/ -> set VITE_BASE_PATH=/<repo>/
// Custom domain or user site -> leave it as "/".
export default defineConfig(({ mode }) => ({
  base: process.env.VITE_BASE_PATH || '/',
  plugins: [react()],
  build: { outDir: 'dist', sourcemap: false, target: 'es2020' },
}));
