import { nodeResolve } from '@rollup/plugin-node-resolve';

const input = 'dist/esm/index.js';

export default [
  {
    input,
    output: {
      file: 'dist/plugin.js',
      format: 'iife',
      name: 'capacitorYoutubePlayer',
      globals: {
        '@capacitor/core': 'capacitorExports',
      },
      sourcemap: true,
      inlineDynamicImports: true,
    },
    // Bundle @capgo/capacitor-native-surface so script-tag users only need Capacitor and this file.
    plugins: [nodeResolve()],
    external: ['@capacitor/core'],
  },
  {
    input,
    output: {
      file: 'dist/plugin.cjs.js',
      format: 'cjs',
      sourcemap: true,
      inlineDynamicImports: true,
    },
    external: ['@capacitor/core', '@capgo/capacitor-native-surface'],
  },
];
