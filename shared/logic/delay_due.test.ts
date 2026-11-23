import { describe, expect, it } from 'vitest';
import fixture from '../fixtures/logic/delay_due.json';
import { amountFor, type AmountInput } from './amount';
import { compareReads } from './compare';
import { answerDue, claimBy } from './dates';
import { delayMinutes } from './delay';
import { remindersIcs } from './ics';
import { fillLetter } from './letter';
import { checkRead } from './quote';

describe('delay due cases', () => {
  it.each(fixture.delay)('delay: $name', ({ input: [scheduled, actual], expected }) => {
    expect(delayMinutes(scheduled, actual)).toEqual(expected);
  });

  it.each(fixture.amount)('amount: $name', ({ input, expected }) => {
    expect(amountFor({ ...fixture.amountDefaults, ...input } as AmountInput)).toEqual(expected);
  });

  it.each(fixture.claimBy)('claim by: $name', ({ input, expected }) => {
    expect(claimBy(input)).toEqual(expected);
  });

  it.each(fixture.answerDue)('answer due: $name', ({ input, expected }) => {
    expect(answerDue(input.receivedOn)).toEqual(expected);
  });

  it.each(fixture.quote)('quote: $name', ({ input, expected }) => {
    expect(checkRead(input.read, input.noticeText)).toEqual(expected);
  });

  it.each(fixture.compare)('compare: $name', ({ input, expected }) => {
    expect(compareReads(input.device, input.cloud)).toEqual(expected);
  });

  it.each(fixture.letter)('letter: $name', ({ input, expected }) => {
    expect(fillLetter(input.draft, input.slots)).toEqual(expected);
  });

  it.each(fixture.ics)('calendar: $name', ({ input, expected }) => {
    expect(remindersIcs(input)).toEqual(expected);
  });

  it('calendar keeps event IDs when the dates and generation time change', () => {
    const input = fixture.ics[0].input;
    const ids = (file: string | null) => file?.match(/^UID:.+$/gm);
    expect(ids(remindersIcs(input))).toEqual([
      'UID:case-123-claim-by@delay-due', 'UID:case-123-answer-due@delay-due',
    ]);
    expect(ids(remindersIcs({
      ...input, answerDue: '2027-01-21', generatedAt: '2026-11-24T13:00:00Z',
    }))).toEqual(ids(remindersIcs(input)));
  });
});
