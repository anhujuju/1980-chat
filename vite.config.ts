import { defineConfig } from 'vite';
import ruby from 'vite-plugin-ruby';
import vue from '@vitejs/plugin-vue';
import { aliases, vueOptions } from './vite.shared';
import yaml from '@rollup/plugin-yaml';

export default defineConfig({
  plugins: [ruby(), vue(vueOptions), yaml()],
  build: {
    // Production source maps are opt-in to keep local Docker builds smaller.
    sourcemap: process.env.VITE_BUILD_SOURCEMAPS === 'true',
    reportCompressedSize: false,
  },
  server: {
    allowedHosts: ['vite', 'localhost'],
  },
  css: {
    preprocessorOptions: {
      scss: {
        api: 'modern-compiler',
      },
    },
  },
  resolve: { alias: aliases },
});
