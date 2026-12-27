## Summary

<!-- Briefly describe what this PR changes and why. -->

## Linked Issue

<!-- e.g. Fixes #123, Closes #456, or N/A -->
Fixes #

## Type of Change

- [ ] Bug fix (`fix/*`)
- [ ] New feature (`feature/*`)
- [ ] Pokémon data / database update
- [ ] Translation / i18n update
- [ ] Documentation (`docs/*`)
- [ ] Refactor / Chore / CI / Performance

## Branch Target Check

<!-- PKScope enforces branch flow in CI (see docs/GIT_WORKFLOW_AND_RELEASES.md): -->
- [ ] Targets the active `release/x.y.z` branch *(for features, fixes, refactors, chores, CI)* **OR**
- [ ] Targets `main` *(only allowed for `docs/*`, `hotfix/*`, or `release/x.y.z` PRs)*

## Verification Checklist

- [ ] `flutter test` passes with 0 failures (or N/A for docs-only PRs)
- [ ] `flutter analyze` reports 0 errors and 0 warnings (or N/A for docs-only PRs)
- [ ] Relevant package tests/analyze pass if `packages/` was modified
- [ ] No hand-edited generated files (`*.g.dart`)
- [ ] Screenshots attached / updated if UI layout changed
