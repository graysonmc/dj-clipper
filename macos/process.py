#!/usr/bin/env python3
"""
DJ Clipper - macOS Processing Script

Processes queued clip requests from iCloud Drive and imports them to Apple Music.
"""

import json
import subprocess
import os
import shutil
import glob
import re
from pathlib import Path
from datetime import datetime
from typing import Optional

# Paths
ICLOUD_BASE = Path.home() / "Library/Mobile Documents/com~apple~CloudDocs/DJ Clipper"
QUEUE_DIR = ICLOUD_BASE / "Queue"
PROCESSED_DIR = ICLOUD_BASE / "Processed"
FAILED_DIR = ICLOUD_BASE / "Failed"

LOCAL_BASE = Path.home() / "Library/Application Support/DJ Clipper"
TEMP_DIR = LOCAL_BASE / "temp"
OUTPUT_DIR = LOCAL_BASE / "output"
LOG_DIR = LOCAL_BASE / "logs"

PLAYLIST_NAME = "DJ Clips"


def setup_directories():
    """Create all required directories."""
    for directory in [QUEUE_DIR, PROCESSED_DIR, FAILED_DIR, TEMP_DIR, OUTPUT_DIR, LOG_DIR]:
        directory.mkdir(parents=True, exist_ok=True)


def log(message: str):
    """Log a message with timestamp."""
    timestamp = datetime.now().isoformat()
    log_line = f"[{timestamp}] {message}"
    print(log_line)

    log_file = LOG_DIR / f"{datetime.now().strftime('%Y-%m-%d')}.log"
    with open(log_file, "a") as f:
        f.write(log_line + "\n")


def notify(title: str, message: str):
    """Send a macOS notification."""
    subprocess.run([
        "osascript", "-e",
        f'display notification "{message}" with title "{title}"'
    ], capture_output=True)


def parse_time(time_str: str) -> int:
    """Convert time string (MM:SS or HH:MM:SS) to seconds."""
    parts = time_str.strip().split(":")
    if len(parts) == 2:
        return int(parts[0]) * 60 + int(parts[1])
    elif len(parts) == 3:
        return int(parts[0]) * 3600 + int(parts[1]) * 60 + int(parts[2])
    raise ValueError(f"Invalid time format: {time_str}")


def format_time_ffmpeg(seconds: int) -> str:
    """Format seconds as HH:MM:SS for ffmpeg."""
    hours = seconds // 3600
    minutes = (seconds % 3600) // 60
    secs = seconds % 60
    return f"{hours:02d}:{minutes:02d}:{secs:02d}"


def sanitize_filename(name: str) -> str:
    """Remove/replace characters that aren't safe for filenames."""
    # Replace problematic characters
    name = re.sub(r'[<>:"/\\|?*]', '', name)
    name = name.strip()
    return name[:200]  # Limit length


def download_audio(url: str, output_path: Path) -> Optional[Path]:
    """Download audio from SoundCloud using yt-dlp."""
    log(f"Downloading: {url}")

    result = subprocess.run([
        "yt-dlp",
        "--embed-thumbnail",
        "--add-metadata",
        "--extract-audio",
        "--audio-format", "m4a",
        "--audio-quality", "0",
        "-o", str(output_path / "%(id)s.%(ext)s"),
        url
    ], capture_output=True, text=True)

    if result.returncode != 0:
        log(f"Download failed: {result.stderr}")
        return None

    # Find the downloaded file
    m4a_files = list(output_path.glob("*.m4a"))
    if not m4a_files:
        # Try other formats
        audio_files = list(output_path.glob("*.*"))
        audio_files = [f for f in audio_files if f.suffix in ['.m4a', '.mp3', '.opus', '.webm']]
        if audio_files:
            return audio_files[0]
        log("No audio file found after download")
        return None

    return m4a_files[0]


def extract_clip(input_file: Path, output_file: Path, start_time: str, end_time: str, clip_name: str) -> bool:
    """Extract a segment from audio file and update metadata."""
    log(f"Extracting clip: {start_time} to {end_time}")

    start_seconds = parse_time(start_time)
    end_seconds = parse_time(end_time)

    if start_seconds >= end_seconds:
        log("Error: Start time must be before end time")
        return False

    # First, extract the segment
    temp_clip = input_file.parent / "temp_clip.m4a"

    result = subprocess.run([
        "ffmpeg", "-y",
        "-i", str(input_file),
        "-ss", format_time_ffmpeg(start_seconds),
        "-to", format_time_ffmpeg(end_seconds),
        "-c", "copy",
        "-map", "0:a",
        "-map", "0:v?",
        "-disposition:v", "attached_pic",
        str(temp_clip)
    ], capture_output=True, text=True)

    if result.returncode != 0:
        log(f"Clip extraction failed: {result.stderr}")
        return False

    # Update the title metadata
    result = subprocess.run([
        "ffmpeg", "-y",
        "-i", str(temp_clip),
        "-metadata", f"title={clip_name}",
        "-c", "copy",
        str(output_file)
    ], capture_output=True, text=True)

    if result.returncode != 0:
        log(f"Metadata update failed: {result.stderr}")
        return False

    # Clean up temp file
    temp_clip.unlink(missing_ok=True)

    return True


def import_to_music(file_path: Path, playlist_name: str) -> bool:
    """Import audio file to Apple Music and add to playlist."""
    log(f"Importing to Music: {file_path.name}")

    applescript = f'''
    tell application "Music"
        set newTrack to add POSIX file "{file_path}"

        if not (exists playlist "{playlist_name}") then
            make new playlist with properties {{name:"{playlist_name}"}}
        end if

        duplicate newTrack to playlist "{playlist_name}"
    end tell
    '''

    result = subprocess.run(
        ["osascript", "-e", applescript],
        capture_output=True, text=True
    )

    if result.returncode != 0:
        log(f"Music import failed: {result.stderr}")
        return False

    return True


def process_clip(json_path: Path) -> bool:
    """Process a single clip request."""
    with open(json_path) as f:
        request = json.load(f)

    log(f"Processing: {request.get('clipName', 'Unknown')}")

    url = request.get("url")
    start_time = request.get("startTime")
    end_time = request.get("endTime")
    clip_name = request.get("clipName", "Untitled Clip")

    if not all([url, start_time, end_time]):
        log("Missing required fields in request")
        return False

    # Create temp working directory for this clip
    work_dir = TEMP_DIR / request.get("id", "unknown")
    work_dir.mkdir(parents=True, exist_ok=True)

    try:
        # Download
        audio_file = download_audio(url, work_dir)
        if not audio_file:
            return False

        # Extract clip
        safe_name = sanitize_filename(clip_name)
        output_file = OUTPUT_DIR / f"{safe_name}.m4a"

        # Handle duplicate names
        counter = 1
        while output_file.exists():
            counter += 1
            output_file = OUTPUT_DIR / f"{safe_name} {counter}.m4a"

        if not extract_clip(audio_file, output_file, start_time, end_time, clip_name):
            return False

        # Import to Music
        if not import_to_music(output_file, PLAYLIST_NAME):
            log("Import failed, keeping file in output folder")
            return False

        return True

    finally:
        # Clean up work directory
        shutil.rmtree(work_dir, ignore_errors=True)


def process_queue():
    """Process all pending clip requests."""
    setup_directories()

    json_files = list(QUEUE_DIR.glob("*.json"))

    if not json_files:
        log("No clips in queue")
        return

    log(f"Found {len(json_files)} clip(s) to process")

    success_count = 0
    fail_count = 0

    for json_file in json_files:
        try:
            if process_clip(json_file):
                json_file.rename(PROCESSED_DIR / json_file.name)
                success_count += 1
                log(f"Success: {json_file.name}")
            else:
                json_file.rename(FAILED_DIR / json_file.name)
                fail_count += 1
                log(f"Failed: {json_file.name}")
        except Exception as e:
            log(f"Error processing {json_file.name}: {e}")
            json_file.rename(FAILED_DIR / json_file.name)
            fail_count += 1

    # Send notification
    if success_count > 0:
        notify("DJ Clipper", f"{success_count} clip(s) imported to {PLAYLIST_NAME}")

    if fail_count > 0:
        notify("DJ Clipper", f"{fail_count} clip(s) failed - check logs")

    log(f"Done: {success_count} success, {fail_count} failed")


if __name__ == "__main__":
    process_queue()
