#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
OUT_DIR="$SCRIPT_DIR/dist"
APP_BUNDLE="$OUT_DIR/rNotes.app"
BUNDLE_LIBS=0
INSTALL_APP=0
SIGN_IDENTITY="-"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --bundle-libs)
            BUNDLE_LIBS=1
            shift
            ;;
        --install)
            INSTALL_APP=1
            shift
            ;;
        --sign-identity)
            SIGN_IDENTITY="$2"
            shift 2
            ;;
        --out-dir)
            OUT_DIR="$2"
            APP_BUNDLE="$OUT_DIR/rNotes.app"
            shift 2
            ;;
        -h|--help)
            echo "Usage: $0 [--bundle-libs] [--install] [--sign-identity <id>] [--out-dir <dir>]"
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            exit 1
            ;;
    esac
done

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "Error: build_macos_app.sh must be run on macOS (detected: $(uname -s))." >&2
    exit 1
fi

# Detect Homebrew prefix (Apple Silicon vs Intel)
if [[ -d /opt/homebrew ]]; then
    BREW_PREFIX="/opt/homebrew"
elif [[ -d /usr/local/Homebrew ]] || [[ -x /usr/local/bin/brew ]]; then
    BREW_PREFIX="/usr/local"
else
    echo "Error: Homebrew not found. Install Homebrew first, then run:" >&2
    echo "  brew install pkg-config gtk4 poppler gstreamer gst-plugins-base gst-plugins-good gst-plugins-bad cairo pango" >&2
    exit 1
fi

export PATH="$BREW_PREFIX/bin:$HOME/.cargo/bin:$PATH"
export PKG_CONFIG_PATH="$BREW_PREFIX/lib/pkgconfig:$BREW_PREFIX/share/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"

for pkg in gtk4 poppler-glib gstreamer-1.0 pangocairo cairo; do
    if ! pkg-config --exists "$pkg"; then
        echo "Error: missing Homebrew pkg-config dependency '$pkg'." >&2
        echo "Run: brew install pkg-config gtk4 poppler gstreamer gst-plugins-base gst-plugins-good gst-plugins-bad gst-libav cairo pango" >&2
        exit 1
    fi
done

if [[ ! -f "$SCRIPT_DIR/rNotes.icns" ]]; then
    echo "Generating rNotes.icns..."
    python3 "$SCRIPT_DIR/generate_icns.py"
fi

echo "Building rNotes V0.61 release binary for macOS ($(uname -m))..."
cargo build --release --manifest-path "$REPO_ROOT/rust/Cargo.toml" -p rnotes-linux --bin rnotes

BIN_SRC="$REPO_ROOT/rust/target/release/rnotes"
if [[ ! -x "$BIN_SRC" ]]; then
    echo "Error: expected binary not found at $BIN_SRC" >&2
    exit 1
fi

echo "Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$SCRIPT_DIR/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$SCRIPT_DIR/rNotes.icns" "$APP_BUNDLE/Contents/Resources/rNotes.icns"
cp "$SCRIPT_DIR/com.rnotes.reminders.plist" "$APP_BUNDLE/Contents/Resources/com.rnotes.reminders.plist"
install -m 755 "$BIN_SRC" "$APP_BUNDLE/Contents/MacOS/rnotes"

if [[ "$BUNDLE_LIBS" -eq 1 ]]; then
    if ! command -v dylibbundler >/dev/null 2>&1; then
        echo "Error: --bundle-libs requires dylibbundler (brew install dylibbundler)." >&2
        exit 1
    fi
    echo "Bundling non-system dynamic libraries into Contents/Frameworks..."
    mkdir -p "$APP_BUNDLE/Contents/Frameworks"
    mv "$APP_BUNDLE/Contents/MacOS/rnotes" "$APP_BUNDLE/Contents/MacOS/rnotes-bin"
    dylibbundler -od -b \
        -x "$APP_BUNDLE/Contents/MacOS/rnotes-bin" \
        -d "$APP_BUNDLE/Contents/Frameworks/" \
        -p "@executable_path/../Frameworks/"
    cat > "$APP_BUNDLE/Contents/MacOS/rnotes" <<'WRAPPER'
#!/usr/bin/env bash
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export DYLD_FALLBACK_LIBRARY_PATH="$DIR/../Frameworks:/opt/homebrew/lib:/usr/local/lib${DYLD_FALLBACK_LIBRARY_PATH:+:$DYLD_FALLBACK_LIBRARY_PATH}"
exec "$DIR/rnotes-bin" "$@"
WRAPPER
    chmod 755 "$APP_BUNDLE/Contents/MacOS/rnotes"
fi

echo "Signing app bundle (identity: $SIGN_IDENTITY)..."
codesign --force --deep --sign "$SIGN_IDENTITY" \
    --entitlements "$SCRIPT_DIR/entitlements.plist" \
    "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "Built and verified: $APP_BUNDLE"

if [[ "$INSTALL_APP" -eq 1 ]]; then
    echo "Installing to /Applications/rNotes.app..."
    rm -rf /Applications/rNotes.app
    cp -R "$APP_BUNDLE" /Applications/rNotes.app
    echo "Installed /Applications/rNotes.app"
fi
