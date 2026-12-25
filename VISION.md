# Endless Drive: what this game is for
Written from the user's own words during the first session (25 Dec 2026). STYLE.md says how it looks; CONTRACT.md says how it is built.

## The idea
"Like Skate, but driving: no score, no point, no obligations." You drive because it feels good, with your own music on.
Never add points, currency, unlocks, missions, timers, damage or penalties. Every car, colour and place is there from the start.
Small discoveries are welcome; markers and checklists are not.

## Mood
- A painted memory of 1986 with a touch of modernity: late summer nights, neon, sodium lamps, warm haze, cassette tapes. Cozy and wistful.
  Alan Wake 2's texture, "but less depressing".
- "Beautiful and kino." Stylized and cinematic; "we don't chase realism". All worlds must look like one game.
- Neon Downtown is the cyberpunk extreme; Dubai, Las Vegas and Tokyo may be modern. The rest lean to the 80s.

## Driving
- Feels kind of real, but easy. Reference: Forza. Planted by default; the car turns as hard as you expect at the speed you are doing.
- Drifting is easy but deliberate: handbrake, or a firm brake while turning, then throttle. Never by accident from steering alone.
- No wobble at speed. Freedom off the road: hop low barriers, land softly, roll back onto the wheels, one button back to the road where you left it.
- Tune by simulating stick moves and measuring the motion (tests/trace.gd), then by the user's hands.
- Traffic is there to flow through smoothly, "like you're switching lanes and curving on a highway". It never punishes.

## Music
- The user plays Spotify through their own player, spot (~/code/builds/spot). The world breathes with it: neon, windows as equalisers, cuts on the beat.
- Song changes light a neon sign by the road with title and artist, in a beautiful script (Snell Roundhand). The game's own radio is off by default.
- No engine or revving sounds. Only subtle, tasteful tire, road, rain and a whisper of wind, under the music.

## Watching
- Auto mode drives and drifts tastefully by itself with cinematic cameras, so you can just watch. Touch a control and the car is yours.
- Film mode: 80s film looks on top of any world.

## Places
- Real maps with care: hills, bridges, skylines you see from far away on the highway, landmarks made by hand, houses that vary like real streets.
- Semi-realistic: real dead ends exist, big roads carry on.
- Journeys: travel from one world into the next without a menu or a loading screen ("drive from the PCH to Tokyo after the PCH ends"), on a timer
  the player sets, or at the real end of a road.
- San Francisco should get special care, "the hills and all".

## Controls
- Controller first (PS5), everything also on the keyboard. Few buttons, no clashes: music is L1 + D-pad.
- Rumble only on crashes. Trigger resistance for brake and throttle. First-person view. Menu as postcards.

## Technical wishes
- 120 fps on an M4 Pro at full resolution. Ray tracing was the first wish; the look is faked well instead, because Godot has none on the Mac.
