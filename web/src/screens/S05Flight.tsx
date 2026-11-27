import { useState } from 'preact/hooks';
import { delayMinutes } from '@shared/logic/delay';
import { parseDay } from '@shared/logic/calendarDay';
import { ReadModelNotice } from '../ui/modelCard';
import { readBookingHere } from '../ai/caseReads';
import type { BookingKey } from '../ai/bookingFields';
import { app, guarded, refreshModelGate, useApp } from '../app/core';
import type { CaseRecord } from '../data/cases';
import { BottomAction, Button, Field, t, Select } from '../ui/parts';

const numberPattern = /^[A-Z0-9]{2,8}$/;
const times = ['sched_arrival', 'actual_arrival'] as const;
const inputHint = 'flight.paste_source';
const bookingLabels: Record<BookingKey, string> = {
  flight_no: 'flight.number', date: 'flight.date', sched_arrival: 'flight.sched_arrival',
  booking_ref: 'flight.booking', names: 'flight.names',
};

function splitTime(value: string | null) {
  const match = /^(.*?)(Z|[+-]\d{2}:\d{2})$/i.exec(value ?? '');
  return { local: match?.[1] ?? '', offset: match?.[2] ?? '' };
}

function joinTime({ local, offset }: ReturnType<typeof splitTime>) {
  if (!local && !offset.trim()) return null;
  return local && offset.trim() ? local + (local.length === 16 ? ':00' : '') + offset.trim().toUpperCase() : '';
}

function validTime(value: string) {
  return delayMinutes(value, value) === 0;
}

export function FlightSheet({ record, close }: { record: CaseRecord; close: () => void }) {
  const [flight, setFlight] = useState(record.flight_no ?? '');
  const [date, setDate] = useState(record.incident_date ?? '');
  const [arrivals, setArrivals] = useState(() => ({
    sched_arrival: splitTime(record.sched_arrival),
    actual_arrival: splitTime(record.actual_arrival),
  }));
  const [type, setType] = useState(record.incident_type);
  const [size, setSize] = useState(record.carrier_size);
  const [told, setTold] = useState(record.told_days_before);
  const [refund, setRefund] = useState(record.chose_refund);
  const [booking, setBooking] = useState(record.booking_ref ?? '');
  const [names, setNames] = useState((record.passenger_names ?? []).join('\n'));
  const [paste, setPaste] = useState<string | null>(null);
  const { gate, gateChecking } = useApp();
  const modelNotice = gate.kind === 'downloadable' || gate.kind === 'downloading' || gate.kind === 'error';
  const [showModel, setShowModel] = useState(false);
  const [pasteTimedOut, setPasteTimedOut] = useState(false);
  const [omitted, setOmitted] = useState<BookingKey[]>([]);
  const [fromPaste, setFromPaste] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const hint = (field: string) => fromPaste.includes(field) ? t(inputHint) : undefined;
  const edit = <T,>(field: string, setter: (value: T) => void, value: T) => {
    setFromPaste((fields) => fields.filter((name) => name !== field));
    setter(value);
  };

  async function usePaste() {
    if (modelNotice) {
      setShowModel(true);
      return;
    }
    setBusy(true);
    setOmitted([]);
    try {
      const value = await readBookingHere(paste ?? '', setOmitted);
      if (value === 'timeout') {
        setPasteTimedOut(true);
        return;
      }
      if (!value) return;
      const fields: string[] = [];
      if (typeof value.flight_no === 'string' && numberPattern.test(value.flight_no)) {
        setFlight(value.flight_no);
        fields.push('number');
      }
      if (typeof value.date === 'string' && parseDay(value.date)) {
        setDate(value.date);
        fields.push('date');
      }
      if (typeof value.sched_arrival === 'string' && validTime(value.sched_arrival)) {
        const scheduled = splitTime(value.sched_arrival);
        setArrivals((current) => ({ ...current, sched_arrival: scheduled }));
        fields.push('sched_arrival');
      }
      if (typeof value.booking_ref === 'string' && value.booking_ref.trim()) {
        setBooking(value.booking_ref);
        fields.push('booking');
      }
      if (Array.isArray(value.names) && value.names.length && value.names.every((name) => typeof name === 'string')) {
        setNames(value.names.join('\n'));
        fields.push('names');
      }
      setFromPaste((previous) => [...new Set([...previous, ...fields])]);
    } finally {
      setPaste(null);
      setBusy(false);
    }
  }

  async function save() {
    const repo = app.repo;
    const number = flight.trim().toUpperCase();
    const scheduled = joinTime(arrivals.sched_arrival);
    const actual = joinTime(arrivals.actual_arrival);
    const people = names.split(/\r?\n/).map((name) => name.trim()).filter(Boolean);
    const required = record.state === 'sent' || record.state === 'answered';
    if ((required || number) && !numberPattern.test(number)) return setError('flight.invalid_number');
    if ((required || date) && !parseDay(date)) return setError('flight.invalid_date');
    if ((scheduled !== null && !validTime(scheduled)) || (actual !== null && !validTime(actual)) ||
      (required && (scheduled === null || (type === 'delay' && actual === null)))) {
      return setError(required ? 'flight.invalid_time' : 'flight.invalid_draft_time');
    }
    if (people.length > 9 || people.some((name) => name.length > 80)) return setError('flight.invalid_names');
    setError('');
    setBusy(true);
    try {
      const saved = await guarded(() => repo.updateCase(record.id, (current) => ({
        ...current, flight_no: number || null, incident_date: date || null, incident_type: type,
        sched_arrival: scheduled, actual_arrival: actual,
        carrier_size: size, told_days_before: told, chose_refund: refund,
        booking_ref: booking.trim() || null, passenger_names: people.length ? people : null,
      })));
      if (saved && repo === app.repo) close();
      else setError('cases.save_failed');
    } finally {
      setBusy(false);
    }
  }

  return <form class="stack" onSubmit={(event) => { event.preventDefault(); void save(); }}>
    <div class="row-btns">
      <Button disabled={busy || gateChecking} onClick={async () => {
        setPasteTimedOut(false);
        // Booking paste is read only on this device (it holds the booking code and names), so with no on device
        // model there is no cloud fallback: say why and leave the fields to type.
        const checked = modelNotice ? gate : await refreshModelGate();
        setShowModel(checked.kind !== 'available');
        if (checked.kind === 'available') setPaste(paste === null ? '' : null);
      }}>{t('flight.paste')}</Button>
    </div>
    {(showModel || gateChecking) && (!gateChecking && (gate.kind === 'unavailable' || gate.kind === 'no_api') ? <p class="small flush">{t('flight.no_model')}</p>
      : <ReadModelNotice gate={gate} checking={gateChecking} onGet={() => {
        if (gate.kind === 'error') void refreshModelGate();
        else void app.hybrid.gate.get();
      }} />)}
    {!!omitted.length && <p role="status">{t('flight.paste_left_out')}. {omitted.map(key => t(bookingLabels[key])).join(', ')}.</p>}
    {pasteTimedOut && <p class="err" role="alert">{t('flight.read_timeout')}</p>}
    {paste !== null && <>
      <Field id="booking-paste" label={t('flight.paste_label')}>
        <textarea class="input" id="booking-paste" maxLength={2000} value={paste} onInput={(e) => setPaste(e.currentTarget.value)} />
      </Field>
      <Button disabled={busy || gateChecking || !paste.trim()} onClick={() => void usePaste()}>{t('flight.read_paste')}</Button>
    </>}
    <Field id="flight-number" label={t('flight.number')} hint={hint('number')}>
      <input class="input" id="flight-number" maxLength={8} value={flight} onInput={(e) => edit('number', setFlight, e.currentTarget.value)} />
    </Field>
    <Field id="incident-date" label={t('flight.date')} hint={hint('date')}>
      <input class="input" id="incident-date" type="date" value={date} onInput={(e) => edit('date', setDate, e.currentTarget.value)} />
    </Field>
    <Field id="incident-type" label={t('flight.type')}>
      <Select id="incident-type" value={type} onChange={(e) => setType(e.currentTarget.value as typeof type)}>
        <option value="delay">{t('flight.delay')}</option><option value="cancellation">{t('flight.cancellation')}</option>
      </Select>
    </Field>
    <p class="small flush">{t('flight.destination_time')}</p>
    {times.map((key) => <div class="arrival-fields" key={key}>
      <Field id={key} label={t(`flight.${key}`)} hint={hint(key)}>
        <input class="input" id={key} type="datetime-local" step={1} value={arrivals[key].local} onInput={(e) => {
          const local = e.currentTarget.value;
          edit(key, setArrivals, { ...arrivals, [key]: { ...arrivals[key], local } });
        }} />
      </Field>
      <Field id={key + '-offset'} label={t(`flight.${key}_offset`)}>
        <input class="input" id={key + '-offset'} placeholder="-05:00" maxLength={6} value={arrivals[key].offset} onInput={(e) => {
          const offset = e.currentTarget.value;
          edit(key, setArrivals, { ...arrivals, [key]: { ...arrivals[key], offset } });
        }} />
      </Field>
    </div>)}
    <Field id="carrier-size" label={t('flight.size')}>
      <Select id="carrier-size" value={size} onChange={(e) => setSize(e.currentTarget.value as typeof size)}>
        {['unsure', 'large', 'small'].map((value) => <option key={value} value={value}>{t(`flight.${value}`)}</option>)}
      </Select>
    </Field>
    <Field id="told-before" label={t('flight.told')}>
      <Select id="told-before" value={told} onChange={(e) => setTold(e.currentTarget.value as typeof told)}>
        {['unsure', '14_or_less', 'over_14'].map((value) => <option key={value} value={value}>{t(`flight.${value}`)}</option>)}
      </Select>
    </Field>
    <label class="check"><input type="checkbox" checked={refund} onChange={(e) => setRefund(e.currentTarget.checked)} />{t('flight.refund')}</label>
    <Field id="booking-reference" label={t('flight.booking')} hint={hint('booking') || t('flight.private')}>
      <input class="input" id="booking-reference" maxLength={12} value={booking} onInput={(e) => edit('booking', setBooking, e.currentTarget.value)} />
    </Field>
    <Field id="passenger-names" label={t('flight.names')} hint={hint('names') || t('flight.names_hint')}>
      <textarea class="input" id="passenger-names" value={names} onInput={(e) => edit('names', setNames, e.currentTarget.value)} />
    </Field>
    {error && <p class="err" role="alert">{t(error)}</p>}
    <BottomAction><Button kind="main" type="submit" disabled={busy}>{t('flight.save')}</Button></BottomAction>
  </form>;
}
