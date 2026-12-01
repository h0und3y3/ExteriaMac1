#!/usr/bin/env python3
"""Adjust the fetched submodules for the modern toolchain.
Usage: patch-submodules.py <repo root>
"""
import sys, os
root = sys.argv[1]

# libtgvoip has its own gyp which does not include common/mac.gypi:
# give it the same libc++ and warning flags as every other target.
p = os.path.join(root, 'Telegram/ThirdParty/libtgvoip/libtgvoip.gyp')
s = open(p).read()
if 'nostdinc++\', \'-isystem\'' not in s:
    old = """                    'MACOSX_DEPLOYMENT_TARGET': '10.8',
                    'CLANG_CXX_LIBRARY': 'libc++',
                  },"""
    new = """                    'MACOSX_DEPLOYMENT_TARGET': '10.8',
                    'CLANG_CXX_LIBRARY': 'libc++',
                    'OTHER_CPLUSPLUSFLAGS': [
                      '-nostdinc++', '-isystem', '/usr/local/libcxx/include/c++/v1',
                      '-D_LIBCPP_DISABLE_AVAILABILITY',
                      '-D_LIBCPP_ENABLE_CXX17_REMOVED_UNARY_BINARY_FUNCTION',
                      '-D_LIBCPP_ENABLE_CXX17_REMOVED_FEATURES',
                      '-Wno-error', '-Wno-deprecated-declarations',
                      '-Wno-c++11-narrowing',
                    ],
                    'OTHER_CFLAGS': [
                      '-Wno-error', '-Wno-implicit-function-declaration',
                      '-Wno-int-conversion', '-Wno-incompatible-pointer-types',
                    ],
                  },"""
    assert old in s, 'libtgvoip.gyp: mac block not found'
    s = s.replace(old, new, 1)
    # opus headers live in Libraries/opus/include (see the include_dirs)
    open(p, 'w').write(s)
print('submodules patched')
