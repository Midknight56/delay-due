import { date as readDate, time as readTime } from '@kit';
import { parseDay } from '@shared/logic/calendarDay';
import { delayMinutes } from '@shared/logic/delay';

const month = '(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t(?:ember)?)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)';
const namedDay = '(?:' + month + String.raw`\.?[ \t]+\d{1,2}|\d{1,2}[ \t]+` + month + String.raw`\.?)`;
const spanishMonths = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre|setiembre', 'octubre', 'noviembre', 'diciembre'];
const frenchMonths = ['janvier', String.raw`f[e\u00E9]vrier`, 'mars', 'avril', 'mai', 'juin', 'juillet', String.raw`ao[u\u00FB]t`, 'septembre', 'octobre', 'novembre', String.raw`d[e\u00E9]cembre`];
const spanishDay = String.raw`\d{1,2}[ \t]+de[ \t]+(?:${spanishMonths.join('|')})[ \t]+de[ \t]+\d{4}`;
const frenchDay = String.raw`\d{1,2}[ \t]+(?:${frenchMonths.join('|')})[ \t]+\d{4}`;
const yearMonthDay = String.raw`\d{4}\u5E74\d{1,2}\u6708\d{1,2}\u65E5`;
const dates = String.raw`(?<![\w/.-])(?:\d{4}[-/.]\d{1,2}[-/.]\d{1,2}|\d{1,2}[-/.]\d{1,2}[-/.]\d{2,4}|` +
  String.raw`${yearMonthDay}|${spanishDay}|${frenchDay}|${namedDay}(?:,?[ \t]+\d{4})?)(?=T\d{2}:|[^\w/]|$)`;
const otherEventLabel = String.raw`(?:booked|issued|sent|printed|dated)(?:[ \t]+on)?|(?:booking|issue|sent|print|printed)[ \t]+date|date[ \t]+(?:of[ \t]+(?:booking|issue|sending|printing)|booked|issued|sent|printed)`;
const weekday = String.raw`(?:Mon(?:day)?|Tue(?:s(?:day)?)?|Wed(?:s|nesday)?|Thu(?:r(?:s(?:day)?)?)?|Fri(?:day)?|Sat(?:urday)?|Sun(?:day)?)\.?`;
const clockTime = String.raw`\d{1,2}(?:[:.]\d{2}(?::\d{2})?)?[ \t]*[ap]m|\d{1,2}[:.]\d{2}(?::\d{2})?`;
const otherEventDetails = String.raw`(?:(?:on|${weekday}|(?:at[ \t]+)?(?:${clockTime}))(?:[ \t]*,[ \t]*|[ \t]+)){0,3}`;
const otherEventDate = new RegExp(String.raw`(\b(?:` + otherEventLabel +
  String.raw`)\b[ \t]*(?:[:–—-][ \t]*)?(?:(?:\r\n?|\n)[ \t]*)?)` + otherEventDetails + dates, 'gi');
const localArrival = String.raw`arriv[e\u00E9]e|llegada`;
const event = new RegExp(String.raw`\b(?:(?<departure>dep(?:art(?:ure|s|ing|ed)?)?|d\u00E9part|leav(?:e|es|ing)|takeoff)|(?<arrival>(?:(?:actual|scheduled|planned|estimated)\s+)?(?:${localArrival}|arr(?:ive[sd]?|ival|iving)?|lands?|landed|landing|ETA)))\b`, 'gi');
const unrelatedDate = new RegExp(String.raw`\b(?:ticket sold|booking window|travel window|(?:actual )?arr(?:ival|ive[sd]?|iving)?|landing|landed|lands?|ETA|${localArrival})\b`, 'i');
const flightNumber = String.raw`(?:[A-Z][A-Z0-9]|[0-9][A-Z])[ \t]*\d{1,4}[A-Z]?`;
const codeLabel = String.raw`(?:PNR|BOOK[I1L]NG[ \t]+(?:REF(?:ERENCE)?|CODE)|BOOK[I1L]NG(?=[ \t]*:)|RECORD[ \t]+LOCATOR|CONFIRMATION(?:[ \t]+(?:CODE|NUMBER))?|REF(?:ERENCE)?)`;
const ref = new RegExp(String.raw`\b` + codeLabel +
  String.raw`\b[ \t]*:?[ \t]*(?:\r?\n[ \t]*)?([A-Z0-9]{6}|[A-Z0-9]{2,4}(?:[ \t]+|\r?\n[ \t]*)[A-Z0-9]{2,4})(?![A-Z0-9])`, 'gi');
const clock = new RegExp(String.raw`(?:(?<=\d)T|(?<![\w.:/]))(${clockTime})[ \t]*(?:local[ \t]*)?\(?[ \t]*(?:(?:UTC|GMT)[ \t]*)?([+-]\d{2}:\d{2}|Z|UTC|GMT)(?![\w:+-])`, 'gi');

export const bookingKeys = ['flight_no', 'date', 'sched_arrival', 'booking_ref', 'names'] as const;
export type BookingKey = (typeof bookingKeys)[number];
export type BookingRead = Partial<Record<Exclude<BookingKey, 'names'>, string>> & { names?: string[] };
type Candidate = Partial<Record<BookingKey, unknown>>;

function unique<T>(items: Iterable<T>): T | undefined {
  const all = new Set(items);
  return all.size === 1 ? all.values().next().value : undefined;
}

const compact = (value: string) => value.replace(/[ \t\r\n]/g, '').toUpperCase();
const escaped = (value: string) => value.replace(/[.*+?^\${}()|[\]\\]/g, '\\$&');
const sourceHas = (source: string, value: string) =>
  new RegExp('(?<![\\p{L}\\p{N}])' + escaped(value) + '(?![\\p{L}\\p{N}])', 'u').test(source);
const buyerRole = '(?:buyer|booker|purchaser|payer)';
const buyerLabel = String.raw`\b(?:(?:booked|bought|purchased|paid(?:[ \t]+for)?)[ \t]+by|${buyerRole}(?:['\u2019]s)?(?:[ \t]+name)?)\b` +
  String.raw`(?:[ \t]+(?:is|was)\b)?(?:[ \t\r\n]+|[ \t]*[:=\u2013\u2014-][ \t\r\n]*)["'\u2018\u2019\u201C\u201D]?`;
const buyerDescription = String.raw`(?:[ \t]+(?:is|was)[ \t]+(?:the[ \t]+)?${buyerRole}\b|[ \t]*\([ \t]*${buyerRole}[ \t]*\)|` +
  String.raw`[ \t]+(?:booked|bought|purchased|paid[ \t]+for)[ \t]+(?:the|this|a|an|their)[ \t]+(?:booking|ticket|flight|trip|fare|reservation)\b)`;

function namedAsBuyer(source: string, name: string) {
  const writtenName = escaped(name);
  return new RegExp(String.raw`(?:${buyerLabel}${writtenName}(?![\p{L}\p{N}])|(?<![\p{L}\p{N}])${writtenName}${buyerDescription})`,
    'iu').test(source);
}

const noTravel = String.raw`(?:` +
  String.raw`(?:(?:is|are|was|were)[ \t]+)?not[ \t]+(?:travell?ing|flying|(?:a[ \t]+)?(?:travell?er|passenger))|` +
  String.raw`(?:not|(?:do|does|did|will)[ \t]+not|(?:don|doesn|didn|won)['\u2019]t)[ \t]+(?:travel|fly)|` +
  String.raw`no[ \t]+(?:viaja(?:n|r[\u00E1n]?)?|vuelan?|volar[\u00E1]?)|ne[ \t]+voyage(?:nt|ra)?[ \t]+pas)`;

function namedAsNotTravelling(source: string, name: string) {
  const writtenName = escaped(name);
  // Match a predicate attached to this name, or a label that starts a clause.
  const afterName = String.raw`(?<![\p{L}\p{M}\p{N}])${writtenName}["'\u2019\u201D]?(?:[ \t]+|[ \t]*[,;:(\u2013\u2014-][ \t]*|[ \t]*\r?\n[ \t]*)` +
    String.raw`(?:(?:he|she|they|il|elle|[\u00E9]l|ella)[ \t]+)?${noTravel}(?![\p{L}\p{M}\p{N}]|[ \t]*:)`;
  const label = String.raw`(?:^|[.!?;|\r\n])[ \t]*${noTravel}[ \t]*:[ \t]*["'\u2018\u201C]?${writtenName}(?![\p{L}\p{M}\p{N}])`;
  return new RegExp(afterName + '|' + label, 'iu').test(source);
}

const matches = (text: string, pattern: string) => [...text.matchAll(new RegExp(pattern, 'gi'))].map(match => match[0]);
const flight = (value: unknown) =>
  typeof value === 'string' && new RegExp('^' + flightNumber + '$', 'i').test(value.trim()) ? compact(value.trim()) : undefined;
const hasYear = (value: string) => /(?:^\d{4}[-/.\u5E74]|\d{4}$)/.test(value);

function checkedDay(year: string, month: string, day: string) {
  const normalized = `${year}-${month.padStart(2, '0')}-${day.padStart(2, '0')}`;
  return parseDay(normalized) ? normalized : undefined;
}

function readWrittenDay(value: string) {
  const numeric = /^(\d{4})\u5E74(\d{1,2})\u6708(\d{1,2})\u65E5$/.exec(value);
  if (numeric) return checkedDay(numeric[1]!, numeric[2]!, numeric[3]!);
  const named = /^(\d{1,2})[ \t]+(?:(de)[ \t]+)?([a-z\u00E9\u00FB]+)[ \t]+(?:de[ \t]+)?(\d{4})$/i.exec(value);
  if (!named) return readDate(value, '');
  const months = named[2] ? spanishMonths : frenchMonths;
  const index = months.findIndex(pattern => new RegExp(`^(?:${pattern})$`, 'i').test(named[3]!));
  return index === -1 ? readDate(value, '') : checkedDay(named[4]!, String(index + 1), named[1]!);
}

function sectionDate(section: string, impliedYear?: string) {
  const written = unique(matches(section, dates));
  if (written) {
    if (hasYear(written)) return readWrittenDay(written);
    if (impliedYear && new RegExp('^' + namedDay + '$', 'i').test(written)) {
      return readWrittenDay(written + ' ' + impliedYear);
    }
  }
}

function bookingDates(paste: string, reported: unknown, reportedArrival: unknown) {
  const source = paste.replace(otherEventDate, '$1 ');
  const markers = [...source.matchAll(event)];
  const sections = markers.map((match, index) => ({
    label: match[0],
    departure: !!match.groups?.departure,
    text: source.slice(match.index! + match[0].length, markers[index + 1]?.index)
      .split(/[;|\r\n]/, 1)[0]!.trim().replace(/^[: ]+/, ''),
  }));
  const departures = sections.filter(section => section.departure);
  const arrivals = sections.filter(section => !section.departure && !/^actual\b/i.test(section.label));
  const arrivalSection = arrivals.length === 1 ? arrivals[0]?.text : undefined;
  // A named booking window supplies the year only to a date within its bounds.
  const window = new RegExp('\\b(?:booking|travel)[ \\t]+window[ \\t:]+(' + dates + ')[ \\t]+to[ \\t]+(' + dates + ')', 'i').exec(source);
  const end = window && readWrittenDay(window[2]!);
  const year = end && end.slice(0, 4);
  const start = year && window && sectionDate(window[1]!, year);
  const withinWindow = (section: string) => {
    const candidate = year && sectionDate(section, year);
    return start && end && candidate && candidate >= start && candidate <= end ? candidate : undefined;
  };
  const writtenArrivalDay = arrivalSection && (sectionDate(arrivalSection) ?? withinWindow(arrivalSection));
  const departure = departures.length === 1 ? departures[0]?.text : undefined;
  let date = departure ? sectionDate(departure) ?? withinWindow(departure) : undefined;
  if (departure && !date) {
    // Adjacent travel dates can share the one written year. A year boundary stays open.
    if (writtenArrivalDay) {
      const candidate = sectionDate(departure, writtenArrivalDay.slice(0, 4));
      const days = candidate && (Date.parse(writtenArrivalDay) - Date.parse(candidate)) / 86400000;
      if (candidate && typeof days === 'number' && days >= 0 && days <= 2) date = candidate;
    }
  } else if (!departures.length && typeof reported === 'string') {
    // A standalone booking date can be copied if there is exactly one written date outside the arrival section.
    const segment = source.split(/[;|\r\n]|[.!?](?=[ \t]+[A-Z])/i).filter(part => !unrelatedDate.test(part));
    const written = unique(segment.flatMap(part => matches(part.replace(/\b\d{4}-\d{2}-\d{2}T(?=\d{2}:\d{2})/gi, ' '), dates)));
    const normalized = written && readWrittenDay(written);
    if (normalized && normalized === readDate(reported, '')) date = normalized;
  }

  const timeMatch = arrivalSection && [...arrivalSection.matchAll(clock)];
  let arrival: string | undefined;
  if (writtenArrivalDay && timeMatch && timeMatch.length === 1) {
    const [, written, zone] = timeMatch[0]!;
    const seconds = /:\d{2}:([0-5]\d)$/.exec(written!)?.[1];
    const time = readTime(written!.trim().replace('.', ':').replace(/(:\d{2}):[0-5]\d$/, '$1'));
    const offset = /^(?:UTC|GMT|Z)$/i.test(zone!) ? 'Z' : zone!;
    const stamp = time && writtenArrivalDay + 'T' + time + ':' + (seconds ?? '00') + offset;
    if (stamp && !written!.startsWith('24:') && delayMinutes(stamp, stamp) === 0) arrival = stamp;
  }
  // In the plain row layout, a separate day and one complete time can be copied as written.
  if (!sections.length && date && typeof reportedArrival === 'string' && !/\bactual\b/i.test(source)) {
    const written = unique(source.split(/\r\n|[\r\n]/).map(line => line.trim()).filter(line => delayMinutes(line, line) === 0));
    if (written && written === reportedArrival.trim()) arrival = written;
  }
  return { date, arrival };
}

export function checkBookingFields(candidate: Candidate, source: string, repaired: readonly string[]) {
  const fields: BookingRead = {};
  const leftOut = new Set<BookingKey>(bookingKeys.filter(key => repaired.includes(key)));
  const references = [...source.matchAll(ref)].map(match => compact(match[1]!)).filter(code =>
    /^[A-Z0-9]{6}$/.test(code) && /[A-Z]/.test(code) && /\d/.test(code));
  const labelledFlight = [...source.matchAll(new RegExp(String.raw`\bflight(?:[ \t]+(?:no\.?|number))?[ \t:#]*((?:` +
    flightNumber + String.raw`))(?![\w/-])`, 'gi'))].map(match => compact(match[1]!));
  const proposedFlight = flight(candidate.flight_no);
  const tokens = matches(source.replace(ref, ''), '(?<![\\w/-])' + flightNumber + '(?![\\w/-])').map(compact);
  const copiedFlight = proposedFlight && tokens.includes(proposedFlight) && !references.includes(proposedFlight) ? proposedFlight : undefined;
  const flightNo = labelledFlight.length ? unique(labelledFlight) : copiedFlight;
  if (flightNo) fields.flight_no = flightNo;

  const { date, arrival } = bookingDates(source, candidate.date, candidate.sched_arrival);
  if (date) fields.date = date;
  if (arrival) fields.sched_arrival = arrival;

  const proposedRef = typeof candidate.booking_ref === 'string' ? candidate.booking_ref.trim() : '';
  const booking = references.length ? unique(references)
    : /^[A-Z0-9]{6}$/i.test(proposedRef) && !tokens.includes(compact(proposedRef)) && sourceHas(source, proposedRef)
      ? proposedRef : undefined;
  if (booking) fields.booking_ref = booking;

  const names = Array.isArray(candidate.names) ? candidate.names : [];
  const copiedNames = names.filter((name): name is string => typeof name === 'string' &&
    /^[\p{L}\p{M}][\p{L}\p{M}.'\u2019 -]*\p{L}$/u.test(name) &&
    sourceHas(source, name) && !namedAsBuyer(source, name) && !namedAsNotTravelling(source, name));
  if (copiedNames.length) fields.names = copiedNames;
  if (copiedNames.length !== names.length) leftOut.add('names');
  for (const key of bookingKeys) {
    if (key === 'names') continue;
    if (fields[key]) leftOut.delete(key);
    else if (typeof candidate[key] === 'string' && candidate[key].trim()) leftOut.add(key);
  }
  return { fields, leftOut: [...leftOut] };
}
