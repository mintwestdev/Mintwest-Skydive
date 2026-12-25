# Mintwest Skydive · Reply Reader Cat

Experimental macOS reader for short, visible, cat-marked replies. This source package includes the app and synthetic fixture source. No compiled app, voice preference or screen data is included.

## Build locally

Use macOS 15.2 or later and Apple developer tools with Swift and a compatible macOS SDK. From the folder containing this README, run:

    bash build.sh

The build uses local Apple tools, writes compiler caches under .build, and creates or replaces an ad hoc signed Reply Reader Cat.app in this folder. It does not launch the app or run tests. Keep the app in a stable folder. Rebuilding can require fresh Screen Recording approval.

## First launch and recovery

**Opening the app starts Cat pair monitoring automatically once macOS allows screen capture.** It examines the whole display containing the reader window, falling back to the primary display. Keep sensitive content off that screen before opening the app. Nothing is added to login items.

1. Open Reply Reader Cat.app in Finder. If macOS prompts, decide whether to allow Screen Recording. Without access the app waits without capturing. It checks permission about once per second without repeating the prompt.
2. If access is missing, check **System Settings → Privacy & Security → Screen & System Audio Recording** for this copy of Reply Reader Cat. Follow any macOS request to quit and reopen. If you prefer not to grant access, click **Stop** to cancel waiting.
3. Wait for **Watching for marked replies** before showing a new cat-marked line. The initial stable view is silent. There is no startup announcement. If speech stays silent, check the selected display, hide competing cat pairs and make sure the reply is new. Click **Stop** and **Preview** to check the AVFoundation voice separately.
4. **Stop** cancels a pending start or active monitoring. A later permission grant, refocus or view reappearance cannot restart it during that launch. Click **Start** to resume. Quitting and launching the app again starts a new automatic attempt.
5. To change displays or voices, stop first, choose the desired option and click **Start**. If a display is missing or the layout changes, reconnect it, check the selection and click **Start**. If no supported English voice is available, choose an available speech option before retrying. Region mode always requires manual selection and Start.

## Format

Use **Cat pair** and keep the area clear of other cats and sensitive material. Leave only one short, fully visible line on a plain contrasting background, with a normal space on either side of the words and clear margins outside both cats. Use the Apple color rendering of U+1F431.

    🐱 Hello there 🐱

Use at most 80 characters of plain English text without embedded emoji. Avoid wrapping, tiny fonts and tightly cropped bubbles. Hide any example, prompt, screenshot, or old annotated reply. Wait for the silent baseline before presenting a new reply. A line present during baseline will normally stay silent. If another reader is also monitoring the display, it may produce separate audio.

The **Region • all text** mode is still unfiltered and does not require cat markers. Do not use it for speaker isolation. The app never switches to it automatically.

## Detection and privacy

Cat pair captures the entire chosen display, including other visible apps. All matching uses local CoreText, CoreGraphics and Vision. There is no network client, transcript, screenshot file, clipboard use or global keyboard automation. The image and pixel buffers are processed in memory. The cached templates are locally rendered emoji, never screen samples. The app writes the AVFoundation voice preference next to itself in `.replyreader-cat-voice`.

The detector does not assume Vision will transcribe emoji. It finds warm-color components and compares normalized patches against locally rendered cat and lookalike glyphs at multiple scales. It requires two strong, similar matches of roughly equal size and aligned height, clear margins and consistent gap color. A recognized extra or uncertain candidate vetoes the frame. It crops the strip between the two matches and uses accurate English Vision OCR there only. It requires one centered observation spanning the strip, at least 0.85 confidence and a nonempty payload. It never joins split observations or reads neighboring lines as a fallback.

A second independent capture must yield the same accepted text. Rejection resets stability. A change, loss or ambiguity requests speech cancellation. Normalized marked messages are deduplicated across the session, with a limit of 512 distinct keys. Stop cancels the loop and resets state. A private UUID guards the session only and is never displayed or used as proof of source.

## Reliability limits

**Cat pairs do not authenticate the sender.** Any app, tab, prompt or image that displays a matching pair with text can trigger speech. Two unrelated aligned cats with text between them may look like a valid annotation. Similar icons and recognition errors can falsely match. Detected ambiguity blocks speech, but a missed third cat or partial glyph may go unnoticed. Avoid private material.

The visual thresholds are uncalibrated. Different emoji fonts, sticker artwork, browser substitutions, orange backgrounds, outlines, animation, scaling, clipping, very short text, multi-column content, low contrast and OCR segmentation may all cause misses or errors. The warm component must be approximately 14–150 pixels tall. The detector can also reject cluttered scenes. No guarantee that a given Skydive rendering will match. Timing uses 200/150 ms targets, 40 ms minimum post-pass pause and 850 ms region delay. Whole-display pixel scanning and first-use template generation have unmeasured CPU, memory and latency costs.

AVFoundation remains the default with a local voice preference saved when you choose a voice. Experimental native system speech is opt-in and marked only. System voice choice depends on AppKit and global settings. The app never changes them. Stop requests cancellation but cannot guarantee an immediate audible cutoff.

## Startup checks

From the project root with Swift available, the following runs only the standalone startup policy checks. They use simulated inputs and do not link the reader, access displays, request permission, or play speech.

    mkdir -p .build
    xcrun swiftc -parse-as-library Sources/Startup.swift Tests/StartupFixtures.swift -o .build/startup-fixtures
    .build/startup-fixtures

These checks do not exercise macOS permission prompts or the window lifecycle.

## Detection fixtures

Tests/CatFixtures.swift contains synthetic geometry, OCR observation, state, and rendered bitmap cases. They cover partial and competing matches, different rows, lookalikes, unmarked content, ambiguity, confidence, loss, repeat suppression, reset, and light/dark valid examples. The fixture source is included for review. No tests were run during packaging. Detection accuracy and the packaged build instructions are unverified.
