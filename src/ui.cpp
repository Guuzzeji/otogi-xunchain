// The game's menus in RmlUi: the pause menu and frame rate counter
// (context 0, src/settings_menu.zig) and the F1 debug menu (context 1,
// src/debug_menu.zig). SDL3's events in (RmlUi's SDL platform backend), its
// GL3 renderer in GL ES 3 mode out, into ANGLE's context over the window after
// the blit. Render thread only. The settings page's sizes follow the window's
// height, the debug menu's stay small: one context each, each with its dp ratio.
#include "RmlUi_Platform_SDL.h"
#include "RmlUi_Renderer_GL3.h"
#include "../setup/ui_common.h"
#include <GLES3/gl3.h>

// RmlUi's warnings and errors (bad markup or styles) to otogi.log.
class System : public SystemInterface_SDL {
public:
    using SystemInterface_SDL::SystemInterface_SDL;
    bool LogMessage(Rml::Log::Type type, const Rml::String& message) override {
        if (type <= Rml::Log::LT_WARNING) fprintf(stderr, "[UI] %s\n", message.c_str());
        return true;
    }
};

// Bar graphs (ui_bars): pixels kept here, uploaded in ui_frame.
enum { graph_w = 256, graph_h = 64 };
struct Graph { Rml::String id; int w = 0; GLuint tex = 0; bool dirty = false; uint32_t px[graph_w * graph_h]; };
static Graph graphs[2];

// The graph called `id`, taken with width w (1..graph_w) the first time; 0 only finds.
static Graph* graph(const Rml::String& id, int w) {
    for (Graph& g : graphs)
        if (g.id == id) return &g;
    for (Graph& g : graphs)
        if (g.id.empty() && w > 0 && w <= graph_w) {
            g.id = id, g.w = w;
            return &g;
        }
    return nullptr;
}

extern "C" unsigned char* ui_png(const char* path, int* w, int* h); // ui.zig: premultiplied RGBA; free()

// Texture sources "graph:<id>" are the bar graphs, *.png decoded in Zig (the
// controller picture); anything else as RmlUi's GL3 renderer loads it.
class Renderer : public RenderInterface_GL3 {
public:
    Rml::TextureHandle LoadTexture(Rml::Vector2i& dims, const Rml::String& source) override {
        if (source.size() > 4 && source.compare(source.size() - 4, 4, ".png") == 0) {
            unsigned char* px = ui_png(source.c_str(), &dims.x, &dims.y);
            if (!px) return {};
            Rml::TextureHandle t = GenerateTexture({px, (size_t)dims.x * dims.y * 4}, dims);
            free(px);
            return t;
        }
        if (source.rfind("graph:", 0) != 0) return RenderInterface_GL3::LoadTexture(dims, source);
        Graph* g = graph(source.substr(6), 0);
        if (!g) return {};
        glGenTextures(1, &g->tex);
        glBindTexture(GL_TEXTURE_2D, g->tex);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, g->w, graph_h, 0, GL_RGBA, GL_UNSIGNED_BYTE, g->px);
        g->dirty = false;
        dims = {g->w, graph_h};
        return (Rml::TextureHandle)g->tex;
    }
};

static SDL_Window* window;
static RenderInterface_GL3* renderer;
static Rml::Context* ctx[2];
static Rml::ElementDocument* doc[2];

static Rml::Element* byId(const char* id) {
    for (Rml::ElementDocument* d : doc)
        if (Rml::Element* el = d ? d->GetElementById(id) : nullptr) return el;
    return nullptr;
}

// ── on* attributes: onclick="close" calls ui_event("close", value) ─────────
// On the settings page a text field counts once Enter is pressed, not on
// every key (a half-typed resolution would switch the screen mode).
class Listener : public Rml::EventListener {
public:
    Rml::String cmd;
    Listener(const Rml::String& c) : cmd(c) {}
    void ProcessEvent(Rml::Event& e) override {
        Rml::Element* el = e.GetCurrentElement();
        if (el->GetOwnerDocument() == doc[0] && !e.GetParameter<bool>("linebreak", true)) return;
        Rml::String v = e.GetParameter<Rml::String>("value", "");
        if (v.empty()) v = el->GetAttribute<Rml::String>("value", "");
        ui_event(cmd.c_str(), v.c_str());
    }
    void OnDetach(Rml::Element*) override { delete this; }
};
class Listeners : public Rml::EventListenerInstancer {
public:
    Rml::EventListener* InstanceEventListener(const Rml::String& value, Rml::Element*) override { return new Listener(value); }
};
static Listeners listeners;

// The pause menu hides each settings row's help; the focused row's shows in #desc.
class FocusHelp : public Rml::EventListener {
public:
    void ProcessEvent(Rml::Event& e) override {
        Rml::Element* desc = byId("desc");
        if (!desc) return;
        Rml::Element* row = e.GetTargetElement()->Closest(".setting");
        Rml::Element* help = row ? row->QuerySelector(".help") : nullptr;
        desc->SetInnerRML(help ? help->GetInnerRML() : "");
    }
};
static FocusHelp focus_help;

extern "C" bool ui_init(SDL_Window* w) {
    window = w;
    renderer = new Renderer(); // compiles its shaders: the GL context must be current
    if (!*renderer) return false;
    Rml::SetSystemInterface(new System(w));
    Rml::SetFileInterface(&files);
    Rml::SetRenderInterface(renderer);
    if (!Rml::Initialise()) return false;
    Rml::Factory::RegisterEventListenerInstancer(&listeners);
    ctx[0] = Rml::CreateContext("settings", {1, 1});
    ctx[1] = Rml::CreateContext("debug", {1, 1});
    return ctx[0] && ctx[1];
}

extern "C" bool ui_load(int i, const char* path) {
    doc[i] = ctx[i]->LoadDocument(path);
    if (doc[i] && i == 0) doc[i]->AddEventListener(Rml::EventId::Focus, &focus_help, true);
    return doc[i] != nullptr;
}

// Shown or hidden. Hiding takes the focus off its controls, which ends text input.
extern "C" void ui_show(int i, bool on) {
    if (!doc[i] || doc[i]->IsVisible() == on) return;
    if (on) return doc[i]->Show();
    doc[i]->Focus();
    doc[i]->Hide();
}

// Nothing focused yet: the first move focuses the first control instead.
static bool focusFirst(int i) {
    Rml::Element* f = ctx[i]->GetFocusElement();
    if (f && f != doc[i] && f != ctx[i]->GetRootElement()) return false;
    ctx[i]->ProcessKeyDown(Rml::Input::KI_TAB, 0);
    return true;
}

// An SDL event for context i (src/debug_menu.zig picks which go where).
extern "C" void ui_input(int i, const SDL_Event* e) {
    if (e->type == SDL_EVENT_KEY_DOWN && (e->key.key == SDLK_UP || e->key.key == SDLK_DOWN || e->key.key == SDLK_LEFT || e->key.key == SDLK_RIGHT) && focusFirst(i)) return;
    SDL_Event copy = *e;
    RmlSDL::InputEventHandler(ctx[i], window, copy);
}

// A text field has the focus: keys are typing.
extern "C" bool ui_typing(int i) {
    Rml::Element* f = ctx[i] ? ctx[i]->GetFocusElement() : nullptr;
    return f && f->GetTagName() == "input";
}

// Focus off any control (Esc out of a text field).
extern "C" void ui_blur(int i) {
    if (doc[i]) doc[i]->Focus();
}

// ── Controller: bits up, down, left, right (d-pad or stick), A, B, LB, RB = 1, 2, 4,
// 8, 16, 32, 64, 128. Moves repeat while held; the first one focuses the first control.
// A clicks. Returns the buttons newly down (B, LB and RB are Zig's).
extern "C" int ui_pad(int i, int b) {
    static int held;
    static Uint64 next_repeat;
    int down = b & ~held;
    const int dirs = 15;
    Uint64 now = SDL_GetTicks();
    if (down & dirs) next_repeat = now + 400;
    else if ((b & dirs) && now >= next_repeat) down |= b & dirs, next_repeat = now + 120;
    held = b;
    if (!down || !doc[i]) return down;
    if ((down & dirs) && focusFirst(i)) return down;
    Rml::Context* c = ctx[i];
    Rml::Element* f = c->GetFocusElement();
    if (down & 1) c->ProcessKeyDown(Rml::Input::KI_UP, 0);
    if (down & 2) c->ProcessKeyDown(Rml::Input::KI_DOWN, 0);
    if (down & 4) c->ProcessKeyDown(Rml::Input::KI_LEFT, 0);
    if (down & 8) c->ProcessKeyDown(Rml::Input::KI_RIGHT, 0);
    if ((down & 16) && f) f->Click();
    return down;
}

// Focus the first control, with the focus ring (the page just opened: lay it
// out first, its controls were hidden, and fit its picture, which moves them).
extern "C" void ui_focus_first(int i) {
    if (!doc[i]) return;
    ctx[i]->Update();
    fitPictures(ctx[i]);
    ctx[i]->Update();
    doc[i]->Focus();
    focusFirst(i);
}

// Focus element `id`, with the focus ring (laid out first: it may have just been shown).
extern "C" void ui_focus(int i, const char* id) {
    if (!doc[i]) return;
    ctx[i]->Update();
    if (Rml::Element* el = doc[i]->GetElementById(id)) el->Focus(true);
}

// A bar graph `id`: n bars (at most graph_w), bar k is v[(at + k) % n] / max of
// its height, drawn into a texture its element shows (`decorator:
// image(graph:<id>)`; Renderer::LoadTexture). It used to be an element a bar:
// 240 re-laid out and re-meshed every frame, each mesh new GL buffers, which
// ANGLE's D3D11 backend makes and first draws at about 30 us apiece: 10 ms a
// frame with the debug menu open, half the shown frame rate.
extern "C" void ui_bars(const char* id, const float* v, int n, int at, float max) {
    Graph* g = graph(id, n);
    if (!g) return;
    for (int k = 0; k < g->w; k++) {
        int h = int(Rml::Math::Clamp(v[(at + k) % n] / max, 0.f, 1.f) * graph_h + 0.5f);
        for (int y = 0; y < graph_h; y++) g->px[y * g->w + k] = y >= graph_h - h ? 0xFF4BA8D4u : 0; // RGBA #d4a84b, row 0 the top
    }
    g->dirty = true;
}

// What is shown, for the test harness: a line per element that has an id or text of its own
// or takes the focus, its fields split by tabs: context, id, tag, classes, box (x y w h, px),
// what of the window it may show in (x y w h), px its content is wider than it, focusable,
// focus (1, or 2 with the ring), text.
static void dump(int i, Rml::Element* e, Rml::String& out) {
    if (!e->IsVisible()) return;
    Rml::String text;
    for (int k = 0; k < e->GetNumChildren(true); k++)
        if (auto t = rmlui_dynamic_cast<Rml::ElementText*>(e->GetChild(k))) text += t->GetText();
    if (e->GetTagName() == "input") text = e->GetAttribute<Rml::String>("value", "");
    for (char& c : text)
        if (c == '\t' || c == '\n' || c == '\r') c = ' ';
    text = Rml::StringUtilities::StripWhitespace(text);
    const bool stop = e->GetComputedValues().tab_index() == Rml::Style::TabIndex::Auto;
    if (!e->GetId().empty() || !text.empty() || stop) {
        const auto p = e->GetAbsoluteOffset(Rml::BoxArea::Border);
        const auto s = e->GetBox().GetSize(Rml::BoxArea::Border);
        const auto d = ctx[i]->GetDimensions();
        Rml::Rectanglei clip = Rml::Rectanglei::FromSize(d);
        Rml::Rectanglei r;
        if (Rml::ElementUtilities::GetClippingRegion(e, r)) clip = clip.IntersectIfValid(r);
        const int focus = ctx[i]->GetFocusElement() != e ? 0 : e->IsPseudoClassSet("focus-visible") ? 2 : 1;
        out += Rml::CreateString("%d\t%s\t%s\t%s\t%d %d %d %d\t%d %d %d %d\t%d\t%d\t%d\t%s\n", i, e->GetId().c_str(), e->GetTagName().c_str(),
            e->GetClassNames().c_str(), int(p.x), int(p.y), int(s.x), int(s.y), clip.Left(), clip.Top(), clip.Width(), clip.Height(),
            int(e->GetScrollWidth() - e->GetClientWidth()), stop, focus, text.c_str());
    }
    for (int k = 0; k < e->GetNumChildren(); k++) dump(i, e->GetChild(k), out);
}

extern "C" const char* ui_dump() {
    static Rml::String out;
    out.clear();
    for (int i = 0; i < 2; i++)
        if (doc[i] && doc[i]->IsVisible()) dump(i, doc[i], out);
    return out.c_str();
}

// One frame of the contexts whose document is shown, over the window (w x h
// pixels; frame buffer 0 bound). ratio: each context's size of a dp. `corner`
// (0 top right, 1 top left, 2 bottom right, 3 bottom left; -1 none): only the
// metrics overlay is shown, so context 0 is just that corner of the window,
// box_w x box_h dp: the renderer's layers (cleared, resolved and blended over
// the window each frame) stay that small.
extern "C" void ui_frame(int w, int h, float ratio0, float ratio1, int corner, float box_w, float box_h) {
    const float ratio[2] = {ratio0, ratio1};
    int vw = w, vh = h, x = 0, y = 0;
    if (corner >= 0) {
        vw = Rml::Math::Min(w, int(box_w * ratio0)), vh = Rml::Math::Min(h, int(box_h * ratio0));
        x = corner & 1 ? 0 : w - vw;
        y = corner & 2 ? 0 : h - vh; // GL's y grows upward
    }
    bool any = false;
    for (int i = 0; i < 2; i++) {
        if (!doc[i] || !doc[i]->IsVisible()) continue;
        if (ctx[i]->GetDimensions() != Rml::Vector2i(vw, vh)) ctx[i]->SetDimensions({vw, vh});
        if (ctx[i]->GetDensityIndependentPixelRatio() != ratio[i]) ctx[i]->SetDensityIndependentPixelRatio(ratio[i]);
        fitPictures(ctx[i]);
        ctx[i]->Update();
        any = true;
    }
    if (!any || w < 1 || h < 1) return;
    // The renderer puts back blend, depth, stencil, scissor and viewport; the
    // rest the game expects to find as it left it is put back here.
    GLint prog, vao, buf, active, tex, sampler, unpack;
    glGetIntegerv(GL_CURRENT_PROGRAM, &prog);
    glGetIntegerv(GL_VERTEX_ARRAY_BINDING, &vao);
    glGetIntegerv(GL_ARRAY_BUFFER_BINDING, &buf);
    glGetIntegerv(GL_ACTIVE_TEXTURE, &active);
    glActiveTexture(GL_TEXTURE0);
    glGetIntegerv(GL_TEXTURE_BINDING_2D, &tex);
    glGetIntegerv(GL_SAMPLER_BINDING, &sampler);
    glGetIntegerv(GL_UNPACK_ALIGNMENT, &unpack);
    glBindSampler(0, 0); // the game's would override the UI's filtering
    glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
    for (Graph& g : graphs)
        if (g.tex && g.dirty) {
            glBindTexture(GL_TEXTURE_2D, g.tex);
            glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, g.w, graph_h, GL_RGBA, GL_UNSIGNED_BYTE, g.px);
            g.dirty = false;
        }
    renderer->SetViewport(vw, vh, x, y);
    renderer->BeginFrame();
    for (int i = 1; i >= 0; i--) // the settings page over the debug menu
        if (doc[i] && doc[i]->IsVisible()) ctx[i]->Render();
    renderer->EndFrame();
    glUseProgram(prog);
    glBindVertexArray(vao);
    glBindBuffer(GL_ARRAY_BUFFER, buf);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, tex);
    glBindSampler(0, sampler);
    glActiveTexture(active);
    glPixelStorei(GL_UNPACK_ALIGNMENT, unpack);
}
