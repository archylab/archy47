#!/bin/bash
# What Archelon Shell is built from, as one hash: the installer, archelon-update, the USB
# image build and distro-dev rebuild the shell when it changes.
here=$(cd "$(dirname "$0")" && pwd)
{ cat "$here/../VERSION" "$here/build.sh"
  (cd "$here/src" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 cat); } 2>/dev/null | sha256sum | cut -c1-64
