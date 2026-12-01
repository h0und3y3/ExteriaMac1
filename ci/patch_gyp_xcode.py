#!/usr/bin/env python3
"""Port of Telegram/Patches/gyp.diff (written for the Python 2 era gyp) to
the Python 3 'gyp-next' Xcode generator.

Usage: patch_gyp_xcode.py <path to gyp-next checkout>

What it does (each step is asserted, so a changed upstream fails loudly):
  1. allows the extra target keys tdesktop's .gyp files use
     (mac_sandbox, mac_sandbox_development_team, mac_hardened_runtime);
  2. expands Xcode variables in extra rule inputs, like the original patch.
The cmake part of the original patch is not needed for the macOS build.
"""
import sys, os

root = sys.argv[1]
path = os.path.join(root, 'pylib', 'gyp', 'generator', 'xcode.py')
with open(path) as f:
    s = f.read()

# 1. keys
old = '''generator_additional_non_configuration_keys = [
    "ios_app_extension",'''
new = '''generator_additional_non_configuration_keys = [
    "mac_sandbox",
    "mac_sandbox_development_team",
    "mac_hardened_runtime",
    "ios_app_extension",'''
assert old in s, 'xcode.py: non-configuration keys block not found'
s = s.replace(old, new, 1)

# 2. extra rule inputs
old = '''            for group in groups:
                for item in rule.get(group, []):
                    pbxp.AddOrGetFileInRootGroup(item)
'''
new = '''            for group in groups:
                for item in rule.get(group, []):
                    concrete_item = ExpandXcodeVariables(item, rule_input_dict)
                    pbxp.AddOrGetFileInRootGroup(concrete_item)
'''
assert old in s, 'xcode.py: rule inputs loop not found'
s = s.replace(old, new, 1)

with open(path, 'w') as f:
    f.write(s)
print('patched', path)
