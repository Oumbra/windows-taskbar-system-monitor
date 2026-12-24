#include "PluginInterface.h"
struct I : IPluginItem { const wchar_t *id, *v; I(const wchar_t* a, const wchar_t* b) : id(a), v(b) {}
 const wchar_t* GetItemName() const override { return id; } const wchar_t* GetItemId() const override { return id; }
 const wchar_t* GetItemLableText() const override { return L""; } const wchar_t* GetItemValueText() const override { return v; }
 const wchar_t* GetItemValueSampleText() const override { return v; } };
struct P : ITMPlugin { I a{L"7KrUeFVl_/motherboard//lpc/nct6687d/0/Fan/CPU Fan", L"861 RPM"}, b{L"7KrUeFVl_/gpu-nvidia/0/Fan/GPU Fan 1", L"2199 RPM"};
 IPluginItem* GetItem(int i) override { return i == 0 ? &a : i == 1 ? &b : nullptr; } void DataRequired() override {} const wchar_t* GetInfo(PluginInfoIndex) override { return L""; } };
extern "C" __declspec(dllexport) ITMPlugin* TMPluginGetInstance() { static P p; return &p; }
