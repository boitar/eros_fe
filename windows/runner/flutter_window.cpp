#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <cwchar>
#include <algorithm>
#include <functional>
#include <filesystem>
#include <mutex>
#include <optional>
#include <regex>
#include <thread>
#include <string>
#include <system_error>
#include <variant>

#include "flutter/generated_plugin_registrant.h"
#ifdef FEH_ENABLE_VELOPACK
#include <Velopack.hpp>
#endif

namespace {

#ifdef FEH_ENABLE_VELOPACK
constexpr UINT kRunUiTask = WM_APP + 17;
constexpr char kReleaseBase[] = "https://github.com/boitar/eros_fe/releases/download/";
constexpr char kPackageId[] = "com.honjow.erosfe";

struct StagedUpdate {
  std::unique_ptr<Velopack::UpdateManager> manager;
  Velopack::VelopackAsset asset;
  std::string tag;
  int64_t request_id;
};

// Only the window thread reads or changes these values.
std::optional<StagedUpdate> g_staged_update;
bool g_download_in_progress = false;
bool g_apply_on_exit = false;
bool g_apply_scheduled = false;

using UpdateChannel = flutter::MethodChannel<flutter::EncodableValue>;
using UpdateTask = std::function<void(UpdateChannel&)>;

// Closing the window invalidates the target while a download is in flight.
struct UpdateMailbox {
  explicit UpdateMailbox(HWND handle) : window(handle) {}

  void Post(UpdateTask task) {
    std::lock_guard<std::mutex> lock(mutex);
    if (!window) return;
    auto queued = std::make_unique<UpdateTask>(std::move(task));
    if (::PostMessageW(window, kRunUiTask, 0,
                       reinterpret_cast<LPARAM>(queued.get()))) {
      queued.release();
    }
  }

  void Close() {
    std::lock_guard<std::mutex> lock(mutex);
    if (!window) return;
    MSG message;
    while (::PeekMessageW(&message, window, kRunUiTask, kRunUiTask, PM_REMOVE)) {
      delete reinterpret_cast<UpdateTask*>(message.lParam);
    }
    window = nullptr;
  }

  std::mutex mutex;
  HWND window;
};

std::shared_ptr<UpdateMailbox> g_update_mailbox;

const flutter::EncodableValue* MapValue(
    const flutter::EncodableMap& map, const char* key) {
  auto found = map.find(flutter::EncodableValue(key));
  return found == map.end() ? nullptr : &found->second;
}

std::string StringValue(const flutter::EncodableMap& map, const char* key) {
  const auto* value = MapValue(map, key);
  if (value) {
    if (const auto* text = std::get_if<std::string>(value)) return *text;
  }
  return {};
}

int64_t IntValue(const flutter::EncodableMap& map, const char* key) {
  const auto* value = MapValue(map, key);
  if (value) {
    if (const auto* number = std::get_if<int32_t>(value)) return *number;
    if (const auto* number = std::get_if<int64_t>(value)) return *number;
  }
  return 0;
}
#endif

std::filesystem::path GetExecutableDirectory() {
  std::wstring buffer(MAX_PATH, L'\0');
  while (true) {
    DWORD length = ::GetModuleFileNameW(
        nullptr, buffer.data(), static_cast<DWORD>(buffer.size()));
    if (length == 0) {
      return {};
    }
    if (length < buffer.size()) {
      buffer.resize(length);
      return std::filesystem::path(buffer).parent_path();
    }
    if (buffer.size() > 32768) {
      return {};
    }
    buffer.resize(buffer.size() * 2);
  }
}

bool IsWindowsLightTheme() {
  DWORD value = 1;
  DWORD data_size = sizeof(value);
  const LONG status = ::RegGetValueW(
      HKEY_CURRENT_USER,
      L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
      L"AppsUseLightTheme", RRF_RT_REG_DWORD, nullptr, &value, &data_size);
  if (status != ERROR_SUCCESS) {
    return true;
  }
  return value != 0;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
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
  RegisterAppIconChannel();
  RegisterUpdateChannel();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  return true;
}

void FlutterWindow::OnDestroy() {
  ApplyDeferredUpdate();
  if (update_channel_) {
#ifdef FEH_ENABLE_VELOPACK
    g_update_mailbox->Close();
    g_update_mailbox.reset();
#endif
    update_channel_->SetMethodCallHandler(nullptr);
    update_channel_ = nullptr;
  }
  if (app_icon_channel_) {
    app_icon_channel_->SetMethodCallHandler(nullptr);
    app_icon_channel_ = nullptr;
  }
  if (HWND hwnd = GetHandle()) {
    if (custom_big_icon_) {
      ::SendMessage(hwnd, WM_SETICON, ICON_BIG, 0);
    }
    if (custom_small_icon_) {
      ::SendMessage(hwnd, WM_SETICON, ICON_SMALL, 0);
    }
  }
  ReleaseCustomIcons();

  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::RegisterUpdateChannel() {
#ifdef FEH_ENABLE_VELOPACK
  g_update_mailbox = std::make_shared<UpdateMailbox>(GetHandle());
  update_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "cn.honjow.fehv/app_update",
          &flutter::StandardMethodCodec::GetInstance());
  update_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const auto* args = call.arguments()
                               ? std::get_if<flutter::EncodableMap>(
                                     call.arguments())
                               : nullptr;
        if (!args) {
          result->Error("invalid_arguments", "Expected update arguments");
          return;
        }
        const int64_t request_id = IntValue(*args, "requestId");
        const std::string tag = StringValue(*args, "tag");
        HWND window = GetHandle();
        if (call.method_name() == "download") {
          if (g_download_in_progress || g_apply_scheduled || g_apply_on_exit) {
            result->Error("busy", "Another update is already in progress");
            return;
          }
          const std::string version = StringValue(*args, "version");
          const auto* assets_value = MapValue(*args, "assets");
          const auto* assets = assets_value
                                   ? std::get_if<flutter::EncodableList>(assets_value)
                                   : nullptr;
          static const std::regex tag_pattern(
              R"([vV]([0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?)(?:\+([0-9]+))?)");
          std::smatch tag_parts;
          if (!std::regex_match(tag, tag_parts, tag_pattern) ||
              tag_parts[1].str() != version || !assets || request_id <= 0) {
            result->Error("unavailable", "Invalid Windows release selection");
            return;
          }
          const std::string version_prefix = version + "-build.";
          const std::string package_prefix = std::string(kPackageId) + "-" + version_prefix;
          const std::string package_suffix = "-win-x64-full.nupkg";
          const std::string explicit_build = tag_parts[2].str();
          bool has_feed = false;
          std::string expected_package;
          std::string expected_version;
          for (const auto& asset : *assets) {
            const auto* name = std::get_if<std::string>(&asset);
            if (!name) continue;
            has_feed |= *name == "releases.win-x64.json";
            if (name->size() <= package_prefix.size() + package_suffix.size() ||
                name->compare(0, package_prefix.size(), package_prefix) != 0 ||
                name->compare(name->size() - package_suffix.size(),
                              package_suffix.size(), package_suffix) != 0) continue;
            const auto build = name->substr(package_prefix.size(),
                name->size() - package_prefix.size() - package_suffix.size());
            if (build.find_first_not_of("0123456789") != std::string::npos ||
                (!explicit_build.empty() && explicit_build != build)) continue;
            if (!expected_package.empty()) {
              result->Error("unavailable", "The selected release has ambiguous Windows packages");
              return;
            }
            expected_package = *name;
            expected_version = version_prefix + build;
          }
          if (!has_feed || expected_package.empty()) {
            result->Error("unavailable", "The selected release has no Windows update package");
            return;
          }

          g_staged_update.reset();
          g_download_in_progress = true;
          std::thread([mailbox = g_update_mailbox, request_id, tag,
                       expected_package, expected_version,
                       result = std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>>(
                           std::move(result))]() {
            auto fail = [mailbox, result](const char* code, const char* message) {
              mailbox->Post([result, code, message](UpdateChannel&) {
                g_download_in_progress = false;
                result->Error(code, message);
              });
            };
            std::unique_ptr<Velopack::UpdateManager> manager;
            try {
              manager = std::make_unique<Velopack::UpdateManager>(
                  std::make_unique<Velopack::HttpSource>(std::string(kReleaseBase) + tag + "/"));
            } catch (const std::exception&) {
              fail("unavailable", "Install the Velopack portable build to enable in-app updates");
              return;
            }
            try {
              auto update = manager->CheckForUpdates();
              if (!update || update->TargetFullRelease.PackageId != kPackageId ||
                  update->TargetFullRelease.Version != expected_version ||
                  update->TargetFullRelease.FileName != expected_package) {
                fail("unavailable", "The selected Windows release is unavailable");
                return;
              }
              struct ProgressContext {
                UpdateMailbox& mailbox;
                int64_t request_id;
              } context{*mailbox, request_id};
              // Fetch only the validated full package from this release.
              update->DeltasToTarget.clear();
              manager->DownloadUpdates(*update, [](void* opaque, size_t percent) {
                auto& context = *static_cast<ProgressContext*>(opaque);
                const double fraction = static_cast<double>(std::min<size_t>(percent, 100)) / 100.0;
                context.mailbox.Post([id = context.request_id, fraction](UpdateChannel& channel) {
                  flutter::EncodableMap payload{
                      {flutter::EncodableValue("requestId"), flutter::EncodableValue(id)},
                      {flutter::EncodableValue("fraction"), flutter::EncodableValue(fraction)}};
                  channel.InvokeMethod("progress", std::make_unique<flutter::EncodableValue>(payload));
                });
              }, &context);
              auto staged = std::make_shared<StagedUpdate>(StagedUpdate{
                  std::move(manager), update->TargetFullRelease, tag, request_id});
              mailbox->Post([result, staged](UpdateChannel&) {
                g_staged_update = std::move(*staged);
                g_download_in_progress = false;
                result->Success();
              });
            } catch (const std::exception&) {
              fail("update_failed", "The Windows update could not be downloaded");
            }
          }).detach();
          return;
        }
        if (call.method_name() == "install") {
          if (!g_staged_update || g_staged_update->tag != tag ||
              g_staged_update->request_id != request_id) {
            result->Error("not_staged", "Download the update before installing");
            return;
          }
          const std::string mode = StringValue(*args, "restart");
          if (mode == "later") {
            g_apply_on_exit = true;
            result->Success();
            return;
          }
          if (mode != "now") {
            result->Error("invalid_arguments", "Unknown restart mode");
            return;
          }
          try {
            if (!g_apply_scheduled) {
              g_staged_update->manager->WaitExitThenApplyUpdates(g_staged_update->asset, false, true);
              g_apply_scheduled = true;
              g_apply_on_exit = false;
            }
            result->Success();
            ::PostMessageW(window, WM_CLOSE, 0, 0);
          } catch (const std::exception&) {
            result->Error("update_failed", "The staged update could not be applied");
          }
          return;
        }
        result->NotImplemented();
      });
#endif
}

void FlutterWindow::ApplyDeferredUpdate() {
#ifdef FEH_ENABLE_VELOPACK
  // The updater waits for at most 60 seconds. Start it during normal window
  // teardown so a user can leave the app open as long as needed after "later".
  if (!g_apply_on_exit || g_apply_scheduled || !g_staged_update) return;
  g_apply_on_exit = false;
  try {
    g_staged_update->manager->WaitExitThenApplyUpdates(g_staged_update->asset, false, false);
    g_apply_scheduled = true;
  } catch (const std::exception&) {
    ::OutputDebugStringW(L"Eros-FE: could not schedule the staged update on exit\n");
  }
#endif
}

void FlutterWindow::RegisterAppIconChannel() {
  app_icon_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "eros/app_icon",
          &flutter::StandardMethodCodec::GetInstance());

  app_icon_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() != "setAppIcon") {
          result->NotImplemented();
          return;
        }
        const auto* style = call.arguments()
                                ? std::get_if<std::string>(call.arguments())
                                : nullptr;
        if (!style) {
          result->Error("invalid_arguments",
                        "Expected app icon style string");
          return;
        }
        std::string error_code;
        std::string error_message;
        if (!ApplyAppIcon(*style, &error_code, &error_message)) {
          result->Error(error_code, error_message);
          return;
        }
        result->Success();
      });
}

bool FlutterWindow::ApplyAppIcon(const std::string& style,
                                 std::string* error_code,
                                 std::string* error_message) {
  auto set_error = [&](const char* code, const char* message) {
    if (error_code) {
      *error_code = code;
    }
    if (error_message) {
      *error_message = message;
    }
  };

  if (style != "auto" && style != "monochrome" && style != "light" &&
      style != "dark" && style != "purple") {
    set_error("invalid_app_icon", "Expected auto, light, dark, or purple");
    return false;
  }

  const std::filesystem::path exe_dir = GetExecutableDirectory();
  if (exe_dir.empty()) {
    set_error("exe_dir_unavailable", "Failed to resolve executable directory");
    return false;
  }

  const std::filesystem::path images_dir =
      exe_dir / L"data" / L"flutter_assets" / L"assets" / L"images";
  const bool want_light =
      (style == "light") ||
      ((style == "auto" || style == "monochrome") && IsWindowsLightTheme());
  const wchar_t* icon_name = nullptr;
  if (style == "purple") {
    icon_name = L"app_icon_purple.ico";
  } else if (want_light) {
    icon_name = L"app_icon_light.ico";
  } else {
    icon_name = L"app_icon_dark.ico";
  }

  std::filesystem::path icon_path = images_dir / icon_name;
  std::error_code ec;
  if (!std::filesystem::exists(icon_path, ec)) {
    if (want_light) {
      const std::filesystem::path fallback_path =
          images_dir / L"app_icon_mono.ico";
      ec.clear();
      if (std::filesystem::exists(fallback_path, ec)) {
        icon_path = fallback_path;
      } else {
        set_error("icon_not_found", "App icon asset file was not found");
        return false;
      }
    } else {
      set_error("icon_not_found", "App icon asset file was not found");
      return false;
    }
  }

  const int big_cx = ::GetSystemMetrics(SM_CXICON);
  const int big_cy = ::GetSystemMetrics(SM_CYICON);
  const int small_cx = ::GetSystemMetrics(SM_CXSMICON);
  const int small_cy = ::GetSystemMetrics(SM_CYSMICON);

  HICON new_big = static_cast<HICON>(::LoadImageW(
      nullptr, icon_path.c_str(), IMAGE_ICON, big_cx, big_cy, LR_LOADFROMFILE));
  HICON new_small = static_cast<HICON>(::LoadImageW(
      nullptr, icon_path.c_str(), IMAGE_ICON, small_cx, small_cy,
      LR_LOADFROMFILE));
  if (!new_big || !new_small) {
    if (new_big) {
      ::DestroyIcon(new_big);
    }
    if (new_small) {
      ::DestroyIcon(new_small);
    }
    set_error("load_icon_failed", "LoadImageW failed to load app icon");
    return false;
  }

  HWND hwnd = GetHandle();
  if (!hwnd) {
    ::DestroyIcon(new_big);
    ::DestroyIcon(new_small);
    set_error("window_unavailable", "Window handle is unavailable");
    return false;
  }

  ::SendMessage(hwnd, WM_SETICON, ICON_BIG, reinterpret_cast<LPARAM>(new_big));
  ::SendMessage(hwnd, WM_SETICON, ICON_SMALL,
                reinterpret_cast<LPARAM>(new_small));

  ReleaseCustomIcons();
  custom_big_icon_ = new_big;
  custom_small_icon_ = new_small;
  current_icon_style_ = (style == "monochrome") ? "auto" : style;
  return true;
}

void FlutterWindow::ReleaseCustomIcons() {
  if (custom_big_icon_) {
    ::DestroyIcon(custom_big_icon_);
    custom_big_icon_ = nullptr;
  }
  if (custom_small_icon_) {
    ::DestroyIcon(custom_small_icon_);
    custom_small_icon_ = nullptr;
  }
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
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
#ifdef FEH_ENABLE_VELOPACK
    case kRunUiTask: {
      std::unique_ptr<UpdateTask> task(reinterpret_cast<UpdateTask*>(lparam));
      if (update_channel_) (*task)(*update_channel_);
      return 0;
    }
#endif
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_SETTINGCHANGE:
      if (lparam != 0 &&
          std::wcscmp(reinterpret_cast<const wchar_t*>(lparam),
                      L"ImmersiveColorSet") == 0 &&
          current_icon_style_ == "auto") {
        try {
          ApplyAppIcon("auto", nullptr, nullptr);
        } catch (...) {
        }
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
