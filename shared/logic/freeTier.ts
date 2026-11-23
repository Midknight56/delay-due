// Reference limits read on 17 November 2026. Each app must verify its own project limits.
export const FREE_DAILY_REQUESTS = {
  'gemini-3.5-flash-lite': 500,
  'gemini-4-hydrogen': 20,
  'gemini-3.8-flash': 20,
} as const;

export type FreeModel = keyof typeof FREE_DAILY_REQUESTS;

export const HEAVY_LIST: readonly FreeModel[] = ['gemini-3.5-flash-lite', 'gemini-4-hydrogen', 'gemini-3.8-flash'];
export const LIGHT_LIST: readonly FreeModel[] = ['gemini-3.5-flash-lite', 'gemini-3.8-flash'];

export const HEAVY_DAILY_REQUESTS = HEAVY_LIST.reduce((total, model) => total + FREE_DAILY_REQUESTS[model], 0);
export const HEAVY_ONLY_DAILY_REQUESTS = HEAVY_LIST
  .filter((model) => !LIGHT_LIST.includes(model))
  .reduce((total, model) => total + FREE_DAILY_REQUESTS[model], 0);
