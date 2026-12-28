#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <fstream>
#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"

namespace {

// Where the last window placement is kept, next to the game's own save.
std::wstring PlacementPath() {
  wchar_t app_data[MAX_PATH];
  DWORD length = GetEnvironmentVariableW(L"APPDATA", app_data, MAX_PATH);
  if (length == 0 || length >= MAX_PATH) {
    return L"";
  }
  std::wstring folder = std::wstring(app_data) + L"\\Rekrab";
  CreateDirectoryW(folder.c_str(), nullptr);
  return folder + L"\\window.bin";
}

WINDOWPLACEMENT CurrentPlacement(HWND window) {
  WINDOWPLACEMENT placement{sizeof(WINDOWPLACEMENT)};
  GetWindowPlacement(window, &placement);
  if (placement.showCmd == SW_SHOWMINIMIZED) {
    placement.showCmd = placement.flags & WPF_RESTORETOMAXIMIZED
                            ? SW_SHOWMAXIMIZED
                            : SW_SHOWNORMAL;
  } else if (placement.showCmd == SW_SHOWNORMAL) {
    // The stored rectangle ignores snapping, so use the visible one. It has to
    // be relative to the work area.
    MONITORINFO monitor{sizeof(MONITORINFO)};
    RECT rect;
    if (GetWindowRect(window, &rect) &&
        GetMonitorInfo(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST),
                       &monitor)) {
      OffsetRect(&rect, monitor.rcMonitor.left - monitor.rcWork.left,
                 monitor.rcMonitor.top - monitor.rcWork.top);
      placement.rcNormalPosition = rect;
    }
  }
  return placement;
}

void SavePlacement(const WINDOWPLACEMENT& placement, bool fullscreen) {
  std::ofstream file(PlacementPath(), std::ios::binary | std::ios::trunc);
  file.write(reinterpret_cast<const char*>(&placement), sizeof(placement));
  file.put(fullscreen ? 1 : 0);
}

// Restores the size and position without showing the window yet. Returns
// whether it should open fullscreen.
bool RestorePlacement(HWND window, WINDOWPLACEMENT* restored) {
  WINDOWPLACEMENT placement{};
  std::ifstream file(PlacementPath(), std::ios::binary);
  if (!file.read(reinterpret_cast<char*>(&placement), sizeof(placement)) ||
      placement.length != sizeof(placement) ||
      IsRectEmpty(&placement.rcNormalPosition)) {
    return false;
  }
  bool fullscreen = file.get() == 1;
  *restored = placement;
  placement.showCmd = SW_HIDE;
  placement.flags = 0;
  // Moving to a monitor with another scale resizes the window, so the second
  // call puts the right size back.
  SetWindowPlacement(window, &placement);
  SetWindowPlacement(window, &placement);
  return fullscreen;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  bool fullscreen = RestorePlacement(GetHandle(), &windowed_);
  bool maximized = !fullscreen && windowed_.showCmd == SW_SHOWMAXIMIZED;
  if (fullscreen) {
    EnterFullscreen();
  }
  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  window_channel_ = std::make_unique<flutter::MethodChannel<>>(
      flutter_controller_->engine()->messenger(), "rekrab/window",
      &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<>& call,
             std::unique_ptr<flutter::MethodResult<>> result) {
        if (call.method_name() == "close") {
          // The same way as the title bar, so the placement is saved.
          PostMessage(GetHandle(), WM_CLOSE, 0, 0);
          result->Success();
          return;
        }
        if (call.method_name() == "toggleFullscreen") {
          ToggleFullscreen();
          result->Success();
          return;
        }
        if (call.method_name() == "isFullscreen") {
          result->Success(flutter::EncodableValue(fullscreen_));
          return;
        }
        const double* opacity = std::get_if<double>(call.arguments());
        if (call.method_name() == "setOpacity" && opacity) {
          SetOpacity(*opacity);
          result->Success();
          return;
        }
        const bool* on_top = std::get_if<bool>(call.arguments());
        if (call.method_name() != "setAlwaysOnTop" || !on_top) {
          result->NotImplemented();
          return;
        }
        SetWindowPos(GetHandle(), *on_top ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0,
                     0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
        result->Success();
      });

  flutter_controller_->engine()->SetNextFrameCallback([this, maximized]() {
    if (maximized) {
      ShowWindow(GetHandle(), SW_SHOWMAXIMIZED);
    } else {
      this->Show();
    }
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::SetOpacity(double opacity) {
  HWND window = GetHandle();
  LONG_PTR style = GetWindowLongPtr(window, GWL_EXSTYLE);
  if (opacity >= 1) {
    SetWindowLongPtr(window, GWL_EXSTYLE, style & ~WS_EX_LAYERED);
    return;
  }
  SetWindowLongPtr(window, GWL_EXSTYLE, style | WS_EX_LAYERED);
  SetLayeredWindowAttributes(window, 0, static_cast<BYTE>(opacity * 255),
                             LWA_ALPHA);
}

void FlutterWindow::EnterFullscreen() {
  HWND window = GetHandle();
  MONITORINFO monitor{sizeof(MONITORINFO)};
  if (!GetMonitorInfo(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST),
                      &monitor)) {
    return;
  }
  fullscreen_ = true;
  const RECT& area = monitor.rcMonitor;
  SetWindowLongPtr(window, GWL_STYLE,
                   GetWindowLongPtr(window, GWL_STYLE) &
                       ~(WS_OVERLAPPEDWINDOW | WS_MAXIMIZE));
  SetWindowPos(window, HWND_TOP, area.left, area.top, area.right - area.left,
               area.bottom - area.top, SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
}

void FlutterWindow::ToggleFullscreen() {
  HWND window = GetHandle();
  if (!fullscreen_) {
    windowed_ = CurrentPlacement(window);
    EnterFullscreen();
    ReportFullscreen();
    return;
  }
  fullscreen_ = false;
  SetWindowLongPtr(window, GWL_STYLE,
                   GetWindowLongPtr(window, GWL_STYLE) | WS_OVERLAPPEDWINDOW);
  SetWindowPlacement(window, &windowed_);
  SetWindowPos(window, nullptr, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER |
                   SWP_FRAMECHANGED);
  ReportFullscreen();
}

void FlutterWindow::ReportFullscreen() {
  window_channel_->InvokeMethod(
      "fullscreen", std::make_unique<flutter::EncodableValue>(fullscreen_));
}

void FlutterWindow::OnDestroy() {
  window_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_CLOSE || (message == WM_ENDSESSION && wparam)) {
    SavePlacement(fullscreen_ ? windowed_ : CurrentPlacement(hwnd),
                  fullscreen_);
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
