# Game runtime notes

Bugs seen while playing and how they were fixed: stage fixes, rendering leaks, draw cost and CPU use.

- [m027-heavens-white-out.md](m027-heavens-white-out.md): In the Heavens (m027) white-out: CopyRects skipped a source that was not the current target.
- [dash-attack-raikoh-invisible.md](dash-attack-raikoh-invisible.md): Raikoh invisible in dash attacks: the after-image target's depth was never cleared.
- [dash-attack-d3d11-frame-drops.md](dash-attack-d3d11-frame-drops.md): dash attacks dropping frames on D3D11: the depth copy became a depth-only shader blit.
- [m007-waterfall.md](m007-waterfall.md): Tower of Water (m007) waterfall: shards, flat white, and the tuned shader.
- [m009-m018-stretched-waterfalls.md](m009-m018-stretched-waterfalls.md): stretched falls in The Green Cave (m009) and Golem's Ravine (m018): the replay leaked texture stage states.
- [m001-path-grass-dirt-flip.md](m001-path-grass-dirt-flip.md): Forbidden Mansion (m001) path flipping between grass and dirt: the replay leaked blend states.
- [m009-green-cave-ceiling.md](m009-green-cave-ceiling.md): The Green Cave (m009) missing its ceiling: the replay leaked CULLMODE.
- [m004-crimson-king-mane.md](m004-crimson-king-mane.md): Crimson King's mane drawn in the fog colour: an unwritten oFog now means no fog.
- [title-ripple.md](title-ripple.md): title screen ripple drew nothing: pixel shader constants now come from the render state.
- [bumpenvmap-texture-mode-6.md](bumpenvmap-texture-mode-6.md): how BUMPENVMAP (texture mode 6) is drawn.
- [pushbuffer-replay-gaps.md](pushbuffer-replay-gaps.md): what the pushbuffer replay still does not handle.
- [playtest-stage-1-2026-11-01.md](playtest-stage-1-2026-11-01.md): stage 1 playtest on 2026-11-01.
- [playtest-steam-deck-2026-12-22.md](playtest-steam-deck-2026-12-22.md): Steam Deck playtest (#59 audio noise, #60 culling at 4:3, edge column, quit relaunch, pad scroll, pause audio): causes found, open.
- [nv2a-ack-thread-cpu.md](nv2a-ack-thread-cpu.md): the nv2a ack thread held a CPU core on `Sleep(0)`; now sleeps 1 ms.
- [draw-cost.md](draw-cost.md): draw cost (issue #2): the report, the bench, and the overall result.
- [draw-cost-pfb-flush-wait.md](draw-cost-pfb-flush-wait.md): the pushbuffer kick waited on the PFB flush bit; the hook writes PUT and returns.
- [draw-cost-sampler-state.md](draw-cost-sampler-state.md): sampler parameters written only when changed.
- [draw-cost-mesh-cache.md](draw-cost-mesh-cache.md): mesh cache for repeated model draws.
- [draw-cost-o2-lifted-code.md](draw-cost-o2-lifted-code.md): lifted game code built at `-O2`.
- [draw-cost-progget-last-program.md](draw-cost-progget-last-program.md): program lookup tries the last program first.
- [draw-cost-apu-register-calls.md](draw-cost-apu-register-calls.md): DirectSound APU register accesses call the register model directly.
- [render-thread.md](render-thread.md): the game thread records frames; a render thread draws them.
- [render-thread-readbacks.md](render-thread-readbacks.md): CopyRects and Lock waiting on the render thread for pixels.
