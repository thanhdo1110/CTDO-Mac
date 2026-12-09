#!/bin/bash
set -e

echo ""
echo "╔══════════════════════════════════════════╗"
echo "║   CTDO — CTDOTEAM (Dev by dothanh1110)   ║"
echo "╚══════════════════════════════════════════╝"
echo ""

# ── Step 0: Terminate existing instances ──
if [ "$CI" != "true" ] && [ "$1" != "--no-run" ]; then
    echo "🛑 Stopping any running instances..."
    pkill -9 CTDO 2>/dev/null || true
    pkill -9 HyperMac 2>/dev/null || true
    pkill -9 DisplayControl 2>/dev/null || true
    sleep 0.5
fi

# ── Step 1: Build (Default: Apple Silicon chip M / Optional: --universal) ──
BUILD_UNIVERSAL=false
for arg in "$@"; do
    if [ "$arg" = "--universal" ]; then
        BUILD_UNIVERSAL=true
    fi
done

if [ "$BUILD_UNIVERSAL" = "true" ]; then
    echo "🔨 Building HyperMac (Release - Universal 2: arm64 + x86_64)..."
    mkdir -p .build/bin_arm64 .build/bin_x86_64 .build/release
    echo "  -> Compiling arm64 (Apple Silicon)..."
    swift build -c release --triple arm64-apple-macosx >/dev/null 2>&1 || swift build -c release
    if [ -f ".build/out/Products/Release/HyperMac" ]; then
        cp .build/out/Products/Release/HyperMac .build/bin_arm64/HyperMac
    elif [ -f ".build/release/HyperMac" ]; then
        cp .build/release/HyperMac .build/bin_arm64/HyperMac
    fi

    echo "  -> Compiling x86_64 (Intel)..."
    swift build -c release --triple x86_64-apple-macosx >/dev/null 2>&1 || true
    if [ -f ".build/out/Products/Release/HyperMac" ]; then
        cp .build/out/Products/Release/HyperMac .build/bin_x86_64/HyperMac
    fi

    BINARY=".build/release/HyperMac"
    if [ -f ".build/bin_arm64/HyperMac" ] && [ -f ".build/bin_x86_64/HyperMac" ]; then
        echo "  -> Merging with lipo (Universal 2)..."
        lipo -create .build/bin_arm64/HyperMac .build/bin_x86_64/HyperMac -output "$BINARY"
    elif [ -f ".build/bin_arm64/HyperMac" ]; then
        cp .build/bin_arm64/HyperMac "$BINARY"
    fi
else
    echo "⚡ Building HyperMac (Tốc độ cao - Chip M: M1/M2/M3/M4)..."
    swift build -c release
    BINARY=".build/release/HyperMac"
fi

if [ ! -f "$BINARY" ]; then
    echo "❌ Build failed – binary not found."
    exit 1
fi
echo "✅ Build succeeded: $(file "$BINARY")"

# ── Step 2: Create .app bundle ──
APP_NAME="CTDO"
BUILD_DIR="build"
APP_DIR="${BUILD_DIR}/${APP_NAME}.app"
CONTENTS="${APP_DIR}/Contents"
MACOS="${CONTENTS}/MacOS"
RESOURCES="${CONTENTS}/Resources"

echo "📦 Creating ${APP_NAME}.app bundle..."
rm -rf "${BUILD_DIR}"
mkdir -p "${MACOS}" "${RESOURCES}"

cp "$BINARY" "${MACOS}/${APP_NAME}"

# Copy Resources (AppIcon.icns, ctdo_logo.png, menubar_icon*.png, cover.jpg, SMC tools, etc.)
if [ -d "Resources" ]; then
    echo "🎨 Copying CTDO brand assets & SMC tools..."
    cp -R Resources/* "${RESOURCES}/"
    chmod +x "${RESOURCES}/smc" "${RESOURCES}/displaycontrol-power" "${RESOURCES}/install-helper.sh" 2>/dev/null || true
fi
if [ -f "LICENSE" ]; then
    cp "LICENSE" "${RESOURCES}/LICENSE"
fi

# Info.plist — LSUIElement hides dock icon (menu-bar only)
cat > "${CONTENTS}/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>CTDO</string>
    <key>CFBundleIdentifier</key>
    <string>com.opensource.hypermac</string>
    <key>CFBundleName</key>
    <string>CTDO</string>
    <key>CFBundleDisplayName</key>
    <string>CTDO</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleVersion</key>
    <string>1.9.8</string>
    <key>CFBundleShortVersionString</key>
    <string>1.9.8</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 CTDOTEAM — Dev by dothanh1110.</string>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>CTDO sử dụng Bluetooth để tự động ngắt kết nối khi gập nắp máy (Sleep Guard), giúp chống tụt pin và chống nóng máy khi ngủ.</string>
    <key>NSBluetoothPeripheralUsageDescription</key>
    <string>CTDO quản lý nguồn Bluetooth khi máy Mac vào chế độ ngủ để tiết kiệm pin.</string>
    <key>NSScreenCaptureUsageDescription</key>
    <string>CTDO cần quyền ghi màn hình để hiển thị ảnh xem trước các cửa sổ trong trình chuyển đổi Alt+Tab và chụp màn hình.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>CTDO sử dụng AppleEvents để điều khiển các ứng dụng và màn hình.</string>
</dict>
</plist>
PLIST

# ── Step 3: Code sign ──
# Dùng chứng chỉ self-signed cố định nếu có (scripts/setup-signing-identity.sh).
# Ký ad-hoc tạo cdhash mới mỗi lần build → macOS thu hồi quyền Accessibility
# sau mỗi lần rebuild. Identity cố định giữ nguyên Designated Requirement.
SIGN_IDENTITY="${HYPERMAC_SIGN_IDENTITY:-HyperMac Self-Signed}"
SIGN_KEYCHAIN="${HYPERMAC_SIGN_KEYCHAIN:-}"
FIND_ARGS=()
if [[ -n "${SIGN_KEYCHAIN}" ]]; then
    FIND_ARGS=("${SIGN_KEYCHAIN}")
fi
# Không dùng -v: trên runner CI, cert tự ký không được trust nên -v (valid only)
# sẽ báo 0 identity dù vẫn ký được. codesign chỉ cần identity + private key.
if security find-identity -p codesigning "${FIND_ARGS[@]}" 2>/dev/null | grep -qF "${SIGN_IDENTITY}"; then
    echo "🔏 Code signing (${SIGN_IDENTITY})..."
    CODESIGN_ARGS=(--force --deep --sign "${SIGN_IDENTITY}" --identifier "com.opensource.hypermac")
    if [[ -n "${SIGN_KEYCHAIN}" ]]; then
        CODESIGN_ARGS+=(--keychain "${SIGN_KEYCHAIN}")
    fi
    codesign "${CODESIGN_ARGS[@]}" "${APP_DIR}"
else
    echo "🔏 Code signing (ad-hoc — quyền Accessibility sẽ mất sau mỗi lần build)..."
    echo "   → Chạy ./scripts/setup-signing-identity.sh một lần để hết bị."
    codesign --force --deep --sign - --identifier "com.opensource.hypermac" "${APP_DIR}" 2>/dev/null || true
fi

# ── Step 3.1: Create release zip package ──
echo "📦 Packaging ${BUILD_DIR}/${APP_NAME}.zip for distribution..."
COPYFILE_DISABLE=1 ditto -c -k --norsrc --keepParent "${APP_DIR}" "${BUILD_DIR}/${APP_NAME}.zip"
echo "✅ Package created: ${BUILD_DIR}/${APP_NAME}.zip"

# ── Step 3.2: Create release DMG package ──
echo "📀 Packaging ${BUILD_DIR}/${APP_NAME}.dmg for distribution..."
DMG_TEMP="${BUILD_DIR}/dmg_temp"
rm -rf "${DMG_TEMP}" "${BUILD_DIR}/${APP_NAME}.dmg"
mkdir -p "${DMG_TEMP}"
cp -R "${APP_DIR}" "${DMG_TEMP}/"
ln -s /Applications "${DMG_TEMP}/Applications"
hdiutil create -volname "${APP_NAME}" -srcfolder "${DMG_TEMP}" -ov -format UDZO "${BUILD_DIR}/${APP_NAME}.dmg" >/dev/null 2>&1 || true
rm -rf "${DMG_TEMP}"
if [ -f "${BUILD_DIR}/${APP_NAME}.dmg" ]; then
    echo "✅ Package created: ${BUILD_DIR}/${APP_NAME}.dmg"
fi

if [ "$CI" = "true" ] || [ "$1" = "--no-run" ]; then
    echo "📦 CI build completed. Artifacts are ready at: ${BUILD_DIR}/${APP_NAME}.zip & ${BUILD_DIR}/${APP_NAME}.dmg"
    exit 0
fi

# ── Step 4: Install to /Applications/ ──
echo "🚀 Installing to /Applications/${APP_NAME}.app..."
pkill -9 CTDO 2>/dev/null || true
pkill -9 HyperMac 2>/dev/null || true
pkill -9 DisplayControl 2>/dev/null || true
sleep 0.3
rm -rf "/Applications/${APP_NAME}.app"
cp -R "${APP_DIR}" "/Applications/${APP_NAME}.app"
rm -rf /Applications/HyperMac.app 2>/dev/null || true
rm -rf /Applications/DisplayControl.app 2>/dev/null || true

# ── Step 5: Launch ──
echo "▶️ Launching /Applications/${APP_NAME}.app..."
open "/Applications/${APP_NAME}.app"

sleep 1
PID=$(pgrep -x "${APP_NAME}" || true)
if [ -n "$PID" ]; then
    echo "✅ ${APP_NAME} is running with PID: $PID"
else
    echo "⚠️ ${APP_NAME} not detected yet, please check Console."
fi

echo ""
echo "══════════════════════════════════════════"
echo "  ✅  CTDO (CTDOTEAM) updated & running!"
echo "══════════════════════════════════════════"
echo ""
