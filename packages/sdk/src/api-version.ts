export const SNAPYSHOCK_SDK_CHANNEL = 'snapyshock.sdk';
export const SNAPYSHOCK_SDK_API_VERSION = 1;
export const SNAPYSHOCK_SDK_MANIFEST_API_VERSIONS = [1] as const;
export type SnapyShockManifestApiVersion = (typeof SNAPYSHOCK_SDK_MANIFEST_API_VERSIONS)[number];
