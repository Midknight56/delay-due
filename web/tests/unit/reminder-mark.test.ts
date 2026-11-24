// The Reminders step is ticked only when the case has a reminder or an answer; a new case shows an empty ring,
// as on Android. Before, the step was always ticked, even with "No reminders due" under it.
import { expect, it } from 'vitest';
import * as cases from '../../src/data/cases';
import { reminderMark } from '../../src/screens/S10Reminders';

const stamp = '2026-02-12T15:00:00.000Z';

it('a new case has no reminder, so its Reminders step is not ticked', () => {
  expect(reminderMark(cases.draftCase('case-a', stamp))).toBe('todo');
});

it('an answered case ticks its Reminders step', () => {
  expect(reminderMark({ ...cases.draftCase('case-a', stamp), state: 'answered' })).toBe('done');
});
