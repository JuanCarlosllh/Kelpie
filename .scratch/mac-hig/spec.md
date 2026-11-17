# Follow the macOS Human Interface Guidelines

## Problem

A review of the app against Apple's macOS Human Interface Guidelines found that the standard parts follow them: the AppKit toolbar, the split view and inspector, the Settings window, alerts as sheets and the Files and Source Control outlines. The departures sit in the parts built by hand: the pointer, badges, sidebar, tab strip, orchestrator controls and a few forms. Mac users notice these first: rows that show a link cursor, low-contrast orange badges, a one-click wipe of website data, and commands that only a context menu or a hover button offers.

## Solution

Fix each departure as its own ticket under `issues/`. Standard AppKit and SwiftUI controls replace hand-built ones where a standard one exists. Every important command reaches the menu bar, with shortcuts that follow Mac conventions.

## Out of scope

- VoiceOver findings: tab traits, reply announcements, per-message focus and switch labels.
- A redesign of the sidebar into a real `List` source list. Ticket 11 brings the behaviour closer without replacing the animated rows.
