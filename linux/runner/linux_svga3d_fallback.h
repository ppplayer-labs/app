#ifndef RUNNER_LINUX_SVGA3D_FALLBACK_H_
#define RUNNER_LINUX_SVGA3D_FALLBACK_H_

#include <algorithm>
#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <dirent.h>
#include <fstream>
#include <functional>
#include <string>
#include <unistd.h>

namespace ppplayer {

namespace detail {

inline std::string TrimLower(std::string value) {
  auto is_space = [](unsigned char c) { return std::isspace(c) != 0; };
  value.erase(value.begin(),
              std::find_if(value.begin(), value.end(),
                           [&](unsigned char c) { return !is_space(c); }));
  value.erase(std::find_if(value.rbegin(), value.rend(),
                           [&](unsigned char c) { return !is_space(c); })
                  .base(),
              value.end());
  std::transform(value.begin(), value.end(), value.begin(),
                 [](unsigned char c) {
                   return static_cast<char>(std::tolower(c));
                 });
  return value;
}

inline bool IsTruthyEnvValue(const std::string& raw) {
  const std::string lower = TrimLower(raw);
  return lower == "1" || lower == "true" || lower == "yes";
}

inline std::string ReadSmallFile(const std::string& path) {
  std::ifstream in(path);
  if (!in.is_open()) {
    return "";
  }
  std::string content;
  std::string line;
  while (std::getline(in, line)) {
    if (!content.empty()) {
      content.push_back('\n');
    }
    content += line;
  }
  return content;
}

inline bool IsDrmCardEntryName(const std::string& name) {
  if (name.size() <= 4 || name.compare(0, 4, "card") != 0) {
    return false;
  }
  for (size_t i = 4; i < name.size(); ++i) {
    if (!std::isdigit(static_cast<unsigned char>(name[i]))) {
      return false;
    }
  }
  return true;
}

inline bool IsVmwareSvga3dDevice(const std::string& device_dir) {
  const std::string vendor = TrimLower(ReadSmallFile(device_dir + "/vendor"));
  const std::string device = TrimLower(ReadSmallFile(device_dir + "/device"));
  // VMware / VirtualBox VMSVGA SVGA II Adapter: PCI 15ad:0405.
  if (vendor == "0x15ad" && device == "0x0405") {
    return true;
  }

  const std::string uevent = TrimLower(ReadSmallFile(device_dir + "/uevent"));
  if (!uevent.empty()) {
    if (uevent.find("driver=vmwgfx") != std::string::npos ||
        uevent.find("pci_id=15ad:0405") != std::string::npos) {
      return true;
    }
  }

  char link_buf[512];
  const std::string driver_link = device_dir + "/driver";
  ssize_t link_len =
      readlink(driver_link.c_str(), link_buf, sizeof(link_buf) - 1);
  if (link_len > 0) {
    link_buf[link_len] = '\0';
    const std::string target = TrimLower(std::string(link_buf));
    if (target.size() >= 6 &&
        target.compare(target.size() - 6, 6, "vmwgfx") == 0) {
      return true;
    }
  }

  return false;
}

inline bool HasReadableDeviceMetadata(const std::string& device_dir) {
  return !ReadSmallFile(device_dir + "/vendor").empty() ||
         !ReadSmallFile(device_dir + "/device").empty() ||
         !ReadSmallFile(device_dir + "/uevent").empty();
}

}  // namespace detail

struct Svga3dDetectionResult {
  bool should_enable_software_fallback = false;
  int svga3d_card_count = 0;
  int other_gpu_card_count = 0;
  const char* reason = "no_svga3d_detected";
};

// Evaluates whether PPPlayer should force Mesa llvmpipe software rendering
// (LIBGL_ALWAYS_SOFTWARE=1) before GTK/EGL/Flutter Impeller initialization.
//
// Flutter 3.50.0's Impeller OpenGLESSDF backend exhibits severe geometry
// corruption (black or mostly blank window) on virtualized VMware SVGA3D
// adapters (vmwgfx kernel driver + Mesa svga Gallium driver, PCI 15ad:0405)
// exposed by VirtualBox VMSVGA, VMware Workstation/Fusion/ESXi, and QEMU
// vmware-svga under both Wayland and XWayland.
//
// Note on detection scope: PCI 15ad:0405 / vmwgfx is intentionally matched
// across all single-GPU vmwgfx virtualized environments rather than relying on
// /sys/devices/virtual/dmi/id/* (which is denied under strict Snap AppArmor
// confinement). All hypervisors exposing PCI 15ad:0405 use the same Mesa svga
// Gallium driver, and any multi-GPU or passthrough system with another DRM GPU
// is strictly excluded.
//
// Safety invariants:
// 1. Respects explicit user overrides (pre-set LIBGL_ALWAYS_SOFTWARE or
//    PPPLAYER_DISABLE_SVGA3D_SW_FALLBACK=1).
// 2. Only triggers when at least one vmwgfx SVGA3D card is present AND zero
//    other DRM GPU cards exist (protecting all physical Intel/AMD/NVIDIA GPUs
//    as well as multi-GPU passthrough VMs).
// 3. Fails open (returns false) if /sys/class/drm is empty or unreadable.
// 4. Reads only /sys/class/drm/cardN/device/{vendor,device,uevent,driver},
//    which is permitted inside strict Snap confinement with zero AppArmor
//    denials.
inline Svga3dDetectionResult EvaluateSvga3dSoftwareFallback(
    const std::string& drm_root,
    const std::function<const char*(const char*)>& get_env) {
  Svga3dDetectionResult result;

  const char* existing_sw = get_env("LIBGL_ALWAYS_SOFTWARE");
  if (existing_sw != nullptr && existing_sw[0] != '\0') {
    result.reason = "user_libgl_always_software_set";
    return result;
  }

  const char* disable_override = get_env("PPPLAYER_DISABLE_SVGA3D_SW_FALLBACK");
  if (disable_override != nullptr &&
      detail::IsTruthyEnvValue(disable_override)) {
    result.reason = "disabled_by_env_override";
    return result;
  }

  DIR* dir = opendir(drm_root.c_str());
  if (dir == nullptr) {
    result.reason = "drm_sysfs_unavailable";
    return result;
  }

  struct dirent* entry = nullptr;
  while ((entry = readdir(dir)) != nullptr) {
    const std::string name(entry->d_name);
    if (!detail::IsDrmCardEntryName(name)) {
      continue;
    }

    const std::string device_dir = drm_root + "/" + name + "/device";
    if (!detail::HasReadableDeviceMetadata(device_dir)) {
      continue;
    }

    if (detail::IsVmwareSvga3dDevice(device_dir)) {
      result.svga3d_card_count++;
    } else {
      result.other_gpu_card_count++;
    }
  }
  closedir(dir);

  if (result.svga3d_card_count > 0 && result.other_gpu_card_count == 0) {
    result.should_enable_software_fallback = true;
    result.reason = "svga3d_only_gpu_detected";
  } else if (result.svga3d_card_count > 0 && result.other_gpu_card_count > 0) {
    result.reason = "other_gpu_present_alongside_svga3d";
  } else if (result.other_gpu_card_count > 0) {
    result.reason = "physical_or_non_svga3d_gpu_detected";
  } else {
    result.reason = "no_drm_cards_detected";
  }

  return result;
}

inline Svga3dDetectionResult MaybeEnableSvga3dSoftwareFallback() {
  const auto result = EvaluateSvga3dSoftwareFallback(
      "/sys/class/drm", [](const char* key) { return std::getenv(key); });
  if (result.should_enable_software_fallback) {
    setenv("LIBGL_ALWAYS_SOFTWARE", "1", 0);
    std::fprintf(
        stderr,
        "PPPlayer: VirtualBox/VMware SVGA3D (vmwgfx 15ad:0405) detected with "
        "no physical GPU; enabling LIBGL_ALWAYS_SOFTWARE=1 before "
        "GTK/Impeller initialization.\n");
  }
  return result;
}

}  // namespace ppplayer

#endif  // RUNNER_LINUX_SVGA3D_FALLBACK_H_
