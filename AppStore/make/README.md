# Making the store pictures and previews

One look across the set: the glass lantern breaks out of the device, a big line
sits top left with a small one under it, dark and light cards take turns, and a
piece of the app is lifted out where it says more than the whole screen.

Every screen is the app itself with sample data. The rainbow and haiku replies
were written by Llama 3.2 1B in the app on 27 December 2026 and are unchanged.
The previews play the rainbow reply back at 40 tokens a second, because no model
runs in the simulator.

1. Copy the repository, apply `film.patch` to the copy, and build it for the
   simulator into `~/.local/src/lantern-film-dd`. The patch never goes in the app.
2. Copy this folder somewhere outside the repository. Put the ids of an iPhone
   Pro Max and a 13-inch iPad simulator in `phone.id` and `pad.id`.
3. Render the lantern at 2400 by 2400 into `art/` with `scripts/lantern-art`:
   `dark`, `bright` and `light`, plus `cut_` copies with only the glass.
4. `shoot.sh phone` and `shoot.sh pad` capture the screens. The Mac window comes
   from the app's own `--snapshot`, saved as `cap/mac-<name>.png`.
5. `cards.py phone`, `pad` or `mac` draws the pictures.
6. `rec.sh` records the app, `score.py` makes the sound, and
   `film.py phone render` cuts the preview.
7. `upload.py <repository>` fills the draft store pages. It stops if a page
   already has pictures, and it never submits.
