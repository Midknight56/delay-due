import { HybridError, hybridParams, type AiBackend, type InstanceParams } from '@kit';

const SIGN_IN_LIMIT_MS = 8_000;

export interface DeviceAvailability {
  availability(options: unknown): Promise<string>;
}

interface SignInDependencies {
  hasUser: () => boolean;
  isOnline: () => boolean;
  startSignIn: () => Promise<unknown>;
  deviceReady: (params: InstanceParams) => Promise<boolean>;
  waitingMessage: () => string;
}

export async function deviceReady(params: InstanceParams, model?: DeviceAvailability): Promise<boolean> {
  try {
    return await model?.availability(hybridParams(params).onDeviceParams?.createOptions) === 'available';
  } catch {
    return false;
  }
}

export function signedInFirst(backend: AiBackend, deps: SignInDependencies): AiBackend {
  async function startSignIn() {
    try { await deps.startSignIn(); } catch { /* The model reports any auth error. */ }
  }

  const needsSignIn = () => !deps.hasUser() && deps.isOnline();

  async function beforeCall(params: InstanceParams, signal?: AbortSignal) {
    if (!needsSignIn()) return;
    signal?.throwIfAborted();
    if (params.mode === 'PREFER_ON_DEVICE') {
      const ready = await deps.deviceReady(params);
      signal?.throwIfAborted();
      if (!needsSignIn()) return;
      if (ready) {
        void startSignIn();
        return;
      }
    }

    let timer: ReturnType<typeof setTimeout> | undefined;
    let onAbort: (() => void) | undefined;
    const limit = new Promise<true>((resolve, reject) => {
      timer = setTimeout(() => resolve(true), SIGN_IN_LIMIT_MS);
      if (signal) {
        onAbort = () => reject(signal.reason);
        signal.addEventListener('abort', onAbort, { once: true });
      }
    });
    try {
      const timedOut = await Promise.race([startSignIn(), limit]);
      signal?.throwIfAborted();
      if (timedOut && params.mode === 'ONLY_IN_CLOUD') {
        throw new HybridError('offline', deps.waitingMessage());
      }
    } finally {
      clearTimeout(timer);
      if (onAbort) signal?.removeEventListener('abort', onAbort);
    }
  }

  return {
    ...backend,
    initializeDeviceModel: (progress) => backend.initializeDeviceModel(progress),
    model(params) {
      const model = backend.model(params);
      if (params.mode === 'ONLY_ON_DEVICE') return model;
      return {
        generate: async (input, signal) => { await beforeCall(params, signal); return model.generate(input, signal); },
        stream: async (input, onChunk, signal) => { await beforeCall(params, signal); return model.stream(input, onChunk, signal); },
      };
    },
  };
}
