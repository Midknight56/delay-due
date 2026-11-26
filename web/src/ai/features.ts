import type { FeatureSpec } from '@kit';

export type { FeatureSpec };
const tariff = {
  id: 'f5_cards', mode: 'ONLY_IN_CLOUD', modelListKey: 'cloud_models_heavy',
  output: 'json', schemaId: 'ai/f5_cards.schema.json', cloudTimeoutMs: 120_000,
} satisfies FeatureSpec;
export const tariffFeature = tariff.id;
const letter = {
  id: 'f6_letter', mode: 'PREFER_IN_CLOUD', modelListKey: 'cloud_models_heavy',
  output: 'json', schemaId: 'ai/f6_letter.schema.json', cloudTimeoutMs: 120_000,
} satisfies FeatureSpec;
export const letterFeature = letter.id;
export const features: FeatureSpec[] = [
  { id: 'notice_reason', mode: 'PREFER_ON_DEVICE', modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f1b_reason.schema.json', deviceSalvage: true },
  { id: 'second_reader', mode: 'ONLY_IN_CLOUD', modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f1b_reason.schema.json' },
  { id: 'notice_photo', mode: 'ONLY_ON_DEVICE', deviceOnly: true, modelListKey: 'cloud_models_light', output: 'json',
    schemaId: 'ai/f1a_notice.schema.json', expectedInputs: ['text', 'image'], payloadKind: 'photo' },
  { id: 'booking_paste', mode: 'ONLY_ON_DEVICE', deviceOnly: true, modelListKey: 'cloud_models_light', output: 'json',
    schemaId: 'ai/f2_booking.schema.json', deviceSalvage: true, deviceLineLabels: {} },
  tariff,
  letter,
];

export const modelTest: FeatureSpec = {
  id: 'model_test',
  mode: 'ONLY_ON_DEVICE',
  modelListKey: 'cloud_models_light',
  output: 'text',
};
