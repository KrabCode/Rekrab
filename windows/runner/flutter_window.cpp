#include "flutter_window.h"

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

void SavePlacement(HWND window) {
  WINDOWPLACEMENT placement{sizeof(WINDOWPLACEMENT)};
  if (!GetWindowPlacement(window, &placement)) {
    return;
  }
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
  std::ofstream file(PlacementPath(), std::ios::binary | std::ios::trunc);
  file.write(reinterpret_cast<const char*>(&placement), sizeof(placement));
}

// Restores the size and position without showing the window yet. Returns
// whether it should open maximized.
bool RestorePlacement(HWND window) {
  WINDOWPLACEMENT placement{};
  std::ifstream file(PlacementPath(), std::ios::binary);
  if (!file.read(reinterpret_cast<char*>(&placement), sizeof(placement)) ||
      placement.length != sizeof(placement) ||
      IsRectEmpty(&placement.rcNormalPosition)) {
    return false;
  }
  bool maximized = placement.showCmd == SW_SHOWMAXIMIZED;
  placement.showCmd = SW_HIDE;
  placement.flags = 0;
  // Moving to a monitor with another scale resizes the window, so the second
  // call puts the right size back.
  SetWindowPlacement(window, &placement);
  SetWindowPlacement(window, &placement);
  return maximized;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  bool maximized = RestorePlacement(GetHandle());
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

void FlutterWindow::OnDestroy() {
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
    SavePlacement(hwnd);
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
