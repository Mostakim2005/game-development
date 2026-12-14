# audio/local — your own sound files

Drop files here and the game uses them **instead of** the synthesised cues. This directory is
gitignored, so nothing you put here enters the repo or a build you publish.

| Cue | Accepted filenames | Extension |
| --- | --- | --- |
| Player shot | `shot`, `tag_shot`, `gunshot` | `.ogg` `.wav` `.mp3` |
| Enemy hit | `hit`, `enemy_hit`, `enemy-hit`, `tag_hit` | `.ogg` `.wav` `.mp3` |
| Hitmarker tick | `marker`, `hitmarker`, `hit_marker` | `.ogg` `.wav` `.mp3` |
| Enemy killed | `down`, `enemy_down`, `enemy-ow`, `enemy-down` | `.ogg` `.wav` `.mp3` |
| Footstep | `step`, `footstep` | `.ogg` `.wav` `.mp3` |
| Player hurt | `hurt`, `player_hurt` | `.ogg` `.wav` `.mp3` |

So `audio/local/enemy-hit.mp3` and `audio/local/enemy-ow.mp3` are picked up as-is, no renaming.

## Preparing a raw clip

The clip does not need to be clean. This trims silence at both ends, folds to mono 44.1 kHz, and
peak-normalises to −1 dBFS so it sits with the synthesised cues:

```powershell
python tools/import_local_audio.py "C:\Users\you\Downloads\clip.mp3" hit
godot --headless --path . --import
```

Cues: `shot`, `hit`, `marker`, `down`, `step`, `hurt`. It writes `audio/local/<cue>.wav` and prints
the resulting peak. Re-run with different cues to use one clip for both hit and death.

If one clip contains both sounds, slice them:

```powershell
python tools/import_local_audio.py "clip.mp3" hit  --start 3.2 --end 3.6
python tools/import_local_audio.py "clip.mp3" down --start 4.1 --end 5.0
```

After adding files:

```powershell
godot --headless --path . --import
godot --path .
```

To confirm what loaded:

```powershell
godot --headless --path . --script res://tests/audio_sources.gd
```

Levels are set in `scripts/main.gd` where the signals are wired, not here. If a clip is much louder
than the synthesised set, drop its `volume_db` by 6–12 there rather than editing the file.

## Licence

This directory exists so asset provenance stays your decision. If a sound is not yours and its
licence does not permit redistribution, leave it here and nowhere else — the repo stays shippable.
If you do want one in version control, add the source URL and licence to `THIRD_PARTY_NOTICES.md`
and remove the matching ignore rule in `.gitignore`.
