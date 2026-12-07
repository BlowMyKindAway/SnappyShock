import os from 'node:os';
import path from 'node:path';
import { assignInjectedEnv } from '@snapyshock/web/server/lib/injected-env.js';

export function configureDevDataDir(env, packaged, home = os.homedir()) {
  if (packaged || env.SNAPYSHOCK_DATA_DIR?.trim()) return;
  assignInjectedEnv(env, {
    SNAPYSHOCK_DATA_DIR: path.join(home, '.config', 'snapyshock-dev'),
  });
}
