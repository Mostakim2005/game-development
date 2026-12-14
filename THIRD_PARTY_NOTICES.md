# Third-party notices

## Current state

This repository ships **no third-party assets**. All art is generated at runtime from Godot
primitives (`scripts/arena.gd`, `scenes/*.tscn`) and all audio in `audio/` is synthesised by
`tools/gen_audio.py`. There is no licence obligation to satisfy for anything currently committed.

## Engine

Godot Engine 4.8, MIT licence — https://godotengine.org/license

## If you add an asset

Record it here before committing:

```
<file path>
Source: <URL>
Author: <name>
Licence: <CC0 1.0 / CC BY 4.0 / royalty-free terms / written permission>
Retrieved: <date>
```

## Files deliberately kept out of version control

`audio/local/` is gitignored (see `audio/local/README.md`). Anything dropped there is used at
runtime but is not distributed with this repository, so its provenance stays with whoever put it
there.
