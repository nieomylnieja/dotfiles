---
name: git-worktrees
description: |
  Use whenever an agent creates or reuses a Git worktree, including for delegated tasks and reviews.
allowed-tools: Bash(*scripts/worktree-setup.sh*) Bash(git worktree *)
---

# Git worktrees

Announce that the task will use an isolated worktree.
Never use a harness's built-in worktree feature.
If the user supplies an existing worktree, verify its identity before reuse.

## Setup

Choose a descriptive branch name such as `fix-login-timeout`.
Use lowercase letters and digits with single dashes between words.
The helper uses this name as the directory directly under `.worktrees/`.

Run the helper from the root of the primary checkout.
If the harness started the task in its own worktree, return to the primary checkout first.

```sh
$DOTFILES/config/agents/skills/git-worktrees/scripts/worktree-setup.sh BRANCH
```

Use `--base BRANCH` only when creating a new branch from a non-default base.
For a detached review, use `--commit COMMIT LABEL` once the commit exists locally.
Use one directory name for `LABEL`, such as `review-pr-42-a1b2c3d`.
The PR number and short commit ID distinguish checkouts of different revisions.
Do not copy ignored or untracked hidden files into a worktree. If the task needs
local configuration, ask for the exact non-secret source and destination as a
separate operation.

The helper must not reset, clean, rebase, merge, or overwrite an existing checkout.
If an existing worktree is dirty, keep it unchanged and report the state.

## Verify identity

Before any task edit, verify and report:

- repository root and worktree path;
- checked-out branch;
- `HEAD` commit;
- expected remote or base commit;
- working-tree status.

For a pull request review, compare the checkout `HEAD` with the PR `headRefOid`.
Do not review local unpushed changes as if reviewers can see them.

## Project setup

Inspect repository instructions for setup and baseline checks.
Do not run package installation, module download, build, activation, or network-fetching commands automatically.
Run a safe baseline check when it is useful and already supported by the environment.
Report failures and let the calling workflow decide whether the baseline blocks the task.
