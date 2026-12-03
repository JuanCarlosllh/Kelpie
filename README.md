# Kelpie

A native macOS ADE, an agentic development environment, built in Swift with SwiftUI and AppKit.

## Install

Kelpie needs macOS 26 or later on a Mac with Apple silicon. Run this in a terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/JuanCarlosllh/Kelpie/main/scripts/install.sh | bash
```

The command downloads the latest release and checks its signature. It clears the quarantine flag and puts Kelpie in Applications. Kelpie is signed ad hoc and not notarized, so macOS refuses to open it while that flag is set.

Run the same command again to reinstall. A running Kelpie quits and opens again, and its terminals keep running. To install in another folder, pass it to the script:

```sh
curl -fsSL https://raw.githubusercontent.com/JuanCarlosllh/Kelpie/main/scripts/install.sh | bash -s ~/Applications
```

[scripts/install.sh](scripts/install.sh) is short, so read it first if you prefer.

## Updates

Kelpie updates itself. It checks for a new release every few hours and restarts into it while you are away, as [docs/features/updates.md](docs/features/updates.md) describes.
