# DJ Clipper - Product Requirements Document

## Overview

DJ Clipper is a personal tool for extracting clips from SoundCloud DJ sets and adding them to Apple Music. It consists of an iOS app for capturing clip requests and a macOS script that processes them locally.

---

## Problem Statement

When listening to DJ sets on SoundCloud, there's no easy way to save specific segments (a great drop, a transition, a track ID) to your personal music library. Current options require manual desktop work with multiple tools, breaking the mobile listening flow.

---

## Solution

A two-part system:
1. **iOS app** - Lightweight form to queue clip requests, stored in iCloud Drive
2. **macOS script** - Runs on laptop open, processes queue, imports to Apple Music

No cloud backend required. Everything runs locally using iCloud Drive as the sync layer.

---

## User Flow

```
1. User hears a great moment in a SoundCloud set on iPhone
2. Copies the SoundCloud link
3. Opens DJ Clipper app
4. App auto-detects URL from clipboard
5. User enters start time, end time, and clip name
6. Taps "Queue Clip"
7. App writes request to iCloud Drive

[Later]

8. User opens MacBook
9. Script auto-runs on login
10. Processes all pending clip requests:
    - Downloads audio from SoundCloud
    - Extracts specified segment
    - Embeds cover art and metadata
    - Imports to Apple Music
    - Adds to "DJ Clips" playlist
11. User sees clips in Apple Music on all devices
```

---

## Components

### iOS App

**Purpose:** Capture clip requests and save to iCloud Drive

**Core Features:**
- Clipboard detection for SoundCloud URLs
- Input fields: start time, end time, clip name
- URL validation (must be soundcloud.com)
- Time format validation (MM:SS or HH:MM:SS)
- Write queue file to iCloud Drive
- View pending queue (optional v1.1)
- Delete/edit queued items (optional v1.1)

**Tech Stack:**
- Swift/SwiftUI (native iOS)
- iCloud Drive via FileManager
- No external dependencies

**UI Screens:**

1. **Main Screen**
   ```
   ┌─────────────────────────────────────┐
   │  DJ Clipper                         │
   ├─────────────────────────────────────┤
   │                                     │
   │  SoundCloud URL                     │
   │  ┌─────────────────────────────┐   │
   │  │ [auto-filled from clipboard]│   │
   │  └─────────────────────────────┘   │
   │                                     │
   │  Start Time        End Time        │
   │  ┌───────────┐    ┌───────────┐   │
   │  │  45:30    │    │  52:15    │   │
   │  └───────────┘    └───────────┘   │
   │                                     │
   │  Clip Name                         │
   │  ┌─────────────────────────────┐   │
   │  │ That insane drop            │   │
   │  └─────────────────────────────┘   │
   │                                     │
   │  ┌─────────────────────────────┐   │
   │  │        Queue Clip           │   │
   │  └─────────────────────────────┘   │
   │                                     │
   │  3 clips pending                   │
   │                                     │
   └─────────────────────────────────────┘
   ```

2. **Queue View (v1.1)**
   - List of pending clips
   - Swipe to delete
   - Tap to edit

**Data Model:**

Queue request saved as JSON file:
```json
{
  "id": "uuid-v4",
  "url": "https://soundcloud.com/artist/set-name",
  "startTime": "45:30",
  "endTime": "52:15",
  "clipName": "That insane drop",
  "createdAt": "2026-01-10T14:30:00Z"
}
```

**File Location:**
```
iCloud Drive/
  DJ Clipper/
    Queue/
      {uuid}.json
      {uuid}.json
    Processed/
      {uuid}.json (moved here after processing)
    Failed/
      {uuid}.json (moved here on error)
```

---

### macOS Processing Script

**Purpose:** Process queued clips and import to Apple Music

**Core Features:**
- Run automatically on user login
- Read all .json files from Queue folder
- Download audio from SoundCloud via yt-dlp
- Extract time segment via ffmpeg
- Embed metadata:
  - Title: user-provided clip name
  - Artist: from SoundCloud
  - Album: original set name from SoundCloud
  - Artwork: cover image from SoundCloud
- Import to Apple Music via AppleScript
- Add to "DJ Clips" playlist
- Move processed requests to Processed folder
- Handle errors gracefully (move to Failed folder)
- Desktop notification on completion

**Tech Stack:**
- Python 3 (or shell script)
- yt-dlp (SoundCloud download)
- ffmpeg (audio processing)
- mutagen (metadata tagging, optional)
- AppleScript (Music app integration)

**Dependencies:**
```bash
brew install yt-dlp ffmpeg python3
```

**Processing Steps:**

```
For each .json in Queue/:

1. Parse request
2. Download full audio + metadata:
   yt-dlp --embed-thumbnail --add-metadata \
          --output "temp/%(id)s.%(ext)s" \
          "{url}"

3. Extract clip:
   ffmpeg -i "temp/{id}.m4a" \
          -ss {startTime} -to {endTime} \
          -c copy \
          -map 0:a -map 0:v? \
          -disposition:v attached_pic \
          "temp/{id}_clip.m4a"

4. Update metadata (title = clipName):
   ffmpeg -i "temp/{id}_clip.m4a" \
          -metadata title="{clipName}" \
          -c copy \
          "output/{clipName}.m4a"

5. Import to Music + add to playlist:
   osascript -e '
     tell application "Music"
       set newTrack to add POSIX file "/path/to/clip.m4a"
       if not (exists playlist "DJ Clips") then
         make new playlist with properties {name:"DJ Clips"}
       end if
       duplicate newTrack to playlist "DJ Clips"
     end tell
   '

6. Move .json to Processed/
7. Clean up temp files
```

**Error Handling:**
- Invalid URL → Move to Failed/, log error
- Download fails → Retry once, then move to Failed/
- Time range invalid → Move to Failed/, log error
- Music import fails → Keep .m4a in output folder, move .json to Failed/

**Notifications:**
```bash
osascript -e 'display notification "3 clips imported to DJ Clips playlist" with title "DJ Clipper"'
```

**Auto-Run Setup:**

Option A - Login Item:
1. Save script as .app via Automator
2. System Settings → General → Login Items → Add app

Option B - LaunchAgent:
```xml
<!-- ~/Library/LaunchAgents/com.djclipper.process.plist -->
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.djclipper.process</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/local/bin/python3</string>
        <string>/Users/grayson/Scripts/dj-clipper/process.py</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>StandardOutPath</key>
    <string>/tmp/djclipper.log</string>
    <key>StandardErrorPath</key>
    <string>/tmp/djclipper.error.log</string>
</dict>
</plist>
```

---

## Technical Requirements

### iOS App
- iOS 16+ (for modern SwiftUI features)
- iCloud Drive enabled
- Permission: iCloud Drive access

### macOS Script
- macOS 12+ (Monterey or later)
- Homebrew packages: yt-dlp, ffmpeg
- Python 3.9+
- Music app (Apple Music subscription for sync, not required for local)
- iCloud Drive enabled and synced

---

## File System Structure

```
~/Library/Mobile Documents/com~apple~CloudDocs/
  DJ Clipper/
    Queue/              # Pending requests (.json)
    Processed/          # Completed requests (.json)
    Failed/             # Failed requests (.json)
    
~/Library/Application Support/DJ Clipper/
    temp/               # Working directory for downloads
    output/             # Final clips before import
    logs/               # Processing logs
```

---

## Edge Cases & Validation

| Case | Handling |
|------|----------|
| Start time > End time | Show error, don't save |
| End time > track length | Clip to end of track |
| Non-SoundCloud URL | Show error, don't save |
| Private/unavailable track | Move to Failed, notify |
| Duplicate clip name | Append number (e.g., "Drop 2") |
| Very long clip (>30 min) | Allow, but warn user |
| No internet on Mac | Skip processing, try next login |
| iCloud not synced | Wait for sync, timeout after 30s |

---

## Success Metrics

Personal tool, so metrics are simple:
- Clips successfully imported without manual intervention
- Total time from queue to playable in Apple Music (target: <5 min after opening Mac)
- Zero failed imports due to bugs (failed due to unavailable tracks is acceptable)

---

## Development Phases

### Phase 1: MVP (Weekend Build)
- [ ] iOS app: Basic form, write to iCloud
- [ ] Mac script: Process queue, import to Music
- [ ] Manual script trigger (not auto-run)

### Phase 2: Polish
- [ ] Auto-run on Mac login
- [ ] Desktop notifications
- [ ] iOS queue viewer
- [ ] Error handling improvements

### Phase 3: Nice-to-Have
- [ ] iOS widget for quick access
- [ ] Shortcut/Share extension (clip from SoundCloud app directly)
- [ ] Batch processing progress indicator
- [ ] Menu bar app showing queue status

---

## Open Questions

1. **Time input UX:** Free text (45:30) vs. picker wheels vs. slider?
2. **Playlist customization:** Always "DJ Clips" or let user choose?
3. **Duplicate detection:** Skip if same URL + times already processed?
4. **Retention policy:** Auto-delete Processed files after N days?

---

## Appendix: Sample Code Snippets

### iOS - Write to iCloud Drive

```swift
func saveClipRequest(_ request: ClipRequest) throws {
    let fileManager = FileManager.default
    
    guard let iCloudURL = fileManager.url(
        forUbiquityContainerIdentifier: nil
    )?.appendingPathComponent("Documents/DJ Clipper/Queue") else {
        throw ClipperError.iCloudUnavailable
    }
    
    // Create directory if needed
    try fileManager.createDirectory(
        at: iCloudURL,
        withIntermediateDirectories: true
    )
    
    let fileURL = iCloudURL.appendingPathComponent("\(request.id).json")
    let data = try JSONEncoder().encode(request)
    try data.write(to: fileURL)
}
```

### macOS - AppleScript Import

```applescript
on importToMusic(filePath, playlistName)
    tell application "Music"
        set newTrack to add (POSIX file filePath)
        
        if not (exists playlist playlistName) then
            make new playlist with properties {name:playlistName}
        end if
        
        duplicate newTrack to playlist playlistName
    end tell
end importToMusic
```

### macOS - Full Processing (Python)

```python
#!/usr/bin/env python3
import json
import subprocess
import os
from pathlib import Path

ICLOUD_BASE = Path.home() / "Library/Mobile Documents/com~apple~CloudDocs/DJ Clipper"
QUEUE_DIR = ICLOUD_BASE / "Queue"
PROCESSED_DIR = ICLOUD_BASE / "Processed"
TEMP_DIR = Path.home() / "Library/Application Support/DJ Clipper/temp"

def process_queue():
    TEMP_DIR.mkdir(parents=True, exist_ok=True)
    PROCESSED_DIR.mkdir(parents=True, exist_ok=True)
    
    for json_file in QUEUE_DIR.glob("*.json"):
        try:
            process_clip(json_file)
            json_file.rename(PROCESSED_DIR / json_file.name)
        except Exception as e:
            print(f"Failed: {json_file.name} - {e}")

def process_clip(json_path):
    with open(json_path) as f:
        req = json.load(f)
    
    # Download
    subprocess.run([
        "yt-dlp", "--embed-thumbnail", "--add-metadata",
        "-o", str(TEMP_DIR / "%(id)s.%(ext)s"),
        req["url"]
    ], check=True)
    
    # Find downloaded file
    # ... clip with ffmpeg, tag, import to Music
    
if __name__ == "__main__":
    process_queue()
```

---

## Version History

| Version | Date | Notes |
|---------|------|-------|
| 0.1 | 2026-01-10 | Initial PRD |