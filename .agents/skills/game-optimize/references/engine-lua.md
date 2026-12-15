# Engine Appendix C: Lua (`LÖVE` / `Defold` / `LuaJIT`)

## 1. Draw Call Batching
* **LÖVE:** Never issue hundreds of individual `love.graphics.draw()` calls in a loop. Pack sprites into a **Texture Atlas** and submit them via `SpriteBatch`, or pre-bake static composite layers into a `Canvas`.
* **Defold:** Keep sprites in shared atlases with matching material tags and blend modes so the renderer auto-batches them into minimal draw calls.
* **State-Change Discipline:** Group draws by shader, blend mode, and texture atlas — every shader/blend switch breaks batching.

## 2. LuaJIT & GC Hygiene
* **Zero Per-Frame Allocations:** Never allocate temporary tables (`{x = 1, y = 2}`) or closures inside `update(dt)` or `draw()`. Pre-allocate flat numeric arrays or object pools.
* **Local Caching:** Cache frequently called globals and math functions in `local` upvalues (e.g., `local sin, cos, floor = math.sin, math.cos, math.floor`).
* **Trace-Friendly Hot Loops:** Keep tight loops LuaJIT trace-friendly:
  * Use numeric `for i = 1, n do` loops over dense sequential arrays (avoid `pairs()` in hot paths).
  * Avoid resizing tables or mixing value types in the same array slot.
* **Module M4 Heavy Simulations:** Use **LuaJIT FFI Struct Arrays** (`ffi.new("Entity[?]", count)`) for contiguous C-like cache locality with zero GC overhead.
