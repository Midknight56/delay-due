/** A rule pack quote as lines to show one under the other. A quote is one line or a list of lines. */
export const quoteLines = (quote: string | readonly string[]): string[] =>
  [quote].flat().map((line) => line.trim()).filter(Boolean);
