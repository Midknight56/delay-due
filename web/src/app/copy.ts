import { app } from './core';
import { act } from './act';
import { buildCopy } from './workspaces';
import { todayIso } from './format';
export { t } from './strings';

export async function exportCopy(): Promise<void> {
  await act('archive', { action: 'save' }, exportCopy0);
}

async function exportCopy0(): Promise<void> {
  app.telemetry.log('save_copy_start');
  const archive = await buildCopy();
  const blob = new Blob([JSON.stringify(archive, null, 2)], { type: 'application/json' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = `delay-due-copy-${todayIso()}.json`;
  document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  app.telemetry.log('save_copy_end', { ok: '1' });
}
