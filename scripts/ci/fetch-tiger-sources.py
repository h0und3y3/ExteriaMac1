#!/usr/bin/env python3
"""Download and unpack the checksum-pinned sources used by bootstrap-tiger.sh.

Usage: fetch-tiger-sources.py OUTPUT_DIRECTORY [ppc|i386|x86_64]

ppc and i386 (the default) need the whole Tiger toolchain input set. x86_64
builds against the 10.5 SDK installed by bootstrap-x86_64-toolchain.sh, so it
skips the Tiger SDK and Csu.
"""
import hashlib
from pathlib import Path
import re
import sys
import tarfile
import urllib.request


SCRIPT_DIR = Path(__file__).resolve().parent

STATIC_SOURCES = (
    ("Csu-Csu-58", ".tar.gz",
     "https://codeload.github.com/apple-oss-distributions/Csu/tar.gz/refs/tags/Csu-58",
     "868defae7abb4cba7fc7d0246d6f70764016993d719659f6c880089d2a1edd91"),
    ("MacOSX10.4u.sdk", ".tar.xz",
     "https://github.com/phracker/MacOSX-SDKs/releases/download/11.3/MacOSX10.4u.sdk.tar.xz",
     "d28276ce6b0f14af30f3bfdc171f8ef4033652da593578568f8be189506c1021"),
    ("gcc-14-branch-gcc-14.2-darwin-r2", ".tar.gz",
     "https://codeload.github.com/iains/gcc-14-branch/tar.gz/refs/tags/gcc-14.2-darwin-r2",
     "23c2a1b2ce01e9d51948339869453229173c6889758137e7e517b545ae8bfc02"),
    ("openssl-1.1.1w", ".tar.gz",
     "https://github.com/openssl/openssl/releases/download/OpenSSL_1_1_1w/openssl-1.1.1w.tar.gz",
     "cf3098950cb4d853ad95c0841f1f9c6d3dc102dccfcacd521d93925208b76ac8"),
    ("zlib-1.3.1", ".tar.gz", "https://zlib.net/fossils/zlib-1.3.1.tar.gz",
     "9a93b2b7dfdac77ceba5a558a580e74667dd6fede4585b91eefb60f03b72df23"),
    ("curl-8.13.0", ".tar.xz", "https://curl.se/download/curl-8.13.0.tar.xz",
     "4a093979a3c2d02de2fbc00549a32771007f2e78032c6faa5ecd2f7a9e152025"),
    ("ffmpeg-8.0", ".tar.xz", "https://ffmpeg.org/releases/ffmpeg-8.0.tar.xz",
     "b2751fccb6cc4c77708113cd78b561059b6fa904b24162fa0be2d60273d27b8e"),
)

# Inputs for the x86_64 dependency stack (OS X 10.5 and later, including Mavericks).
X86_64_SOURCES = {"gcc-14-branch-gcc-14.2-darwin-r2", "openssl-1.1.1w", "zlib-1.3.1",
                  "curl-8.13.0", "ffmpeg-8.0"}


def read_tdlib_pin():
    values = {}
    for line in (SCRIPT_DIR / "tdlib-version.sh").read_text().splitlines():
        match = re.fullmatch(r"TELEGRAM_PPC_TDLIB_([A-Z0-9_]+)=([0-9A-Za-z.]*)", line.strip())
        if match:
            values[match.group(1)] = match.group(2)
    for key in ("VERSION", "COMMIT", "LAYER"):
        if not values.get(key):
            raise RuntimeError(f"tdlib-version.sh does not define TELEGRAM_PPC_TDLIB_{key}")
    if not re.fullmatch(r"[0-9a-f]{40}", values["COMMIT"]):
        raise RuntimeError("TELEGRAM_PPC_TDLIB_COMMIT must be a full 40-character commit hash")
    return values


def sources_for(arch, pin):
    tdlib = ("td-" + pin["COMMIT"], ".tar.gz",
             "https://codeload.github.com/tdlib/td/tar.gz/" + pin["COMMIT"],
             pin.get("SHA256") or None)
    static = [source for source in STATIC_SOURCES if arch != "x86_64" or source[0] in X86_64_SOURCES]
    return static + [tdlib]


def digest(path):
    with path.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def verify_tdlib_source(source_dir, pin):
    """Make sure the unpacked tree really is the pinned TDLib revision."""
    cmake_lists = (source_dir / "CMakeLists.txt").read_text()
    version = re.search(r"project\(TDLib\s+VERSION\s+([0-9.]+)", cmake_lists)
    layer = re.search(r"MTPROTO_LAYER\s*=\s*([0-9]+)",
                      (source_dir / "td/telegram/Version.h").read_text())
    if not version or version.group(1) != pin["VERSION"]:
        raise RuntimeError(f"Unexpected TDLib version {version and version.group(1)}; expected {pin['VERSION']}")
    if not layer or layer.group(1) != pin["LAYER"]:
        raise RuntimeError(f"Unexpected TDLib API layer {layer and layer.group(1)}; expected {pin['LAYER']}")


def fetch(root, arch):
    pin = read_tdlib_pin()
    tdlib_name = "td-" + pin["COMMIT"]
    cache = root / "downloads"
    source_root = root / "src"
    cache.mkdir(parents=True, exist_ok=True)
    source_root.mkdir(parents=True, exist_ok=True)
    for name, extension, url, checksum in sources_for(arch, pin):
        archive = cache / (name + extension)
        if not archive.exists() or (checksum and digest(archive) != checksum):
            temporary = archive.with_suffix(archive.suffix + ".tmp")
            print("Downloading", url, flush=True)
            with urllib.request.urlopen(url, timeout=120) as response, temporary.open("wb") as output:
                while block := response.read(1024 * 1024):
                    output.write(block)
            if checksum and digest(temporary) != checksum:
                raise RuntimeError(f"Source checksum mismatch: {url}")
            temporary.replace(archive)
        if name == tdlib_name and not checksum:
            print(f"{archive.name} sha256={digest(archive)} (set TELEGRAM_PPC_TDLIB_SHA256 to pin it)", flush=True)
        if not (source_root / name / ".sailplane-source").exists():
            def source_filter(member, destination):
                if name.endswith(".sdk") and member.issym() and member.linkname.startswith("/"):
                    # Host-only Java and local framework links are not SDK inputs.
                    return None
                return tarfile.data_filter(member, destination)

            with tarfile.open(archive) as source:
                source.extractall(source_root, filter=source_filter)
            (source_root / name / ".sailplane-source").touch()
        if name == tdlib_name:
            verify_tdlib_source(source_root / name, pin)


if __name__ == "__main__":
    if len(sys.argv) not in (2, 3) or (len(sys.argv) == 3 and sys.argv[2] not in ("ppc", "i386", "x86_64")):
        sys.exit(__doc__)
    fetch(Path(sys.argv[1]).resolve(), sys.argv[2] if len(sys.argv) == 3 else "ppc")
