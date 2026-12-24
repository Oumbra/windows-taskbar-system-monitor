#include <windows.h>
#include <algorithm>
using std::min; using std::max;
#include <gdiplus.h>
#include <cstdio>
#include "PluginInterface.h"
using namespace Gdiplus;
int main() {
    LoadLibraryW(L"HardwareMonitor.dll"); // fake fan plugin
    auto p = ((ITMPlugin * (*)()) GetProcAddress(LoadLibraryW(L"Tuiles.dll"), "TMPluginGetInstance"))();
    IPluginItem* it = p->GetItem(0); int w = it->GetItemWidth();
    ITMPlugin::MonitorInfo a[3];
    a[0].cpu_temperature = 45; a[0].cpu_usage = 5; a[0].gpu_temperature = 24;
    a[1].cpu_temperature = 88; a[1].cpu_usage = 100; a[1].gpu_temperature = 100; a[1].gpu_usage = 100; a[1].down_speed = 118ull << 20;
    a[2].cpu_temperature = -1; a[2].gpu_temperature = -1; a[2].gpu_usage = -1; a[2].down_speed = 999 << 10;
    Bitmap bmp((w + 20) * 3, 40 * 3 * 3);
    { Graphics g(&bmp); g.SetInterpolationMode(InterpolationModeNearestNeighbor); g.SetPixelOffsetMode(PixelOffsetModeHalf);
      for (int i = 0; i < 3; i++) {
        p->OnMonitorInfo(a[i]);
        HDC sc = GetDC(0), dc = CreateCompatibleDC(sc); HBITMAP hb = CreateCompatibleBitmap(sc, w + 20, 40); HGDIOBJ o = SelectObject(dc, hb); RECT rc{0, 0, w + 20, 40}; HBRUSH br = CreateSolidBrush(RGB(8, 54, 118)); FillRect(dc, &rc, br); it->DrawItem(dc, 10, 4, w, 32, true); SelectObject(dc, o); Bitmap row(hb, nullptr);
        g.DrawImage(&row, Rect(0, i * 120, (w + 20) * 3, 120), 0, 0, w + 20, 40, UnitPixel);
      } }
    CLSID png; CLSIDFromString(L"{557CF406-1A04-11D3-9A73-0000F81EF32E}", &png);
    printf("width=%d save=%d\n", w, bmp.Save(L"apercu.png", &png));
}
