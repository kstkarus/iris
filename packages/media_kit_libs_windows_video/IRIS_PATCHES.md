# Iris Windows media libraries

This is `media_kit_libs_windows_video` 1.0.11 from pub.dev; its MIT license is
included. The plugin registration and ANGLE libraries are unchanged.

`windows/CMakeLists.txt` downloads the LGPL x86-64 libmpv archive from
[kstkarus/iris-deps libmpv-windows-20261101](https://github.com/kstkarus/iris-deps/releases/tag/libmpv-windows-20261101)
(a permanent mirror of upstream `zhongfly/mpv-winbuild 2026-11-01-914a11c30c`,
whose daily releases expire after 30 days), verified against its SHA-256. The
archive contains the DLL, import library and matching mpv headers. A version
stamp ensures that an existing build replaces the previous native library
instead of keeping the old FFmpeg in a nonempty cache directory. Header files
are also copied into the layout expected by `media_kit_video`.

This replaces the upstream September 2023 library, which reports FFmpeg 6.0
and corrupts H.264 packets when resuming Alloha's fragmented MP4 streams.
