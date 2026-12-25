# Mintwest Skydive · Reply Reader Cat

Experimental macOS reader for short, visible, cat-marked replies. This source package includes the app and synthetic fixture source. No compiled app, voice preference or screen data is included.

## Build and install once

Use macOS 15.2 or newer with Apple developer tools. From this directory run:

    bash build.sh

The script prints the compiler, the selected SDK and the verified temporary app path. It neither launches the app nor updates an installation. It compiles into a fresh local directory, packages the plist without copying Finder metadata, signs ad hoc and requires strict signature verification. Only use the final **Verified temporary build** path.

- **Compiler mismatch.** Build and test scripts probe the same framework imports with the active compiler. They try the developer tools' default SDK before the SDK reported by xcrun. For example, Swift 6.3.3 worked here with macOS 26.5 while xcrun returned 27.0, which required a newer compiler. To select a compatible installed SDK for one run, use `READER_SDK=/absolute/path/to/MacOSX.sdk bash build.sh` and the same prefix for tests. A bad override fails explicitly. Check the printed probe log. No global toolchain change is needed.
- **Signing failure.** The default build root is ReplyReaderBuilds in the user's temporary directory. If FinderInfo or resource forks interfere, use a fresh, writable, non-synced local directory via `READER_BUILD_ROOT=/absolute/local/path bash build.sh`. Avoid Finder interaction with staging files. Do not open failed bundles, clear quarantine or override Gatekeeper. If macOS blocks a build, stop and verify its origin.
- **Persistent installation.** Before opening, move the verified app in Finder to one stable, local, user-writable folder such as `~/Applications/Reply Reader Cat/`. Temporary build paths can disappear. Keep the folder writable so the adjacent voice preference can persist. Never overwrite a running copy. For an upgrade, plan the switch separately and preserve the existing preference file. Avoid opening multiple copies with the same name. Ad hoc signatures can change across builds even with the same bundle identifier.

## Start and hear a reply

**Opening the app starts Cat pair monitoring automatically once screen capture is allowed.** Clear sensitive content from the entire display first. The reader uses its own window's display, falling back to the primary display when the attached window has no matching screen. Automatic display selection follows the window while access is pending and locks when reading starts. To follow a moved window on the next start, choose **Automatic · reader display** while stopped. It adds no login item.

1. Open the installed bundle in Finder. If you consent to whole-display monitoring, respond to macOS's Screen Recording prompt for that app. **Stop** cancels a pending start or monitoring. A later grant or window reappearance cannot restart a stopped session. Use **Start** to resume. A new launch makes a new automatic attempt.
2. For a voice-only check, click **Stop**, leave experimental system speech off, choose an installed English **Voice**, then click **Preview**. Preview uses AVFoundation and does not need screen capture. If silent, check the selected voice and audio output. The experimental option is for marked replies only and has no preview.
3. Select **Cat pair** and the desired **Search display** while stopped. Click **Start**. Speech is automatic in this mode. No extra speech switch is required. Region mode always requires manual selection and Start.
4. Hide this document and any other cat examples. Wait for **Watching for marked replies**. The baseline is silent. Show one new, fully visible marked line and keep it still for confirmation. A successful preview verifies voice output only. A live test must also verify recognition and audible playback of the new reply.

## If startup stalls

- **Connecting to the reader window** means the controls have not attached yet. After ten missing-window checks, the reader stops waiting without capturing. Once its window is visible, click **Start**. If the display arrangement changes, check the selection again.
- **Waiting for Screen Recording** means the running app's access check returned false. The app polls about once a second and requests access once per attempt. Compare the displayed path with your installed copy. In **System Settings → Privacy & Security → Screen & System Audio Recording**, check the screen recording section, not audio-only access. An enabled older entry may be insufficient. Use **+** to select the exact installed bundle if needed. If reopening is required and duplicates exist, choose **Later**, quit normally and manually open the intended bundle. Stop if a security warning names an unexpected copy.
- **Last resort for a confirmed stale grant.** If the correct bundle still fails after normal authorization and relaunch, a scoped reset followed by normal reauthorization worked in one rebuild. It clears the Screen Recording decision for **every copy** sharing `local.skydive.replyreader.cat`. Obtain explicit approval first. Quit the affected app, then run the following in Terminal only if that reset is intended.

      tccutil reset ScreenCapture local.skydive.replyreader.cat

  Open only the installed copy and respond to macOS's prompt. The reset cannot grant access. If refused, stop. Never broaden the reset or bypass system protections. No build, test or app code runs this command.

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

## Reproducible tests

Run from the source directory. These commands use synthetic data. They never launch the reader, request screen access or play speech.

| Command | Coverage |
| --- | --- |
| `bash test.sh core` | Startup policy, window timeout and retry, consent and Stop ordering, geometry, synthetic OCR observations, stability, deduplication and light/dark glyph location. Explicitly skips Vision recognition. |
| `bash test.sh all` (default) | Core plus standalone Vision controls and rendered negative and positive OCR cases. Required failures return a nonzero exit code. |
| `bash Tests/BuildFixtures.sh` | Rejects a missing SDK override, builds in a path containing spaces with FinderInfo on a disposable input plist, verifies the signature and checks a previous output sentinel. |

Each run gets a fresh temporary directory for caches and outputs. The packaging test removes its own temporary directory on exit to avoid leaving another app with the same identifier. Startup tests simulate attachment and authorization. They cannot exercise SwiftUI window timing, system prompts or live capture.

### Interpreting Vision failures

The full suite reports each rendered case, the error domain and code, and two diagnostic allocations for the same 1024 × 320 420f pixel format. The fast recognition control and pixel-buffer probes are diagnostic only. The app still requires accurate recognition.

In a restricted macOS 26.6.2 test environment, ordinary allocation succeeded while IOSurface-backed allocation and fast Vision returned `-6662` (allocation failed). Accurate Vision returned `Foundation._GenericObjCError.nilError` even for plain text without markers. That narrows the investigation but does not establish the cause of accurate OCR failure. Compare `bash test.sh all` in the intended macOS desktop environment using the same SDK. Record the compiler, SDK and diagnostic lines. A passing core suite alone does not establish that OCR or live speech works.
