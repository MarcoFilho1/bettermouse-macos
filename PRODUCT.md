# Product

<!-- impeccable:product-schema 1 -->

## Platform

macos (native app, AppKit + SwiftUI). One web surface: the landing page in docs/ (GitHub Pages, plain HTML/CSS/JS, pt-BR, mode Persuade; icon green field, M PLUS Rounded 1c headings, Onest text; the demos run the same curves as the app)

## Users
People who use a regular mouse (or a keyboard with scroll keys) on a Mac and miss how scrolling works on Windows: smooth, predictable, the same distance in every app. The app is public and used by people who never saw it, so copy must make sense on first contact.

## Product Purpose
A menu bar utility that replaces LinearMouse for this job: animated wheel scrolling with Windows direction and constant distance per notch, a click that never gets lost after scrolling (the WhatsApp bug), a cursor that keeps a fixed speed with no acceleration, and back/forward side buttons. Success: the person forgets the app is running and never thinks about scrolling again.

## Positioning
Scroll events carry real gesture phases and every click closes the gesture first, so apps never jump back or eat the click. Distance stays the same across apps, including terminals that scroll by whole lines.

## Operating Context
Runs from the menu bar, all day, next to apps like Chrome, WhatsApp, Terminal and Slack. The settings window is opened rarely, to tune feel per device. Requires the macOS Accessibility permission.

## Capabilities and Constraints
- Settings are per device (mouse, keyboard, "new devices" defaults) and apply live, without restart.
- Scroll: styles (smooth, extra smooth, Windows, no animation), distance per notch, direction, fine tuning (attack, tail, hold acceleration, joining fast notches, modifier keys).
- Line-mode apps (terminals) get whole-line events.
- Cursor: fixed speed per device, macOS acceleration on/off.
- Back/forward buttons: side buttons become the trackpad swipe in apps that only understand the gesture (Safari, Finder); other apps keep the button.
- Minimal RAM and CPU; nothing runs while idle.

## Brand Commitments
- Name: BetterMouse. Icon: scroll arrows (up/down chevrons with a stem and side ticks), white on green.
- The owner asked for the settings window to follow the native macOS settings convention (reference: LinearMouse, without copying it). Convention is the commitment: System Settings is the craft bar.
- UI copy in Brazilian Portuguese, plain words, no jargon.

## Product Principles
- Every control says what changes in words a non-technical person understands, with plain endpoints (short/long, slow/fast).
- Common choices first, fine tuning out of the way.
- Show the feel instead of describing it.
- Never surprise: changes apply live and can be undone with a reset.
