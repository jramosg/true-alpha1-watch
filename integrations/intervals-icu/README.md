# TrueAlpha1 × Intervals.icu Pack

Public Intervals.icu scripts for **TrueAlpha1** (Custom Activity Fields and the `TrueAlpha1 DFA α1` Plotly Custom Chart).

Setup guide (bilingual EN/ES, including watch *Every Second* recording and `@pepe`’s lossless `rr_ticks[6]` / `RR ms` / `PVC Detection Dashboard`):
https://truealpha1.jonramos.dev/en/intervals/

## Contents

### 1. Custom Streams (`Activity → Charts → Custom Streams`)
- **`TrueAlpha1 Transitional`** (`TrueAlpha1Transitional`) — FIT record field `transitional` (`0/1` non-stationarity & short-gap `≤ 6 s` flag)
- **`TrueAlpha1 Artifacts %`** (`TrueAlpha1Artifacts`) — FIT record field `artifact_pct` (`%` corrected beats in the 120 s window)

### 2. Custom Activity Fields (`Customize → Activity Fields`)
| File | Name | Code | Units | Format |
|---|---|---|---|---|
| [time-above-hrvt1.field.js](time-above-hrvt1.field.js) | `Time above HRVT1` | `TA1BelowVT1` | `min` | `.1f` |
| [time-above-hrvt2.field.js](time-above-hrvt2.field.js) | `Time above HRVT2` | `TA1BelowVT2` | `min` | `.1f` |
| [alpha1-valid-pct.field.js](alpha1-valid-pct.field.js) | `α1 Valid %` | `TA1ValidPct` | `%` | `.1f` |

> `TA1BelowVT1` and `TA1BelowVT2` keep their original field codes for backwards compatibility with existing Fitness charts; their display names and descriptions use `Time above HRVT1` (`α1 < 0.75`) and `Time above HRVT2` (`α1 < 0.50`). Both count steady-state seconds only (`transitional !== 1`).

### 3. Custom Plotly Chart (`Activity → Charts → Add → Plotly Script`)
- [truealpha1-dfa-a1.chart.js](truealpha1-dfa-a1.chart.js) — **`TrueAlpha1 DFA α1`**: plots `dfa_a1` coloured by zone (`AER ≥ 0.75`, `TRN 0.50–0.75`, `ANA < 0.50`) with `HRVT1` (`0.75`) and `HRVT2` (`0.50`) dashed lines, separating `Transitional (~)` windows as grey open circles and printing `Steady %`, `>HRVT1`, and `>HRVT2` in the title.
