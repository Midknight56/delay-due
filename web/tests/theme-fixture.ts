export const copper = {
  background: '#F7F5F0', surface: '#FFFFFF', raised: '#E8E6E0', text: '#1E2422',
  second_text: '#414743', second_on_raised: '#414743', line: '#202722',
  main: '#C0622B', main_text: '#000000', device: '#1C8C5E', device_text: '#000000',
  cloud: '#DAE8EF', cloud_text: '#1E2422', wait: '#FAE6B9', wait_text: '#1E2422',
  error: '#792921', error_on_raised: '#792921', accent: '#C0622B', focus: '#33352B', shade: '#000000',
};

export const darkCopper = {
  ...copper, background: '#151E1B', surface: '#1F2A25', raised: '#29342F', text: '#F7F5F0',
  second_text: '#E8E6E0', second_on_raised: '#E8E6E0', line: '#F7F5F0',
  main: '#E07A3F', main_text: '#191A26', device: '#153D32', device_text: '#E8E6E0',
  cloud: '#1E3346', cloud_text: '#E8E6E0', wait: '#49351D', wait_text: '#E8E6E0',
  error: '#F8ABA2', error_on_raised: '#F8ABA2', accent: '#CC6833', focus: '#F7F5F0',
};

export const series = ['#006152', '#8B3472', '#284C79'];
export const darkSeries = ['#72DDBD', '#F5AFE0'];

export const theme = (light = copper, dark?: typeof copper, colors?: string[], darkColors?: string[]) => ({
  default: 'Copper wire',
  palettes: {
    'Copper wire': {
      light, ...(dark ? { dark } : {}),
      ...(colors ? { series: { light: colors, ...(darkColors ? { dark: darkColors } : {}) } } : {}),
    },
  },
});
