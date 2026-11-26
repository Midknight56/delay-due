import { HybridError, type Attachment, type JobContext, type Job } from '@kit';
import prompt from '@shared/prompts/f1b_reason.txt?raw';
import pack from '@shared/rules/ca-appr.json';
import { checkRead } from '@shared/logic/quote';
import { app, cloudOpen, guarded } from '../app/core';
import { type CaseRead, type CaseRecord, type Reason, missingVerdictFields, scrubNotice } from '../data/cases';

const secondReader = 'second_reader';

function prepare(record: CaseRecord) {
  const limit = app.hybrid.config.number('notice_max_chars');
  const text = scrubNotice(record.notice_text, record).slice(0, Math.min(2000, limit && limit > 0 ? limit : 2000)).trim();
  const expanded = prompt.replace(/\{pack\.(control_examples|safety_examples|outside_examples)\}/g,
    (_, name: 'control_examples' | 'safety_examples' | 'outside_examples') => pack[name].map((example) => example.text).join('; '));
  return { text, input: { prompt: 'Answer with a JSON object with class and quote fields.\n\n' +
    expanded.replace('{notice_text}', () => text) } };
}

function checked(answer: Reason, text: string) {
  return text.includes(answer.quote) ? checkRead(answer, text) : { ok: false as const, reason: 'Quote was not copied exactly.' };
}

export async function confirmNotice(id: string, raw: string) {
  const repo = app.repo;
  const saved = await guarded(() => repo.updateCase(id, (current) => {
    const text = scrubNotice(raw.slice(0, 4000), current);
    // The same words again keep the class picked by hand; new words need a new pick.
    return { ...current, notice_text: text, device_read: null, cloud_read: null,
      chosen_class: text === current.notice_text ? current.chosen_class ?? null : null };
  }));
  if (!saved || app.repo !== repo) return false;
  const latest = repo.snap().cases.find((item) => item.id === id);
  if (!latest || latest.notice_text !== saved.notice_text || missingVerdictFields(latest).length) return true;
  const { input, text } = prepare(saved);
  if (!text) return true;
  // No on device model (most judges' phones, every browser without one): with Cloud help on, the cloud reader starts
  // now; What goes up asks first.
  if ((await app.hybrid.gate.check(['text'])).kind !== 'available') {
    if (cloudOpen() && secondReaderEnabled() && repo === app.repo) await requestSecond(latest);
    return app.repo === repo;
  }
  const result = await app.hybrid.router.runChecked<Reason>('notice_reason', input, {
    opts: { mode: 'ONLY_ON_DEVICE' }, check: (answer) => checked(answer, text),
  });
  if (result.ok && result.sourceReported && result.source === 'device' && result.value && repo === app.repo) {
    const read: CaseRead = { ...result.value, side: 'device', model: result.modelName ?? 'device', at: new Date().toISOString() };
    await guarded(() => repo.updateCase(id, (current) => current.notice_text === saved.notice_text &&
      !current.device_read && !missingVerdictFields(current).length
      ? { ...current, device_read: read }
      : null));
  }
  return app.repo === repo;
}

export interface BookingRead {
  flight_no?: unknown;
  date?: unknown;
  sched_arrival?: unknown;
  booking_ref?: unknown;
  names?: unknown;
}

export async function readBooking(text: string): Promise<BookingRead | null> {
  const result = await app.hybrid.router.runChecked<BookingRead>('booking_paste', {
    prompt: 'Copy only fields present as JSON: flight_no, date (YYYY-MM-DD), sched_arrival (with offset), booking_ref, names (an array of strings). Leave missing fields empty.\n\n' + text.slice(0, 2000),
  }, { check: (value) => value && typeof value === 'object' && !Array.isArray(value)
    ? { ok: true } : { ok: false, reason: 'Expected booking fields.' } });
  return result.ok && result.sourceReported && result.source === 'device' ? result.value ?? null : null;
}

/** A booking read for the open workspace. A sign up during the read moves the same workspace to the account, so
 *  only a different workspace drops the answer. */
export async function readBookingHere(text: string): Promise<BookingRead | null> {
  const workspace = app.repo.snap().workspace?.id;
  const value = await readBooking(text);
  return value && workspace && app.repo.snap().workspace?.id === workspace ? value : null;
}

export async function readPhoto(attachment: Attachment): Promise<string | null> {
  const result = await app.hybrid.router.runChecked<{ text: string }>('notice_photo', {
    prompt: 'Copy the words from this notice into the JSON field "text". Use only words in the picture.',
    attachments: [attachment],
  });
  return result.ok && result.sourceReported && result.source === 'device'
    ? result.value?.text.trim().slice(0, 4000) || null : null;
}

/** A notice reason cannot be read here: no on device model and Cloud help closed. */
export const cannotReadHere = () => app.state.gate.kind !== 'available' && !cloudOpen();
/** Why it cannot be read here: Cloud help off, or on but closed (no settings check yet, offline, not allowed). */
export const cannotReadKey = () => (app.state.consent.cloud_help_on ? 'verdict.cloud_closed' : 'verdict.no_model');

export const secondReaderEnabled = () => app.hybrid.config.string('second_reader_enabled') !== 'false';

function currentJob(record: CaseRecord) {
  return app.hybrid.jobs.list().then((jobs) => jobs.find((job) =>
    job.kind === secondReader && job.sourceVersion === record.id &&
    ['waiting', 'waiting_quota', 'running', 'blocked'].includes(job.status)));
}

export async function requestSecond(record: CaseRecord) {
  if (missingVerdictFields(record).length) return;
  const { text, input } = prepare(record);
  const repo = app.repo;
  if (!text || !secondReaderEnabled() || await currentJob(record) || app.repo !== repo) return;
  const desc = app.hybrid.router.describe(secondReader, input);
  const online = app.signal.online();
  const approved = online && await reviewSecond(record);
  if (online && !approved) return;
  const latest = repo.snap().cases.find((item) => item.id === record.id);
  if (app.repo !== repo || !latest || latest.notice_text !== record.notice_text || missingVerdictFields(latest).length) return;
  await app.hybrid.queue.enqueue('second_reader', secondReader, { id: record.id, text },
    { private: true, bytes: desc.bytes, approved, sourceVersion: record.id });
  void app.hybrid.queue.tick();
}

async function reviewSecond(record: CaseRecord, modelIndex?: number): Promise<boolean> {
  const repo = app.repo;
  const { text, input } = prepare(record);
  const current = () => {
    const latest = repo.snap().cases.find((item) => item.id === record.id);
    return app.repo === repo && latest && !missingVerdictFields(latest).length && prepare(latest).input.prompt === input.prompt;
  };
  if (!text || !secondReaderEnabled() || !current()) return false;
  const desc = app.hybrid.router.describe(secondReader, input, modelIndex === undefined ? {} : { modelIndex });
  if (await app.hybrid.preview.confirm(desc) !== 'send' || !current() || !cloudOpen()) return false;
  if (modelIndex === undefined) return true;
  const result = await app.hybrid.router.run<Reason>('second_reader', input, { consentGiven: true, modelIndex, stepDown: false });
  if (!result.sourceReported || result.source !== 'cloud' || !result.value || !checked(result.value, text).ok) {
    throw new HybridError('bad_request', 'The second reader could not quote the notice.');
  }
  if (current()) {
    const read: CaseRead = { ...result.value, side: 'cloud', model: result.modelName ?? 'cloud', at: new Date().toISOString() };
    await repo.updateCase(record.id, (latest) => latest.notice_text === record.notice_text && !missingVerdictFields(latest).length
      ? { ...latest, cloud_read: read,
        chosen_class: !latest.cloud_read && latest.device_read && latest.device_read.class !== read.class ? null : latest.chosen_class }
      : null);
  }
  return true;
}

export async function runSecond(_job: Job, { payload, modelIndex }: JobContext) {
  const record = payload && typeof payload === 'object' && !Array.isArray(payload)
    ? app.repo.snap().cases.find((item) => item.id === payload.id && prepare(item).text === payload.text)
    : null;
  if (!record || !(await reviewSecond(record, modelIndex))) throw new HybridError('bad_request', 'The review is no longer available.');
  return null;
}

const reviewing = new Set<string>();

export async function reviewPendingSeconds() {
  const repo = app.repo;
  const store = app.store;
  const { jobs, queue } = app.hybrid;
  for (const job of await jobs.list()) {
    if (!app.signal.online() || repo !== app.repo || !secondReaderEnabled()) return;
    if (job.kind !== secondReader || job.status !== 'waiting' || job.approved ||
      !job.payloadRef || reviewing.has(job.id)) continue;
    reviewing.add(job.id);
    try {
      const saved = await store.get<{ id: string; text: string }>('work', job.payloadRef);
      const record = repo.snap().cases.find((item) => item.id === saved?.id && prepare(item).text === saved.text);
      const approved = !!record && await reviewSecond(record);
      if (repo !== app.repo || (await jobs.get(job.id))?.status !== 'waiting') continue;
      if (approved) await jobs.update(job.id, { approved: true });
      else await queue.remove(job.id);
    } finally {
      reviewing.delete(job.id);
    }
  }
  await queue.tick();
}
