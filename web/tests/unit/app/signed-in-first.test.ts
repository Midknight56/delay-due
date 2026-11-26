import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import type { AiBackend, AiModel, InstanceParams } from '@kit';
import { boot, stop } from './boot';

const input = { prompt: 'Say hello.' };
const answer = { text: 'Hello.', source: 'device' } as const;
let core: Awaited<ReturnType<typeof boot>>;
let backend: AiBackend;
let signIn: ReturnType<typeof vi.fn<() => Promise<string>>>;
let model: AiModel;

beforeEach(async () => {
  const hybrid = await import('../../../src/ai/hybrid');
  const create = vi.spyOn(hybrid, 'createHybrid');
  core = await boot('&device=available');
  backend = create.mock.calls[0]![0].backend;
  create.mockRestore();
  core.app.hybrid.queue.stop();
  signIn = vi.fn(() => new Promise<string>(() => {}));
  core.app.fb = { kit: { currentUser: () => null, signInQuietly: signIn } } as never;
  model = {
    generate: vi.fn().mockResolvedValue(answer),
    stream: vi.fn().mockResolvedValue(answer),
  };
  core.app.demo!.model = () => model;
  vi.useFakeTimers();
});

afterEach(async () => {
  await stop(core);
  vi.useRealTimers();
  vi.resetModules();
});

function setup(mode: InstanceParams['mode'], method: keyof AiModel) {
  const wrapped = backend.model({ mode, cloudModel: null, expectedInputs: ['text'], cloudTimeoutMs: 45_000 });
  const onChunk = vi.fn();
  const watch = (signal?: AbortSignal) => {
    const call = method === 'generate' ? wrapped.generate(input, signal) : wrapped.stream(input, onChunk, signal);
    const done = vi.fn();
    const failed = vi.fn();
    void call.then(done, failed);
    return { done, failed };
  };
  return { wrapped, onChunk, watch, called: model[method] };
}

it.each(['generate', 'stream'] as const)('%s answers on a ready device during sign-in', async (method) => {
  const { watch, called, onChunk } = setup('PREFER_ON_DEVICE', method);
  const signal = new AbortController().signal;
  const { done } = watch(signal);
  await vi.advanceTimersByTimeAsync(0);
  expect(done).toHaveBeenCalledWith(answer);
  expect(signIn).toHaveBeenCalledOnce();
  expect(called).toHaveBeenCalledWith(...(method === 'generate' ? [input, signal] : [input, onChunk, signal]));
});

it('returns the device-only model unchanged and skips sign-in', async () => {
  const { wrapped } = setup('ONLY_ON_DEVICE', 'generate');
  expect(wrapped).toBe(model);
  await expect(wrapped.generate(input)).resolves.toEqual(answer);
  expect(signIn).not.toHaveBeenCalled();
});

it.each(['generate', 'stream'] as const)('%s gives cloud-only sign-in eight seconds', async (method) => {
  const { watch, called } = setup('ONLY_IN_CLOUD', method);
  const { failed } = watch();
  await vi.advanceTimersByTimeAsync(7999);
  expect(failed).not.toHaveBeenCalled();
  await vi.advanceTimersByTimeAsync(1);
  expect(failed).toHaveBeenCalledWith(expect.objectContaining({
    kind: 'offline', message: 'Still waiting for sign in.',
  }));
  expect(called).not.toHaveBeenCalled();
});

it.each(['PREFER_IN_CLOUD', 'PREFER_ON_DEVICE'] as const)('%s calls the model after eight seconds with no ready device', async (mode) => {
  core.app.demo!.state = 'unavailable';
  const { watch, called } = setup(mode, 'generate');
  const { done } = watch();
  await vi.advanceTimersByTimeAsync(7999);
  expect(called).not.toHaveBeenCalled();
  await vi.advanceTimersByTimeAsync(1);
  expect(done).toHaveBeenCalledWith(answer);
});

it('ends a cancelled wait with the original error', async () => {
  const { watch, called } = setup('ONLY_IN_CLOUD', 'stream');
  const controller = new AbortController();
  const reason = new Error('cancelled');
  const { failed } = watch(controller.signal);
  await vi.advanceTimersByTimeAsync(1000);
  controller.abort(reason);
  await vi.advanceTimersByTimeAsync(0);
  expect(failed).toHaveBeenCalledWith(reason);
  expect(called).not.toHaveBeenCalled();
  expect(vi.getTimerCount()).toBe(0);
});

it('lets the model report its own error after sign-in rejects', async () => {
  signIn.mockRejectedValue(new Error('sign-in blocked'));
  const { watch } = setup('ONLY_IN_CLOUD', 'generate');
  const authError = new Error('Request is missing required authentication credential');
  vi.mocked(model.generate).mockRejectedValue(authError);
  const { failed } = watch();
  await vi.advanceTimersByTimeAsync(0);
  expect(failed).toHaveBeenCalledWith(authError);
  expect(model.generate).toHaveBeenCalledOnce();
});
