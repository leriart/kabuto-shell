# Kani Runtime

Kani lives in its own repository: <https://github.com/leriart/kani> (Rust fork
of the QML runtime, AGPL-3.0). Kabuto consumes it as a published release and
installs it into its own prefix (`<prefix>/opt/kabuto-kani/`, by default
`~/.local/opt/kabuto-kani`), never as `qs`/`kani` on the PATH and never by
replacing the system runtime. Uninstalling Kabuto removes that prefix
entirely.

## Runtime selection

| Variable | Values | Effect |
| --- | --- | --- |
| `KABUTO_RUNTIME` | `kani` (default) · `quickshell` | The launcher and IPC use Kani from its own prefix; `quickshell` forces the system C++ binary as an escape hatch. When the shell is already running, IPC follows the runtime of that live process, so a fallback to Quickshell keeps KGlobalAccel shortcuts working. |
| `KABUTO_RUNTIME_BIN` | path | Forces the exact executable path (wins over name resolution). |
| `KABUTO_KANI_BIN` | path | Forces the Kani path in the launcher. |
| `KABUTO_KANI_TARBALL` | path | Local Kani bundle installed by `packaging/user-bootstrap.sh` (with sibling `.sha256` or `KABUTO_KANI_SHA256`). |
| `KABUTO_KANI_URL` | URL | Kani release URL; defaults to the canonical GitHub release. |
| `KABUTO_KANI_SHA256` | hex | Expected bundle SHA-256; takes priority over the sibling `.sha256`. |
| `KABUTO_QSRS_VERSION` | version (default `0.1.29`) | Expected Kani bundle version. |
| `KANI_RHI` | `vulkan` (default) · `gl` | Shared QRhi backend. Vulkan is used by default and falls back to OpenGL ES with a warning if it cannot initialize; `gl` forces OpenGL. An explicit `QSG_RHI_BACKEND` overrides both. |
| `KANI_PER_WINDOW_GL` | `1` | Restores upstream one-GL-context-per-window mode (no shared RHI). Legacy alias: `QSRS_PER_WINDOW_GL`. |
| `KANI_AUTO_RECLAIM` / `KANI_AUTO_RECLAIM_SECOND` | seconds (default `25` / `90`) | Automatic passes of the same purge as `qs memory reclaim` to return the startup peak retained by jemalloc arenas. `"0"` or an invalid value disables each pass. Legacy aliases: `QSRS_AUTO_RECLAIM*`. |
| `KANI_NO_RECLAIM` | `1` | Disables all automatic memory reclaim. Legacy alias: `QSRS_NO_RECLAIM`. |
| `KANI_MAX_THREADS` | integer > 0 (default `4`) | Global `QThreadPool` cap before creating windows. Legacy alias: `QSRS_MAX_THREADS`. |
| `KANI_GPU_VENDOR` | PCI id (`0x10de`…) | Forces the vendor reported by the `kani gpu:` probe (normally read from `/sys/class/drm`). Legacy alias: `QSRS_GPU_VENDOR`. |
| `KANI_RHI_BACKEND` | integer or name | Selects the physical device on multi-GPU systems (index from `QRhi::enumerateAdapters(Vulkan)` or device name). |

Without Kani's own prefix, the launcher honestly falls back to the
`quickshell` on the PATH so the shell still starts. Duplicate-instance
protection accepts both binaries (`quickshell`, `qs`, `kani`) so an instance
of one runtime blocks the other.

## Where the bundle comes from

`packaging/user-bootstrap.sh` (`user_qs_rs`) resolves the source in this order:

1. `KABUTO_KANI_TARBALL` (local path, verified with SHA-256);
2. `dist/kani-<version>-x86_64.tar.gz` from the repository (local cache; not
   present in clean installs);
3. the published GitHub release:
   `https://github.com/leriart/kani/releases/download/v<version>/kani-<version>-x86_64.tar.gz`
   (or `KABUTO_KANI_URL`), downloaded with `curl`/`wget` to a temporary file
   and verified with SHA-256 (`KABUTO_KANI_SHA256` or the sibling `.sha256`
   from the release). If the network fails, it warns and continues to step 4;
4. compiling from a Kani checkout (`KANI_REPO_DIR`, `~/.local/src/kani`, or
   `../kani` next to this repository) with `scripts/build-kani.sh` if `cargo`
   and Qt are available (`QT_DIR` or the user toolchain). Without any of these,
   it warns and the launcher falls back to `quickshell`.

The bootstrap compares the version installed in the prefix (declared by its
`SOURCES`, or read from the binary if missing) with `KABUTO_QSRS_VERSION`: if
it matches, nothing is touched; if it differs, the bundle is reinstalled in
that prefix. The replacement keeps the previous prefix in `<prefix>-prev` and
restores it if the new one is not usable. Without this check, an old prefix
(for example 0.1.25 without touch masks reapplied at any scale) survived a pin
bump and touch stopped working in the notch and outer catchers.

## Building the bundle from a checkout

The build runs in user space, without `sudo`, using the toolchain in
`~/.local/opt/kabuto-kani-toolchain/` and Qt 6.12.1 with private headers:

```sh
scripts/build-kani.sh            # bundle + .sha256 in dist/
QT_DIR=/path/to/qt scripts/build-kani.sh /other/output
```

`scripts/build-kani.sh` is a thin wrapper: it locates the Kani tree
(`KANI_REPO_DIR`, `../kani`, `~/.local/src/kani`, or
`$XDG_CACHE_HOME/kabuto/kani-src`; if none exists and `KANI_GIT_URL` is set,
it clones the remote default branch there) and delegates to its
`scripts/bundle.sh`, which produces `kani-<version>-x86_64.tar.gz` with its own
Qt. CPU tuning of the binary can optionally be adjusted with
`KANI_TARGET_CPU` (see the script header).

**Distro Qt as QT_DIR**: if the system already ships Qt 6.12 with private
headers (for example Arch: `QT_DIR=/usr`), `bundle.sh` resolves plugins, QML,
and libraries through `qmake -query` and packages the same way as with the aqt
toolchain. The resulting bundle links **that** Qt: when the distro updates Qt,
rebuild it with `scripts/build-kani.sh`. The dedicated aqt toolchain remains
the recommended path for portable builds.

The prefix is derived the same way in bootstrap, launcher, IPC, and
uninstaller: `dirname "${XDG_BIN_HOME:-$HOME/.local/bin}"`.

For manual development builds, use the Kani checkout:

```sh
cd "$KANI_REPO_DIR"   # or ../kani, ~/.local/src/kani
cargo build -p kani
scripts/test.sh            # isolated QMLs (offscreen); exit 77 = skip
scripts/test.sh tests/qml/idleinhibitor.qml
```

## Measuring resource use

`scripts/bench-kani.sh` (wrapper around `scripts/bench-kani.py`) samples a
Kani process by reading `/proc`: RSS/PSS/HWM, threads, CPU percentage, top
threads, and video/image file descriptors (to detect duplicated decoding). It
requires no root or external dependencies:

```sh
scripts/bench-kani.sh --service kabuto-shell.service --seconds 8 \
    --json-out /tmp/kani-bench.json
scripts/bench-kani.sh --pid 1234 --seconds 5
```

Always compare release against the original runtime with the same Kabuto
configuration (same wallpaper, screens, and session) and windows of at least
8 s.

## Status and known limits

- Kabuto QML runs unchanged; Kani patches are runtime-level (protocols, IPC,
  shared rendering, caches, and memory management). Details live in the Kani
  repository.
- KWin does not expose `ext-workspace-v1` or foreign-toplevel: Kabuto resolves
  workspaces and windows through its Go bridge (`kabuto-wm`/`kabutodesktops`).
- Without `zwp_idle_inhibit_manager_v1` the inhibitor exists but does not
  inhibit (warning in the log), as on wlroots without the protocol.
- `kani` tracks Quickshell 0.3.2; later upstream APIs are not available until
  ported. License: AGPL-3.0 (see the Kani repository).
- Kani 0.1.29 includes the pure-Rust `qml-syntax` parser and the initial
  `qml-runtime` headless engine; Qt 6 remains the production runtime for the
  shell.
