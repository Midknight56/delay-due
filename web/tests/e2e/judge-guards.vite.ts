import { defineConfig, mergeConfig } from 'vite';
import config from '../../vite.config';

const reader = '/web/src/ai/caseReads.ts';
const changes = {
  missing: [reader, ' || missingVerdictFields(latest).length) return true;', ') return true;'],
  photo: [reader, 'result.value?.text.trim().slice(0, 4000)', 'result.value?.text.slice(0, 4000)'],
  offline: [reader, 'const approved = online && await reviewSecond(record);', 'const approved = await reviewSecond(record);'],
  cloud: ['/web/src/ai/letter.ts', 'app.state.online && cloudOpen() &&', 'app.state.online &&'],
  send: ['/web/src/ai/tariff.ts', 'await hybrid.preview.assertClean?.(desc.text);', ''],
} as const;
const change = changes[process.env.JUDGE_GUARD_OFF as keyof typeof changes];
if (!change) throw new Error('Set JUDGE_GUARD_OFF to missing, photo, offline, cloud, or send.');

export default mergeConfig(config, defineConfig({
  plugins: [{
    name: 'judge-guard-check',
    enforce: 'pre',
    transform(code, id) {
      const [path, guard, replacement] = change;
      if (!id.replaceAll('\\', '/').endsWith(path)) return;
      if (code.split(guard).length !== 2) this.error('Expected exactly one guard to change.');
      return code.replace(guard, replacement);
    },
  }],
}));
