import path from 'node:path';
import { availableParallelism } from 'node:os';
import { fileURLToPath } from 'node:url';
import { configDefaults, defineConfig } from 'vitest/config';

const here = path.dirname(fileURLToPath(import.meta.url));
const maxWorkers = Math.max(1, Math.min(4, availableParallelism() - 1));

export default defineConfig({
  resolve: {
    alias: [
      { find: 'bun:test', replacement: path.resolve(here, './test/bun-test-shim.ts') },
      { find: '@snapyshock/sdk/schemas', replacement: path.resolve(here, '../sdk/src/schemas.ts') },
      { find: '@snapyshock/sdk/ui', replacement: path.resolve(here, '../sdk/src/ui/index.ts') },
      { find: '@snapyshock/sdk', replacement: path.resolve(here, '../sdk/src/index.ts') },
      { find: '@snapyshock/ui', replacement: path.resolve(here, '../ui/src') },
      { find: '@web', replacement: path.resolve(here, './src') },
      { find: /^@\//, replacement: `${path.resolve(here, '../ui/src')}/` },
    ],
  },
  test: {
    maxWorkers,
    include: [...configDefaults.include, '../ui/src/**/*.vitest.tsx'],
    exclude: [...configDefaults.exclude, 'opencode-server/**/*.test.mjs'],
    testTimeout: 30_000,
    hookTimeout: 30_000,
    globalSetup: ['./test/temporary-directory.ts'],
    setupFiles: ['./test/isolated-data-dir.ts', './test/isolated-git-config.ts', './test/loopback-supertest.js'],
    env: {
      SNAPYSHOCK_ENTERPRISE_MODE: '',
      DO_NOT_TRACK: '',
      SNAPYSHOCK_RELAY_URL: '',
      SNAPYSHOCK_JEV_URL: '',
      SNAPYSHOCK_JEV_MODEL: '',
      SNAPYSHOCK_JEV_API_KEY: '',
      OPENCODE_DISABLE_CLAUDE_CODE: '',
      OPENCODE_DISABLE_CLAUDE_CODE_SKILLS: '',
    },
  },
});
