# ProCraft Lite — the layout on an iPad that stops at iOS 12

The iPad app in `ios/` needs iOS 17: its interface is SwiftUI (iOS 13) with Observation (iOS 17).
An iPad mini 3 stops at iOS 12.5.8, so it cannot run it — not at any deployment target.

This folder is a second, much smaller interface on the **same core**: `crates/core` is untouched,
and it already does the painting — brushes, strokes, layers, compositing, undo — in Rust, with
`CanvasSession` drawing into a `CAMetalLayer` the Swift side hands over (`acquire_layer` +
`attach_window`). Metal, Core Animation and UIKit all exist on iOS 12, so only the chrome has to be
written again.

## What runs today (stage 0)

The gallery first, then an artwork opened from it:

* the gallery, to `GalleryView`'s numbers: the title 36 bold 32 in and 11 down in a 55-high row, the
  capsule of Select / Import / Photo (15 medium, 45 high, #1C1C1C on a #393939 edge), the round +
  44 across 20 from the edge, and a grid as wide as the screen over its columns (three upright,
  four on its side, `gallery_columns`), a thumbnail 39 down in a square 8 to its corners with the
  picture fitted in it, its name 12 below in 12 bold, its size under that in 10
* Select picks artworks and swaps the capsule for Preview / Share / Duplicate / Delete; Duplicate
  and Delete act on the folders through `ArtworkStore`, the rest say they are not here yet
* + makes an artwork folder (`new_folder`) and opens it; a cell opens one with
  `CanvasSession.open(dir:)`; Gallery saves it with `save(dir:)` before coming back, so its
  thumbnail and name are read again as the gallery shows
* every touch goes through the core's touch pipeline (`touch_down` / `touch_moves` / `touch_up` /
  `touch_cancel_one` / `touch_tick` / `touch_deadline`), with coalesced touches, pointer ids,
  pressure, tilt and timestamps, so multi-finger gestures are judged by the core and not by the shell
* the brush library at the top, fed by `brush_library` / `brush_preview` / `select_brush`, with
  the current set's rows and their previews
* the colour disc with the hue ring, fed by `rgb_to_p3_hsv` / `disc_picture` / `p3_hsv_to_rgb` /
  `disc_to_square_point`, reporting back through `set_color`
* tool buttons set paint / smudge / erase (`set_tool`), the side bar sets size and opacity, and
  undo / redo / fit / hide-bars come back as `TouchCommand`s from the core
* the top bar, to `Pc`'s numbers: 44 high, its margin 40, Gallery 58 wide at 18 pt, the four action
  buttons 44 × 38 on 32-point discs, the four tools and the colour dot counted from the right edge
* the side bar at the left: 51 × 519, rounded 20 on its right corners, a track each for size and
  opacity, undo and redo at its foot
* the icons are the app's own: their `d` strings come straight out of ios/ProCraft/Icons.swift (see
  `PcIconData.swift`), drawn here by a `CGPath` of the same points, not redrawn by eye
* the layers panel at the top right: 304 wide, 35 to its corners, a row a layer with its
  thumbnail, its name, its blend mode's letter and its check, the current one on #0076FD
* the canvas is fitted clear of the chrome (`set_fit_insets`)

Not here yet: stacks and the swipe actions on a cell, renaming, Preview, Import and Photo, the
actions / adjustments / selection / transform panels behind the wrench, export, and the plugins.

## Building it without a Mac

`.github/workflows/ios12-unsigned-ipa.yml` builds the unsigned `.ipa` on a GitHub macOS runner.
Push this repository, then **Actions → iOS 12 unsigned ipa → Run workflow**, and download the
`procraft-lite-ios12-unsigned` artifact when it finishes.

The artifact is a zip holding the unsigned `.ipa`. Nothing about it is signed, so any on-device
signer will take it: eSign (轻松签), 全能签, AltStore or Sideloadly — no computer needed if the
signer runs on the iPad itself. Copy the `.ipa` over (WeChat's file transfer, QQ, iCloud Drive),
open it in the signer, sign with your certificate and install. A certificate that expires or is
revoked is only a re-sign away: keep the `.ipa`.

Developer Mode is an iPadOS 16+ thing and does not apply here; a free Apple ID's signature, if you
sign with one, lasts 7 days.

## Building it on a Mac

Needs **Xcode 16 or older**: Xcode 26 refuses deployment targets below iOS 15, and its device
support no longer starts apps on iOS 12 at all.

```sh
rustup target add aarch64-apple-ios
brew install xcodegen
bash ios12-lite/build-ipa.sh        # dist/ProCraftLite-unsigned.ipa

# or, to run it straight from Xcode:
cd ios12-lite && ./build-rust.sh && xcodegen generate && open ProCraftLite.xcodeproj
```

## What it borrows from ibisPaint's way of running on old hardware

ibisPaint (still shipping to iOS 12, still shipping to Android 6) is C++ and OpenGL with its own
threading — no framework that needs a newer OS. The same three habits are what this shell keeps:

1. **The UI thread never draws.** Every frame is the core's render thread, into the layer
   (`attach_window` spawns it); the Swift side only turns touches into samples.
2. **No per-touch allocation where it can be helped.** Coalesced touches are mapped into one
   `[PenSample]` per event, handed over as a slice — no per-point objects, no dictionary lookups.
3. **A budget for the weak.** The engine already has a floor it can be held to —
   `old_gpu_limits()` in `crates/gpu/src/lib.rs`, "what a 2014 Mali offers on OpenGL ES 3.1":
   4096-pixel textures, no storage buffers in any stage, 16 KB of workgroup storage. That is the
   class of GPU an A7 is in, and it is why this is worth trying at all rather than a rewrite.

## The two risks worth knowing before the first build

1. **The core on an A7.** An A7 is the first Metal GPU, and it is weaker than anything the app was
   tested on. If the canvas stays black or the core reports a lost device, that is where it breaks —
   and no amount of Swift fixes it. `attach_window` starting its render thread is the test.
2. **The generated Swift bindings.** They are written for iOS 17 and may use language or runtime
   features that only back-deploy so far. If the build complains there, the fix belongs in
   `crates/core` (or in the bindgen call in `build-rust.sh`), not in this folder.
