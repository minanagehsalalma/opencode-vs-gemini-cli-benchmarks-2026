# Local Benchmark Summary

Date: May 4, 2026

## Scope

These runs were collected locally on Windows to compare OpenCode and Gemini CLI under controlled, repeatable PowerShell harnesses.

## Valid benchmark sets

### 1. Strict Pro head-to-head

Harness:
- `scripts/benchmark-strict-headtohead.ps1`

Model paths:
- OpenCode: `google/antigravity-gemini-3.1-pro`
- Gemini CLI: `gemini-3.1-pro-preview`

Result:

| Metric | OpenCode | Gemini CLI |
|---|---:|---:|
| Successes | 10/10 | 10/10 |
| Timeouts | 0 | 0 |
| Under 60s | 10/10 | 9/10 |
| Median | 22.7s | 23.0s |
| Mean | 25.9s | 32.5s |

Interpretation:
- Outcome quality tied on this suite.
- OpenCode was slightly more consistent.
- This did not reproduce a dramatic blowout either way.

### 2. Corrected Flash round two

Harness:
- `scripts/benchmark-strict-round2.ps1`

Raw result:
- `results/benchmark-strict-round2-flash-results.json`

Model paths:
- OpenCode: `google/antigravity-gemini-3-flash`
- Gemini CLI: `gemini-3-flash-preview`

Result:

| Metric | OpenCode | Gemini CLI |
|---|---:|---:|
| Successes | 25/25 | 23/25 |
| Timeouts | 0 | 4 |
| Under 60s | 25/25 | 15/25 |
| Median | 15.4s | 48.1s |
| Mean | 15.9s | 77.7s |

Per-task summary:

| Task | OpenCode | Gemini CLI |
|---|---:|---:|
| `patch-json` | 5/5 | 4/5 |
| `fix-js` | 5/5 | 5/5 |
| `extract-data` | 5/5 | 5/5 |
| `refactor-module` | 5/5 | 4/5 |
| `repo-search-edit` | 5/5 | 5/5 |

Interpretation:
- On Flash, OpenCode was materially faster and more stable on this machine.
- Gemini CLI still solved most tasks, but its slow outliers and timeouts were substantial.

## Excluded / non-definitive artifacts

- The initial round-two Pro JSON run is not treated as a final result because the harness had task-design and verification issues that were corrected afterward.
- A corrected second Pro round could not be completed because Gemini CLI hit `QUOTA_EXHAUSTED` on `gemini-3.1-pro-preview` during live verification.

## Caveats

- OpenCode direct raw Google Gemini calls were not healthy locally due project permission errors, so the OpenCode side here uses the antigravity route.
- These results are local and setup-specific. They are evidence, not a universal ranking.
