# Crimson King's mane drawn in the fog colour (Palace of Gold, m004)

Area: game-runtime · Status: fixed · Issues: #14
Stages: m004 (first seen in the opening cutscene) · Updated: 2026-12-21

## Summary
The Crimson King's red mane drew in the fog colour (dark navy) because its vertex program never writes oFog and the host started oFog at 0. An unwritten oFog now starts at 1, meaning no fog.

## Symptom
Crimson King's mane (issue #14, m004 Palace of Gold, first seen in the opening cutscene's "...in stone..." shot): the mane came out the fog colour (m004: FF081018, dark navy; black elsewhere).

## Where
- Guest: vertex program `D730B1B8` (guest `1E0A1F1`), the strand hair; texture `media\Hair2.dds` (red; the player's hair is `Hair.dds`, black); the mane is part of `chr\c020.dat` (program 2A115F15 for the rest of the model).
- Host: `src/gl_hle.zig` `genVs`: oFog starts at 1 (no fog) instead of 0.

## Cause
The program never writes oFog. The host started oFog at 0, which with FOGTABLEMODE NONE is fully fogged.

## Fix
Commit `c8ff907` (Draw the Crimson King's mane in red; an unwritten oFog means no fog):
```glsl
         // oFog.x is a distance for table fog and the factor itself with FOGTABLEMODE
-        // NONE (Otogi writes 1 - z/far). A NaN factor reads as no fog, as on the NV2A.
+        // NONE (Otogi writes 1 - z/far). A NaN factor reads as no fog, as on the NV2A, and so
+        // does a program that never writes oFog (the strand hair, D730B1B8: at 0 the Crimson
+        // King's mane drew in the fog colour).
...
-            \\  vec4 oD0 = vec4(0.0, 0.0, 0.0, 1.0), oD1 = oD0, oFog = vec4(0.0);
+            \\  vec4 oD0 = vec4(0.0, 0.0, 0.0, 1.0), oD1 = oD0, oFog = vec4(1.0);
```

## Tested
Checked on d3d11, gl and vulkan.

## Details
- Crimson King's mane (issue #14, m004 Palace of Gold, first seen in the opening cutscene's "...in stone..." shot): the mane is not part of his model (`chr\c020.dat`: body, a red tuft, a club, all program 2A115F15) but Otogi's strand hair: vertex program D730B1B8 (guest 1E0A1F1), one FLOAT2 input, strands built from constants, texture `media\Hair2.dds` (red; the player's hair is `Hair.dds`, black), 90 draws, fog on. Its pixel shader is just the texture with the vertex alpha, and the program never writes oFog. The host started oFog at 0, which with FOGTABLEMODE NONE is fully fogged: the mane came out the fog colour (m004: FF081018, dark navy; black elsewhere). An unwritten oFog now starts at 1 (no fog), as the Xbox's red mane shows. 9 of the 235 programs never write oFog; stages 1 and 5 look the same otherwise (the player's black hair is the same program). Checked on d3d11, gl and vulkan. Not a recorded-pushbuffer or leaked-state problem (cf. stages 2 and 10).

## Open
None recorded.
