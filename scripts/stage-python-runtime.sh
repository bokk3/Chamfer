#!/usr/bin/env bash
set -euo pipefail

root=/runtime
install -d "$root/usr/local/bin" "$root/usr/local/lib" "$root/usr/share/fonts/truetype" /app/data
cp /usr/local/bin/python3.12 "$root/usr/local/bin/"
ln -s python3.12 "$root/usr/local/bin/python3"
ln -s python3.12 "$root/usr/local/bin/python"
cp -a /usr/local/lib/python3.12 "$root/usr/local/lib/"
rm -rf "$root/usr/local/lib/python3.12/ensurepip" "$root/usr/local/lib/python3.12/site-packages"
cp -a /usr/share/fonts/truetype/dejavu "$root/usr/share/fonts/truetype/"

# Preserve sonames for system libraries. The distroless CC base provides glibc and libstdc++.
find /usr/local/lib/python3.12 /app/backend/.venv/lib -type f \( -name '*.so' -o -name '*.so.*' \)   -exec ldd {} \; > /tmp/chamfer-runtime-ldd
ldd /usr/local/bin/python3.12 /usr/local/lib/libpython3.12.so.1.0 >> /tmp/chamfer-runtime-ldd
cp -L /usr/local/lib/libpython3.12.so.1.0 "$root/usr/local/lib/"
awk '$2 == "=>" && $3 ~ /^\/(usr\/)?lib\// { print $3 }' /tmp/chamfer-runtime-ldd | sort -u |
  while IFS= read -r library; do
    case "${library##*/}" in
      ld-linux*|libc.so.*|libm.so.*|libdl.so.*|libpthread.so.*|librt.so.*|libstdc++.so.*|libgcc_s.so.*) continue ;;
    esac
    cp -L "$library" "$root/usr/local/lib/"
  done
