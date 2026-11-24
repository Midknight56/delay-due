import { describe, expect, it } from 'vitest';
import { personalHit, personalReason } from './personalScan';

const kitAlphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

function countHeld(makeId: (pick: (alphabet: string) => string) => string): number {
  let state = 0x29ab47e1;
  const pick = (alphabet: string) => {
    state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
    return alphabet[Math.floor(state / 2 ** 32 * alphabet.length)]!;
  };
  let held = 0;
  for (let i = 0; i < 10_000; i++) {
    if (personalReason(`Part ${makeId(pick)} is missing.`, []) === 'phone') held++;
  }
  return held;
}

describe('personal data scan', () => {
  it('checks only the literal values supplied for this call', () => {
    expect(personalReason('Reference A.14', [' a.14 '])).toBe('value');
    expect(personalHit('Reference AB14', ['A.14', ' '])).toBe(false);
    expect(personalHit('Reference A.14', [])).toBe(false);
  });

  it('checks email addresses and phone numbers with an empty list', () => {
    expect(personalReason('Write to person@example.com', [])).toBe('email');
    expect(personalReason('Call +1 (902) 555 0100', [])).toBe('phone');
  });

  it('lets 10,000 seeded UUIDs through', () => {
    const held = countHeld((pick) =>
      'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (digit) =>
        pick(digit === 'x' ? '0123456789abcdef' : '89ab')));
    expect(held).toBe(0);
  });

  it('lets 10,000 seeded kit IDs through', () => {
    const held = countHeld((pick) =>
      pick('01234567') + Array.from({ length: 25 }, () => pick(kitAlphabet)).join(''));
    expect(held).toBe(0);
  });
});
