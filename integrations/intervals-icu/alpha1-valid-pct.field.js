// Intervals.icu Custom Activity Field: α1 Valid % (Code: TA1ValidPct)
// Units: % | Format: .1f
{
  const a1 = icu.streams.dfa_a1;
  if (!a1 || a1.length === 0) null;
  else {
    let v = 0;
    for (let i = 0; i < a1.length; i++) {
      if (a1[i] != null && !isNaN(a1[i]) && a1[i] > 0) v++;
    }
    (v * 100.0) / a1.length;
  }
}
