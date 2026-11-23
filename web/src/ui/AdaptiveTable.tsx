import { useLayoutEffect, useRef, useState } from 'preact/hooks';
import { WholeWords } from './parts';

type Cell = { value: string | number; mono?: boolean; bytes?: number };
type Column = { label: string; numeric?: boolean };
type Row = { id: string; cells: Cell[] };

export function AdaptiveTable({ columns, rows, ...attrs }: {
  columns?: Column[];
  rows: Row[];
  'data-ledger'?: boolean;
  'data-up-log'?: boolean;
}) {
  const frame = useRef<HTMLDivElement>(null);
  const table = useRef<HTMLTableElement>(null);
  const [stacked, setStacked] = useState(false);

  useLayoutEffect(() => {
    const outer = frame.current!;
    const grid = table.current!;
    const fit = () => setStacked(grid.offsetWidth > outer.clientWidth);
    const observer = new ResizeObserver(fit);
    observer.observe(outer);
    observer.observe(grid);
    fit();
    return () => observer.disconnect();
  }, []);

  const value = (cell: Cell) => <span class={cell.mono ? 'mono' : undefined} data-bytes={cell.bytes}>
    <WholeWords text={String(cell.value)} />
  </span>;

  return <div class="table-frame" ref={frame} {...attrs}>
    <table class={`table${stacked ? ' table-measure' : ''}`} ref={table} aria-hidden={stacked || undefined}>
      {columns && <thead><tr>{columns.map((col) => <th scope="col" class={col.numeric ? 'num' : undefined}>
        {value({ value: col.label })}
      </th>)}</tr></thead>}
      <tbody>{rows.map((row) => <tr key={row.id}>{row.cells.map((cell, index) => {
        if (index === 0) return <th scope="row">{value(cell)}</th>;
        return <td class={columns?.[index]?.numeric ? 'num' : undefined}>{value(cell)}</td>;
      })}</tr>)}</tbody>
    </table>
    {stacked && <div class="table-stack">
      {columns ? rows.map((row) => <dl class="table-record" key={row.id}>
        {row.cells.map((cell, index) => <div><dt>{value({ value: `${columns[index].label}:` })}</dt><dd>{value(cell)}</dd></div>)}
      </dl>) : <dl class="table-record">
        {rows.map(({ id, cells: [label, cell] }) => <div key={id}><dt>{value({ value: `${label.value}:` })}</dt><dd>{value(cell)}</dd></div>)}
      </dl>}
    </div>}
  </div>;
}
