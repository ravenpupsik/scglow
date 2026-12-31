#include "tray_plugin.h"

#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>
#include <windowsx.h>

#include <algorithm>

#include "resource.h"

namespace {

using Value = flutter::EncodableValue;
using List = flutter::EncodableList;

constexpr UINT kIconId = 1;
constexpr UINT kCmdToggle = 1;
constexpr UINT kCmdNext = 2;
constexpr UINT kCmdShow = 3;
constexpr UINT kCmdQuit = 4;

std::wstring Widen(const std::string& s) {
  if (s.empty()) return L"";
  int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()),
                              nullptr, 0);
  std::wstring out(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()),
                      out.data(), n);
  return out;
}

std::string StringArg(const flutter::EncodableMap& map, const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return "";
  if (auto s = std::get_if<std::string>(&it->second)) return *s;
  return "";
}

bool BoolArg(const flutter::EncodableMap& map, const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return false;
  if (auto b = std::get_if<bool>(&it->second)) return *b;
  return false;
}

std::wstring EscapeAmp(const std::wstring& s) {
  std::wstring out;
  for (wchar_t c : s) {
    if (c == L'&') out += L'&';
    out += c;
  }
  return out;
}

}

TrayPlugin::TrayPlugin(flutter::BinaryMessenger* messenger, HWND window)
    : window_(window),
      taskbar_created_(RegisterWindowMessage(L"TaskbarCreated")) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "scglow/tray",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    HandleMethodCall(call, std::move(result));
  });
  AddIcon();
}

TrayPlugin::~TrayPlugin() {
  channel_->SetMethodCallHandler(nullptr);
  open_ = false;
  if (popup_) DestroyWindow(popup_);
  NOTIFYICONDATA nid = {};
  nid.cbSize = sizeof(nid);
  nid.hWnd = window_;
  nid.uID = kIconId;
  Shell_NotifyIcon(NIM_DELETE, &nid);
}

void TrayPlugin::AddIcon() {
  NOTIFYICONDATA nid = {};
  nid.cbSize = sizeof(nid);
  nid.hWnd = window_;
  nid.uID = kIconId;
  nid.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  nid.uCallbackMessage = kTrayMessage;
  nid.hIcon = static_cast<HICON>(
      LoadImage(GetModuleHandle(nullptr), MAKEINTRESOURCE(IDI_APP_ICON),
                IMAGE_ICON, GetSystemMetrics(SM_CXSMICON),
                GetSystemMetrics(SM_CYSMICON), LR_DEFAULTCOLOR));
  std::wstring tip = L"scglow";
  if (has_track_) {
    tip += L" \u2014 " + title_;
    if (!artist_.empty()) tip += L" \u00b7 " + artist_;
  }
  wcsncpy_s(nid.szTip, tip.c_str(), _TRUNCATE);
  if (!Shell_NotifyIcon(NIM_MODIFY, &nid)) Shell_NotifyIcon(NIM_ADD, &nid);
  if (nid.hIcon) DestroyIcon(nid.hIcon);
}

void TrayPlugin::Send(const char* action) {
  channel_->InvokeMethod("action",
                         std::make_unique<flutter::EncodableValue>(action));
}

void TrayPlugin::ShowMenu() {
  if (open_) {
    CloseMenu();
    return;
  }
  // A screen reader needs native menu items with accessible names.
  BOOL screen_reader = FALSE;
  SystemParametersInfo(SPI_GETSCREENREADER, 0, &screen_reader, 0);
  if (!ready_ || screen_reader) return ShowBasicMenu();
  GetCursorPos(&anchor_);
  auto monitor = MonitorFromPoint(anchor_, MONITOR_DEFAULTTONEAREST);
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  if (!GetMonitorInfo(monitor, &info)) return ShowBasicMenu();
  work_ = info.rcWork;
  if (!popup_) {
    WNDCLASS wc{};
    wc.lpfnWndProc = PopupProc;
    wc.hInstance = GetModuleHandle(nullptr);
    wc.lpszClassName = L"scglow.TrayPopup";
    RegisterClass(&wc);
    popup_ = CreateWindowEx(WS_EX_TOOLWINDOW | WS_EX_TOPMOST | WS_EX_LAYERED,
                            wc.lpszClassName, L"scglow", WS_POPUP, 0, 0, 1, 1,
                            nullptr, nullptr, wc.hInstance, this);
    if (!popup_) return ShowBasicMenu();
  }
  open_ = true;
  pinned_ = moved_ = false;
  const int dpi = static_cast<int>(FlutterDesktopGetDpiForMonitor(monitor));
  channel_->InvokeMethod("open", std::make_unique<Value>(List{
      Value(++session_), Value(dpi), Value(static_cast<int>(work_.right - work_.left)),
      Value(static_cast<int>(work_.bottom - work_.top))}));
}

void TrayPlugin::CloseMenu() {
  if (!open_) return;
  open_ = false;
  if (GetCapture() == popup_) ReleaseCapture();
  ShowWindow(popup_, SW_HIDE);
  channel_->InvokeMethod("closed", std::make_unique<Value>(session_));
}

// Flutter paints into premultiplied RGBA even when its main window is hidden.
// A layered tool window keeps the rounded edges and shadow off the taskbar.
void TrayPlugin::DrawMenu(const List& frame) {
  if (!open_ || std::get<int>(frame.at(0)) != session_) return;
  const int w = std::get<int>(frame.at(1));
  const int h = std::get<int>(frame.at(2));
  const auto& rgba = std::get<std::vector<uint8_t>>(frame.at(3));
  if (w <= 0 || h <= 0 || w > work_.right - work_.left ||
      h > work_.bottom - work_.top ||
      rgba.size() != static_cast<size_t>(w) * h * 4) return;
  hand_ = std::get<bool>(frame.at(4));
  popup_width_ = w;
  POINT dest{std::clamp(anchor_.x - w / 2, work_.left, work_.right - w),
             anchor_.y - h >= work_.top ? anchor_.y - h : anchor_.y};
  dest.y = std::clamp(dest.y, work_.top, work_.bottom - h);
  if (moved_) {
    RECT rect{};
    GetWindowRect(popup_, &rect);
    dest.x = std::clamp(rect.left, work_.left, work_.right - w);
    dest.y = std::clamp(rect.top, work_.top, work_.bottom - h);
  }
  BITMAPINFO bitmap{};
  bitmap.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bitmap.bmiHeader.biWidth = w;
  bitmap.bmiHeader.biHeight = -h;
  bitmap.bmiHeader.biPlanes = 1;
  bitmap.bmiHeader.biBitCount = 32;
  void* pixels = nullptr;
  HDC dc = CreateCompatibleDC(nullptr);
  HBITMAP dib = CreateDIBSection(dc, &bitmap, DIB_RGB_COLORS, &pixels, nullptr, 0);
  bool ok = false;
  if (dc && dib) {
    auto out = static_cast<uint8_t*>(pixels);
    for (size_t i = 0; i < rgba.size(); i += 4) {
      out[i] = rgba[i + 2];
      out[i + 1] = rgba[i + 1];
      out[i + 2] = rgba[i];
      out[i + 3] = rgba[i + 3];
    }
    auto old = SelectObject(dc, dib);
    POINT origin{};
    SIZE size{w, h};
    BLENDFUNCTION blend{AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
    ok = UpdateLayeredWindow(popup_, nullptr, &dest, &size, dc, &origin, 0,
                             &blend, ULW_ALPHA) != FALSE;
    SelectObject(dc, old);
  }
  if (dib) DeleteObject(dib);
  if (dc) DeleteDC(dc);
  if (!ok) {
    CloseMenu();
    ShowBasicMenu();
    return;
  }
  if (!IsWindowVisible(popup_)) {
    ShowWindow(popup_, SW_SHOW);
    SetForegroundWindow(popup_);
    SetFocus(popup_);
  }
  POINT mouse;
  GetCursorPos(&mouse);
  if (!pinned_ && WindowFromPoint(mouse) == popup_) {
    SetCursor(LoadCursor(nullptr, hand_ ? IDC_HAND : IDC_ARROW));
  }
}

LRESULT CALLBACK TrayPlugin::PopupProc(HWND hwnd, UINT message, WPARAM wparam,
                                       LPARAM lparam) {
  if (message == WM_NCCREATE) {
    auto create = reinterpret_cast<CREATESTRUCT*>(lparam);
    SetWindowLongPtr(hwnd, GWLP_USERDATA,
                     reinterpret_cast<LONG_PTR>(create->lpCreateParams));
  }
  auto self = reinterpret_cast<TrayPlugin*>(GetWindowLongPtr(hwnd, GWLP_USERDATA));
  if (!self || !self->open_) return DefWindowProc(hwnd, message, wparam, lparam);
  auto input = [self](const char* type, int x = 0, int y = 0) {
    self->channel_->InvokeMethod("input", std::make_unique<Value>(
        List{Value(self->session_), Value(type), Value(x), Value(y)}));
  };
  switch (message) {
    case WM_ACTIVATE:
      if (!self->pinned_ && LOWORD(wparam) == WA_INACTIVE) self->CloseMenu();
      break;
    case WM_NCHITTEST: {
      // Windows handles dragging the wordmark, including pointer capture.
      if (!self->pinned_ || self->popup_width_ == 0) break;
      POINT pt{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
      ScreenToClient(hwnd, &pt);
      const int x = MulDiv(pt.x, 376, self->popup_width_);
      const int y = MulDiv(pt.y, 376, self->popup_width_);
      if (x >= 12 && x < 132 && y >= 12 && y < 58) return HTCAPTION;
      break;
    }
    case WM_MOVING:
      self->moved_ = true;
      return TRUE;
    case WM_EXITSIZEMOVE: {
      if (!self->moved_) break;
      const auto monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
      MONITORINFO info{};
      info.cbSize = sizeof(info);
      if (GetMonitorInfo(monitor, &info)) {
        self->work_ = info.rcWork;
        self->channel_->InvokeMethod("resize", std::make_unique<Value>(List{
            Value(self->session_), Value(static_cast<int>(FlutterDesktopGetDpiForMonitor(monitor))),
            Value(static_cast<int>(self->work_.right - self->work_.left)),
            Value(static_cast<int>(self->work_.bottom - self->work_.top))}));
      }
      break;
    }
    case WM_CANCELMODE:
      if (!self->pinned_) self->CloseMenu();
      break;
    case WM_CLOSE:
    case WM_RBUTTONUP:
      self->CloseMenu();
      return 0;
    case WM_SETCURSOR:
      SetCursor(LoadCursor(nullptr, LOWORD(lparam) == HTCAPTION
          ? IDC_SIZEALL : (self->hand_ ? IDC_HAND : IDC_ARROW)));
      return TRUE;
    case WM_MOUSEMOVE: {
      TRACKMOUSEEVENT track{sizeof(track), TME_LEAVE, hwnd, 0};
      TrackMouseEvent(&track);
      input("move", GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam));
      return 0;
    }
    case WM_MOUSELEAVE:
      if (GetCapture() != hwnd) input("leave");
      return 0;
    case WM_LBUTTONDOWN:
      SetCapture(hwnd);
      input("down", GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam));
      return 0;
    case WM_LBUTTONUP:
      input("up", GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam));
      if (GetCapture() == hwnd) ReleaseCapture();
      return 0;
    case WM_CAPTURECHANGED:
      if (lparam) input("cancel");
      return 0;
    case WM_MOUSEWHEEL:
      input("wheel", GET_WHEEL_DELTA_WPARAM(wparam));
      return 0;
    case WM_KEYDOWN:
      switch (wparam) {
        case VK_ESCAPE: self->CloseMenu(); break;
        case VK_TAB: input(GetKeyState(VK_SHIFT) < 0 ? "back" : "tab"); break;
        case VK_LEFT: input("left"); break;
        case VK_RIGHT: input("right"); break;
        case VK_UP: input("louder"); break;
        case VK_DOWN: input("softer"); break;
        case VK_RETURN: if (!(lparam & (1 << 30))) input("enter"); break;
        case VK_SPACE: if (!(lparam & (1 << 30))) input("play"); break;
      }
      return 0;
  }
  return DefWindowProc(hwnd, message, wparam, lparam);
}

void TrayPlugin::ShowBasicMenu() {
  HMENU menu = CreatePopupMenu();
  std::wstring header = L"scglow";
  if (has_track_) {
    header += L" \u2014 " + title_;
    if (!artist_.empty()) header += L" \u00B7 " + artist_;
  }
  if (header.size() > 60) header = header.substr(0, 59) + L"\u2026";
  AppendMenu(menu, MF_STRING | MF_GRAYED, 0, EscapeAmp(header).c_str());
  AppendMenu(menu, MF_SEPARATOR, 0, nullptr);
  UINT track_flags = MF_STRING | (has_track_ ? 0 : MF_GRAYED);
  AppendMenu(menu, track_flags, kCmdToggle,
             russian_ ? (playing_ ? L"\u041f\u0430\u0443\u0437\u0430" : L"\u0421\u043b\u0443\u0448\u0430\u0442\u044c")
                      : (playing_ ? L"Pause" : L"Play"));
  AppendMenu(menu, track_flags, kCmdNext, russian_ ? L"\u0414\u0430\u043b\u0435\u0435" : L"Next");
  AppendMenu(menu, MF_STRING, kCmdShow, russian_ ? L"\u041f\u043e\u043a\u0430\u0437\u0430\u0442\u044c" : L"Show");
  AppendMenu(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenu(menu, MF_STRING, kCmdQuit, russian_ ? L"\u0412\u044b\u0439\u0442\u0438" : L"Quit");

  POINT pt;
  GetCursorPos(&pt);
  SetForegroundWindow(window_);
  UINT cmd = TrackPopupMenu(menu,
                            TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON,
                            pt.x, pt.y, 0, window_, nullptr);
  PostMessage(window_, WM_NULL, 0, 0);
  DestroyMenu(menu);
  switch (cmd) {
    case kCmdToggle:
      Send("toggle");
      break;
    case kCmdNext:
      Send("next");
      break;
    case kCmdShow:
      Send("show");
      break;
    case kCmdQuit:
      Send("quit");
      break;
  }
}

bool TrayPlugin::HandleWindowMessage(UINT message, WPARAM wparam,
                                     LPARAM lparam) {
  if (message == taskbar_created_) {
    AddIcon();
    return false;
  }
  if (message != kTrayMessage) return false;
  switch (LOWORD(lparam)) {
    case WM_LBUTTONUP:
    case WM_LBUTTONDBLCLK:
      if (!pinned_) CloseMenu();
      Send("show");
      break;
    case WM_RBUTTONUP:
    case WM_CONTEXTMENU:
      ShowMenu();
      break;
  }
  return true;
}

void TrayPlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() == "frame") {
    if (auto frame = std::get_if<List>(call.arguments())) DrawMenu(*frame);
    result->Success();
    return;
  }
  if (call.method_name() == "pin" || call.method_name() == "unpin") {
    if (open_ && std::get<int>(*call.arguments()) == session_) {
      pinned_ = call.method_name() == "pin";
    }
    result->Success();
    return;
  }
  if (call.method_name() == "hide" || call.method_name() == "fallback") {
    if (open_ && std::get<int>(*call.arguments()) == session_) {
      CloseMenu();
      if (call.method_name() == "fallback") ShowBasicMenu();
    }
    result->Success();
    return;
  }
  if (call.method_name() == "update") {
    if (auto map = std::get_if<flutter::EncodableMap>(call.arguments())) {
      ready_ = true;
      playing_ = BoolArg(*map, "playing");
      russian_ = BoolArg(*map, "russian");
      has_track_ = BoolArg(*map, "hasTrack");
      title_ = Widen(StringArg(*map, "title"));
      artist_ = Widen(StringArg(*map, "artist"));
      AddIcon();
    }
    result->Success();
    return;
  }
  result->NotImplemented();
}
