import { describe, expect, it } from 'vitest';
import { pickNameHint } from '../../src/app/strings';

// The setup screen's name hint: an app's own "workspace_name_hint" when its domain strings set one, else the
// shell's setup.name_hint ("Studio").
describe('setup name hint', () => {
  const shell = { 'setup.name_hint': 'Studio' };

  it('uses the app key when present', () => {
    expect(pickNameHint({ ...shell, workspace_name_hint: 'My job' })).toBe('My job');
  });

  it('falls back to the shell key when the app sets none', () => {
    expect(pickNameHint(shell)).toBe('Studio');
  });

  it('falls back when the app key is empty', () => {
    expect(pickNameHint({ ...shell, workspace_name_hint: '' })).toBe('Studio');
  });
});
