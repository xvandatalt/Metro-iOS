# Metro-iOS

An offline, Material Design music player for **iOS 15.0+**, ported faithfully from [xVanDat/Metro](https://github.com/xVanDat/Metro) (v26.09.26) with 100% UI parity and dual iOS music scanning sources.

## Highlights

- **Dual-Source Welcome & Library Scanner**:
  - **iTunes Library** (`MPMediaLibrary`): Scans local music synced from computer via iTunes/Finder while automatically filtering out Cloud & DRM-protected Apple Music items.
  - **App Documents Sandbox** (`Files -> On My iPhone -> Metro` & Finder/iTunes File Sharing): Scans MP3, M4A/AAC, FLAC, WAV, ALAC, AIFF files directly from the app's sandbox `Documents` folder.
- **100% Metro Android UI Parity**:
  - Material 3 Light / Kinda Dark (`#202124`) / Just Black AMOLED (`#000000`) / Follow System + Dynamic Tonal Palette + Desaturated Dark Mode + Custom TTF/OTF Fonts.
  - Sliding Now Playing sheet with exact crossfade physics, 56pt Mini-Player with circular progress & swipe gestures, 8 configurable Bottom Navigation tabs.
  - **All 21 Now Playing Themes**, including `AnimatedGradient`, `YouTubeMusic`, `Spotify`, `MD3`, `Classic`, `Gradient`, `Tiny`, `Circle`, `Peek`, `Blur`, `Color`, `Card`, `Full`, `Fit`, etc., plus 6 Album Cover Styles & 8 swipe transitions.
- **Full Offline Audio Engine (`AVAudioEngine`)**:
  - Gapless playback, Crossfade (0–12s), Audio Fade (0–1000ms), Playback Speed (0.25–4.0x) & Pitch (0.5–2.0x), ReplayGain (Off/Track/Album, clamped −24..0 dB), Built-in 10-band Equalizer, Sleep Timer, Per-track Resume (tracks ≥ 10 min), Bookmarks.
- **Lyrics, Search, Tag Editor & Backups**:
  - Synced `.lrc` & embedded lyrics (`REPLACE_COVER`, `OVER_COVER`, full-screen interactive seekable editor).
  - Accent-insensitive Vietnamese search (`đ → d`, diacritics stripping).
  - Playlist import (M3U, M3U8, PLS, XSPF, WPL, ASX) & M3U export, Tag Editor (Sandbox files), `.rmbak` ZIP Backup & Restore, complete English & Vietnamese localization.

## Cloud Building (GitHub Actions — No Mac Required)

Push to `main` / `dev` or trigger **Actions -> Build Metro-iOS (TrollStore IPA)** (runs on `macos-15-intel`). Download `Metro-iOS-trollstore.ipa` (fake-signed with `ldid -S` for TrollStore) or `Metro-iOS-unsigned.ipa` from the workflow artifacts.

## License

Released under the [GNU General Public License v3.0](LICENSE.md).
