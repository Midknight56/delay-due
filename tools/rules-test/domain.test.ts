import { readFileSync } from 'node:fs';
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';
import { assertFails, assertSucceeds, initializeTestEnvironment, type RulesTestEnvironment } from '@firebase/rules-unit-testing';
import { collection, deleteDoc, doc, getDoc, getDocs, setDoc, updateDoc, type Firestore } from 'firebase/firestore';
import records from '../../shared/fixtures/logic/domain_records.json';

// The refusal cases R1 to R17 of the Delay Due Firebase plan (R18 is the kit's job test in sync-walk.test.ts).
const wsId = '00000000-0000-4000-8000-000000000001';
const date = '2026-11-02T15:00:00.000Z';
const workspace = { id: wsId, schema_version: 1, name: 'Trips', revision: 1, created_at: date, updated_at: date };
const ws = `users/alice/workspaces/${wsId}`;
const casePath = `${ws}/cases/${records.cases.id}`;
const eventPath = `${casePath}/events/${records.events.id}`;
const cardPath = `${ws}/cards/${records.cards.id}`;
const kase = records.cases as Record<string, unknown>;
const event = records.events as Record<string, unknown>;
const card = records.cards as Record<string, unknown>;

const rulesFile = process.env.RULES_FILE ?? new URL('../../firebase/firestore.rules', import.meta.url);
const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8081').split(':');
let env: RulesTestEnvironment;
const as = (uid: string) => env.authenticatedContext(uid).firestore() as unknown as Firestore;
const guest = () => env.unauthenticatedContext().firestore() as unknown as Firestore;

async function seed(...rows: [string, Record<string, unknown>][]) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore() as unknown as Firestore;
    for (const [path, data] of rows) await setDoc(doc(db, path), data);
  });
}
const seedAll = () => seed([ws, workspace], [casePath, kase], [eventPath, event], [cardPath, card]);

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-delay-due',
    firestore: { rules: readFileSync(rulesFile, 'utf8'), host, port: Number(port) },
  });
});
afterAll(async () => { await env?.cleanup(); });
beforeEach(async () => { await env.clearFirestore(); });

describe('allowed: the owner keeps cases, events and cards', () => {
  it('creates, reads, lists, updates and deletes a case, an event and a card', async () => {
    await seed([ws, workspace]);
    const db = as('alice');
    await assertSucceeds(setDoc(doc(db, casePath), kase));
    await assertSucceeds(setDoc(doc(db, eventPath), event));
    await assertSucceeds(setDoc(doc(db, cardPath), card));
    await assertSucceeds(getDoc(doc(db, casePath)));
    await assertSucceeds(getDocs(collection(db, `${ws}/cases`)));
    await assertSucceeds(getDocs(collection(db, `${casePath}/events`)));
    await assertSucceeds(getDocs(collection(db, `${ws}/cards`)));
    await assertSucceeds(updateDoc(doc(db, casePath), { state: 'sent', sent_on: '2026-11-03', revision: 2 }));
    await assertSucceeds(updateDoc(doc(db, eventPath), { text: 'Gate agent said crew again.' }));
    await assertSucceeds(updateDoc(doc(db, cardPath), { page: null }));
    await assertSucceeds(deleteDoc(doc(db, eventPath)));
    await assertSucceeds(deleteDoc(doc(db, casePath)));
    await assertSucceeds(deleteDoc(doc(db, cardPath)));
  });

  it('accepts a blank draft: no flight number, date or times yet', async () => {
    await seed([ws, workspace]);
    await assertSucceeds(setDoc(doc(as('alice'), `${ws}/cases/case-6`), {
      ...records.draft_case, id: 'case-6', incident_type: 'delay',
      flight_no: null, incident_date: null, sched_arrival: null, actual_arrival: null,
    }));
  });

  it('accepts a cancellation refunded with no new booking, which has no arrival time', async () => {
    await seed([ws, workspace]);
    await assertSucceeds(setDoc(doc(as('alice'), `${ws}/cases/case-5`), {
      ...records.draft_case, id: 'case-5', chose_refund: true, actual_arrival: null,
    }));
  });

  it('accepts a draft case with every nullable field null, and a case with both reads and a chosen class', async () => {
    await seed([ws, workspace]);
    const db = as('alice');
    await assertSucceeds(setDoc(doc(db, `${ws}/cases/${records.draft_case.id}`), records.draft_case));
    await assertSucceeds(setDoc(doc(db, casePath), {
      ...kase, chosen_class: 'safety', cloud_read: { ...(kase.cloud_read as object), class: 'safety', quote: 'crew' },
    }));
  });
});

describe('refused', () => {
  it('R1: a stranger cannot read, write or delete another person\'s case, event or card', async () => {
    await seedAll();
    const bob = as('bob');
    for (const [path, data] of [[casePath, kase], [eventPath, event], [cardPath, card]] as const) {
      await assertFails(getDoc(doc(bob, path)));
      await assertFails(setDoc(doc(bob, path), data));
      await assertFails(deleteDoc(doc(bob, path)));
    }
    await assertFails(getDocs(collection(bob, `${ws}/cases`)));
  });

  it('R2: a signed out person can neither read nor write', async () => {
    await seedAll();
    for (const [path, data] of [[casePath, kase], [eventPath, event], [cardPath, card]] as const) {
      await assertFails(getDoc(doc(guest(), path)));
      await assertFails(setDoc(doc(guest(), path), data));
    }
  });

  it('R3: an unknown collection is denied', async () => {
    await seedAll();
    const db = as('alice');
    await assertFails(setDoc(doc(db, `${casePath}/notes/n1`), { text: 'x' }));
    await assertFails(setDoc(doc(db, `${ws}/tickets/t1`), { text: 'x' }));
    await assertFails(getDoc(doc(db, `${ws}/tickets/t1`)));
  });

  it('R4: a case, event or card with an unknown key, a missing key or another id is refused', async () => {
    await seed([ws, workspace], [casePath, kase]);
    const db = as('alice');
    await assertFails(setDoc(doc(db, casePath), { ...kase, extra: true }));
    const { flight_no: _f, ...noFlight } = kase;
    await assertFails(setDoc(doc(db, casePath), noFlight));
    await assertFails(setDoc(doc(db, `${ws}/cases/case-9`), kase));
    await assertFails(setDoc(doc(db, eventPath), { ...event, extra: true }));
    await assertFails(setDoc(doc(db, cardPath), { ...card, extra: true }));
  });

  it('R5: a case holding the booking code or passenger names never reaches the cloud', async () => {
    await seed([ws, workspace]);
    const db = as('alice');
    await assertFails(setDoc(doc(db, casePath), { ...kase, booking_ref: 'ABC123' }));
    await assertFails(setDoc(doc(db, casePath), { ...kase, passenger_names: ['Alex Lee'] }));
    await assertFails(setDoc(doc(db, casePath), { ...kase, notice_photo: 'local-1' }));
  });

  it('R6: an event holding a photo never reaches the cloud', async () => {
    await seed([ws, workspace], [casePath, kase]);
    const db = as('alice');
    for (const field of ['photo_local_id', 'image', 'picture']) {
      await assertFails(setDoc(doc(db, eventPath), { ...event, [field]: 'local-1' }));
    }
  });

  it('R7: code owns the money and the dates: a case holding amount, claim_by, answer_due or delay_minutes is refused', async () => {
    await seed([ws, workspace], [casePath, kase]);
    const db = as('alice');
    for (const [field, value] of [['amount', 700], ['claim_by', '2027-11-02'], ['answer_due', '2026-12-03'], ['delay_minutes', 375]] as const) {
      await assertFails(setDoc(doc(db, `${ws}/cases/case-3`), { ...kase, id: 'case-3', [field]: value }));
      await assertFails(updateDoc(doc(db, casePath), { [field]: value, revision: 2 }));
    }
  });

  it('R8: an update cannot change the creation time', async () => {
    await seed([ws, workspace], [casePath, kase]);
    await assertFails(updateDoc(doc(as('alice'), casePath), { created_at: '2026-11-03T00:00:00.000Z', revision: 2 }));
  });

  it('R9: an update must step the revision by exactly 1', async () => {
    await seed([ws, workspace], [casePath, kase]);
    const db = as('alice');
    await assertFails(updateDoc(doc(db, casePath), { state: 'sent' }));
    await assertFails(updateDoc(doc(db, casePath), { state: 'sent', revision: 3 }));
  });

  it('R10: a class outside the four is refused', async () => {
    await seed([ws, workspace]);
    const db = as('alice');
    await assertFails(setDoc(doc(db, casePath), { ...kase, device_read: { ...(kase.device_read as object), class: 'weather' } }));
    await assertFails(setDoc(doc(db, casePath), { ...kase, chosen_class: 'weather' }));
  });

  it('R11: not_stated needs an empty quote, and any other class needs a quote', async () => {
    await seed([ws, workspace]);
    const db = as('alice');
    const read = kase.device_read as Record<string, unknown>;
    await assertFails(setDoc(doc(db, casePath), { ...kase, device_read: { ...read, class: 'not_stated', quote: 'crew' } }));
    await assertFails(setDoc(doc(db, casePath), { ...kase, device_read: { ...read, quote: '' } }));
    await assertFails(setDoc(doc(db, casePath), { ...kase, device_read: { ...read, side: 'server' } }));
    await assertSucceeds(setDoc(doc(db, casePath), { ...kase, device_read: { ...read, class: 'not_stated', quote: '' } }));
  });

  it('R12: notice text over 4,000 characters, or a flight number under 2 or over 8, is refused', async () => {
    await seed([ws, workspace]);
    const db = as('alice');
    await assertFails(setDoc(doc(db, casePath), { ...kase, notice_text: 'a'.repeat(4001) }));
    await assertFails(setDoc(doc(db, casePath), { ...kase, flight_no: 'A' }));
    await assertFails(setDoc(doc(db, casePath), { ...kase, flight_no: 'AC1234567' }));
    await assertSucceeds(setDoc(doc(db, casePath), { ...kase, notice_text: 'a'.repeat(4000), flight_no: 'AC123456' }));
  });

  it('R13: a state, carrier size, notice time, incident type or pack outside its list is refused', async () => {
    await seed([ws, workspace]);
    const db = as('alice');
    for (const [field, value] of [['state', 'paid'], ['carrier_size', 'huge'], ['told_days_before', '30'],
      ['incident_type', 'lost_bag'], ['pack', 'eu-261']] as const) {
      await assertFails(setDoc(doc(db, casePath), { ...kase, [field]: value }));
    }
  });

  it('R14: a date that does not exist is refused', async () => {
    await seed([ws, workspace]);
    const db = as('alice');
    for (const field of ['incident_date', 'sent_on', 'received_on', 'answered_on']) {
      await assertFails(setDoc(doc(db, casePath), { ...kase, [field]: '2027-02-30' }));
    }
    await assertFails(setDoc(doc(db, casePath), { ...kase, sched_arrival: 'tomorrow' }));
  });

  it('R14b: a delay always has an arrival time', async () => {
    await seed([ws, workspace]);
    await assertFails(setDoc(doc(as('alice'), casePath), { ...kase, actual_arrival: null }));
  });

  it('R14c: past the draft, a case needs its flight number, date and times', async () => {
    await seed([ws, workspace]);
    const db = as('alice');
    for (const field of ['flight_no', 'incident_date', 'sched_arrival', 'actual_arrival']) {
      await assertFails(setDoc(doc(db, casePath), { ...kase, [field]: null }));
    }
  });

  it('R15: an event must belong to its parent case', async () => {
    await seed([ws, workspace], [casePath, kase]);
    await assertFails(setDoc(doc(as('alice'), eventPath), { ...event, case_id: 'case-9' }));
  });

  it('R16: a card needs a quote word for word, never blank', async () => {
    await seed([ws, workspace]);
    const db = as('alice');
    await assertFails(setDoc(doc(db, cardPath), { ...card, quote: '' }));
    await assertFails(setDoc(doc(db, cardPath), { ...card, page: 0 }));
    await assertFails(setDoc(doc(db, cardPath), { ...card, source_name: '' }));
  });

  it('R17: while Delete my data runs, writes stop but cleanup deletes still work', async () => {
    await seedAll();
    await seed(['users/alice/deletion/marker', { schema_version: 1, started_at: new Date() }]);
    const db = as('alice');
    await assertFails(setDoc(doc(db, `${ws}/cases/case-4`), { ...kase, id: 'case-4' }));
    await assertFails(updateDoc(doc(db, casePath), { state: 'sent', revision: 2 }));
    await assertFails(setDoc(doc(db, `${casePath}/events/event-2`), { ...event, id: 'event-2' }));
    await assertFails(setDoc(doc(db, `${ws}/cards/card-2`), { ...card, id: 'card-2' }));
    await assertSucceeds(deleteDoc(doc(db, eventPath)));
    await assertSucceeds(deleteDoc(doc(db, casePath)));
    await assertSucceeds(deleteDoc(doc(db, cardPath)));
  });
});
