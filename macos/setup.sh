#!/bin/bash
# DJ Clipper - macOS Setup Script

set -e

echo "=== DJ Clipper Setup ==="
echo

# Check for Homebrew
if ! command -v brew &> /dev/null; then
    echo "Homebrew not found. Please install it first:"
    echo "  /bin/bash -c \"\$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\""
    exit 1
fi

# Install dependencies
echo "Installing dependencies..."
brew install yt-dlp ffmpeg

# Create iCloud directories
echo "Creating iCloud directories..."
ICLOUD_BASE="$HOME/Library/Mobile Documents/com~apple~CloudDocs/DJ Clipper"
mkdir -p "$ICLOUD_BASE/Queue"
mkdir -p "$ICLOUD_BASE/Processed"
mkdir -p "$ICLOUD_BASE/Failed"

# Create local directories
echo "Creating local directories..."
LOCAL_BASE="$HOME/Library/Application Support/DJ Clipper"
mkdir -p "$LOCAL_BASE/temp"
mkdir -p "$LOCAL_BASE/output"
mkdir -p "$LOCAL_BASE/logs"

# Make script executable
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
chmod +x "$SCRIPT_DIR/process.py"

# Install LaunchAgent
echo "Installing LaunchAgent..."
PLIST_SRC="$SCRIPT_DIR/com.djclipper.process.plist"
PLIST_DST="$HOME/Library/LaunchAgents/com.djclipper.process.plist"

# Update plist with correct path
sed "s|/Users/graysonmcneish/track-extractor/macos|$SCRIPT_DIR|g" "$PLIST_SRC" > "$PLIST_DST"

# Load LaunchAgent
launchctl unload "$PLIST_DST" 2>/dev/null || true
launchctl load "$PLIST_DST"

echo
echo "=== Setup Complete ==="
echo
echo "The processing script will now run automatically when you log in."
echo "To run it manually: python3 $SCRIPT_DIR/process.py"
echo
echo "Next steps:"
echo "1. Open the iOS project in Xcode (ios/DJClipper)"
echo "2. Enable iCloud capability in Xcode"
echo "3. Build and run on your iPhone"
