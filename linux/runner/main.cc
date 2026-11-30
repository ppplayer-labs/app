#include <cstdlib>
#include <dlfcn.h>
#include <limits.h>
#include <string>
#include <unistd.h>

#include "linux_svga3d_fallback.h"
#include "my_application.h"

namespace {

// Flutter Linux engines (>=3.50) export unversioned LLVM libunwind symbols
// (such as _Unwind_GetIP) without exporting _Unwind_Backtrace. When Rust FFI
// libraries (libmetadata_god.so via lofty/anyhow/flutter_rust_bridge) capture
// backtraces, libgcc_s.so.1::_Unwind_Backtrace passes a GCC _Unwind_Context*
// into _Unwind_GetIP, which interposes into libflutter_linux_gtk.so's LLVM
// libunwind and segfaults (NULL+0x10).
//
// Pre-loading libmetadata_god.so with RTLD_NOW | RTLD_LOCAL | RTLD_DEEPBIND
// binds its own DT_NEEDED (libgcc_s.so.1) ahead of the global symbol scope so
// _Unwind_Backtrace and _Unwind_GetIP both resolve coherently to libgcc_s.so.1
// without altering any symbol bindings in libflutter_linux_gtk.so. Subsequent
// Dart DynamicLibrary.open('libmetadata_god.so') calls reuse this exact handle,
// keeping Rust backtraces crash-safe even when RUST_BACKTRACE=1 is explicitly
// requested by a user.
void PreloadMetadataGodWithDeepbind() {
#ifdef RTLD_DEEPBIND
  char exe_buf[PATH_MAX];
  ssize_t len = readlink("/proc/self/exe", exe_buf, sizeof(exe_buf) - 1);
  if (len > 0) {
    exe_buf[len] = '\0';
    std::string exe_path(exe_buf);
    size_t slash = exe_path.find_last_of('/');
    if (slash != std::string::npos) {
      std::string lib_path = exe_path.substr(0, slash) + "/lib/libmetadata_god.so";
      if (dlopen(lib_path.c_str(), RTLD_NOW | RTLD_LOCAL | RTLD_DEEPBIND) != nullptr) {
        return;
      }
    }
  }
  // Fallback to RPATH/LD_LIBRARY_PATH lookup if bundle layout differs.
  dlopen("libmetadata_god.so", RTLD_NOW | RTLD_LOCAL | RTLD_DEEPBIND);
#endif
}

}  // namespace

int main(int argc, char** argv) {
  // Must run before GTK/EGL/Flutter Impeller initialize Mesa so VirtualBox
  // VMSVGA SVGA3D guests safely fall back to llvmpipe without affecting any
  // physical Intel/AMD/NVIDIA GPU or multi-GPU passthrough system.
  ppplayer::MaybeEnableSvga3dSoftwareFallback();

  // Defense-in-depth: avoid auto-enabling RUST_BACKTRACE=1 in production while
  // preserving explicit user overrides (which are safe under RTLD_DEEPBIND).
  setenv("RUST_BACKTRACE", "0", 0);
  setenv("RUST_LIB_BACKTRACE", "0", 0);
  PreloadMetadataGodWithDeepbind();

  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
