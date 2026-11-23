import type { Job, JobHandler } from '@kit';
import { app } from '../app/core';
import { sha256Hex } from '../data/journal';
import { jobDoc } from '../data/jobDoc';
import { runSecond } from './caseReads';
import { readTariffJob } from './tariff';
import { tariffFeature } from './features';

/** Add a handler for each queued feature an app introduces. */
export function jobHandlers(): Record<string, JobHandler> {
  return { second_reader: runSecond, [tariffFeature]: readTariffJob };
}

async function jobDocumentId(id: string): Promise<string> {
  if (/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(id)) return id;
  // The queue uses ULIDs. The journal and cloud job records use UUIDs.
  const hash = await sha256Hex(id);
  const variant = '89ab'[Number.parseInt(hash[16]!, 16) & 3];
  return `${hash.slice(0, 8)}-${hash.slice(8, 12)}-4${hash.slice(13, 16)}-${variant}${hash.slice(17, 20)}-${hash.slice(20, 32)}`;
}

export async function mirrorJob(job: Job) {
  if (!app.state.snap.workspace || job.deviceId !== app.state.prefs.device_id) return;
  const repo = app.repo;
  const id = await jobDocumentId(job.id);
  if (app.repo !== repo) return;
  const previous = repo.snap().jobs.find((row) => row.id === id);
  await repo.putJob(jobDoc(job, id, previous, job.deviceId, new Date(job.updatedAt).toISOString()));
}
