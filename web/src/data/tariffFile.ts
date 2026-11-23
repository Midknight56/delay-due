const maxBytes = 15 * 1024 * 1024;
const maxChars = 256 * 1024;

async function readPdf(file: File): Promise<string> {
  const [{ getDocument, GlobalWorkerOptions }, { default: worker }] = await Promise.all([
    import('pdfjs-dist'), import('pdfjs-dist/build/pdf.worker.min.mjs?url'),
  ]);
  GlobalWorkerOptions.workerSrc = worker;
  const task = getDocument({ data: await file.arrayBuffer(), stopAtErrors: true });
  try {
    const document = await task.promise;
    if (document.numPages > 10_000) throw new Error('Tariff has too many pages');
    const pages: string[] = [];
    let length = 0;
    for (let page = 1; page <= document.numPages; page++) {
      const content = await (await document.getPage(page)).getTextContent();
      const text = content.items.flatMap((item) => 'str' in item ? [item.str + (item.hasEOL ? '\n' : '')] : []).join('').trim();
      length += text.length + 20;
      if (length > maxChars) throw new Error('Tariff text is too long');
      pages.push(text);
    }
    return pages.join('\f');
  } finally {
    await task.destroy();
  }
}

export interface TariffFile { text: string; sourceName: string; paged: boolean }

export async function readTariffFile(file: File): Promise<TariffFile> {
  if (file.size > maxBytes) throw new Error('Tariff file is too large');
  const pdf = file.type === 'application/pdf' || /\.pdf$/i.test(file.name);
  if (!pdf && file.type !== 'text/plain' && !/\.txt$/i.test(file.name)) throw new Error('Unsupported tariff file');
  const text = pdf ? await readPdf(file) : new TextDecoder('utf-8', { fatal: true }).decode(await file.arrayBuffer()).trim();
  if (!text.trim() || text.includes('\0') || text.length > maxChars) throw new Error('No usable tariff text');
  return { text, sourceName: Array.from(file.name).slice(0, 120).join(''), paged: pdf };
}
