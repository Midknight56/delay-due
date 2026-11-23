import { apprRule, compensationArticle } from './appr';

type CarrierSize = 'large' | 'small' | 'unsure';
type NoticeTiming = 'over_14' | '14_or_less' | 'unsure';

export interface AmountInput {
  minutes: number | null;
  carrierSize: CarrierSize;
  toldDaysBefore: NoticeTiming;
  chosenClass: 'control' | 'safety' | 'outside' | 'not_stated' | null;
  choseRefund: boolean;
  incidentType: 'delay' | 'cancellation';
}

export interface AmountResult {
  amounts: number[];
  section: string;
  reason: string;
}

interface Tier {
  minimum_minutes: number;
  amount: number;
}

const largeTiers = ['large_first_tier', 'large_second_tier', 'large_third_tier']
  .map((id) => apprRule<Tier>(id).value);
const smallTiers = apprRule<Tier[]>('small_tiers').value;
const refund = apprRule<Record<Exclude<CarrierSize, 'unsure'>, number>>('refund');
const delayNotice = apprRule<{ max_days: number }>('delay_notice');
const cancellationNotice = apprRule<{ max_days: number }>('cancellation_notice');
const eligibility = apprRule<{ eligible_class: string }>('control_only').value;
const arrival = apprRule<unknown>('original_ticket_arrival');

function tierAmount(tiers: Tier[], minutes: number): number {
  for (let index = tiers.length - 1; index >= 0; index--) {
    if (minutes >= tiers[index].minimum_minutes) return tiers[index].amount;
  }
  throw new Error('Missing eligible compensation tier');
}

export function amountFor(input: AmountInput): AmountResult {
  const { minutes, carrierSize, toldDaysBefore, chosenClass, choseRefund, incidentType } = input;
  const tiers = carrierSize === 'small' ? smallTiers : largeTiers;
  if (
    chosenClass !== eligibility.eligible_class ||
    toldDaysBefore === 'over_14' ||
    (minutes === null ? !choseRefund : !Number.isFinite(minutes) || minutes < tiers[0].minimum_minutes)
  ) {
    return { amounts: [], section: compensationArticle, reason: `No amount under section ${compensationArticle}` };
  }

  const sizes = carrierSize === 'unsure' ? ['large', 'small'] as const : [carrierSize];
  const payableMinutes = minutes ?? tiers[0].minimum_minutes;
  const amounts = sizes.map((size) => choseRefund
    ? refund.value[size]
    : tierAmount(size === 'large' ? largeTiers : smallTiers, payableMinutes));
  const notice = incidentType === 'cancellation' ? cancellationNotice : delayNotice;
  let reason = incidentType === 'cancellation'
    ? `Cancellation under section ${notice.section}.`
    : 'Minimum compensation.';
  if (toldDaysBefore === 'unsure') {
    reason += `\nonly if you were told ${notice.value.max_days} days or less before`;
  }

  return { amounts, section: choseRefund ? refund.section : arrival.section, reason };
}
