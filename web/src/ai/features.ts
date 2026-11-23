import type { FeatureSpec } from '@kit';

export type { FeatureSpec };
const tariff = {
  id: 'f5_cards', mode: 'ONLY_IN_CLOUD', modelListKey: 'cloud_models_heavy',
  output: 'json', schemaId: 'ai/f5_cards.schema.json', cloudTimeoutMs: 120_000,
} satisfies FeatureSpec;
export const tariffFeature = tariff.id;
export const features: FeatureSpec[] = [tariff];

export const modelTest: FeatureSpec = {
  id: 'model_test',
  mode: 'ONLY_ON_DEVICE',
  modelListKey: 'cloud_models_light',
  output: 'text',
};
