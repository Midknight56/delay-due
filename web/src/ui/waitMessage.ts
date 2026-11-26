import type { Job } from '@kit';

export function waitMessageKey(online: boolean, hasUser: boolean, lastError: Job['lastError'] = null) {
  if (!online) return 'wait.signal';
  if (lastError !== 'offline') return;
  return hasUser ? 'wait.cloud_pending' : 'wait.sign_in';
}
