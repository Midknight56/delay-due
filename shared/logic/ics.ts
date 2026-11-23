import domain from '../schemas/domain_enums.json';
import { parseDay } from './calendarDay';

const caseIdPattern = new RegExp(domain.$defs.record_id.pattern);
const utcTimestamp = /^(\d{4}-\d{2}-\d{2})T([01]\d|2[0-3]):([0-5]\d):([0-5]\d)(?:\.\d+)?Z$/;

interface Reminders {
  caseId: string;
  claimBy: string | null;
  answerDue?: string | null;
  generatedAt: string;
}

export function remindersIcs({ caseId, claimBy, answerDue, generatedAt }: Reminders): string | null {
  const timestamp = utcTimestamp.exec(generatedAt);
  if (!caseIdPattern.test(caseId) || !timestamp || !parseDay(timestamp[1]) ||
      (claimBy == null && answerDue == null) || (claimBy != null && !parseDay(claimBy)) ||
      (answerDue != null && !parseDay(answerDue))) return null;

  const stamp = timestamp[1].replaceAll('-', '') + 'T' + timestamp.slice(2, 5).join('') + 'Z';
  const event = (kind: string, date: string, title: string) => [
    'BEGIN:VEVENT',
    `UID:${caseId}-${kind}@delay-due`,
    `DTSTAMP:${stamp}`,
    `DTSTART;VALUE=DATE:${date.replaceAll('-', '')}`,
    `SUMMARY:${title}`,
    'END:VEVENT',
  ];
  const lines = [
    'BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Delay Due//Reminders//EN', 'CALSCALE:GREGORIAN',
    ...(claimBy == null ? [] : event('claim-by', claimBy, 'Claim by')),
    ...(answerDue == null ? [] : event('answer-due', answerDue, 'Answer due')),
    'END:VCALENDAR', '',
  ];
  // All values are ASCII. Only a UID using a long case ID can exceed 75 octets.
  return lines.map((line) => line.length <= 75 ? line : line.slice(0, 75) + '\r\n ' + line.slice(75)).join('\r\n');
}
