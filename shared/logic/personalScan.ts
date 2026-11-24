import { hasPhone } from '@kit';

const EMAIL = /[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/;

export type PersonalReason = 'value' | 'email' | 'phone';

/** Check email, phone and literal values provided by the app at run time. */
export function personalReason(text: string, denyList: readonly string[]): PersonalReason | null {
  const lower = text.toLowerCase();
  for (const entry of denyList) {
    const value = entry.trim().toLowerCase();
    if (value && lower.includes(value)) return 'value';
  }
  if (EMAIL.test(text)) return 'email';
  if (hasPhone(text)) return 'phone';
  return null;
}

export function personalHit(text: string, denyList: readonly string[]): boolean {
  return personalReason(text, denyList) !== null;
}
