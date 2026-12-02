# Wallpaper prompts (Midjourney)

Archelon's photographic wallpapers, one per theme colour: the sea of the giant Cretaceous
turtle the system is named after. The turtle itself is in three (crimson, indigo, mono),
always small and far away; the other eight are its sea and shore with no animal in them.
Each is led by its colour (the file name), so picking it also recolours the desktop, and
archelon-theme gives every theme its own.

## How they were made

- **Midjourney v7, `--ar 16:10`, `--s 150`**, then **Upscale (Subtle)**: 2752×1728, the
  shape of most laptop screens (the reference laptop is 2560×1600).
- **No `--sref`.** A style reference copies the reference's composition and colour grade:
  every picture came out the same teal close-up and the theme colours were lost. The set
  holds together through the shared wording instead.
- **The subject small, in the central third,** with plain water or sky at the edges: the
  desktop scales the picture to fill any screen, and the bar and windows sit over the
  edges. Saying "small" isn't always enough; **Reframe** (shrink the picture inside the
  frame and describe the new space) zooms out an image that came too close.
- `--no animals, turtle, creature` keeps the turtle out of the scenes that shouldn't have it.
- Save as PNG under the file name below, then run `make-index.py` (needs python-pillow).
  It strips the metadata Midjourney writes into each PNG (the account name, the prompt
  and the job ID) before indexing; don't commit a picture straight from the download.

## Prompts

**archelon-crimson.png** (the turtle)
```
near-black deep water, a single soft beam of deep crimson light falling from a red-lit surface far above, fine drifting particles glowing red, far away in the beam the small dark silhouette of a giant prehistoric sea turtle with a ridged shell, deep crimson and black, cinematic underwater photograph, the turtle small and far away in the central third, vast empty black negative space, minimal, calm, black quiet edges --ar 16:10 --v 7 --s 150 --no text, letters, logo, watermark, signature, people, boats, fish, coral, rocks
```

**archelon-ember.png**
```
vivid orange lava glowing on a black volcanic shore at night, orange embers and steam drifting over a dark still sea, glowing orange reflections on the water, cinematic photograph, the glow in the central third, vast empty negative space, minimal, calm, dark quiet edges --ar 16:10 --v 7 --s 150 --no animals, turtle, creature, text, letters, logo, watermark, signature, people, boats
```

**archelon-amber.png**
```
warm amber light raking low across dark layered sea-floor stone, golden amber dust hanging in the air, faint fossil shell plates and ammonites pressed into the rock, cinematic photograph, the light in the central third, vast empty dark negative space, minimal, calm, dark quiet edges --ar 16:10 --v 7 --s 150 --no animals, turtle, skeleton, creature, text, letters, logo, watermark, signature, people, museum
```

**archelon-forest.png**
```
deep emerald green water of a shallow prehistoric sea, green sunbeams falling through onto a dark green seagrass meadow, everything tinted rich green, cinematic underwater photograph, the light in the central third, vast empty negative space, minimal, calm, dark quiet edges --ar 16:10 --v 7 --s 150 --no animals, turtle, fish, creature, text, letters, logo, watermark, signature, people, boats, coral
```

**archelon-ocean.png**
```
bright clear sky-blue open ocean seen from below, rays of blue sunlight falling from the rippling surface into deep blue water, everything saturated azure blue, cinematic underwater photograph, the light in the central third, vast empty negative space, minimal, calm, dark quiet edges --ar 16:10 --v 7 --s 150 --no animals, turtle, fish, creature, text, letters, logo, watermark, signature, people, boats, coral
```

**archelon-indigo.png** (the turtle)
```
a night sea under a deep indigo sky full of stars, dark indigo water glowing with specks of electric blue bioluminescence, far away the small silhouette of a giant prehistoric sea turtle with a ridged shell surfacing, everything tinted deep indigo and blue-violet, cinematic photograph, the turtle small and far away in the central third, vast empty negative space, minimal, calm, dark quiet edges --ar 16:10 --v 7 --s 150 --no text, letters, logo, watermark, signature, people, boats, fish, land
```

**archelon-violet.png**
```
a vivid violet and purple aurora filling the night sky over a calm glassy prehistoric sea, purple light mirrored on black water, stars, everything tinted violet and purple, cinematic photograph, the aurora in the central third, vast empty negative space, minimal, calm, dark quiet edges --ar 16:10 --v 7 --s 150 --no animals, turtle, creature, text, letters, logo, watermark, signature, people, boats, land, mountains, green
```

**archelon-rose.png**
```
soft rose pink dawn over a still prehistoric sea, pink and magenta mist drifting on the water, rose-coloured sky and reflections, everything tinted rose pink, cinematic photograph, the glow in the central third, vast empty negative space, minimal, calm, dark quiet edges --ar 16:10 --v 7 --s 150 --no animals, turtle, creature, text, letters, logo, watermark, signature, people, boats, land, sun, orange
```

**archelon-mono.png** (the turtle)
```
black and white photograph, near-black deep water, a single soft beam of silver light falling from the surface, far away the small silhouette of a giant prehistoric sea turtle with a ridged shell caught in the beam, fine drifting particles, monochrome, deep blacks, cinematic, the turtle small and far away in the central third, vast empty black negative space, minimal, calm, black quiet edges --ar 16:10 --v 7 --s 150 --no colour, color, blue, red, text, letters, logo, watermark, signature, people, boats, fish
```

**archelon-grey.png**
```
black and white photograph, a calm grey sea under a soft overcast grey sky, mist on the water, gentle swells, mid-grey tones everywhere, monochrome, muted, cinematic, the horizon in the central third, vast empty grey negative space, minimal, calm, soft grey edges --ar 16:10 --v 7 --s 150 --no animals, turtle, creature, colour, color, blue, black background, text, letters, logo, watermark, signature, people, boats, land, rocks
```

**archelon-white.png**
```
high-key black and white photograph, a pale white sea under a bright white foggy sky, soft white light everywhere, the horizon dissolving into mist, gentle ripples, monochrome, airy, cinematic, the horizon in the central third, vast empty white negative space, minimal, calm, soft white edges --ar 16:10 --v 7 --s 150 --no animals, turtle, creature, colour, color, blue, dark, black, text, letters, logo, watermark, signature, people, boats, land, rocks
```
