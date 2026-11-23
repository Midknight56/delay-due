import { startServiceWorker, type SwHandle } from '../../kit/serviceWorker';
import { app, set } from './core';
import { t } from '../ui/parts';

export interface OfflineState { ready: boolean; noShell: boolean; updateReady: boolean }
export const offlineStart: OfflineState = { ready: false, noShell: false, updateReady: false };

/** The words for the offline line: ready, still saving, or no saved copy yet. */
export function offlineWords(o: OfflineState): string {
  if (o.ready) return t('offline.ready');
  if (o.noShell) return t('offline.no_shell');
  return t('offline.saving');
}

/** Screens where a capture or an export may be in progress: an update never swaps the app under them. */
export const canUpdateOn = (route: string) => route !== 'setup' && !route.includes('?');

let handle: SwHandle | null = null;

/** Starts the worker in a built app only (the dev server's files change on every edit). */
export async function startOffline(nav: Navigator = navigator) {
  if (!import.meta.env.PROD || !nav.serviceWorker) return;
  let o = { ...offlineStart };
  const put = (next: Partial<OfflineState>) => { o = { ...o, ...next }; set({ offline: o }); };
  handle = await startServiceWorker(nav, app.signal, { onChange: (s) => put(s) });
  if (nav.serviceWorker.controller) put({ ready: true });
  nav.serviceWorker.addEventListener('controllerchange', () => put({ ready: true }));
  nav.serviceWorker.ready.then(() => { if (nav.serviceWorker.controller) put({ ready: true }); }).catch(() => {});
}

/** The person tapped Update: applied only when an edit is closed. */
export function applyUpdate(route: string): boolean {
  if (!handle || !canUpdateOn(route)) return false;
  handle.apply();
  return true;
}
