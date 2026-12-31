#include "glow_plugin.h"
#include <mmdeviceapi.h>
#include <flutter/standard_method_codec.h>
#include <algorithm>

using Microsoft::WRL::ComPtr;
using Value = flutter::EncodableValue;

GlowPlugin::GlowPlugin(flutter::BinaryMessenger* messenger, HWND host) {
  channel_ = std::make_unique<Channel>(messenger, "scglow/experience",
                                      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this, host](const auto& call, auto result) {
    if (call.method_name() == "peak") {
      result->Success(Value(Peak()));
    } else if (call.method_name() == "hide") {
      if (window_) ShowWindow(window_, SW_HIDE);
      result->Success();
    } else if (call.method_name() == "lyrics") {
      const auto& args = std::get<flutter::EncodableList>(*call.arguments());
      Show(host, std::get<std::string>(args.at(0)), std::get<int>(args.at(1)),
           std::get<int>(args.at(2)));
      if (window_) result->Success();
      else result->Error("window", "Could not create lyrics window");
    } else {
      result->NotImplemented();
    }
  });
}

GlowPlugin::~GlowPlugin() {
  channel_->SetMethodCallHandler(nullptr);
  if (window_) DestroyWindow(window_);
}

// Only read the rendering session of this process. Never capture system audio.
double GlowPlugin::Peak() {
  const auto now = GetTickCount64();
  if (now >= check_at_) {
    check_at_ = now + 2500;
    AudioSessionState active{};
    if (session_ && (FAILED(session_->GetState(&active)) || active != AudioSessionStateActive)) {
      session_.Reset();
      meter_.Reset();
    }
    if (!meter_) FindSession();
  }
  float level = 0;
  if (meter_ && SUCCEEDED(meter_->GetPeakValue(&level))) return level;
  return -1.0;
}

void GlowPlugin::FindSession() {
    ComPtr<IMMDeviceEnumerator> devices;
    ComPtr<IMMDevice> device;
    ComPtr<IAudioSessionManager2> manager;
    ComPtr<IAudioSessionEnumerator> sessions;
    int count = 0;
    if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                                IID_PPV_ARGS(&devices))) ||
        FAILED(devices->GetDefaultAudioEndpoint(eRender, eMultimedia, &device)) ||
        FAILED(device->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL,
                                nullptr, reinterpret_cast<void**>(manager.GetAddressOf()))) ||
        FAILED(manager->GetSessionEnumerator(&sessions)) ||
        FAILED(sessions->GetCount(&count))) return;
    for (int i = 0; i < count; ++i) {
      ComPtr<IAudioSessionControl> session;
      ComPtr<IAudioSessionControl2> info;
      DWORD pid = 0;
      AudioSessionState state{};
      if (SUCCEEDED(sessions->GetSession(i, &session)) &&
          SUCCEEDED(session.As(&info)) &&
          info->GetProcessId(&pid) == S_OK && pid == GetCurrentProcessId() &&
          SUCCEEDED(info->GetState(&state)) && state == AudioSessionStateActive &&
          SUCCEEDED(session.As(&meter_))) {
        session_ = session;
        return;
      }
    }
}

void GlowPlugin::Show(HWND host, const std::string& text, int size, int accent) {
  const int n = MultiByteToWideChar(CP_UTF8, 0, text.c_str(), -1, nullptr, 0);
  if (!n) return;
  text_.resize(n);
  MultiByteToWideChar(CP_UTF8, 0, text.c_str(), -1, text_.data(), n);
  text_.resize(n - 1);
  accent_ = RGB(accent >> 16, (accent >> 8) & 255, accent & 255);
  if (!window_ || size_ != size || !IsWindowVisible(window_)) {
    size_ = size;
    if (!window_) {
      RECT origin{};
      GetWindowRect(host, &origin);
      WNDCLASSW wc{};
      wc.lpfnWndProc = Proc;
      wc.hInstance = GetModuleHandle(nullptr);
      wc.hCursor = LoadCursor(nullptr, IDC_ARROW);
      wc.lpszClassName = L"scglow.DesktopLyrics";
      RegisterClassW(&wc);
      window_ = CreateWindowExW(WS_EX_TOPMOST | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW |
          WS_EX_LAYERED, wc.lpszClassName, L"scglow lyrics", WS_POPUP,
          (origin.left + origin.right) / 2, (origin.top + origin.bottom) / 2,
          1, 1, nullptr, nullptr, wc.hInstance, this);
      if (!window_) return;
      SetLayeredWindowAttributes(window_, 0, 238, LWA_ALPHA);
    }
    FitToMonitor();
  }
  if (!IsWindowVisible(window_)) ShowWindow(window_, SW_SHOWNOACTIVATE);
  InvalidateRect(window_, nullptr, FALSE);
}

void GlowPlugin::FitToMonitor(const RECT* suggested, int dpi) {
  RECT bounds{};
  if (suggested) bounds = *suggested;
  else if (!GetWindowRect(window_, &bounds)) return;
  MONITORINFO monitor{};
  monitor.cbSize = sizeof(monitor);
  if (!GetMonitorInfo(MonitorFromRect(&bounds, MONITOR_DEFAULTTONEAREST), &monitor)) return;
  const RECT area = monitor.rcWork;
  if (!dpi) dpi = static_cast<int>(GetDpiForWindow(window_));
  const int w = std::min(MulDiv(740, dpi, 96), std::max(1, int(area.right - area.left) - 24));
  const int h = std::min(MulDiv(size_ * 3 + 32, dpi, 96), int(area.bottom - area.top));
  const bool first = bounds.right - bounds.left == 1;
  const LONG x = first ? (area.left + area.right - w) / 2 : bounds.left;
  const LONG y = first ? area.bottom - h - MulDiv(80, dpi, 96) : bounds.top;
  SetWindowPos(window_, nullptr, std::clamp(x, area.left, area.right - w),
               std::clamp(y, area.top, area.bottom - h), w, h,
               SWP_NOACTIVATE | SWP_NOZORDER);
  HRGN clip = CreateRoundRectRgn(0, 0, w + 1, h + 1, h / 2, h / 2);
  if (!SetWindowRgn(window_, clip, TRUE)) DeleteObject(clip);
  InvalidateRect(window_, nullptr, FALSE);
}

void GlowPlugin::Paint() {
  PAINTSTRUCT ps{};
  HDC dc = BeginPaint(window_, &ps);
  RECT bounds{};
  GetClientRect(window_, &bounds);
  HDC back = CreateCompatibleDC(dc);
  HBITMAP bitmap = CreateCompatibleBitmap(dc, bounds.right, bounds.bottom);
  auto old_bitmap = SelectObject(back, bitmap);
  auto fill = CreateSolidBrush(RGB(20, 19, 25));
  FillRect(back, &bounds, fill);
  DeleteObject(fill);
  int pad = bounds.bottom / 2;
  RECT stripe{pad, bounds.bottom - 5, bounds.right - pad, bounds.bottom - 2};
  fill = CreateSolidBrush(accent_);
  FillRect(back, &stripe, fill);
  DeleteObject(fill);
  auto font = CreateFontW(-MulDiv(size_, bounds.bottom, size_ * 3 + 32),
      0, 0, 0, FW_SEMIBOLD, FALSE, FALSE, FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
      CLIP_DEFAULT_PRECIS, ANTIALIASED_QUALITY, DEFAULT_PITCH, L"Segoe UI");
  auto previous = SelectObject(back, font);
  SetBkMode(back, TRANSPARENT);
  SetTextColor(back, RGB(248, 247, 251));
  RECT body{pad, 0, bounds.right - pad, bounds.bottom};
  RECT measure = body;
  constexpr UINT format = DT_CENTER | DT_WORDBREAK | DT_NOPREFIX | DT_END_ELLIPSIS;
  DrawTextW(back, text_.c_str(), -1, &measure, format | DT_CALCRECT);
  body.top = std::max(0L, (bounds.bottom - measure.bottom) / 2);
  DrawTextW(back, text_.c_str(), -1, &body, format);
  RECT close{bounds.right - pad, 0, bounds.right, bounds.bottom};
  SetTextColor(back, RGB(186, 182, 195));
  DrawTextW(back, L"\u00d7", -1, &close, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
  BitBlt(dc, 0, 0, bounds.right, bounds.bottom, back, 0, 0, SRCCOPY);
  SelectObject(back, previous);
  SelectObject(back, old_bitmap);
  DeleteObject(font);
  DeleteObject(bitmap);
  DeleteDC(back);
  EndPaint(window_, &ps);
}

LRESULT CALLBACK GlowPlugin::Proc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
  if (msg == WM_NCCREATE) {
    auto cs = reinterpret_cast<CREATESTRUCTW*>(lp);
    SetWindowLongPtr(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(cs->lpCreateParams));
  }
  auto self = reinterpret_cast<GlowPlugin*>(GetWindowLongPtr(hwnd, GWLP_USERDATA));
  if (self && self->window_ && msg == WM_DPICHANGED) {
    self->FitToMonitor(reinterpret_cast<const RECT*>(lp), LOWORD(wp));
    return 0;
  }
  if (self && self->window_ && (msg == WM_DISPLAYCHANGE || msg == WM_EXITSIZEMOVE ||
      (msg == WM_SETTINGCHANGE && wp == SPI_SETWORKAREA))) {
    self->FitToMonitor();
  }
  if (self && msg == WM_PAINT) {
    self->Paint();
    return 0;
  }
  if (self && msg == WM_LBUTTONDOWN) {
    RECT rect{};
    GetClientRect(hwnd, &rect);
    if (LOWORD(lp) < rect.right - rect.bottom / 2) {
      POINT pt{};
      GetCursorPos(&pt);
      SendMessage(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, MAKELPARAM(pt.x, pt.y));
      return 0;
    }
    msg = WM_CLOSE;
  }
  if (self && msg == WM_CLOSE) {
    ShowWindow(hwnd, SW_HIDE);
    self->channel_->InvokeMethod("closed", nullptr);
    return 0;
  }
  return DefWindowProc(hwnd, msg, wp, lp);
}
