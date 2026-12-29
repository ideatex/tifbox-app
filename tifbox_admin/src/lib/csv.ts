type Cell = string | number | boolean | null | undefined;
/** A leading = + - @ would run as a formula in a spreadsheet, so text like that gets a quote in front. */
export const cell = (v: Cell) => {
  let s = v == null ? '' : String(v);
  if (typeof v === 'string' && /^[=+\-@\t\r]/.test(s)) s = `'${s}`;
  return /[",\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
};
export const toCsv = (head: string[], rows: Cell[][]) => [head, ...rows].map((r) => r.map(cell).join(',')).join('\r\n');
export function download(name: string, head: string[], rows: Cell[][]) {
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob(['\uFEFF', toCsv(head, rows)], { type: 'text/csv;charset=utf-8' }));
  a.download = `${name}.csv`;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 5000);
}
