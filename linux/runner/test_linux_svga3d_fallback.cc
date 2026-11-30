#include <cassert>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <map>
#include <string>

#include "linux_svga3d_fallback.h"

namespace fs = std::filesystem;

namespace {

class TempDrmTree {
 public:
  explicit TempDrmTree(const std::string& name) {
    root_ = fs::temp_directory_path() / ("ppplayer_drm_test_" + name);
    fs::remove_all(root_);
    fs::create_directories(root_);
  }

  ~TempDrmTree() {
    std::error_code ec;
    fs::remove_all(root_, ec);
  }

  void AddCard(const std::string& card_name,
               const std::string& vendor,
               const std::string& device,
               const std::string& uevent = "") {
    const fs::path dev_dir = root_ / card_name / "device";
    fs::create_directories(dev_dir);
    if (!vendor.empty()) {
      std::ofstream(dev_dir / "vendor") << vendor << "\n";
    }
    if (!device.empty()) {
      std::ofstream(dev_dir / "device") << device << "\n";
    }
    if (!uevent.empty()) {
      std::ofstream(dev_dir / "uevent") << uevent << "\n";
    }
  }

  void AddConnector(const std::string& connector_name) {
    fs::create_directories(root_ / connector_name / "device" / "device");
  }

  std::string path() const { return root_.string(); }

 private:
  fs::path root_;
};

std::function<const char*(const char*)> MakeEnv(
    const std::map<std::string, std::string>& env) {
  return [&env](const char* key) -> const char* {
    auto it = env.find(key);
    return it == env.end() ? nullptr : it->second.c_str();
  };
}

void TestVirtualBoxSvga3dOnlyEnablesFallback() {
  TempDrmTree drm("svga3d_only");
  drm.AddCard("card0", "0x15ad", "0x0405", "DRIVER=vmwgfx\nPCI_ID=15AD:0405");
  drm.AddConnector("card0-Virtual-1");
  drm.AddConnector("card0-Virtual-2");

  std::map<std::string, std::string> env;
  const auto res =
      ppplayer::EvaluateSvga3dSoftwareFallback(drm.path(), MakeEnv(env));
  assert(res.should_enable_software_fallback == true);
  assert(res.svga3d_card_count == 1);
  assert(res.other_gpu_card_count == 0);
}

void TestIntelMesaDoesNotTrigger() {
  TempDrmTree drm("intel");
  drm.AddCard("card0", "0x8086", "0x46a6", "DRIVER=i915\nPCI_ID=8086:46A6");
  drm.AddConnector("card0-eDP-1");

  std::map<std::string, std::string> env;
  const auto res =
      ppplayer::EvaluateSvga3dSoftwareFallback(drm.path(), MakeEnv(env));
  assert(res.should_enable_software_fallback == false);
  assert(res.svga3d_card_count == 0);
  assert(res.other_gpu_card_count == 1);
}

void TestAmdRadeonMesaDoesNotTrigger() {
  TempDrmTree drm("amd");
  drm.AddCard("card0", "0x1002", "0x744c", "DRIVER=amdgpu\nPCI_ID=1002:744C");

  std::map<std::string, std::string> env;
  const auto res =
      ppplayer::EvaluateSvga3dSoftwareFallback(drm.path(), MakeEnv(env));
  assert(res.should_enable_software_fallback == false);
  assert(res.other_gpu_card_count == 1);
}

void TestNvidiaProprietaryDoesNotTrigger() {
  TempDrmTree drm("nvidia_prop");
  drm.AddCard("card0", "0x10de", "0x2684", "DRIVER=nvidia\nPCI_ID=10DE:2684");

  std::map<std::string, std::string> env;
  const auto res =
      ppplayer::EvaluateSvga3dSoftwareFallback(drm.path(), MakeEnv(env));
  assert(res.should_enable_software_fallback == false);
  assert(res.other_gpu_card_count == 1);
}

void TestNvidiaNouveauDoesNotTrigger() {
  TempDrmTree drm("nvidia_nouveau");
  drm.AddCard("card0", "0x10de", "0x2206", "DRIVER=nouveau\nPCI_ID=10DE:2206");

  std::map<std::string, std::string> env;
  const auto res =
      ppplayer::EvaluateSvga3dSoftwareFallback(drm.path(), MakeEnv(env));
  assert(res.should_enable_software_fallback == false);
  assert(res.other_gpu_card_count == 1);
}

void TestHybridPassthroughGpuProtected() {
  TempDrmTree drm("passthrough");
  drm.AddCard("card0", "0x15ad", "0x0405", "DRIVER=vmwgfx\nPCI_ID=15AD:0405");
  drm.AddCard("card1", "0x10de", "0x2684", "DRIVER=nvidia\nPCI_ID=10DE:2684");

  std::map<std::string, std::string> env;
  const auto res =
      ppplayer::EvaluateSvga3dSoftwareFallback(drm.path(), MakeEnv(env));
  assert(res.should_enable_software_fallback == false);
  assert(res.svga3d_card_count == 1);
  assert(res.other_gpu_card_count == 1);
}

void TestVirtioAndQxlDoNotTrigger() {
  TempDrmTree drm("virtio_qxl");
  drm.AddCard("card0", "0x1af4", "0x1050", "DRIVER=virtio-pci");
  drm.AddCard("card1", "0x1b36", "0x0100", "DRIVER=qxl");

  std::map<std::string, std::string> env;
  const auto res =
      ppplayer::EvaluateSvga3dSoftwareFallback(drm.path(), MakeEnv(env));
  assert(res.should_enable_software_fallback == false);
  assert(res.svga3d_card_count == 0);
  assert(res.other_gpu_card_count == 2);
}

void TestMissingOrEmptyDrmFailsOpen() {
  TempDrmTree drm("empty");
  std::map<std::string, std::string> env;
  const auto res_empty =
      ppplayer::EvaluateSvga3dSoftwareFallback(drm.path(), MakeEnv(env));
  assert(res_empty.should_enable_software_fallback == false);

  const auto res_missing = ppplayer::EvaluateSvga3dSoftwareFallback(
      "/nonexistent/ppplayer/drm/path", MakeEnv(env));
  assert(res_missing.should_enable_software_fallback == false);
}

void TestMalformedVendorDeviceTreatedConservatively() {
  TempDrmTree drm_garbage("malformed");
  drm_garbage.AddCard("card0", "not-a-hex-id", "???", "DRIVER=unknown");
  std::map<std::string, std::string> env;
  const auto res_garbage = ppplayer::EvaluateSvga3dSoftwareFallback(
      drm_garbage.path(), MakeEnv(env));
  assert(res_garbage.should_enable_software_fallback == false);
  assert(res_garbage.other_gpu_card_count == 1);

  TempDrmTree drm_partial("partial_svga_vendor");
  // Same vendor (0x15ad) but different device ID must NOT trigger SVGA3D.
  drm_partial.AddCard("card0", "0x15ad", "0x0740", "DRIVER=vmxnet3");
  const auto res_partial = ppplayer::EvaluateSvga3dSoftwareFallback(
      drm_partial.path(), MakeEnv(env));
  assert(res_partial.should_enable_software_fallback == false);
  assert(res_partial.other_gpu_card_count == 1);

  TempDrmTree drm_upper("uppercase_whitespace");
  drm_upper.AddCard("card0", "  0X15AD \t", " 0X0405  ");
  const auto res_upper =
      ppplayer::EvaluateSvga3dSoftwareFallback(drm_upper.path(), MakeEnv(env));
  assert(res_upper.should_enable_software_fallback == true);
  assert(res_upper.svga3d_card_count == 1);
}

void TestMultipleVirtualCardsAndVmwareUeventScope() {
  // Multiple vmwgfx SVGA3D cards with no other GPU -> triggers fallback.
  TempDrmTree drm_multi_svga("multi_svga");
  drm_multi_svga.AddCard("card0", "0x15ad", "0x0405", "DRIVER=vmwgfx");
  drm_multi_svga.AddCard("card1", "0x15ad", "0x0405", "DRIVER=vmwgfx");
  std::map<std::string, std::string> env;
  const auto res_multi = ppplayer::EvaluateSvga3dSoftwareFallback(
      drm_multi_svga.path(), MakeEnv(env));
  assert(res_multi.should_enable_software_fallback == true);
  assert(res_multi.svga3d_card_count == 2);
  assert(res_multi.other_gpu_card_count == 0);

  // Mixed vmwgfx + VirtIO GPU -> does NOT trigger fallback.
  TempDrmTree drm_mixed("svga_plus_virtio");
  drm_mixed.AddCard("card0", "0x15ad", "0x0405", "DRIVER=vmwgfx");
  drm_mixed.AddCard("card1", "0x1af4", "0x1050", "DRIVER=virtio-pci");
  const auto res_mixed =
      ppplayer::EvaluateSvga3dSoftwareFallback(drm_mixed.path(), MakeEnv(env));
  assert(res_mixed.should_enable_software_fallback == false);
  assert(res_mixed.svga3d_card_count == 1);
  assert(res_mixed.other_gpu_card_count == 1);

  // VMware Workstation/Fusion/ESXi uevent-only vmwgfx -> triggers fallback.
  TempDrmTree drm_vmware("vmware_uevent");
  drm_vmware.AddCard("card0", "", "", "DRIVER=vmwgfx\nMODALIAS=pci:v000015AD");
  const auto res_vmware = ppplayer::EvaluateSvga3dSoftwareFallback(
      drm_vmware.path(), MakeEnv(env));
  assert(res_vmware.should_enable_software_fallback == true);
  assert(res_vmware.svga3d_card_count == 1);
}

void TestUserOverridesRespected() {
  TempDrmTree drm("overrides");
  drm.AddCard("card0", "0x15ad", "0x0405", "DRIVER=vmwgfx\nPCI_ID=15AD:0405");

  std::map<std::string, std::string> env_libgl_zero = {
      {"LIBGL_ALWAYS_SOFTWARE", "0"}};
  assert(ppplayer::EvaluateSvga3dSoftwareFallback(
             drm.path(), MakeEnv(env_libgl_zero))
             .should_enable_software_fallback == false);

  std::map<std::string, std::string> env_libgl_one = {
      {"LIBGL_ALWAYS_SOFTWARE", "1"}};
  assert(ppplayer::EvaluateSvga3dSoftwareFallback(
             drm.path(), MakeEnv(env_libgl_one))
             .should_enable_software_fallback == false);

  std::map<std::string, std::string> env_opt_out = {
      {"PPPLAYER_DISABLE_SVGA3D_SW_FALLBACK", "1"}};
  assert(ppplayer::EvaluateSvga3dSoftwareFallback(
             drm.path(), MakeEnv(env_opt_out))
             .should_enable_software_fallback == false);
}

}  // namespace

int main() {
  TestVirtualBoxSvga3dOnlyEnablesFallback();
  TestIntelMesaDoesNotTrigger();
  TestAmdRadeonMesaDoesNotTrigger();
  TestNvidiaProprietaryDoesNotTrigger();
  TestNvidiaNouveauDoesNotTrigger();
  TestHybridPassthroughGpuProtected();
  TestVirtioAndQxlDoNotTrigger();
  TestMissingOrEmptyDrmFailsOpen();
  TestMalformedVendorDeviceTreatedConservatively();
  TestMultipleVirtualCardsAndVmwareUeventScope();
  TestUserOverridesRespected();
  std::printf("ALL_LINUX_SVGA3D_FALLBACK_TESTS_PASSED (11/11)\n");
  return 0;
}
