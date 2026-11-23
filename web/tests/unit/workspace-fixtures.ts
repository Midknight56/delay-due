import payloads from '../../../shared/fixtures/sync-payloads/web.json';
import { withWorkspaceFields } from '../../../shared/fixtures/workspace-fields';

export function webSyncFixture() {
  return {
    ...payloads,
    writes: payloads.writes.map((write) =>
      write.kind === 'workspace' && write.data ? { ...write, data: withWorkspaceFields(write.data) } : write),
  };
}
