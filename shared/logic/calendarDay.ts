const dayPattern = /^\d{4}-\d{2}-\d{2}$/;

export function parseDay(text: string): Date | null {
  if (!dayPattern.test(text)) return null;
  const day = new Date(`${text}T00:00:00Z`);
  return Number.isFinite(day.getTime()) && day.toISOString().slice(0, 10) === text ? day : null;
}

export function formatDay(day: Date): string | null {
  const text = day.toISOString().slice(0, 10);
  return dayPattern.test(text) ? text : null;
}
