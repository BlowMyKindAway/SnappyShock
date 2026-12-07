import type { HostedSurface } from '@/lib/runtimeSurface';

declare global {
  interface Window {
    __SNAPYSHOCK_SURFACE__?: HostedSurface;
  }
}
