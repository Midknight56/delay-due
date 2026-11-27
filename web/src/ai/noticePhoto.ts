import limits from '@shared/tables/notice_photo.json';

export async function hasNoticePhotoContrast(file: File): Promise<boolean> {
  const image = await createImageBitmap(file);
  try {
    const canvas = document.createElement('canvas');
    const tile = 512;
    canvas.width = Math.min(tile, image.width);
    canvas.height = Math.min(tile, image.height);
    const ctx = canvas.getContext('2d', { willReadFrequently: true });
    if (!ctx) return false;
    const low = [255, 255, 255];
    const high = [0, 0, 0];
    // Read at full resolution in tiles so small letters keep their contrast.
    for (let y = 0; y < image.height; y += tile) {
      for (let x = 0; x < image.width; x += tile) {
        const width = Math.min(tile, image.width - x);
        const height = Math.min(tile, image.height - y);
        ctx.clearRect(0, 0, width, height);
        ctx.drawImage(image, x, y, width, height, 0, 0, width, height);
        const { data } = ctx.getImageData(0, 0, width, height);
        for (let i = 0; i < data.length; i += 4) {
          const alpha = data[i + 3]!;
          for (let c = 0; c < 3; c++) {
            // Judge the visible colour on white, including transparent PNGs.
            const channel = 255 - Math.round((255 - data[i + c]!) * alpha / 255);
            low[c] = Math.min(low[c]!, channel);
            high[c] = Math.max(high[c]!, channel);
            if (high[c]! - low[c]! >= limits.minimum_channel_range) return true;
          }
        }
      }
    }
    return false;
  } finally {
    image.close();
  }
}
