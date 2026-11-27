// Used only in development and browser tests.
import type { AiBackend, BackendResponse, CallInput } from '@kit';

export type DeviceState = 'unavailable' | 'downloadable' | 'downloading' | 'available' | 'no_api';
export interface DemoBackend extends AiBackend {
  calls: Array<{ prompt: string; source: BackendResponse['source'] }>;
  scripts: Array<{ match: string; steps: Array<Partial<BackendResponse> & { hang?: boolean }> }>;
  state: DeviceState;
}

export function createDemoBackend({ state = 'unavailable' }: { state?: DeviceState; online?: () => boolean } = {}): DemoBackend {
  const demo: DemoBackend = {
    state,
    calls: [],
    scripts: [],
    async initializeDeviceModel(progress) {
      demo.state = 'available';
      progress(1);
    },
    model(params) {
      const generate = async ({ prompt }: CallInput, signal?: AbortSignal): Promise<BackendResponse> => {
        const source = params.mode === 'ONLY_ON_DEVICE' ? 'device' : 'cloud';
        demo.calls.push({ prompt, source });
        const step = demo.scripts.find((entry) => prompt.includes(entry.match) && entry.steps.length)?.steps.shift();
        if (step?.hang) {
          signal?.throwIfAborted();
          return new Promise((_resolve, reject) => signal?.addEventListener('abort', () => reject(signal.reason), { once: true }));
        }
        const sourceReported = step?.sourceReported ?? true;
        return {
          text: step?.text ?? 'Test model response.',
          source: sourceReported ? step?.source ?? source : 'cloud',
          sourceReported,
        };
      };
      return {
        generate,
        async stream(input, onChunk, signal) {
          const result = await generate(input, signal);
          onChunk(result.text);
          return result;
        },
      };
    },
  };
  return demo;
}

export function demoLanguageModel(demo: DemoBackend) {
  return demo.state === 'no_api' ? undefined : { availability: async () => demo.state };
}
