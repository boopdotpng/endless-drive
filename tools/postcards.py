"""Turns shots/postcards/*.png into the menu's pictures, and a contact sheet for review."""
import glob, os
from PIL import Image
fs = sorted(glob.glob('shots/postcards/*.png'))
for f in fs:
    Image.open(f).convert('RGB').resize((1280, 800), Image.LANCZOS).save('assets/postcards/' + os.path.basename(f)[:-4] + '.jpg', quality=88)
s = Image.new('RGB', (1500, 313 * ((len(fs) + 2) // 3)))
for i, f in enumerate(fs): s.paste(Image.open(f).convert('RGB').resize((500, 313)), (i % 3 * 500, i // 3 * 313))
s.save('shots/review/postcards.png'); print(len(fs), [os.path.basename(f)[:-4] for f in fs])
