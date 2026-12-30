// Intervals.icu Custom Chart (Plotly Script): TrueAlpha1 DFA α1
{
  const a1 = icu.streams.dfa_a1;
  const time = icu.streams.time;
  const trans = icu.streams.TrueAlpha1Transitional || icu.streams.TA1Trans;
  const art = icu.streams.TrueAlpha1Artifacts || icu.streams.TA1Art;

  let chart;

  if (!a1 || !time || a1.length === 0) {
    chart = {
      data: [],
      layout: { title: 'TrueAlpha1 DFA α1 — No alpha1 stream found' }
    };
  } else {
    const HRVT1 = 0.75;
    const HRVT2 = 0.50;

    const fmtTime = (sec) => {
      const m = Math.floor(sec / 60);
      const s = Math.floor(sec % 60);
      return m + ':' + (s < 10 ? '0' : '') + s;
    };

    const lineX = [], lineY = [];
    const aerX = [], aerY = [], aerT = [];
    const trnX = [], trnY = [], trnT = [];
    const anaX = [], anaY = [], anaT = [];
    const trsX = [], trsY = [], trsT = [];

    let validCount = 0;
    let steadyCount = 0;
    let aboveHrvt1 = 0;
    let aboveHrvt2 = 0;
    let maxY = 1.6;

    for (let i = 0; i < a1.length; i++) {
      const v = a1[i];
      const tSec = time[i];
      const tMin = tSec / 60.0;

      if (v == null || isNaN(v) || v <= 0) {
        lineX.push(tMin);
        lineY.push(null);
        continue;
      }

      validCount++;
      if (v > maxY) maxY = v;
      lineX.push(tMin);
      lineY.push(v);

      const isTrans = trans && trans[i] === 1;
      const artStr = (art && art[i] != null && !isNaN(art[i]) && art[i] >= 0)
        ? `<br>Art: ${art[i].toFixed(1)}%`
        : '';
      const hover = `${fmtTime(tSec)}<br>α1: ${v.toFixed(2)}${isTrans ? ' (~)' : ''}${artStr}`;

      if (isTrans) {
        trsX.push(tMin);
        trsY.push(v);
        trsT.push(hover);
      } else {
        steadyCount++;
        if (v < HRVT1) aboveHrvt1++;
        if (v < HRVT2) aboveHrvt2++;
        if (v >= HRVT1) {
          aerX.push(tMin); aerY.push(v); aerT.push(hover);
        } else if (v >= HRVT2) {
          trnX.push(tMin); trnY.push(v); trnT.push(hover);
        } else {
          anaX.push(tMin); anaY.push(v); anaT.push(hover);
        }
      }
    }

    const steadyPct = validCount > 0 ? Math.round((steadyCount * 100) / validCount) : 0;
    const titleText =
      `TrueAlpha1 DFA α1 — Steady: ${steadyPct}% | >HRVT1: ${fmtTime(aboveHrvt1)} | >HRVT2: ${fmtTime(aboveHrvt2)}`;

    const data = [
      {
        x: lineX,
        y: lineY,
        type: 'scatter',
        mode: 'lines',
        line: { color: 'rgba(148,163,184,0.35)', width: 1.5 },
        hoverinfo: 'skip',
        showlegend: false
      },
      {
        name: 'AER (≥0.75)',
        x: aerX, y: aerY, text: aerT,
        type: 'scatter', mode: 'markers',
        marker: { color: '#22c55e', size: 4 },
        hovertemplate: '%{text}<extra></extra>'
      },
      {
        name: 'TRN (0.50–0.75)',
        x: trnX, y: trnY, text: trnT,
        type: 'scatter', mode: 'markers',
        marker: { color: '#f59e0b', size: 4 },
        hovertemplate: '%{text}<extra></extra>'
      },
      {
        name: 'ANA (<0.50)',
        x: anaX, y: anaY, text: anaT,
        type: 'scatter', mode: 'markers',
        marker: { color: '#ef4444', size: 4.5 },
        hovertemplate: '%{text}<extra></extra>'
      }
    ];

    if (trsX.length > 0) {
      data.push({
        name: 'Transitional (~)',
        x: trsX, y: trsY, text: trsT,
        type: 'scatter', mode: 'markers',
        marker: { color: 'rgba(148,163,184,0.7)', symbol: 'circle-open', size: 4.5 },
        hovertemplate: '%{text}<extra></extra>'
      });
    }

    const layout = {
      title: { text: titleText, font: { size: 13 } },
      xaxis: { title: 'Time (min)', zeroline: false },
      yaxis: { title: 'DFA α1', range: [0, Math.min(2.2, maxY + 0.15)], zeroline: false },
      legend: { orientation: 'h', y: -0.22 },
      margin: { t: 40, r: 20, b: 60, l: 50 },
      shapes: [
        {
          type: 'line', xref: 'paper', x0: 0, x1: 1, y0: HRVT1, y1: HRVT1,
          line: { color: '#f59e0b', width: 1.5, dash: 'dash' }
        },
        {
          type: 'line', xref: 'paper', x0: 0, x1: 1, y0: HRVT2, y1: HRVT2,
          line: { color: '#ef4444', width: 1.5, dash: 'dash' }
        }
      ]
    };

    chart = { data, layout };
  }

  chart;
}
