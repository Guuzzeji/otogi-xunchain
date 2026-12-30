// Win32 window + D3D11 for the launcher, drawn by RmlUi (its Win32 platform
// and DX11 renderer, Backends/). Zig owns the state: it sets markup by element
// id (ui_set, ui_attr, ...; ui_common.h) and gets every on* attribute's value
// as a command (ui_event). The documents, stylesheets, art and fonts live in
// the exe (ui_file, setup/main.zig).
#include "RmlUi_Include_Windows.h"
#include "RmlUi_Platform_Win32.h"
#include "RmlUi_Renderer_DX11.h"
#include "ui_common.h"
#include <commdlg.h>
#include <dwmapi.h>
#include <shellapi.h>
#include <shobjidl.h>
#include <wincodec.h>
#include <xinput.h>
#include <stdlib.h>

static HWND hwnd;
static ID3D11Device* dev;
static ID3D11DeviceContext* ctx;
static IDXGISwapChain* chain;
static ID3D11RenderTargetView* rtv;
static bool resized = true;
static int win_w, win_h;
static char gpu_name[128];
static Rml::Context* context;
static Rml::ElementDocument* doc;
class System;
static System* sys;
static TextInputMethodEditor_Win32* ime;

static float dpRatio() { return GetDpiForWindow(hwnd) / 96.0f; }

// OTOGI_UI_LOG=<file>: RmlUi's warnings and errors there (bad markup or styles).
class System : public SystemInterface_Win32 {
public:
    FILE* log = nullptr;
    bool LogMessage(Rml::Log::Type type, const Rml::String& message) override {
        if (log && type <= Rml::Log::LT_WARNING) fprintf(log, "%s\n", message.c_str()), fflush(log);
        return true;
    }
};

// ── Images: JPG/PNG through WIC, the codecs Windows ships ──────────────────
static bool decodeImage(const void* data, size_t len, Rml::Vector<Rml::byte>& px, UINT& w, UINT& h) {
    CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    IWICImagingFactory* wic;
    if (CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&wic)) != S_OK) return false;
    bool ok = false;
    IWICStream* stream;
    IWICBitmapDecoder* dec;
    IWICBitmapFrameDecode* frame;
    IWICFormatConverter* conv;
    if (wic->CreateStream(&stream) == S_OK) {
        if (stream->InitializeFromMemory((BYTE*)data, (DWORD)len) == S_OK && wic->CreateDecoderFromStream(stream, nullptr, WICDecodeMetadataCacheOnDemand, &dec) == S_OK) {
            if (dec->GetFrame(0, &frame) == S_OK) {
                if (wic->CreateFormatConverter(&conv) == S_OK) {
                    frame->GetSize(&w, &h);
                    // RmlUi wants premultiplied alpha.
                    if (conv->Initialize(frame, GUID_WICPixelFormat32bppPRGBA, WICBitmapDitherTypeNone, nullptr, 0, WICBitmapPaletteTypeCustom) == S_OK) {
                        px.resize(w * h * 4);
                        ok = conv->CopyPixels(nullptr, w * 4, (UINT)px.size(), px.data()) == S_OK;
                    }
                    conv->Release();
                }
                frame->Release();
            }
            dec->Release();
        }
        stream->Release();
    }
    wic->Release();
    return ok;
}

class Renderer : public RenderInterface_DX11 {
public:
    Renderer(ID3D11Device* d) : RenderInterface_DX11(d) {}
    Rml::TextureHandle LoadTexture(Rml::Vector2i& dims, const Rml::String& source) override {
        Rml::FileHandle f = files.Open(source);
        if (!f) return 0;
        files.Seek(f, 0, SEEK_END);
        Rml::Vector<Rml::byte> bytes(files.Tell(f));
        files.Seek(f, 0, SEEK_SET);
        files.Read(bytes.data(), bytes.size(), f);
        files.Close(f);
        Rml::Vector<Rml::byte> px;
        UINT w, h;
        if (!decodeImage(bytes.data(), bytes.size(), px, w, h)) return 0;
        dims = {(int)w, (int)h};
        return GenerateTexture(px, dims);
    }
};
static Renderer* renderer;

// ── on* attributes: onclick="play" calls ui_event("play", value) ──────────
// "win:min", "win:max" and "win:close" are the title bar's own.
class Listener : public Rml::EventListener {
public:
    Rml::String cmd;
    Listener(const Rml::String& c) : cmd(c) {}
    void ProcessEvent(Rml::Event& e) override {
        if (cmd == "win:min") return (void)ShowWindow(hwnd, SW_MINIMIZE);
        if (cmd == "win:max") return (void)ShowWindow(hwnd, IsZoomed(hwnd) ? SW_RESTORE : SW_MAXIMIZE);
        if (cmd == "win:close") return (void)PostMessageW(hwnd, WM_CLOSE, 0, 0);
        Rml::Element* el = e.GetCurrentElement();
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

// ── Frameless window: the page draws its own title bar (#titlebar) ─────────
static LRESULT hitTest(POINT p) {
    RECT r;
    GetWindowRect(hwnd, &r);
    const int edge = (int)(6 * dpRatio());
    if (!IsZoomed(hwnd)) {
        bool l = p.x < r.left + edge, rt = p.x >= r.right - edge, t = p.y < r.top + edge, b = p.y >= r.bottom - edge;
        if (t && l) return HTTOPLEFT;
        if (t && rt) return HTTOPRIGHT;
        if (b && l) return HTBOTTOMLEFT;
        if (b && rt) return HTBOTTOMRIGHT;
        if (l) return HTLEFT;
        if (rt) return HTRIGHT;
        if (t) return HTTOP;
        if (b) return HTBOTTOM;
    }
    // In #titlebar but not on anything clickable: drag the window.
    ScreenToClient(hwnd, &p);
    for (Rml::Element* el = context ? context->GetElementAtPoint({(float)p.x, (float)p.y}) : nullptr; el; el = el->GetParentNode()) {
        if (el->HasAttribute("onclick")) return HTCLIENT;
        if (el->GetId() == "titlebar") return HTCAPTION;
    }
    return HTCLIENT;
}

static void createTarget() {
    ID3D11Texture2D* bb;
    chain->GetBuffer(0, IID_PPV_ARGS(&bb));
    dev->CreateRenderTargetView(bb, nullptr, &rtv);
    bb->Release();
}

static LRESULT WINAPI wndProc(HWND h, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
    case WM_NCCALCSIZE:
        if (wp && IsZoomed(h)) { // a maximized window hangs its frame off the screen
            RECT* rc = &((NCCALCSIZE_PARAMS*)lp)->rgrc[0];
            UINT dpi = GetDpiForWindow(h);
            int f = GetSystemMetricsForDpi(SM_CXFRAME, dpi) + GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
            rc->left += f, rc->right -= f, rc->top += f, rc->bottom -= f;
        }
        if (wp) return 0; // no caption, no border: the client is the whole window
        break;
    case WM_NCHITTEST:
        return hitTest({(short)LOWORD(lp), (short)HIWORD(lp)});
    case WM_SIZE:
        if (wp != SIZE_MINIMIZED) win_w = LOWORD(lp), win_h = HIWORD(lp), resized = true;
        return 0;
    case WM_DPICHANGED: {
        RECT* r = (RECT*)lp;
        SetWindowPos(h, nullptr, r->left, r->top, r->right - r->left, r->bottom - r->top, SWP_NOZORDER | SWP_NOACTIVATE);
        if (context) context->SetDensityIndependentPixelRatio(dpRatio());
        return 0;
    }
    case WM_GETMINMAXINFO:
        ((MINMAXINFO*)lp)->ptMinTrackSize = {(LONG)(880 * dpRatio()), (LONG)(600 * dpRatio())};
        return 0;
    case WM_CLOSE:
        PostQuitMessage(0);
        return 0;
    case WM_KEYDOWN: // Enter or Space on a focused button clicks it; Esc is back (out of a text field first)
        if (!(lp & (1 << 30))) { // a row in Settings waiting for a key (Zig: logic.caught), by Windows key code, sides told apart
            UINT vk = (UINT)wp;
            if (vk == VK_SHIFT) vk = GetKeyState(VK_RSHIFT) & 0x8000 ? VK_RSHIFT : VK_LSHIFT;
            if (vk == VK_CONTROL) vk = (lp & (1 << 24)) ? VK_RCONTROL : VK_LCONTROL;
            char n[8];
            snprintf(n, sizeof n, "%u", vk);
            ui_event("key-vk", n);
        }
        if (context) {
            Rml::Element* f = context->GetFocusElement();
            const bool typing = f && f->GetTagName() == "input";
            if ((wp == VK_RETURN || wp == VK_SPACE) && f && f->HasAttribute("onclick") && !typing) {
                f->Click();
                return 0;
            }
            if (wp == VK_ESCAPE) {
                if (typing) doc->Focus();
                else ui_event("back", "");
                return 0;
            }
            if (wp >= VK_LEFT && wp <= VK_DOWN && (!f || f == doc || f == context->GetRootElement())) { // the first move: focus the first control
                context->ProcessKeyDown(Rml::Input::KI_TAB, 0);
                return 0;
            }
        }
        break;
    }
    if (context && !RmlWin32::WindowProcedure(context, *ime, h, msg, wp, lp)) return 0;
    return DefWindowProcW(h, msg, wp, lp);
}

extern "C" bool ui_init(const wchar_t* title, int w, int h) {
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    // Icon 1 is setup/assets/otogi-xunchain.ico (setup/launcher.rc).
    WNDCLASSEXW wc = {sizeof(wc), CS_HREDRAW | CS_VREDRAW, wndProc, 0, 0, GetModuleHandleW(nullptr), LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(1)), LoadCursor(nullptr, IDC_ARROW), nullptr, nullptr, L"OtogiLauncher", nullptr};
    RegisterClassExW(&wc);
    float scale = GetDpiForSystem() / 96.0f;
    RECT work;
    SystemParametersInfoW(SPI_GETWORKAREA, 0, &work, 0);
    w = Rml::Math::Min((int)(w * scale), (int)(work.right - work.left));
    h = Rml::Math::Min((int)(h * scale), (int)(work.bottom - work.top));
    hwnd = CreateWindowExW(0, wc.lpszClassName, title, WS_OVERLAPPEDWINDOW, work.left + (work.right - work.left - w) / 2, work.top + (work.bottom - work.top - h) / 2, w, h, nullptr, nullptr, wc.hInstance, nullptr);
    const MARGINS shadow = {0, 0, 1, 0}; // keeps DWM's shadow and rounded corners
    DwmExtendFrameIntoClientArea(hwnd, &shadow);
    SetWindowPos(hwnd, nullptr, 0, 0, 0, 0, SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER);

    DXGI_SWAP_CHAIN_DESC sd = {};
    sd.BufferCount = 2;
    sd.BufferDesc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    sd.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
    sd.OutputWindow = hwnd;
    sd.SampleDesc.Count = 1;
    sd.Windowed = TRUE;
    sd.SwapEffect = DXGI_SWAP_EFFECT_DISCARD;
    const D3D_FEATURE_LEVEL levels[2] = {D3D_FEATURE_LEVEL_11_0, D3D_FEATURE_LEVEL_10_0};
    D3D_FEATURE_LEVEL got;
    HRESULT r = D3D11CreateDeviceAndSwapChain(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, 0, levels, 2, D3D11_SDK_VERSION, &sd, &chain, &dev, &got, &ctx);
    if (r != S_OK) // no usable GPU (a bare VM): software
        r = D3D11CreateDeviceAndSwapChain(nullptr, D3D_DRIVER_TYPE_WARP, nullptr, 0, levels, 2, D3D11_SDK_VERSION, &sd, &chain, &dev, &got, &ctx);
    if (r != S_OK) return false;
    IDXGIDevice* dxgi;
    IDXGIAdapter* adapter;
    DXGI_ADAPTER_DESC desc;
    if (dev->QueryInterface(IID_PPV_ARGS(&dxgi)) == S_OK) {
        if (dxgi->GetAdapter(&adapter) == S_OK) {
            if (adapter->GetDesc(&desc) == S_OK) WideCharToMultiByte(CP_UTF8, 0, desc.Description, -1, gpu_name, sizeof gpu_name, nullptr, nullptr);
            adapter->Release();
        }
        dxgi->Release();
    }
    createTarget();

    sys = new System();
    if (const char* p = getenv("OTOGI_UI_LOG")) sys->log = fopen(p, "w");
    sys->SetWindow(hwnd);
    ime = new TextInputMethodEditor_Win32();
    renderer = new Renderer(dev);
    Rml::SetSystemInterface(sys);
    Rml::SetFileInterface(&files);
    Rml::SetRenderInterface(renderer);
    Rml::SetTextInputHandler(ime);
    Rml::Initialise();
    Rml::Factory::RegisterEventListenerInstancer(&listeners);
    RECT cr;
    GetClientRect(hwnd, &cr);
    win_w = cr.right, win_h = cr.bottom;
    context = Rml::CreateContext("main", {win_w, win_h});
    if (!context) return false;
    context->SetDensityIndependentPixelRatio(dpRatio());
    ShowWindow(hwnd, SW_SHOWDEFAULT);
    return true;
}

extern "C" bool ui_load(const char* path) {
    doc = context->LoadDocument(path);
    if (!doc) return false;
    // The console layout (no title bar): SteamOS's Game Mode, on Linux; here
    // only for a test, OTOGI_CONSOLE=1.
    const char* c = getenv("OTOGI_CONSOLE");
    doc->SetClass("console", c && *c == '1');
    doc->Show();
    return true;
}

// A pad is plugged in: the page shows its buttons.
extern "C" bool win_pad() {
    XINPUT_STATE s;
    return XInputGetState(0, &s) == ERROR_SUCCESS;
}

// ── Controller: d-pad/stick move focus, A clicks, B is "back", LB/RB switch pages
static void pad() {
    static WORD held;
    static bool wait = true; // at the start and after another window was active: until every button is up
    static ULONGLONG next_repeat;
    XINPUT_STATE s;
    if (XInputGetState(0, &s) != ERROR_SUCCESS) return;
    WORD b = s.Gamepad.wButtons;
    const SHORT dead = 16000;
    if (s.Gamepad.sThumbLY > dead) b |= XINPUT_GAMEPAD_DPAD_UP;
    if (s.Gamepad.sThumbLY < -dead) b |= XINPUT_GAMEPAD_DPAD_DOWN;
    if (s.Gamepad.sThumbLX < -dead) b |= XINPUT_GAMEPAD_DPAD_LEFT;
    if (s.Gamepad.sThumbLX > dead) b |= XINPUT_GAMEPAD_DPAD_RIGHT;
    // Only while the launcher is the active window: not while playing the game.
    if (GetForegroundWindow() != hwnd) return (void)(wait = true);
    // A button still down from before (the A that quit the game) is not a press here.
    if (wait && b) return;
    wait = false;
    // A pad row in Settings catches the next button (Zig: logic.pad_slots' order). Sent
    // before the clicks below, which Zig ignores for a button it just took.
    {
        static int slots_prev;
        const WORD order[16] = {XINPUT_GAMEPAD_A,         XINPUT_GAMEPAD_B,          XINPUT_GAMEPAD_X,         XINPUT_GAMEPAD_Y,         XINPUT_GAMEPAD_LEFT_SHOULDER, XINPUT_GAMEPAD_RIGHT_SHOULDER, 0, 0,
                                XINPUT_GAMEPAD_DPAD_UP, XINPUT_GAMEPAD_DPAD_DOWN,  XINPUT_GAMEPAD_DPAD_LEFT, XINPUT_GAMEPAD_DPAD_RIGHT, XINPUT_GAMEPAD_START,         XINPUT_GAMEPAD_BACK,           XINPUT_GAMEPAD_LEFT_THUMB, XINPUT_GAMEPAD_RIGHT_THUMB};
        int slots = 0;
        for (int i = 0; i < 16; i++) slots |= (order[i] && (s.Gamepad.wButtons & order[i]) ? 1 : 0) << i;
        if (s.Gamepad.bLeftTrigger > 64) slots |= 1 << 6;
        if (s.Gamepad.bRightTrigger > 64) slots |= 1 << 7;
        const int fresh = slots & ~slots_prev;
        slots_prev = slots;
        if (fresh) {
            char n[4];
            snprintf(n, sizeof n, "%d", (int)__builtin_ctz(fresh));
            ui_event("pad-slot", n);
        }
    }
    WORD down = b & ~held;
    const WORD dirs = XINPUT_GAMEPAD_DPAD_UP | XINPUT_GAMEPAD_DPAD_DOWN | XINPUT_GAMEPAD_DPAD_LEFT | XINPUT_GAMEPAD_DPAD_RIGHT;
    ULONGLONG now = GetTickCount64();
    if (down & dirs) next_repeat = now + 400;
    else if ((b & dirs) && now >= next_repeat) down |= b & dirs, next_repeat = now + 120;
    held = b;
    padScroll(context, s.Gamepad.sThumbRY / -32768.f); // the right stick scrolls the log or page around the focus (XInput: up is positive)
    if (!down) return;
    Rml::Element* f = context->GetFocusElement();
    if ((down & dirs) && (!f || f == doc || f == context->GetRootElement())) {
        context->ProcessKeyDown(Rml::Input::KI_TAB, 0); // first press: focus the first control
        return;
    }
    if (down & XINPUT_GAMEPAD_DPAD_UP) context->ProcessKeyDown(Rml::Input::KI_UP, 0);
    if (down & XINPUT_GAMEPAD_DPAD_DOWN) context->ProcessKeyDown(Rml::Input::KI_DOWN, 0);
    if (down & XINPUT_GAMEPAD_DPAD_LEFT) context->ProcessKeyDown(Rml::Input::KI_LEFT, 0);
    if (down & XINPUT_GAMEPAD_DPAD_RIGHT) context->ProcessKeyDown(Rml::Input::KI_RIGHT, 0);
    if ((down & XINPUT_GAMEPAD_A) && f) f->Click();
    if (down & XINPUT_GAMEPAD_B) ui_event("back", "");
    if (down & XINPUT_GAMEPAD_LEFT_SHOULDER) ui_event("page-step", "-1");
    if (down & XINPUT_GAMEPAD_RIGHT_SHOULDER) ui_event("page-step", "1");
}

// One frame: messages, controller, layout, draw. False once the window closes.
extern "C" bool ui_frame() {
    MSG msg;
    while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
        if (msg.message == WM_QUIT) return false;
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
    pad(); // every frame: it has to see the window lose the foreground
    if (resized && win_w > 0 && win_h > 0) {
        resized = false;
        rtv->Release();
        chain->ResizeBuffers(0, win_w, win_h, DXGI_FORMAT_UNKNOWN, 0);
        createTarget();
        renderer->SetViewport(win_w, win_h);
        context->SetDimensions({win_w, win_h});
    }
    fitPictures(context);
    context->Update();
    renderer->Clear(rtv);
    renderer->BeginFrame();
    context->Render();
    renderer->EndFrame(rtv);
    chain->Present(1, 0);
    if (IsIconic(hwnd)) Sleep(50);
    return true;
}

static Rml::Element* byId(const char* id) { return doc ? doc->GetElementById(id) : nullptr; }

extern "C" void ui_clipboard(const char* text) { sys->SetClipboardText(text); }

extern "C" const char* win_gpu_name() { return gpu_name; }

// File > Open dialog for a disc image, or the default.xbe of a folder of the
// disc's files; buf gets the UTF-8 path.
extern "C" bool win_pick_iso(char* buf, int len) {
    wchar_t path[MAX_PATH] = L"";
    OPENFILENAMEW ofn = {sizeof(ofn)};
    ofn.hwndOwner = hwnd;
    ofn.lpstrFilter = L"Xbox disc image or default.xbe\0*.iso;default.xbe\0All files\0*.*\0";
    ofn.lpstrFile = path;
    ofn.nMaxFile = MAX_PATH;
    ofn.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST;
    if (!GetOpenFileNameW(&ofn)) return false;
    return WideCharToMultiByte(CP_UTF8, 0, path, -1, buf, len, nullptr, nullptr) > 0;
}

// Open a file or folder the way Explorer would (Play, Open folder, Open log).
extern "C" void win_open(const char* path) {
    wchar_t w[MAX_PATH];
    if (MultiByteToWideChar(CP_UTF8, 0, path, -1, w, MAX_PATH) == 0) return;
    ShellExecuteW(hwnd, L"open", w, nullptr, nullptr, SW_SHOWNORMAL);
}

// Folder picker; buf gets the UTF-8 path.
extern "C" bool win_pick_folder(char* buf, int len) {
    bool ok = false;
    CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    IFileOpenDialog* dlg;
    if (CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dlg)) == S_OK) {
        DWORD opts;
        dlg->GetOptions(&opts);
        dlg->SetOptions(opts | FOS_PICKFOLDERS);
        IShellItem* item;
        wchar_t* path;
        if (dlg->Show(hwnd) == S_OK && dlg->GetResult(&item) == S_OK) {
            if (item->GetDisplayName(SIGDN_FILESYSPATH, &path) == S_OK) {
                ok = WideCharToMultiByte(CP_UTF8, 0, path, -1, buf, len, nullptr, nullptr) > 0;
                CoTaskMemFree(path);
            }
            item->Release();
        }
        dlg->Release();
    }
    return ok;
}

// Another launcher is open (the game's Quit to launcher starts one): bring its
// window forward and say so, and this one quits. The mutex lasts as long as
// this process.
extern "C" bool win_other_instance() {
    CreateMutexW(nullptr, FALSE, L"Local\\OtogiXUnchainLauncher");
    if (GetLastError() != ERROR_ALREADY_EXISTS) return false;
    if (HWND w = FindWindowW(L"OtogiLauncher", nullptr)) {
        if (IsIconic(w)) ShowWindow(w, SW_RESTORE);
        SetForegroundWindow(w);
    }
    return true;
}
