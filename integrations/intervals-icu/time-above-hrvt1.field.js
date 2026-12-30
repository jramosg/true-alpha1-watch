// Intervals.icu Custom Activity Field: Time above HRVT1 (Code: TA1BelowVT1)
// Units: min | Format: .1f
{
  const a1 = icu.streams.dfa_a1;
  const trans = icu.streams.TrueAlpha1Transitional;
  if (!a1) null;
  else {
    let s = 0;
    for (let i = 0; i < a1.length; i++) {
      if (a1[i] > 0 && a1[i] < 0.75 && (!trans || trans[i] !== 1)) s++;
    }
    s / 60.0;
  }
}
