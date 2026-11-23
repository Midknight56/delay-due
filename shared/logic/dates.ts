import { apprRule } from './appr';
import { formatDay, parseDay } from './calendarDay';

const claimLimit = apprRule<{ anniversary_years: number; days_before: number }>('claim_limit').value;
const responseDays = apprRule<{ days_after_receipt: number }>('answer_limit').value.days_after_receipt;

export function claimBy(incidentDate: string): { date: string; leapDayAdjusted: boolean } | null {
  const day = parseDay(incidentDate);
  if (!day) return null;
  const originalDay = day.getUTCDate();
  day.setUTCFullYear(day.getUTCFullYear() + claimLimit.anniversary_years);
  const leapDayAdjusted = day.getUTCDate() !== originalDay;
  if (leapDayAdjusted) day.setUTCDate(0);
  day.setUTCDate(day.getUTCDate() - claimLimit.days_before);
  const date = formatDay(day);
  return date ? { date, leapDayAdjusted } : null;
}

export function answerDue(receivedOn: string): string | null {
  const day = parseDay(receivedOn);
  if (!day) return null;
  day.setUTCDate(day.getUTCDate() + responseDays);
  return formatDay(day);
}
