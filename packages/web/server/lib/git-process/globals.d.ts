import type { GitProcess, GitSpawnOptions } from './index.js';

declare global {
  var snapyshockGitSpawn: ((file: string, args: readonly string[], options?: GitSpawnOptions) => GitProcess) | undefined;
  var snapyshockSimpleGitRouted: boolean | undefined;
}
