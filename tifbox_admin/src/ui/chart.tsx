'use client';
import { useState } from 'react';

export interface Bar { label: string; short: string; value: number }
/** One series, so there is no legend. Each column can be hovered, tapped or focused, and a table holds the same numbers. */
export function BarChart({ bars, format, title }: { bars: Bar[]; format: (n: number) => string; title: string }) {
  const [at, setAt] = useState<number | null>(null);
  const top = nice(Math.max(...bars.map((b) => b.value), 0));
  const every = Math.ceil(bars.length / 8);
  const shown = at === null ? null : bars[at];
  return (
    <figure className="chart">
      <figcaption className="sr-only">{title}</figcaption>
      <div className="chart-read" aria-live="polite">{shown ? <><strong>{format(shown.value)}</strong> {shown.label}</> : <><strong>{format(bars.reduce((s, b) => s + b.value, 0))}</strong> in total</>}</div>
      <div className="chart-plot" onMouseLeave={() => setAt(null)}>
        {[1, 0.5, 0].map((f) => <span key={f} className="chart-line" style={{ bottom: `${f * 100}%` }}><i>{f === 0 ? '0' : format(top * f)}</i></span>)}
        <div className="chart-bars">
          {bars.map((b, i) => (
            <button key={b.label} type="button" aria-label={`${b.label}: ${format(b.value)}`} className={at === i ? 'on' : undefined} onMouseEnter={() => setAt(i)} onFocus={() => setAt(i)} onBlur={() => setAt(null)} onClick={() => setAt(i)}>
              <span style={{ height: `${top ? (b.value / top) * 100 : 0}%` }} />
            </button>
          ))}
        </div>
      </div>
      <div className="chart-axis" aria-hidden>{bars.map((b, i) => <span key={b.label} className={(i / every) % 2 ? 'alt' : undefined}>{i % every === 0 ? b.short : ''}</span>)}</div>
      <details className="chart-table"><summary>Show as a table</summary><table><tbody>{bars.map((b) => <tr key={b.label}><th scope="row">{b.label}</th><td>{format(b.value)}</td></tr>)}</tbody></table></details>
    </figure>
  );
}
export function nice(n: number) {
  if (n <= 0) return 1;
  const p = 10 ** Math.floor(Math.log10(n));
  return [1, 2, 4, 5, 10].map((m) => m * p).find((x) => x >= n)!;
}
