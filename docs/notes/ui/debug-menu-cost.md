# F1 debug menu drops frames on D3D11 (issue #41): the bar graphs as textures

Area: ui · Status: fixed · Issues: #41 · Stages: m000 · Updated: 2026-12-21

## Summary
The open F1 menu cost about 10 ms of the render thread per shown frame on D3D11 because its 240 graph bars were RmlUi elements. The bars are now one texture per graph, which brought m000 from 60 to 140 shown frames a second.

## Where
- Host: `src/ui.cpp` `ui_bars`, `graph`, `Renderer::LoadTexture` (`graph:<id>` sources).
- Document: `src/ui/debug.rml` (`.graph`, `#g-work`, `#g-draw`).

## Fix
Commit `5633f78` (Stop dash attacks and the F1 menu from dropping frames on D3D11):
```cpp
+// Bar graphs (ui_bars): pixels kept here, uploaded in ui_frame.
+enum { graph_w = 256, graph_h = 64 };
+struct Graph { Rml::String id; int w = 0; GLuint tex = 0; bool dirty = false; uint32_t px[graph_w * graph_h]; };
+static Graph graphs[2];
+
+// Texture sources "graph:<id>" are the bar graphs; anything else as RmlUi's GL3 renderer loads it.
+class Renderer : public RenderInterface_GL3 {
+    Rml::TextureHandle LoadTexture(Rml::Vector2i& dims, const Rml::String& source) override {
+        if (source.rfind("graph:", 0) != 0) return RenderInterface_GL3::LoadTexture(dims, source);
+        Graph* g = graph(source.substr(6), 0);
+        ...
+        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, g->w, graph_h, 0, GL_RGBA, GL_UNSIGNED_BYTE, g->px);
+        ...
+    }
+};
-    Rml::Element* el = byId(id);
+    Graph* g = graph(id, n);
+    g->dirty = true;
+    for (Graph& g : graphs)
+        if (g.tex && g.dirty) {
+            glBindTexture(GL_TEXTURE_2D, g.tex);
+            glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, g.w, graph_h, GL_RGBA, GL_UNSIGNED_BYTE, g.px);
```

## Details
- Cost (issue #41, "F1 drops frames"): the graphs were 240 `div`s whose heights changed every game frame. RmlUi re-laid them out and re-meshed them (about 250 meshes a shown frame), and each mesh is a new VAO and two new buffers; ANGLE's D3D11 backend charges about 15 us to make one and 17 us to draw it the first time. The open menu cost 10.3 ms of the render thread a shown frame on D3D11 (1.3 on gl), and m000 showed 60 frames a second instead of 143 (dev PC, 1440p, 144 Hz). As textures: 0.9 ms, 140 shown. Measured by timing `debug_menu.draw` and a counting subclass of the GL3 renderer.

## Tested
- Dev PC, 1440p, 144 Hz, D3D11 backend, m000: 60 shown frames a second before, 143 after (numbers from the Details above; the 0.9 ms and 140 shown figures are the texture version).

## Open
- Nothing recorded here.
