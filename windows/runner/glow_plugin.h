#pragma once
#include <windows.h>
#include <endpointvolume.h>
#include <flutter/method_channel.h>
#include <wrl/client.h>
#include <memory>
#include <string>

class GlowPlugin {
 public:
  GlowPlugin(flutter::BinaryMessenger* messenger, HWND host);
  ~GlowPlugin();
 private:
  double Peak();
  void Show(HWND host, const std::string& text, int size, int accent);
  void Paint();
  static LRESULT CALLBACK Proc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp);
  using Channel = flutter::MethodChannel<flutter::EncodableValue>;
  std::unique_ptr<Channel> channel_;
  HWND window_ = nullptr;
  std::wstring text_;
  int size_ = 22;
  COLORREF accent_ = RGB(255, 100, 130);
  Microsoft::WRL::ComPtr<IAudioMeterInformation> meter_;
  ULONGLONG check_at_ = 0;
};
