# OpenCode vs Gemini CLI Benchmarks

Local benchmark artifacts comparing OpenCode and Gemini CLI on Gemini 3 family models, collected on Windows in May 2026.

## What is in this repo

- `scripts/benchmark-opencode-vs-gemini.ps1`
  Small latency probe for short prompts.
- `scripts/benchmark-task-success.ps1`
  Early task-completion harness.
- `scripts/benchmark-strict-headtohead.ps1`
  Stricter Pro-tier head-to-head with fixed timeouts and mechanical verification.
- `scripts/benchmark-strict-round2.ps1`
  Harder repeated benchmark harness used for the corrected Flash-tier rerun.
- `results/benchmark-strict-round2-flash-results.json`
  Raw JSON output from the corrected 5-pass Flash benchmark.
- `results/local-benchmark-summary.md`
  Human-readable summary of the defensible benchmark results and caveats.

## Headline results

### Strict Pro head-to-head

OpenCode and Gemini CLI both finished `10/10` tasks successfully.

- OpenCode: median `22.7s`, mean `25.9s`, `10/10` under `60s`
- Gemini CLI: median `23.0s`, mean `32.5s`, `9/10` under `60s`

This was a close result, with a slight consistency edge for OpenCode on this machine.

### Corrected Flash round two

OpenCode won clearly on the harder repeated suite.

- OpenCode: `25/25` passed, `0` timeouts, median `15.4s`, mean `15.9s`
- Gemini CLI: `23/25` passed, `4` timed-out runs, median `48.1s`, mean `77.7s`

## Important caveat

These OpenCode runs used the working local path:

- `google/antigravity-gemini-3.1-pro`
- `google/antigravity-gemini-3-flash`

OpenCode's direct raw Google Gemini path was not healthy on this system during testing due project permission failures, so this repo should not be read as a pure official-Google-path comparison.

## Reproducing

Examples:

```powershell
pwsh -NoProfile -File .\scripts\benchmark-strict-headtohead.ps1
```

```powershell
pwsh -NoProfile -File .\scripts\benchmark-strict-round2.ps1 -OpenCodeModel 'google/antigravity-gemini-3-flash' -GeminiModel 'gemini-3-flash-preview' -SuiteName 'benchmark-strict-round2-flash-suite' -ReportFile 'benchmark-strict-round2-flash-results.json'
```

## Source verification note

The Sigmabench article claiming OpenCode beat Gemini CLI across all reported metrics was verified as real. The broader claim that OpenCode was the only CLI where Gemini 3.1 Pro worked was outdated by May 4, 2026 because Gemini CLI officially supported Gemini 3.1 Pro rollout by then.
