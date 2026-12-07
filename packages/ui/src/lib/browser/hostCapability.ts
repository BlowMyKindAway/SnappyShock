export const canDriveBrowserPage = (): boolean => (
  Boolean(globalThis.window?.__SNAPYSHOCK_ELECTRON__)
);
