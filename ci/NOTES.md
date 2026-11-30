# CI notes (UNTESTED first iteration)
* Add repo secrets API_ID / API_HASH (https://my.telegram.org). Auto-update and Crashpad are disabled.
* Run "macOS build" workflow manually. Dependencies are cached after the first success.
* Expect to iterate: Qt 5.6.2, FFmpeg 3.4 and OpenSSL 1.0.2 against a modern Xcode may need extra patches. Send build logs.
* Sanity-check first: install the official v1.8.15 for OS X 10.8/10.9 from telegram.org and confirm login + 2FA work on today's servers.
* libc++/libc++abi 17 are built for 10.8 and linked statically (-nostdlib++), so the app doesn't rely on the old system libc++ of 10.9. std::filesystem is disabled in that libc++ (needs 10.15+).
* The workflow fails if the binary has LC_BUILD_VERSION (dyld on 10.9 can't load such binaries).
