import { describe, expect, it } from 'vitest';
import { personalHit, personalReason } from './personalScan';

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
});
