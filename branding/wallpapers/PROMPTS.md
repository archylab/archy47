# Wallpaper prompts (Midjourney)

The eight Predarch wallpapers as Midjourney prompts. Each is led by one colour (its file
name), so picking it also recolours the desktop.

## Settings for every image

- **Aspect ratio `--ar 16:10`**, the shape of most laptop screens (the reference laptop is
  2560×1600).
- **Upscale 2× (Subtle)** after picking a result: about 2900×1800, sharper than 2560×1600.
- **Works on every screen:** the desktop scales the image to fill the screen, so 16:9
  screens lose a little top and bottom and ultrawides lose more. Each prompt keeps the
  subject in the central third with plain sky or ground at the edges, so nothing
  important gets cut.
- **Consistent set:** add the same style reference to every prompt, e.g. `--sref` with the
  URL of the first image you like, so all eight look like one family.
- Save as PNG with the file names below into `branding/wallpapers/`.

Shared ending for every prompt (already included below):

```
, anime background art, cinematic lighting, highly detailed, calm composition, subject in the central third, open sky and quiet edges, dark areas for desktop icons and text --ar 16:10 --v 7 --s 250 --no text, letters, words, signs, logo, watermark, signature, UI
```

## Prompts

**predarch-crimson.png**
```
rooftop at night above a dense neon city in heavy rain, crimson and deep red light, a lone small figure sitting on the ledge seen from behind, glowing skyline and reflections on the wet roof, anime background art, cinematic lighting, highly detailed, calm composition, subject in the central third, open sky and quiet edges, dark areas for desktop icons and text --ar 16:10 --v 7 --s 250 --no text, letters, words, signs, logo, watermark, signature, UI
```

**predarch-ocean.png**
```
small seaside town at blue hour, a two-car train running along the coast, calm deep blue sea, first stars, warm window lights, hydrangeas by a stone path, anime background art, cinematic lighting, highly detailed, calm composition, subject in the central third, open sky and quiet edges, dark areas for desktop icons and text --ar 16:10 --v 7 --s 250 --no text, letters, words, signs, logo, watermark, signature, UI
```

**predarch-forest.png**
```
emerald terraced rice fields in a mountain valley at dawn, layers of mist between green ridges, soft sun low on the horizon, maple leaves in the foreground, anime background art, cinematic lighting, highly detailed, calm composition, subject in the central third, open sky and quiet edges, dark areas for desktop icons and text --ar 16:10 --v 7 --s 250 --no text, letters, words, signs, logo, watermark, signature, UI
```

**predarch-amber.png**
```
city skyline at golden hour seen from a grassy hill, amber and orange haze, a river catching the sunset, a lone tree silhouette, long soft shadows, anime background art, cinematic lighting, highly detailed, calm composition, subject in the central third, open sky and quiet edges, dark areas for desktop icons and text --ar 16:10 --v 7 --s 250 --no text, letters, words, signs, logo, watermark, signature, UI
```

**predarch-violet.png**
```
violet aurora over snowy mountain peaks and a frozen lake at night, stars, purple light reflected in cracked ice, vast and quiet, anime background art, cinematic lighting, highly detailed, calm composition, subject in the central third, open sky and quiet edges, dark areas for desktop icons and text --ar 16:10 --v 7 --s 250 --no text, letters, words, signs, logo, watermark, signature, UI
```

**predarch-rose.png**
```
quiet traditional street at dusk lined with cherry blossom trees, pink petals drifting, glowing lanterns, wet stone path, distant hills, anime background art, cinematic lighting, highly detailed, calm composition, subject in the central third, open sky and quiet edges, dark areas for desktop icons and text --ar 16:10 --v 7 --s 250 --no text, letters, words, signs, logo, watermark, signature, UI
```

**predarch-indigo.png**
```
rain-soaked futuristic city street at night, indigo and electric blue reflections on wet pavement, tall distant towers in fog, a single street lamp, empty and moody, anime background art, cinematic lighting, highly detailed, calm composition, subject in the central third, open sky and quiet edges, dark areas for desktop icons and text --ar 16:10 --v 7 --s 250 --no text, letters, words, signs, logo, watermark, signature, UI
```

**predarch-mono.png**
```
minimal monochrome city at night seen from high above, silver and grey tones, a curving coastline and a bridge of lights, low clouds, lots of negative space, anime background art, cinematic lighting, highly detailed, calm composition, subject in the central third, open sky and quiet edges, dark areas for desktop icons and text --ar 16:10 --v 7 --s 250 --no text, letters, words, signs, logo, watermark, signature, UI
```

## Adding them

Drop the PNGs into `branding/wallpapers/` with these names (replacing the current ones),
then re-run `./install.sh`, or copy them to `/usr/share/backgrounds/predarch/`. Check each
one for stray text or logos first; image models sometimes slip them in.
