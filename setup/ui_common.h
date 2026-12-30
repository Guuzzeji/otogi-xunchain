// What both RmlUi hosts share: the launcher's (setup/window.cpp, Win32 + D3D11)
// and the game's menus (src/ui.cpp, SDL3 + GL ES 3). Zig owns the state: it
// sets markup by element id (ui_set, ui_attr, ...) and serves the documents,
// stylesheets and fonts from the exe (ui_file). The host defines byId first.
#include <RmlUi/Core.h>
#include <stdio.h>
#include <string.h>
#include <unordered_map>

extern "C" void ui_event(const char* cmd, const char* value);           // Zig: an on* attribute's command
extern "C" const unsigned char* ui_file(const char* path, size_t* len); // Zig: a file inside the exe

static Rml::Element* byId(const char* id);

// ── Files: embedded first, else the disk (Windows fonts) ──────────────────
struct MemFile {
    const unsigned char* p;
    size_t n, at;
    FILE* f;
};
class Files : public Rml::FileInterface {
public:
    Rml::FileHandle Open(const Rml::String& path) override {
        size_t n = 0;
        const char* name = path.c_str();
        while (*name == '/') name++;
        if (const unsigned char* p = ui_file(name, &n)) return (Rml::FileHandle) new MemFile{p, n, 0, nullptr};
        FILE* f = fopen(path.c_str(), "rb");
        return f ? (Rml::FileHandle) new MemFile{nullptr, 0, 0, f} : 0;
    }
    void Close(Rml::FileHandle h) override {
        MemFile* m = (MemFile*)h;
        if (m->f) fclose(m->f);
        delete m;
    }
    size_t Read(void* buf, size_t size, Rml::FileHandle h) override {
        MemFile* m = (MemFile*)h;
        if (m->f) return fread(buf, 1, size, m->f);
        size = Rml::Math::Min(size, m->n - m->at);
        memcpy(buf, m->p + m->at, size);
        m->at += size;
        return size;
    }
    bool Seek(Rml::FileHandle h, long off, int origin) override {
        MemFile* m = (MemFile*)h;
        if (m->f) return fseek(m->f, off, origin) == 0;
        long base = origin == SEEK_SET ? 0 : origin == SEEK_CUR ? (long)m->at : (long)m->n;
        if (base + off < 0 || base + off > (long)m->n) return false;
        m->at = base + off;
        return true;
    }
    size_t Tell(Rml::FileHandle h) override {
        MemFile* m = (MemFile*)h;
        return m->f ? ftell(m->f) : m->at;
    }
};
static Files files;

// A font from the exe (ui_file) or from disk.
extern "C" bool ui_font(const char* path, bool fallback) { return Rml::LoadFontFace(path, fallback); }
// A font under another family name: on Linux the system's sans and mono stand
// in for the theme's Segoe UI and Consolas.
extern "C" bool ui_font_as(const char* path, const char* family, bool bold) {
    return Rml::LoadFontFace(path, family, Rml::Style::FontStyle::Normal, bold ? Rml::Style::FontWeight::Bold : Rml::Style::FontWeight::Normal);
}

// ── Zig sets the page by element id. Unchanged values cost nothing. ─────────
static std::unordered_map<Rml::String, std::pair<Rml::Element*, Rml::String>> last;

// Inner markup. Elements with class "follow" (a log) stay scrolled to the end
// while they are at it.
extern "C" void ui_set(const char* id, const char* rml) {
    Rml::Element* el = byId(id);
    if (!el) return;
    auto it = last.find(id);
    // The element too: markup set on a parent makes new ones, which start empty.
    if (it != last.end() && it->second.first == el && it->second.second == rml) return;
    last[id] = {el, rml};
    const bool follow = el->IsClassSet("follow") && el->GetScrollTop() + el->GetClientHeight() >= el->GetScrollHeight() - 4;
    el->SetInnerRML(rml);
    if (follow) {
        el->GetOwnerDocument()->UpdateDocument();
        el->SetScrollTop(el->GetScrollHeight());
    }
}

extern "C" void ui_attr(const char* id, const char* name, const char* value) {
    Rml::Element* el = byId(id);
    if (!el) return;
    if (!value) return el->RemoveAttribute(name);
    if (!el->HasAttribute(name) || el->GetAttribute<Rml::String>(name, "") != value) el->SetAttribute(name, Rml::String(value));
}

// Pictures that scale (class "fit"; data-w, data-h: their size in em, an em
// being 10dp at 1x). Every length inside them is in em, so their font size
// scales the whole picture and it stays laid out (clicks, scrolling to the
// focus). Each frame, before Update: the size that fits the parent's width
// and the height of the page they scroll in, 0.75x to 1.5x; the width wins.
// data-fill: the picture's full height in em; it gets the page's height up to
// that (the Keyboard tab: the list under the keyboard scrolls, not the page).
// And the hovered or focused element's data-light lights (class "lit") the
// elements whose data-c is the same (the Keyboard tab's keys).
static void fitPictures(Rml::Context* ctx) {
    Rml::String light;
    for (Rml::Element* e : {ctx->GetHoverElement(), ctx->GetFocusElement()})
        for (; e && light.empty(); e = e->GetParentNode()) light = e->GetAttribute<Rml::String>("data-light", "");
    const float dp = ctx->GetDensityIndependentPixelRatio();
    for (int d = 0; d < ctx->GetNumDocuments(); d++) {
        Rml::ElementList els;
        ctx->GetDocument(d)->GetElementsByClassName(els, "fit");
        for (Rml::Element* el : els) {
            Rml::Element* parent = el->GetParentNode();
            if (!parent || parent->GetClientWidth() <= 0) continue; // on a hidden page
            float page = float(ctx->GetDimensions().y);
            for (Rml::Element* p = parent; p; p = p->GetParentNode()) {
                const auto o = p->GetComputedValues().overflow_y();
                if (o == Rml::Style::Overflow::Auto || o == Rml::Style::Overflow::Scroll) { page = p->GetClientHeight(); break; }
            }
            const float w = el->GetAttribute<float>("data-w", 80) * 10 * dp, h = el->GetAttribute<float>("data-h", 40) * 10 * dp;
            const float s = Rml::Math::Min(parent->GetClientWidth() / w, Rml::Math::Clamp(page / h, 0.75f, 1.5f));
            const float px = Rml::Math::Round(10 * dp * s * 4) / 4;
            if (el->GetComputedValues().font_size() != px) el->SetProperty(Rml::PropertyId::FontSize, Rml::Property(px, Rml::Unit::PX));
            if (el->HasAttribute("data-fill")) {
                const float fill = Rml::Math::Round(Rml::Math::Min(page - 2.6f * px, el->GetAttribute<float>("data-fill", 0) * px));
                if (el->GetComputedValues().height().value != fill) el->SetProperty(Rml::PropertyId::Height, Rml::Property(fill, Rml::Unit::PX));
            }
        }
        Rml::ElementList lit;
        ctx->GetDocument(d)->QuerySelectorAll(lit, "[data-c]");
        for (Rml::Element* e : lit) {
            const bool on = !light.empty() && e->GetAttribute<Rml::String>("data-c", "") == light;
            if (e->IsClassSet("lit") != on) e->SetClass("lit", on);
        }
    }
}

extern "C" void ui_class(const char* id, const char* cls, bool on) {
    if (Rml::Element* el = byId(id))
        if (el->IsClassSet(cls) != on) el->SetClass(cls, on);
}

// ── Focus for a pad: into a page, back to a list ─────────────────────────
// The first control in `el`, not a text field (that would start typing).
static Rml::Element* firstTabbable(Rml::Element* el) {
    if (el->GetComputedValues().display() == Rml::Style::Display::None) return nullptr;
    if (el->GetComputedValues().tab_index() == Rml::Style::TabIndex::Auto && !el->IsPseudoClassSet("disabled") && el->GetTagName() != "input") return el;
    for (int i = 0; i < el->GetNumChildren(); i++)
        if (Rml::Element* t = firstTabbable(el->GetChild(i))) return t;
    return nullptr;
}

// Focus the first control in element `id` (or it, if it is one), with the
// focus ring; laid out first, as it may have just been shown. Unless `force`,
// only if the focus is the pad's or the keyboard's: a mouse click leaves it.
extern "C" void ui_focus_in(const char* id, bool force) {
    Rml::Element* el = byId(id);
    if (!el) return;
    Rml::Context* c = el->GetContext();
    Rml::Element* f = c->GetFocusElement();
    if (!force && !(f && f->IsPseudoClassSet("focus-visible"))) return;
    c->Update();
    if (Rml::Element* t = firstTabbable(el)) t->Focus(true);
}

// The focus is element `id` or inside it.
extern "C" bool ui_focus_within(const char* id) {
    Rml::Element* el = byId(id);
    if (!el) return false;
    for (Rml::Element* f = el->GetContext()->GetFocusElement(); f; f = f->GetParentNode())
        if (f == el) return true;
    return false;
}

// ── Scrolling for a pad: the right stick ─────────────────────────────────
// The closest element around the focus that scrolls up and down and has room
// that way (dir < 0: up, > 0: down, 0: either): a log, then at its end the page.
static Rml::Element* scrollable(Rml::Context* c, float dir) {
    for (Rml::Element* e = c->GetFocusElement(); e; e = e->GetParentNode()) {
        const auto o = e->GetComputedValues().overflow_y();
        if (o != Rml::Style::Overflow::Auto && o != Rml::Style::Overflow::Scroll) continue;
        const float top = e->GetScrollTop(), room = e->GetScrollHeight() - e->GetClientHeight() - top;
        if ((dir <= 0 && top >= 1) || (dir >= 0 && room >= 1)) return e; // whole pixels: SetScrollTop rounds
    }
    return nullptr;
}

// Each frame, the stick's up/down (-1 to 1, down positive): scrolls that
// element, faster the further the stick is pushed, at most 1500 dp a second.
static void padScroll(Rml::Context* c, float stick) {
    static double last;
    static float carry; // the part of a pixel not scrolled yet
    const double now = Rml::GetSystemInterface()->GetElapsedTime();
    const float dt = Rml::Math::Min(float(now - last), 0.1f), dead = 0.25f, push = Rml::Math::Absolute(stick); // 0.1: no jump after a pause
    last = now;
    Rml::Element* e = push > dead ? scrollable(c, stick) : nullptr;
    if (!e) return (void)(carry = 0);
    carry += (stick < 0 ? -1 : 1) * (push - dead) / (1 - dead) * 1500 * c->GetDensityIndependentPixelRatio() * dt;
    const float whole = Rml::Math::Round(carry);
    carry -= whole;
    if (whole != 0) e->SetScrollTop(e->GetScrollTop() + whole);
}

// The right stick would scroll something now (the launcher's hint bar).
extern "C" bool ui_can_scroll() { return scrollable(Rml::GetContext(0), 0) != nullptr; }

// A form control's value, unless the player is typing in it.
extern "C" void ui_value(const char* id, const char* value) {
    Rml::Element* el = byId(id);
    if (!el || el == el->GetContext()->GetFocusElement()) return;
    auto* fc = rmlui_dynamic_cast<Rml::ElementFormControl*>(el);
    if (fc && fc->GetValue() != value) fc->SetValue(value);
}
