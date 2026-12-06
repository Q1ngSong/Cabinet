# Shared local build paths. Source after setting cabinet_root.
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$cabinet_root/.build/module-cache}"
export SWIFTPM_MODULECACHE_OVERRIDE="${SWIFTPM_MODULECACHE_OVERRIDE:-$CLANG_MODULE_CACHE_PATH}"

# Some CLT updates leave a Swift 5 private PackageDescription interface beside the
# Swift 6 public interface and library. Shadow only that inconsistent module locally.
if [ -z "${SWIFT_EXEC:-}" ]; then
    cabinet_compiler=$(xcrun --find swiftc)
    cabinet_interfaces="$(dirname "$cabinet_compiler")/../lib/swift/pm/ManifestAPI/PackageDescription.swiftmodule"
    cabinet_arch=$(uname -m)
    cabinet_private="$cabinet_interfaces/$cabinet_arch-apple-macos.private.swiftinterface"
    cabinet_public="$cabinet_interfaces/$cabinet_arch-apple-macos.swiftinterface"
    if [ -f "$cabinet_private" ] && [ -f "$cabinet_public" ] && \
       ! grep -q 'swiftLanguageModes' "$cabinet_private" && grep -q 'swiftLanguageModes' "$cabinet_public"; then
        export CABINET_SWIFTC="$cabinet_compiler"
        export CABINET_MANIFEST_LIBRARY="$cabinet_root/.build/toolchain/ManifestAPI"
        mkdir -p "$CABINET_MANIFEST_LIBRARY/PackageDescription.swiftmodule"
        cp "$cabinet_public" "$CABINET_MANIFEST_LIBRARY/PackageDescription.swiftmodule/"
        export SWIFT_EXEC="$cabinet_root/.build/toolchain/swiftc"
        cat > "$SWIFT_EXEC" <<'COMPILER'
#!/bin/sh
exec "$CABINET_SWIFTC" -I "$CABINET_MANIFEST_LIBRARY" "$@"
COMPILER
        chmod +x "$SWIFT_EXEC"
    fi
fi
