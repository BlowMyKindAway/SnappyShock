import { describe, expect, it } from 'vitest';

import { INJECTED_ENV_KEY, assignInjectedEnv, injectedEnvKeys, withUserEnv, withoutInjectedEnv } from './injected-env.js';

describe('assignInjectedEnv', () => {
  it('sets the values and records their names', () => {
    const env = { PATH: '/usr/bin' };

    expect(assignInjectedEnv(env, { SNAPYSHOCK_RUNTIME: 'desktop', SNAPYSHOCK_DESKTOP_NOTIFY: 'true' })).toBe(env);

    expect(env).toEqual({
      PATH: '/usr/bin',
      SNAPYSHOCK_RUNTIME: 'desktop',
      SNAPYSHOCK_DESKTOP_NOTIFY: 'true',
      [INJECTED_ENV_KEY]: 'SNAPYSHOCK_RUNTIME,SNAPYSHOCK_DESKTOP_NOTIFY',
    });
    expect(injectedEnvKeys(env)).toEqual(new Set(['SNAPYSHOCK_RUNTIME', 'SNAPYSHOCK_DESKTOP_NOTIFY', INJECTED_ENV_KEY]));
  });

  it('leaves a value the shell already had as the user\'s', () => {
    const env = { OPENCODE_PASSWORD: 'theirs', SNAPYSHOCK_SKIP_API_COMPRESSION: 'false' };

    assignInjectedEnv(env, {
      OPENCODE_PASSWORD: 'theirs',
      OPENCODE_SERVER_PASSWORD: 'theirs',
      SNAPYSHOCK_SKIP_API_COMPRESSION: env.SNAPYSHOCK_SKIP_API_COMPRESSION || 'true',
    });

    expect(env.SNAPYSHOCK_SKIP_API_COMPRESSION).toBe('false');
    expect(injectedEnvKeys(env)).toEqual(new Set(['OPENCODE_SERVER_PASSWORD', INJECTED_ENV_KEY]));
  });

  it('adds to a record inherited from the parent process', () => {
    const env = assignInjectedEnv({}, { SNAPYSHOCK_RUNTIME: 'desktop' });
    const child = assignInjectedEnv({ ...env }, { OPENCODE_CONFIG: '/tmp/opencode.json', SNAPYSHOCK_RUNTIME: 'desktop' });

    expect(child[INJECTED_ENV_KEY]).toBe('SNAPYSHOCK_RUNTIME,OPENCODE_CONFIG');
    expect(env[INJECTED_ENV_KEY]).toBe('SNAPYSHOCK_RUNTIME');
  });

  it('skips undefined values and writes no record when nothing changed', () => {
    const env = { SNAPYSHOCK_HOST: '0.0.0.0' };

    assignInjectedEnv(env, { SNAPYSHOCK_UI_PASSWORD: undefined, SNAPYSHOCK_HOST: '0.0.0.0' });

    expect(env).toEqual({ SNAPYSHOCK_HOST: '0.0.0.0' });
    expect(injectedEnvKeys(env).size).toBe(0);
  });
});

describe('injectedEnvKeys', () => {
  it('ignores a malformed record', () => {
    expect(injectedEnvKeys({ [INJECTED_ENV_KEY]: '' }).size).toBe(0);
    expect(injectedEnvKeys({ [INJECTED_ENV_KEY]: ',,' })).toEqual(new Set([INJECTED_ENV_KEY]));
  });
});

describe('withoutInjectedEnv', () => {
  it('drops what SnapyShock put into the shell and keeps the user\'s own', () => {
    const env = assignInjectedEnv({ PATH: '/usr/bin', OPENCODE_PASSWORD: 'theirs' }, {
      SNAPYSHOCK_DIST_DIR: '/Applications/SnapyShock.app/web-dist',
      SNAPYSHOCK_UI_PASSWORD: 'desktop',
      OPENCODE_PASSWORD: 'theirs',
    });

    expect(withoutInjectedEnv(env)).toEqual({ PATH: '/usr/bin', OPENCODE_PASSWORD: 'theirs' });
    expect(withoutInjectedEnv({ PATH: '/usr/bin' })).toEqual({ PATH: '/usr/bin' });
  });
});

describe('withUserEnv', () => {
  it('hands a value over as the user\'s own, so a server started with it keeps it', () => {
    const env = assignInjectedEnv({ PATH: '/usr/bin' }, { SNAPYSHOCK_UI_PASSWORD: 'old', SNAPYSHOCK_RUNTIME: 'web' });

    const next = withUserEnv(env, { SNAPYSHOCK_UI_PASSWORD: 'kept' });

    expect(withoutInjectedEnv(next)).toEqual({ PATH: '/usr/bin', SNAPYSHOCK_UI_PASSWORD: 'kept' });
    expect(withoutInjectedEnv(withUserEnv({ A: '1' }, { B: '2' }))).toEqual({ A: '1', B: '2' });
  });
});
