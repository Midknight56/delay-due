import { parseDay } from './calendarDay';

const arrivalPattern = /^(\d{4}-\d{2}-\d{2})[Tt]([01]\d|2[0-3]):([0-5]\d):([0-5]\d)(?:\.(\d+))?([Zz]|([+-])([01]\d|2[0-3]):([0-5]\d))$/;

function instantParts(text: string) {
  const match = arrivalPattern.exec(text);
  if (!match) return null;
  const [, date, hours, minutes, seconds, fraction = '', , sign, offsetHours, offsetMinutes] = match;
  const day = parseDay(date);
  if (!day) return null;
  const offset = sign ? (sign === '-' ? -1 : 1) * (Number(offsetHours) * 60 + Number(offsetMinutes)) : 0;
  const localMinutes = Number(hours) * 60 + Number(minutes);
  return {
    seconds: day.getTime() / 1_000 + (localMinutes - offset) * 60 + Number(seconds),
    fraction: fraction.replace(/0+$/, ''),
  };
}

/** Use the original ticket's scheduled arrival and the actual arrival, including on a replacement booking. */
export function delayMinutes(sched: string, actual: string): number | null {
  const start = instantParts(sched);
  const end = instantParts(actual);
  if (!start || !end) return null;
  const wholeSeconds = end.seconds - start.seconds;
  // Trimmed decimal strings sort in numerical order. Borrow a second if the end fraction is smaller.
  return Math.floor((wholeSeconds - (end.fraction < start.fraction ? 1 : 0)) / 60);
}
