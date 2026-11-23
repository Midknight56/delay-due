import { describe, it, expect, afterEach } from 'vitest';
import { boot, stop, openGate } from './boot';
import { sourceSide } from '../../../src/ai/jobNote';
import { t } from '../../../src/app/copy';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));

describe('the model response has no source', () => {
  it('reports an unknown source and counts no device success', async () => {
    core = await boot('&device=available');
    await openGate(core);
    core.app.demo!.scripts.push({ match: t('gate.test_prompt'), steps: [{ sourceReported: false }] });
    const result = await core.runModelCheck();
    expect(result).toMatchObject({ sourceReported: false });
    expect(sourceSide(result)).toBe('unknown');
    expect(t('chip.unknown')).toBe('Source not reported');
    const counts = await core.app.hybrid.ledger.counts();
    expect(counts.model_test?.device ?? 0).toBe(0);
  });
});
