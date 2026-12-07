import { createConfiguredWebAPIs } from './runtimeConfig';
import type { RuntimeAPIs } from '@snapyshock/ui/lib/api/types';
import '@snapyshock/ui/index.css';
import '@snapyshock/ui/styles/fonts';
import '@snapyshock/ui/styles/katex-css';
import { importWithChunkRecovery } from '@snapyshock/ui/lib/chunkLoadRecovery';

declare global {
  interface Window {
    __SNAPYSHOCK_RUNTIME_APIS__?: RuntimeAPIs;
  }
}

window.__SNAPYSHOCK_RUNTIME_APIS__ = createConfiguredWebAPIs();


void importWithChunkRecovery(() => import('@snapyshock/ui/apps/renderElectronMiniChatApp'))
  .then(({ renderElectronMiniChatApp }) => {
    renderElectronMiniChatApp(window.__SNAPYSHOCK_RUNTIME_APIS__ ?? createConfiguredWebAPIs());
  });
