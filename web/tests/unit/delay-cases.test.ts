import { expect, it } from 'vitest';
import deviceOnly from '../../../shared/tables/device_only.json';
import { replay } from '../../src/data/journal';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { createRepo, workspacePath } from '../../src/data/repo';
import { createMemoryRemote } from '../../src/data/syncRemote';
import { routeFor } from '../../src/app/route';
import { saveSetup } from '../../src/screens/S02Setup';
import { filterCases } from '../../src/screens/S03Home';

async function workspace() {
  const store = createMemoryOwnerStore('local/cases');
  const repo = createRepo({ store });
  const saved = await repo.createWorkspace({ name: 'My delays' });
  return { repo, store, prefix: workspacePath(saved.id) + '/cases/' };
}

it('saves Setup once and starts with no cases', async () => {
  const store = createMemoryOwnerStore('local/setup');
  const repo = createRepo({ store });
  expect(await saveSetup(repo)).toBe(true);
  expect(await saveSetup(repo)).toBe(false);
  expect(await store.all('records')).toHaveLength(1);
  expect(repo.snap().cases).toEqual([]);
  expect(routeFor({ hasWorkspace: true, tourDone: true, route: 'setup' })).toBe('home');
});

it('creates a blank draft in the workspace and finds it again after reload', async () => {
  const { repo, store, prefix } = await workspace();
  const draft = await repo.createCase(repo.snap().workspace!.id);
  expect(draft.id).toMatch(/^[0-7][0-9A-HJKMNP-TV-Z]{25}$/);
  expect(draft).toMatchObject({ pack: 'ca-appr', state: 'draft', revision: 1, amount: null, claim_by: null });
  expect(await store.get('records', prefix + draft.id)).toEqual(draft);
  const reopened = createRepo({ store });
  await reopened.load();
  expect(reopened.snap().cases).toEqual([draft]);
});

it('keeps drafts, verdicts and sent cases open and moves answered cases to Done', async () => {
  const { repo, prefix } = await workspace();
  const drafts = await Promise.all(Array.from({ length: 4 }, () => repo.createCase(repo.snap().workspace!.id)));
  const states = ['draft', 'verdict', 'sent', 'answered'] as const;
  for (const [index, draft] of drafts.entries()) {
    await repo.putDomainRecord(prefix + draft.id, {
      ...draft, state: states[index], revision: 2, flight_no: 'ZZ123', incident_date: '2026-11-23',
      sched_arrival: '2026-11-23T11:00:00Z', actual_arrival: '2026-11-23T17:20:00Z',
    });
  }
  expect(filterCases(repo.snap().cases, false).map(({ state }) => state).sort()).toEqual(['draft', 'sent', 'verdict']);
  expect(filterCases(repo.snap().cases, true).map(({ id }) => id)).toEqual([drafts[3]!.id]);
});

it('sends a case write without any device only field', async () => {
  const { repo, store, prefix } = await workspace();
  const remote = createMemoryRemote();
  const draft = await repo.createCase(repo.snap().workspace!.id);
  const path = prefix + draft.id;
  const local = { ...draft, booking_ref: 'LOCAL', passenger_names: ['Example'], notice_photo: 'local/photo' };
  await repo.putDomainRecord(path, local);
  expect(await store.get('records', path)).toEqual(local);
  const result = await replay(store, remote, { canSync: () => true });
  expect(result.denied).toBe(0);
  const sent = remote.docs.get(path);
  expect(sent).toMatchObject({
    id: draft.id, state: 'draft', amount: null,
    flight_no: null, incident_date: null, sched_arrival: null, actual_arrival: null,
  });
  for (const key of deviceOnly) expect(sent).not.toHaveProperty(key);
});

it.each([['delay', 'draft'], ['cancellation', 'verdict']] as const)(
  'keeps a %s with no actual arrival in %s',
  async (incident_type, state) => {
    const { repo } = await workspace();
    const draft = await repo.createCase(repo.snap().workspace!.id);
    const saved = await repo.updateCase(draft.id, (current) => ({
      ...current, incident_type, flight_no: 'ZZ123', incident_date: '2026-11-23',
      sched_arrival: '2026-11-23T11:00:00Z', actual_arrival: null, chosen_class: 'control',
    }));
    expect(saved?.state).toBe(state);
  },
);
