# Mintwest Skydive · Reply Reader Cat

Experimental macOS app that reads short, visible English replies between two cat markers. This branch contains source and synthetic tests. It includes no compiled app, saved voice choice or screen data.

**Before opening the app**, clear sensitive content from the display. Once authorized, the reader automatically starts watching the entire selected display, including other apps. Any matching line can trigger speech. Building and testing do not start the reader.

## Get the right source

Use macOS 15.2 or newer, Apple Command Line Tools or Xcode with Swift and a compatible macOS SDK, and access to this private repository. The default speech path also needs an eligible installed English voice. No API key or third-party package manager is required.

The repository defaults to `main`. Use `mintwest-skydive` for this reader. From a parent folder where `Mintwest-Skydive` does not already exist, use your authorized GitHub account:

```bash
git clone --single-branch --branch mintwest-skydive https://github.com/mintwestdev/Mintwest-Skydive.git &&
  cd Mintwest-Skydive && git branch --show-current && git rev-parse HEAD
```

Expect `mintwest-skydive` and the commit ID. If cloning fails, stop and check access and the destination. For a source archive, select that branch before downloading and open Terminal in the extracted folder. Run the remaining commands beside `build.sh`, `toolchain.sh` and `Info.plist`.

## Build and keep one installed copy

```bash
bash build.sh
```

For options use `bash build.sh --help`. To check the toolchain and plist and type-check the app without creating a bundle, use `bash build.sh --check`. Both the check and the build use temporary compiler files. The check skips linking and signing.

1. Wait for **Verified temporary build**. The build creates a new directory, packages the plist without copying Finder metadata, signs ad hoc and runs strict signature verification. It never installs, replaces or launches an app. A valid local signature does not guarantee Gatekeeper approval.
2. In Finder press **Shift–Command–G** and paste just the directory printed after **Finder > Go > Go to Folder**. Locate `Reply Reader Cat.app`. Temporary folders can disappear.
3. Before opening, move that app into a stable, local, writable folder such as `~/Applications/Reply Reader Cat/`. Create the folder if needed. When you choose a voice, the app saves its ID in `.replyreader-cat-voice` beside the bundle. If upgrading, arrange a separate switch and preserve that file. Never overwrite a running copy or open competing copies.
4. Open the installed app from Finder. If macOS blocks it or names an unexpected copy, stop and check its path and provenance. Do not clear quarantine or override Gatekeeper.

### Build troubleshooting

| Symptom | Next step |
| --- | --- |
| Missing compiler or tools | Check `xcode-select -p` and `xcrun --find swiftc`. Make sure Apple developer tools are available before retrying. |
| SDK probe failed | Check the final selected SDK and compiler. The scripts try the selected developer tools' default SDK before the one reported by xcrun. An early probe can fail while a later one succeeds. If none work, inspect the printed log path. For a known compatible installed SDK use `READER_SDK="/absolute/path/to/MacOSX.sdk" bash build.sh --check`. Use that same prefix for builds and tests. An explicit override disables fallback. |
| Unwritable output, FinderInfo or resource fork errors | The default work root is ReplyReaderBuilds under the user's temporary directory. Retry with `READER_BUILD_ROOT="/absolute/local/path" bash build.sh` using a fresh, writable, non-synced directory. Leave staging files alone. Use only a verified result. |

## First launch and audible check

1. **Decide about capture.** The app attempts Cat pair monitoring on each launch. If you consent, respond to the macOS Screen Recording prompt for this copy. If you decline, dismiss the prompt and click **Stop** to cancel waiting. Stop also ends active monitoring. Refocusing the window or granting access later cannot restart a stopped session. The app adds no login item.
2. **Check sound separately.** Click **Stop** if shown. Leave experimental system speech off. Choose **Voice** and click **Preview**. Expect a short spoken sample beginning “Hi there.” Preview needs no screen access. It checks AVFoundation output only. If the picker is empty, check for an installed Apple English voice. Personal Voice and novelty voices are excluded. The experimental option has no preview and works only with Cat pair.
3. **Prepare one display.** While stopped, choose **Cat pair** and **Search display**. **Automatic · reader display** follows the attached window while permission is pending, with the primary display as fallback. The choice locks when reading starts. After moving the window, stop and choose Automatic again if needed. Hide this README, other cat examples and private content.
4. **Start and wait.** Click **Start** if stopped. If the app started automatically and you skipped the voice and display checks, leave it running. Wait for **Watching for marked replies** with no marked line visible. The first stable view is silent. No separate speech switch is needed.
5. **Show one new line** using the format below. Keep it visible and still. Expect just the enclosed words once. A phrase present during baseline may already count as seen. Use a different phrase for each attempt. Confirm actual audio before treating the live test as passed.

## If startup or reading stalls

| Reader status | What to check |
| --- | --- |
| Connecting to the reader window… | The controls are still attaching. After ten unsuccessful checks the reader stops waiting. Once visible, click **Start** to retry. |
| Waiting for Screen Recording | The running copy's access check returned false. See the steps below. |
| Waiting for stable baseline… or Unclear cat pair | Clear other markers and partial lines. Wait for the watching status before introducing a fresh line. |
| Watching for marked replies, but silent | Confirm the search display, margins and a new phrase. Try **Stop** and **Preview** to isolate audio output. |
| Capture or OCR failed | Check the display and authorization. Run the synthetic tests below to check Vision separately. This message alone cannot identify a permission problem. |

### If the permission switch already looks enabled

The reader checks access about once per second while waiting and requests it once per attempt. Check **This copy** in the window against the intended install path. Rebuilt ad hoc signatures can differ even with the same app name.

1. In **System Settings → Privacy & Security → Screen & System Audio Recording**, check the screen recording list. Audio-only access is insufficient. Use **+** to select the exact installed app if needed.
2. Follow any macOS request to reopen. If duplicates exist, choose **Later**, quit normally and manually reopen the intended copy. A warning naming a different copy is a reason to stop.
3. **Optional last resort, only with explicit approval.** If normal authorization and relaunch still fail, a scoped reset followed by normal reauthorization worked in one rebuild. It clears the Screen Recording decision for **all copies** sharing `local.skydive.replyreader.cat`. Quit the affected app first. Only if that reset is intended, run `tccutil reset ScreenCapture local.skydive.replyreader.cat` in Terminal. Reopen the intended copy and respond to macOS. The command grants no access. If refused, stop. Never broaden the reset or bypass system protections. No script or app code runs this command.

## Format

Use **Cat pair** and keep the area clear of other cats and sensitive material. Leave only one short, fully visible line on a plain contrasting background, with a normal space on either side of the words and clear margins outside both cats. Use the Apple color rendering of U+1F431.

    🐱 Hello there 🐱

Use at most 80 characters of plain English text without embedded emoji. Avoid wrapping, tiny fonts and tightly cropped bubbles. Hide any example, prompt, screenshot, or old annotated reply. Wait for the silent baseline before presenting a new reply. A line present during baseline will normally stay silent. If another reader is also monitoring the display, it may produce separate audio.

**Region • all text** reads unfiltered text without markers. It requires manual region selection and **Start**. Keep the controls outside the chosen area. Do not use it for speaker isolation. The app never switches to it automatically.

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
| `bash Tests/BuildFixtures.sh` | Checks help, invalid arguments and the bundle-free source check, rejects a missing SDK override, builds in a path containing spaces with FinderInfo on a disposable input plist, verifies the signature and checks a previous output sentinel. |

Each run gets a fresh temporary directory for caches and outputs. The packaging test removes its own temporary directory on exit to avoid leaving another app with the same identifier. Startup tests simulate attachment and authorization. They cannot exercise SwiftUI window timing, system prompts or live capture.

### Interpreting Vision failures

The full suite reports each rendered case, the error domain and code, and two diagnostic allocations for the same 1024 × 320 420f pixel format. The fast recognition control and pixel-buffer probes are diagnostic only. The app still requires accurate recognition.

In a restricted macOS 26.6.2 test environment, ordinary allocation succeeded while IOSurface-backed allocation and fast Vision returned `-6662` (allocation failed). Accurate Vision returned `Foundation._GenericObjCError.nilError` even for plain text without markers. The empty-pair negative and both valid rendered lines failed during recognition. The empty pair produced an error before classification. The underlying cause of accurate OCR failure remains unknown. Compare `bash test.sh all` in the intended macOS desktop environment using the same SDK. Record the compiler, SDK and diagnostic lines. A passing core suite alone does not establish that OCR or live speech works.
