# AnyZip

Native open-source archive manager for macOS. Integrates seamlessly into Finder through Quick Look previews, context menus, and default file handling.

## Features

- **Quick Look** — press Space on any archive to see its contents without extracting
- **Finder context menu** — right-click to extract or compress with format selection
- **Default file handler** — double-click .rar, .7z, and other archives to extract
- **Password support** — extract and create encrypted archives, with Keychain integration
- **Menu bar app** — configure defaults from a minimal menu bar icon

### Supported Formats

| Operation | Formats |
|-----------|---------|
| Extract | ZIP, 7Z, RAR, TAR, GZ, BZ2, XZ, LZMA, ISO, CAB, CPIO, PAX |
| Create | ZIP, 7Z, TAR, TAR.GZ, TAR.BZ2, TAR.XZ |
| Encrypt | ZIP (AES-256), 7Z |

## Install

### Homebrew

```bash
brew install --cask anyzip
```

### Manual

Download the latest `.dmg` from [Releases](../../releases), open it, and drag AnyZip to Applications.

## Build from Source

### Prerequisites

- macOS 14.0+
- Xcode 16+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`
- CMake: `brew install cmake`

### Steps

```bash
# 1. Build C libraries (libarchive, unrar)
chmod +x Scripts/build-clibs.sh
./Scripts/build-clibs.sh

# 2. Generate Xcode project
xcodegen generate

# 3. Build
xcodebuild build \
  -project AnyZip.xcodeproj \
  -scheme AnyZip \
  -configuration Release

# Or open in Xcode
open AnyZip.xcodeproj
```

### Create DMG

```bash
chmod +x Scripts/create-dmg.sh
./Scripts/create-dmg.sh
```

## Architecture

```
AnyZip.app (menu bar host)
├── Quick Look Extension    — archive preview on Space
├── Finder Extension        — context menu actions
└── AnyZipCore (framework)  — shared archive engine
    ├── ArchiveKit          — unified Swift API over C libs
    ├── FormatRegistry      — format/UTI mapping
    └── PasswordManager     — Keychain integration
```

The archive engine wraps three C libraries statically linked into the app:

- **libarchive** — ZIP, TAR, GZ, BZ2, XZ, LZMA, ISO, CAB, CPIO
- **unrar** — RAR4, RAR5
- **7zz** (optional CLI) — encrypted 7Z fallback

## License

MIT
