const CORE_VERSION = /^(\d+)\.(\d+)\.(\d+)$/;
export const SNAPYSHOCK_ENGINE_PATTERN = /^(>=)?\d+\.\d+\.\d+$/;

type SnapyShockVersionParts = {
  major: number;
  minor: number;
  patch: number;
};

export const parseSnapyShockVersion = (value: string): SnapyShockVersionParts | null => {
  const core = String(value || '').trim().replace(/^v/i, '').split(/[-+]/)[0] ?? '';
  const match = CORE_VERSION.exec(core);
  if (!match) {
    return null;
  }
  return {
    major: Number(match[1]),
    minor: Number(match[2]),
    patch: Number(match[3]),
  };
};

export const compareSnapyShockVersions = (left: string, right: string): number => {
  const a = parseSnapyShockVersion(left);
  const b = parseSnapyShockVersion(right);
  if (!a || !b) {
    return 0;
  }
  if (a.major !== b.major) return a.major - b.major;
  if (a.minor !== b.minor) return a.minor - b.minor;
  return a.patch - b.patch;
};

export const openChamberEngineMinimum = (engine: string): string | null => {
  const trimmed = engine.trim();
  if (!SNAPYSHOCK_ENGINE_PATTERN.test(trimmed)) {
    return null;
  }
  const floor = trimmed.startsWith('>=') ? trimmed.slice(2) : trimmed;
  return parseSnapyShockVersion(floor) ? floor : null;
};

export const hostMeetsSnapyShockEngine = (
  hostVersion: string,
  engine: string,
): boolean => {
  const minimum = openChamberEngineMinimum(engine);
  if (!minimum) {
    return false;
  }
  if (!parseSnapyShockVersion(hostVersion)) {
    return false;
  }
  return compareSnapyShockVersions(hostVersion, minimum) >= 0;
};
