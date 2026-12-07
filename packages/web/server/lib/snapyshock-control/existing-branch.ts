import { SnapyShockControlError } from './error.js';
import { asNonEmptyString } from '../shared/guards.js';

interface ExistingBranchFields {
  existingBranch?: unknown;
  worktree?: unknown;
  pullRequest?: unknown;
}

export const assertSessionActionExistingBranch = (action: string, input: ExistingBranchFields) => {
  if (input.existingBranch !== undefined && !asNonEmptyString(input.existingBranch)) {
    throw new SnapyShockControlError('existingBranch must be a non-empty branch name', 400);
  }
  if (input.existingBranch === undefined) return;
  if (action !== 'session.create') {
    throw new SnapyShockControlError('existingBranch applies only to session.create or session.moveToWorktree', 400);
  }
  if (input.pullRequest === undefined && !asNonEmptyString(input.worktree)) {
    throw new SnapyShockControlError('existingBranch needs worktree: pass the folder name for the worktree that checks the branch out', 400);
  }
};
