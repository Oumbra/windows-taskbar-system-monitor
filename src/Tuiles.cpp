// TrafficMonitor plugin: draws the 8 metrics as coloured tiles (value above label).
// Fan speeds come from the HardwareMonitor plugin loaded in the same process.
#include <windows.h>
#include <algorithm>
using std::min; using std::max;
#include <gdiplus.h>
#include <mutex>
#include <string>
#include <vector>
#include "PluginInterface.h"
using namespace Gdiplus;

// Category colours (R, G, B)
static const Color TEMP(255, 255, 200, 130), LOAD(255, 165, 220, 255), FAN(255, 140, 245, 190),
                   RAM(255, 222, 204, 255), NET(255, 255, 232, 130);
static const Color LABEL(255, 255, 255, 255);

struct Tile { const wchar_t* label; Color color; int width; std::wstring value, unit; };
static const int GAP = 4, HEIGHT = 32, COUNT = 8;

static std::wstring Num(int v) { return v < 0 ? L"\u2013" : std::to_wstring(v); }

// Reads the real taskbar colours just above and below our window, so that the
// tiles can be drawn as translucent glass (the host window has no real alpha).
struct Backdrop {
    std::vector<COLORREF> top, bottom;
    static BOOL CALLBACK Find(HWND h, LPARAM l) {
        DWORD pid = 0; GetWindowThreadProcessId(h, &pid);
        if (pid == GetCurrentProcessId() && IsWindowVisible(h)) { *(HWND*)l = h; return FALSE; }
        return TRUE;
    }
    static void Row(HDC screen, int x, int y, int w, std::vector<COLORREF>& out) {
        out.clear();
        BITMAPINFO bi{}; bi.bmiHeader = { sizeof(BITMAPINFOHEADER), w, -1, 1, 32, BI_RGB };
        DWORD* px = nullptr;
        HBITMAP bm = CreateDIBSection(nullptr, &bi, DIB_RGB_COLORS, (void**)&px, nullptr, 0);
        if (!bm) return;
        HDC mem = CreateCompatibleDC(screen); HGDIOBJ old = SelectObject(mem, bm);
        if (BitBlt(mem, 0, 0, w, 1, screen, x, y, SRCCOPY)) {
            GdiFlush();
            for (int i = 0; i < w; i++) out.push_back(RGB(px[i] >> 16 & 255, px[i] >> 8 & 255, px[i] & 255));
        }
        SelectObject(mem, old); DeleteDC(mem); DeleteObject(bm);
    }
    void Read() {
        top.clear(); bottom.clear();
        HWND bar = FindWindowW(L"Shell_TrayWnd", nullptr), me = nullptr;
        if (bar) EnumChildWindows(bar, Find, (LPARAM)&me);
        RECT r, b;
        if (!me || !GetWindowRect(me, &r) || !GetWindowRect(bar, &b) || r.right <= r.left) return;
        if (r.top - 3 <= b.top || r.bottom + 2 >= b.bottom) return;
        HDC screen = GetDC(nullptr);
        Row(screen, r.left, r.top - 3, r.right - r.left, top);
        Row(screen, r.left, r.bottom + 2, r.right - r.left, bottom);
        ReleaseDC(nullptr, screen);
    }
    static Color Mean(const std::vector<COLORREF>& v, int x, int w, COLORREF def) {
        int n = 0, r = 0, g = 0, b = 0;
        for (int i = max(x, 0); i < x + w && i < (int)v.size(); i++, n++) { r += GetRValue(v[i]); g += GetGValue(v[i]); b += GetBValue(v[i]); }
        return n ? Color(255, r / n, g / n, b / n) : Color(255, GetRValue(def), GetGValue(def), GetBValue(def));
    }
};

class Item : public IPluginItem {
    Backdrop back;
public:
    std::mutex lock;
    Tile tiles[COUNT] = {
        {L"CPU Temp", TEMP, 60}, {L"CPU Load", LOAD, 60}, {L"CPU Fan", FAN, 72},
        {L"GPU Temp", TEMP, 60}, {L"GPU Load", LOAD, 60}, {L"GPU Fan", FAN, 72},
        {L"RAM", RAM, 66}, {L"Network", NET, 72} };
    void Set(int i, std::wstring v, const wchar_t* u) { tiles[i].value = v; tiles[i].unit = u; }

    const wchar_t* GetItemName() const override { return L"Tuiles"; }
    const wchar_t* GetItemId() const override { return L"TuilesCam"; }
    const wchar_t* GetItemLableText() const override { return L""; }
    const wchar_t* GetItemValueText() const override { return L""; }
    const wchar_t* GetItemValueSampleText() const override { return L""; }
    bool IsCustomDraw() const override { return true; }
    int GetItemWidth() const override {
        int w = GAP * (COUNT - 1);
        for (auto& t : tiles) w += t.width;
        return w;
    }
    void DrawItem(void* hDC, int x, int y, int w, int h, bool) override {
        std::lock_guard<std::mutex> g(lock);
        float s = h / (float)HEIGHT;
        Graphics gr((HDC)hDC);
        gr.SetPageUnit(UnitPixel);
        gr.SetTextRenderingHint(TextRenderingHintClearTypeGridFit);
        FontFamily reg(L"Segoe UI");
        Font big(&reg, 17 * s, FontStyleBold, UnitPixel), small_(&reg, 10 * s, FontStyleRegular, UnitPixel), bold(&reg, 10 * s, FontStyleBold, UnitPixel);
        StringFormat f(StringFormat::GenericTypographic());
        f.SetFormatFlags(f.GetFormatFlags() | StringFormatFlagsNoWrap | StringFormatFlagsNoClip);
        back.Read();
        COLORREF def = GetPixel((HDC)hDC, x, y);
        float cx = (float)x;
        for (auto& t : tiles) {
            float tw = t.width * s, r = 5.f * s, d = 2 * r;
            RectF b(cx, (float)y, tw, (float)h);
            GraphicsPath p;
            p.AddArc(b.X, b.Y, d, d, 180, 90);
            p.AddArc(b.GetRight() - d, b.Y, d, d, 270, 90);
            p.AddArc(b.GetRight() - d, b.GetBottom() - d, d, d, 0, 90);
            p.AddArc(b.X, b.GetBottom() - d, d, d, 90, 90);
            p.CloseFigure();
            SolidBrush col(t.color), lab(LABEL);
            gr.SetPixelOffsetMode(PixelOffsetModeHalf);
            // 1. taskbar colour, 2. uniform white veil
            RectF grad(b.X, b.Y - 1, b.Width, b.Height + 2);
            LinearGradientBrush under(grad, Backdrop::Mean(back.top, (int)cx, (int)tw, def),
                                      Backdrop::Mean(back.bottom, (int)cx, (int)tw, def), LinearGradientModeVertical);
            SolidBrush veil(Color(34, 255, 255, 255));
            gr.SetSmoothingMode(SmoothingModeNone);
            gr.FillRectangle(&under, b);
            gr.SetSmoothingMode(SmoothingModeAntiAlias);
            gr.FillPath(&veil, &p);
            gr.SetPixelOffsetMode(PixelOffsetModeDefault);

            RectF mv, mu, ml; PointF o(0, 0);
            gr.MeasureString(t.value.c_str(), -1, &big, o, &f, &mv);
            gr.MeasureString(t.unit.c_str(), -1, &small_, o, &f, &mu);
            gr.MeasureString(t.label, -1, &bold, o, &f, &ml);
            float sp = t.unit.empty() ? 0 : 2 * s;
            float vx = cx + (tw - mv.Width - sp - mu.Width) / 2;
            gr.DrawString(t.value.c_str(), -1, &big, PointF(vx, y - 1.f * s), &f, &col);
            gr.DrawString(t.unit.c_str(), -1, &small_, PointF(vx + mv.Width + sp, y + 6.f * s), &f, &col);
            gr.DrawString(t.label, -1, &bold, PointF(cx + (tw - ml.Width) / 2, y + 18.f * s), &f, &lab);
            cx += tw + GAP * s;
        }
    }
};

// Moving average of the last 4 samples (about 4 s), to avoid jumpy load values
struct Smooth {
    int buf[4] = {}, n = 0;
    int Add(int v) {
        if (v < 0) { n = 0; return v; }
        buf[n++ % 4] = v;
        int c = min(n, 4), sum = 0;
        for (int i = 0; i < c; i++) sum += buf[i];
        return (sum + c / 2) / c;
    }
};

class Plugin : public ITMPlugin {
    Smooth cpuLoad, gpuLoad;
    ULONG_PTR token = 0;
    // Sensor ids, overridden by plugins\Tuiles.ini (written by install.ps1)
    std::wstring cpuFan = L"/Fan/CPU Fan", gpuFan = L"/Fan/GPU Fan 1";
    static int Fan(const std::wstring& sfx) {
        if (sfx.empty()) return -1;
        HMODULE m = GetModuleHandleW(L"HardwareMonitor.dll");
        auto get = m ? (ITMPlugin * (*)()) GetProcAddress(m, "TMPluginGetInstance") : nullptr;
        ITMPlugin* p = get ? get() : nullptr;
        for (int i = 0; p && i < 32; i++) {
            IPluginItem* it = p->GetItem(i);
            if (!it) break;
            std::wstring id = it->GetItemId();
            if (id.size() >= sfx.size() && id.compare(id.size() - sfx.size(), sfx.size(), sfx) == 0) {
                const wchar_t* v = it->GetItemValueText();
                return v && iswdigit(v[0]) ? _wtoi(v) : -1;
            }
        }
        return -1;
    }
public:
    Item item;
    Plugin() { GdiplusStartupInput in; GdiplusStartup(&token, &in, nullptr); }
    IPluginItem* GetItem(int i) override { return i == 0 ? &item : nullptr; }
    void DataRequired() override {}
    void OnExtenedInfo(ExtendedInfoIndex index, const wchar_t* data) override {
        if (index != EI_CONFIG_DIR || !data) return;
        wchar_t full[MAX_PATH], v[512];
        if (!GetFullPathNameW((std::wstring(data) + L"Tuiles.ini").c_str(), MAX_PATH, full, nullptr)) return;
        GetPrivateProfileStringW(L"capteurs", L"cpu_fan", cpuFan.c_str(), v, 512, full); cpuFan = v;
        GetPrivateProfileStringW(L"capteurs", L"gpu_fan", gpuFan.c_str(), v, 512, full); gpuFan = v;
    }
    void OnMonitorInfo(const MonitorInfo& m) override {
        MEMORYSTATUSEX ms{ sizeof(ms) }; GlobalMemoryStatusEx(&ms);
        int cf = Fan(cpuFan), gf = Fan(gpuFan);
        wchar_t ram[16], net[16];
        swprintf_s(ram, L"%.1f", (ms.ullTotalPhys - ms.ullAvailPhys) / 1073741824.0);
        double k = (m.up_speed + m.down_speed) / 1024.0; bool mb = k >= 1000;
        if (mb) k /= 1024;
        swprintf_s(net, mb && k < 100 ? L"%.1f" : L"%.0f", k);
        std::lock_guard<std::mutex> g(item.lock);
        item.Set(0, m.cpu_temperature > 0 ? Num(m.cpu_temperature) + L"\u00B0" : Num(-1), L"");
        item.Set(1, Num(cpuLoad.Add(m.cpu_usage)), L"%");
        item.Set(2, Num(cf), L"RPM");
        item.Set(3, m.gpu_temperature > 0 ? Num(m.gpu_temperature) + L"\u00B0" : Num(-1), L"");
        item.Set(4, Num(gpuLoad.Add(m.gpu_usage)), L"%");
        item.Set(5, Num(gf), L"RPM");
        item.Set(6, ram, L"GB");
        item.Set(7, net, mb ? L"MB/s" : L"KB/s");
    }
    const wchar_t* GetInfo(PluginInfoIndex i) override {
        switch (i) {
        case TMI_NAME: return L"Tuiles";
        case TMI_DESCRIPTION: return L"Mesures en tuiles color\u00E9es, valeur au-dessus du libell\u00E9";
        case TMI_VERSION: return L"1.0";
        default: return L"";
        }
    }
};

extern "C" __declspec(dllexport) ITMPlugin* TMPluginGetInstance() { static Plugin* p = new Plugin; return p; }
