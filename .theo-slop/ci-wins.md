# CI execution time

.github/workflows/test.yml runs make test for 26.1, 31.1 and snapshot. These cover distinct versions. The Makefile compiles one file once per fresh job. No Cargo or Nix build commands, single-job restriction or explicit tool compilation appear. All four action references use release tags matching actions.lock.

## One opportunity: cancel superseded PR runs

Group pull_request runs by workflow and PR number with cancel-in-progress enabled. Give push runs unique run IDs to preserve branch coverage. A same-repository PR update can trigger both push and PR jobs, but the merge ref can differ from the branch head.

At the local offline median of 0.394026 seconds per forced build and test, skipping three entire pending test steps on already running obsolete jobs saves an estimated 1.182 execution seconds per superseded matrix. A completed matrix saves zero. This proxy excludes queue time, setup and downloads. Hosted timings are unavailable.

There is no explicit job timeout or Cask dependency cache. A timeout bounds hangs. Cache value depends on restore cost and dependency freshness with unpinned Cort. Neither has measured savings here. Workflow unchanged.

WORKFLOW_ACTIONS_LOCK_NEEDED: no
