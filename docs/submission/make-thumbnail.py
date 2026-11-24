import sys
from PIL import Image, ImageDraw, ImageFont

shots_dir, font_dir, out = sys.argv[1], sys.argv[2], sys.argv[3]
W, H = 1800, 1200
NAVY, ORANGE, BG, SECOND = '#0A2A66', '#F26B21', '#F4F7FB', '#405780'
bold = ImageFont.truetype(font_dir + '/atkinson-hyperlegible-next-latin-700-normal.woff', 92)
mid = ImageFont.truetype(font_dir + '/atkinson-hyperlegible-next-latin-700-normal.woff', 50)
small = ImageFont.truetype(font_dir + '/atkinson-hyperlegible-next-latin-400-normal.woff', 34)

img = Image.new('RGB', (W, H), BG)
d = ImageDraw.Draw(img)
d.text((80, 60), 'Delay Due', font=bold, fill=NAVY)
d.text((80, 170), '6 h 20 min late. Under section 19 this pays $700.', font=mid, fill=ORANGE)
d.text((80, 240), 'Read the airline\'s notice on your phone, even in airplane mode.', font=small, fill=SECOND)

phone_h = 860
names = ['03.png', '04.png', '08.png']
phones = []
for n in names:
    p = Image.open(shots_dir + '/' + n).convert('RGB')
    w = int(p.width * phone_h / p.height)
    phones.append(p.resize((w, phone_h), Image.LANCZOS))
gap = 70
total = sum(p.width for p in phones) + gap * (len(phones) - 1)
x = (W - total) // 2
y = 310
for p in phones:
    frame = Image.new('RGB', (p.width + 16, p.height + 16), NAVY)
    mask = Image.new('L', frame.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, frame.width - 1, frame.height - 1], radius=40, fill=255)
    frame.paste(p, (8, 8))
    img.paste(frame, (x - 8, y - 8), mask)
    x += p.width + gap
img.save(out, optimize=True)
print(img.size)
