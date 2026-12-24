<div align="center">
  <img src="assets/app_icon_readme.png" alt="Phantek Gallery" width="120" />

  # Phantek Gallery

  **Offline Android gallery for photos, videos, PSD files, and manga, with on-device OCR and OpenAI-compatible API dialogue translation.**

  [![Version](https://img.shields.io/badge/Version-v2.22.1-3b82f6.svg?style=flat-square)](https://github.com/zerabyte88/phantek-gallery/releases)
  [![Platform](https://img.shields.io/badge/Platform-Android%208.0%2B-10b981.svg?style=flat-square&logo=android&logoColor=white)](https://github.com/zerabyte88/phantek-gallery/releases)
  [![Architecture](https://img.shields.io/badge/Arch-arm64--v8a-8b5cf6.svg?style=flat-square&logo=arm&logoColor=white)](https://github.com/zerabyte88/phantek-gallery/releases)
  [![Engine](https://img.shields.io/badge/Engine-Flutter%20%7C%20OpenAI--Compatible-6366f1.svg?style=flat-square)](https://github.com/zerabyte88/phantek-gallery/releases)
  [![License](https://img.shields.io/badge/License-MIT-f59e0b.svg?style=flat-square&logo=open-source-initiative&logoColor=white)](LICENSE)

  [Download APK](https://github.com/zerabyte88/phantek-gallery/releases/latest) • [Features](#features) • [Translation Setup](#translation-setup) • [Supported Formats](#supported-formats) • [Tech Stack](#tech-stack) • [Permissions](#permissions) • [Build](#build-from-source) • [License](#license)

  **English** | [Bahasa Indonesia](README.id.md)
</div>

---

## Overview

Phantek Gallery is an offline-first Android gallery for photos, videos, Adobe Photoshop (`.psd`) files, and manga. Your media stays on your device with zero tracking, no ads, and no mandatory cloud accounts.

For comic and manga readers, Phantek Gallery pairs on-device OCR (**Google ML Kit Text Recognition**) with any **OpenAI-compatible API** (any local AI inference server over LAN, or remote OpenAI-compatible endpoints) for natural comic dialogue localization without phone thermal or RAM strain.

---

## Features

### Gallery & Viewing

- **Fast Startup & Large-Library Thumbnail Pipeline**: Native Android bulk MediaStore scanning, background isolate JSON caching, non-blocking disk cache indexing, top-first thumbnail queue ordering (with deferred hi-res upgrades while initial thumbnails load), and single-pass tab sorting with lazy album grouping.
- **Responsive Grid & Continuous Pinch-to-Zoom**: Choose between **3, 4, 6, or 8 columns** from Settings or zoom smoothly across all tabs (All, Photos, Videos, Albums) and inside album folders (including empty space in sparse albums) using a 2-finger pinch gesture with 1:1 finger-tracked 2-layer crossfade scaling, continuous multi-level stepping while holding, automatic snap on release, scroll-position alignment, subtle boundary resistance at min/max limits, zero-lag thumbnail caching, and automatic scroll locking.
- **Fast Navigation & Selection**: Instant tab switching across grid and album views, virtualized date-grouped timeline, right-edge fast-scroll handle with Month/Year indicator, frosted-blur search across grid and albums, and hold-and-drag range selection.
- **Viewport-Aware Idle Hi-Res Thumbnails**: Automatically sharpens visible photo, video, and PSD thumbnails once scrolling settles so fine details stay readable without opening each item, then reverts and evicts hi-res bitmaps when scrolling resumes.
- **PSD Layer Viewer**: Open Adobe Photoshop (`.psd`) documents with embedded JPEG previews and a dedicated sheet to toggle individual layer visibility.
- **Hardware Video & Full-Viewport Media Zoom**: Built on AndroidX Media3 / ExoPlayer with double-tap seek, gesture brightness/volume controls, fast seekbar frame preview, resume playback, and unclipped full-viewport pinch and double-tap zoom for both photos and videos.
- **EXIF & Technical Inspector**: Compact 2-column inspector showing camera EXIF (model, aperture, shutter speed, ISO, focal length), artwork metadata (format, color space, print DPI, creator software, PSD layer count), and video/audio specs (bitrate, FPS, codecs, channels, sample rate), automatically hiding unavailable fields.

### Manga Reader & Translation

- **OpenAI-Compatible API Translation**: Connect to any private local AI server over Wi-Fi/LAN (such as LM Studio, Ollama, llama.cpp, vLLM, KoboldCpp, LocalAI, Jan, and more) or any remote OpenAI-compatible API endpoint (including custom paths beyond `/v1`).
- **Customizable Overlay Styles & Text Size**: Choose between *Google Lens*, *Classic Manga*, *Dark Contrast*, and *Translucent* bubble styles plus adjustable font scale with live JP to EN preview in Settings.
- **Natural Speech Bubble Geometry**:
  - **Preserved Bubble Contours**: Speech bubbles keep their natural comic bounds without artificial ballooning or obscuring artwork.
  - **Vertical Dialogue Flow**: Automatically rotates English translations for tall, narrow Asian speech bubbles (90 degrees clockwise with RTL column flow) so vertical dialogue fits cleanly.
- **Manga Reader with Natural Sort & Page Jump**: Continuous vertical reading mode with edge-to-edge layout, chapter progress indicators, bottom page-jump bar (scrubber slider, prev/next buttons, and direct "Go to Page" input), and natural alphanumeric sorting (`Chapter 1`, `1.1`, `2.1`, `10`).

### Privacy & Security

- **Local-First & Private**: No analytics and no tracking. Gallery browsing and OCR run 100% on-device; translation requests go only to the OpenAI-compatible endpoint you configure, and saved API keys are encrypted via **Android Keystore (AES-256-GCM)**.
- **Biometric App Lock**: Fingerprint, face unlock, or device PIN lock screen with configurable auto-lock timeout (*Immediately*, *30s*, *1m*, *5m*).
- **Screen Protection**: Optional Android `FLAG_SECURE` toggle to block screenshots, screen recordings, and task-switcher previews.
- **Recycle Bin**: Staged `.trash` directory with configurable auto-purge intervals (7, 14, 30 days, or never), drag selection, and confirmation prompts for both restore and permanent delete actions.

### Personalization

- **Visual Themes & App Name**: *Dark Mode*, *Light Mode*, *Sunlight*, *Snowfall*, *Midnight*, and *Sakura* with dynamic theme headers that pause automatically when covered or backgrounded, plus an **App Name** picker (`Phantek Gallery`, `Gallery`, `Albums`) in **Settings > Appearance** to blend in with other apps.
- **Customize Theme Color & High Contrast**: Pick any custom accent color from curated presets or a live hue slider, and enable **High Contrast** mode for sharper borders and higher text legibility across dark and light themes.
- **22 Languages**: Sorted A-Z by native language name.

---

## Translation Setup

Phantek Gallery uses the standard OpenAI-compatible REST protocol (`GET /models` for connection testing and `POST /chat/completions` with optional `Authorization: Bearer <key>`).

### Option 1: Local AI Server (Any OpenAI-Compatible Server)

Works with any local inference server that exposes an OpenAI-compatible API, such as LM Studio, Ollama, llama.cpp (`llama-server`), vLLM, KoboldCpp, LocalAI, Jan, and others.

1. **Start Server on PC**:
   - Launch your preferred local AI server and load a translation model (e.g. `Qwen/Qwen2.5-7B-Instruct`).
   - Enable LAN/network access on the server, then note its port (e.g. `1234`, `11434`, `8080`) and your PC's local IP address (e.g. `http://192.168.1.100:1234`).
   - *(Optional)* Allow incoming LAN traffic on that port in your PC firewall.
2. **Configure in Phantek Gallery**:
   - Open **Settings > Manga Translation > OpenAI-Compatible API**.
   - Enter the **API Base URL** (e.g. `http://192.168.1.100:1234` or `http://10.0.2.2:1234` on Android Emulator). Bare host URLs automatically append `/v1`.
   - Tap **Test Connection** to verify reachability and pick a loaded model.

### Option 2: Remote OpenAI-Compatible API

1. Open **Settings > Manga Translation > OpenAI-Compatible API**.
2. Enter your provider's **API Base URL**, for example:
   - `https://api.openai.com/v1`
   - `https://openrouter.ai/api/v1`
   - `https://api.groq.com/openai/v1`
   - Custom non-`/v1` base paths (e.g. `https://generativelanguage.googleapis.com/v1beta/openai` or `https://open.bigmodel.cn/api/paas/v4`) are preserved as entered, and any trailing `/chat/completions` is stripped automatically.
3. Enter your **API Key** and **Model Identifier**, then tap **Test Connection** and **Save**.

---

## Supported Formats

<div align="center">

| Type | Extension | Codec / Details | Notes |
| :---: | :---: | :---: | :--- |
| **Photos** | `.jpg`, `.jpeg`, `.png`, `.webp`, `.heic`, `.bmp` | Standard image decoders | EXIF extraction and downsampled caching |
| **Animation** | `.gif` | Multi-frame decoder | Frame-by-frame playback |
| **Design** | `.psd` | Adobe Photoshop Document | Embedded JPEG preview and per-layer toggle |
| **Videos** | `.mp4`, `.mkv`, `.mov`, `.webm` | H.264, H.265 (HEVC), VP9, AV1 | Hardware accelerated via AndroidX Media3 / ExoPlayer |

</div>

---

## Tech Stack

<div align="center">

| Layer | Package / Tool | Role |
| :---: | :---: | :--- |
| **Framework** | Flutter (Dart SDK `^3.5`) | UI rendering, animations, gestures, and localization |
| **State Management** | `flutter_riverpod` (`^2.5.1`) | Reactive state and dependency injection |
| **Video Engine** | `video_player` (`^2.9.2`) | Hardware video playback via AndroidX Media3 / ExoPlayer |
| **Translation API** | OpenAI-compatible REST client | Manga dialogue localization via local AI servers or remote endpoints |
| **On-Device OCR** | `google_mlkit_text_recognition` (`^1.0.1`) | Offline script recognition (Japanese, Chinese, Korean, Latin) |
| **Media Scanning** | `photo_manager`, `permission_handler` | Scoped storage media queries and permission handling |
| **Native Bridge** | Kotlin MethodChannels | `FLAG_SECURE`, MediaStore bulk scanner & thumbnail loader, FileProvider |
| **Storage & Caching** | `shared_preferences`, `path_provider` | Settings persistence and thumbnail disk cache |

</div>

---

## Permissions

<div align="center">

| Permission | Purpose |
| :--- | :--- |
| `READ_MEDIA_IMAGES` / `READ_MEDIA_VIDEO` | Access photos and videos on Android 13+ (API 33+) |
| `READ_MEDIA_VISUAL_USER_SELECTED` | Partial, user-selected media access on Android 14+ (API 34+) |
| `READ_EXTERNAL_STORAGE` / `WRITE_EXTERNAL_STORAGE` | Storage access on Android 12 and below |
| `MANAGE_EXTERNAL_STORAGE` | Direct file handling for the `.trash` recycle bin and raw file operations |
| `ACCESS_MEDIA_LOCATION` | Read location metadata from camera photos |

</div>

---

## Build from Source

### Prerequisites

- Flutter SDK `^3.5`
- Android SDK and Java 17+

### Steps

```bash
# Clone the repository
git clone https://github.com/zerabyte88/phantek-gallery.git
cd phantek-gallery

# Install dependencies
flutter pub get

# Run tests
flutter test

# Build a 64-bit release APK
flutter build apk --release --target-platform android-arm64
```

The compiled APK (`arm64-v8a`) is written to `build/app/outputs/flutter-apk/app-release.apk`.

---

## License

This project is open-source software licensed under the **[MIT License](LICENSE)**.

Third-party components (AndroidX Media3, Flutter, and bundled plugins) are subject to their own open-source licenses (Apache 2.0, BSD, MIT), which can be viewed in the app under **Settings > About > License**.
