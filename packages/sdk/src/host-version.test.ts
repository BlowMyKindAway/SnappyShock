import { describe, expect, test } from 'bun:test';

import {
  compareSnapyShockVersions,
  hostMeetsSnapyShockEngine,
  openChamberEngineMinimum,
  parseSnapyShockVersion,
} from './host-version.ts';

describe('openChamber host version', () => {
  test('parses core semver', () => {
    expect(parseSnapyShockVersion('1.22.0')).toEqual({ major: 1, minor: 22, patch: 0 });
    expect(parseSnapyShockVersion('v1.22.0-beta.1')).toEqual({ major: 1, minor: 22, patch: 0 });
    expect(parseSnapyShockVersion('junk')).toBeNull();
  });

  test('compares versions', () => {
    expect(compareSnapyShockVersions('1.22.0', '1.21.9')).toBeGreaterThan(0);
    expect(compareSnapyShockVersions('1.22.0', '1.22.0')).toBe(0);
    expect(compareSnapyShockVersions('1.21.0', '1.22.0')).toBeLessThan(0);
  });

  test('normalizes engines.snapyshock floors', () => {
    expect(openChamberEngineMinimum('1.22.0')).toBe('1.22.0');
    expect(openChamberEngineMinimum('>=1.22.0')).toBe('1.22.0');
    expect(openChamberEngineMinimum('^1.22.0')).toBeNull();
  });

  test('checks host against engines.snapyshock', () => {
    expect(hostMeetsSnapyShockEngine('1.22.0', '>=1.22.0')).toBe(true);
    expect(hostMeetsSnapyShockEngine('1.22.0', '1.22.0')).toBe(true);
    expect(hostMeetsSnapyShockEngine('1.21.9', '>=1.22.0')).toBe(false);
    expect(hostMeetsSnapyShockEngine('unknown', '>=1.22.0')).toBe(false);
  });
});
