# The look: a painted memory of 1986
Stylized and cinematic, not realistic (user decision). It should feel like a film photograph of a place you half remember.
References in this repo: shots/review/film_pch.png, film_city.png, miami.png, watch_pch.png; assets/postcards/{keys,miami,vegas}.jpg.
What we are moving away from: flat daylight on bare low-poly shapes, e.g. shots/keys/b.png, shots/review/vegas.png.

## Rules
1. **Light first.** Every object sits in the scene: soft contact shadow, darker towards the ground and in corners, colour bounced from what
   is next to it. Precompute into vertex colour or cheap shader terms; live effects only where measured.
2. **One palette per hour.** Dawn rose and grey-blue; noon warm cream light with blue-violet shadows, never grey or black; golden hour amber
   and rose; dusk violet and magenta with warm windows; night navy, not black, with sodium orange pools and coloured neon. Shadows always carry colour.
3. **Air has depth.** Haze lifts and tints everything with distance. Three planes: rich foreground, softer middle, pale silhouettes.
4. **Shape over detail.** Clear silhouettes, slightly soft edges, gentle painterly variation in colour (large, low contrast), no photo noise,
   no high-frequency texture that shimmers. Bevel or shade what the eye rests on; leave the rest calm.
5. **Equal detail at equal distance.** Per 100 px on screen every world gets the same richness: near 0-40 m (recesses, trim, grass, litter of life),
   middle 40-250 m (windows with depth, ledges, roof clutter), far (silhouette, lights, haze). Nothing bare next to something detailed.
6. **Lamps light the road.** Any lamp you can see throws a visible pool on ground, walls and cars. Never drive into plain black.
7. **Words are real words** or a calm abstract stripe. No gibberish lettering.
8. **Calm motion.** Nothing flashes above 1 Hz over large areas. Photosensitivity rules in CONTRACT.md stand.

## How
- Shared code owns the look: src/core/materials.gd, src/atmosphere/, src/foliage/ (one plant kit). Worlds configure; they do not invent materials.
- Film mode stays an optional extra on top; a lighter version of its colour, haze and softness is the normal look.
- Judge with tools/lookbook.sh: the same fixed views and hours in every world, side by side. Fix the weakest first.
- Budget: total frame 8.3 ms at 3456x2234. A look change has to pay for itself; report cost with tools/run.sh gpu ... --bench (on again for
  the look and performance agents only; runs alone).
