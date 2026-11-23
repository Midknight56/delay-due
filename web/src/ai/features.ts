import type { FeatureSpec } from '@kit';

export type { FeatureSpec };
/** Add app features here. The shell only runs its built-in model check. */
export const features: FeatureSpec[] = [];

export const modelTest: FeatureSpec = {
  id: 'model_test',
  mode: 'ONLY_ON_DEVICE',
  modelListKey: 'cloud_models_light',
  output: 'text',
};
