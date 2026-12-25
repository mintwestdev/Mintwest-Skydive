# Mintwest Skydive · Reply Reader Cat

Experimental macOS app that reads short, visible English replies between two cat markers. This branch contains source and synthetic tests. It includes no compiled app, saved voice choice or screen data.

**Before opening the app**, clear sensitive content from the display. Once authorized, the reader automatically starts watching the entire selected display, including other apps. Any matching line can trigger speech. Building and testing do not start the reader.

## Get the right source

Use macOS 15.2 or newer, Apple Command Line Tools or Xcode with Swift and a compatible macOS SDK, and access to this private repository. Speech uses macOS system speech. No API key or third-party package manager is required.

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
3. Before opening, move that app into a stable, local, writable folder such as `~/Applications/Reply Reader Cat/`. Create the folder if needed. This version leaves any existing `.replyreader-cat-voice` file untouched. It neither reads nor writes voice preferences. Never overwrite a running copy or open competing copies.
4. Open the installed app from Finder. If macOS blocks it or names an unexpected copy, stop and check its path and provenance. Do not clear quarantine or override Gatekeeper.

### Build troubleshooting

| Symptom | Next step |
| --- | --- |
| Missing compiler or tools | Check `xcode-select -p` and `xcrun --find swiftc`. Make sure Apple developer tools are available before retrying. |
| SDK probe failed | Check the final selected SDK and compiler. The scripts try the selected developer tools' default SDK before the one reported by xcrun. An early probe can fail while a later one succeeds. If none work, inspect the printed log path. For a known compatible installed SDK use `READER_SDK="/absolute/path/to/MacOSX.sdk" bash build.sh --check`. Use that same prefix for builds and tests. An explicit override disables fallback. |
| Unwritable output, FinderInfo or resource fork errors | The default work root is ReplyReaderBuilds under the user's temporary directory. Retry with `READER_BUILD_ROOT="/absolute/local/path" bash build.sh` using a fresh, writable, non-synced directory. Leave staging files alone. Use only a verified result. |

## System speech

Both scan areas use the same detached AppKit text view. There is no in-app voice picker, preview, downloaded voice management or AVFoundation fallback. The reader never changes the Mac's voice settings.

To check the system voice separately, use **System Settings → Accessibility → Read & Speak → System voice**. Use the info button to hear a sample. If available, you can select **Siri (Voice 4)** there. That choice affects other apps. See [Apple’s system voice guide](https://support.apple.com/guide/mac-help/change-the-voice-your-mac-uses-to-speak-text-mchlp2290/mac). The Siri assistant setting alone does not establish the voice used for reading text. **The reader cannot force or verify Siri Voice 4.** A Settings sample does not verify playback from the reader.

## First launch and audible check

1. **Decide about capture.** Each new launch attempts **Whole display** monitoring, even if the previous session used a region. Clear private content first. If you consent, respond to the Screen Recording prompt for this copy. Otherwise dismiss it and click **Stop**. Refocusing the window or granting access later cannot restart a stopped session. The app adds no login item.
2. **Choose the scan area.** Click **Stop** before changing it. **Automatic · reader display** follows the attached window while permission is pending, with the primary display as fallback. The choice locks when reading starts. For a smaller area choose **Selected region → Select Region…** and drag around the intended line with room for both markers. Keep the controls outside the selection. Both modes require the same cat pair.
3. **Start and wait.** Hide this document and other examples. Click **Start** if stopped. Wait for **Watching for marked replies** with no marked line visible. The first stable view is silent.
4. **Show one new line** using the format below. Keep it visible and still. Check that you hear only the enclosed words once. Use a fresh phrase for each attempt. A line present during baseline may already count as seen. Stop requests speech cancellation, but audio may continue.

## If startup or reading stalls

| Reader status | What to check |
| --- | --- |
| Connecting to the reader window… | The controls are still attaching. After ten unsuccessful checks the reader stops waiting. Once visible, click **Start** to retry. |
| Waiting for Screen Recording | The running copy's access check returned false. See the steps below. |
| Waiting for stable baseline… or Unclear cat pair | Clear other markers and partial lines. Wait for the watching status before introducing a fresh line. |
| Watching for marked replies, but silent | Check the scan area and margins, then try a new phrase. Check audio output and the system voice sample separately. A request can be silent or interrupted. |
| Capture or OCR failed | Check the display and authorization. Run the synthetic tests below to check Vision separately. This message alone cannot identify a permission problem. |

### If the permission switch already looks enabled

Whole display startup checks access about once per second while waiting and requests it once per attempt. Check **This copy** in the window against the intended install path. Rebuilt ad hoc signatures can differ even with the same app name. Region startup requires existing access. If it is missing, check Settings and click **Start** again after authorization.

1. In **System Settings → Privacy & Security → Screen & System Audio Recording**, check the screen recording list. Audio-only access is insufficient. Use **+** to select the exact installed app if needed.
2. Follow any macOS request to reopen. If duplicates exist, choose **Later**, quit normally and manually reopen the intended copy. A warning naming a different copy is a reason to stop.
3. **Optional last resort, only with explicit approval.** If normal authorization and relaunch still fail, a scoped reset followed by normal reauthorization worked in one rebuild. It clears the Screen Recording decision for **all copies** sharing `local.skydive.replyreader.cat`. Quit the affected app first. Only if that reset is intended, run `tccutil reset ScreenCapture local.skydive.replyreader.cat` in Terminal. Reopen the intended copy and respond to macOS. The command grants no access. If refused, stop. Never broaden the reset or bypass system protections. No script or app code runs this command.

## Format

Keep the area clear of other cats and sensitive material. Leave only one short, fully visible line on a plain contrasting background, with a normal space on either side of the words and clear margins outside both cats. Use the Apple color rendering of U+1F431.

    🐱 Hello there 🐱

Use at most 120 characters of plain English text without embedded emoji. The limit applies to the raw OCR observation, including spaces and punctuation before normalization. A longer line can still exceed marker spacing limits or split into multiple observations. Avoid wrapping, tiny fonts and tightly cropped bubbles. Hide any example, prompt, screenshot, or old annotated reply. Wait for the silent baseline before presenting a new reply. A line present during baseline will normally stay silent. If another reader is also monitoring the display, it may produce separate audio.

**Compatibility change.** Selected region replaces the old unfiltered region mode. Only the chosen rectangle is searched. A pair outside the rectangle is invisible to the detector. The region must fit on one display and exclude the controls. A display change clears the selection. The reader never expands an invalid region to a whole display during a session.

## Detection and privacy

Whole display captures the entire chosen display, including other visible apps. All matching uses local CoreText, CoreGraphics and Vision. There is no network client, transcript, screenshot file, clipboard use or global keyboard automation. The image and pixel buffers are processed in memory. The cached templates are locally rendered emoji, never screen samples.

The detector does not assume Vision will transcribe emoji. It finds warm-color components and compares normalized patches against locally rendered cat and lookalike glyphs at multiple scales. It requires two strong, similar matches of roughly equal size and aligned height, clear margins and consistent gap color. A recognized extra or uncertain candidate vetoes the frame. It crops the strip between the two matches and uses accurate English Vision OCR there only. It requires one centered observation spanning the strip, at least 0.85 confidence and a nonempty payload. It never joins split observations or reads neighboring lines as a fallback.

A second independent capture must yield the same accepted text. Rejection resets stability. A change, loss or ambiguity requests speech cancellation. Normalized marked messages are deduplicated across the session, with a limit of 512 distinct keys. Stop cancels the loop and resets state. A private UUID guards the session only and is never displayed or used as proof of source.

### What happens after a missed reply

- The reader reserves the normalized key before speech. Case and punctuation variants can share a key. The silent baseline counts toward the 512-key cap. The reader never evicts a key to make room.
- Only a failed text or selection-range check **before** calling `startSpeaking` permits one more attempt. That attempt needs two fresh matching frames. Once dispatched, the key remains suppressed for the session, even after a cancellation or an inaudible request. AppKit gives no reliable audible-start receipt here. Starting a new session creates a new silent baseline.
- If a screenshot callback returns neither an image nor an error, the reader breaks confirmation, requests silence and allows up to two fresh reads after 250 and 500 ms. A successful read resets the consecutive failure count. A third empty result stops monitoring. An explicit capture error, lost access, invalid area or thrown Vision error stops monitoring without retry. A callback that never arrives has no timeout.

## Reliability limits

**Cat pairs do not authenticate the sender.** Any app, tab, prompt or image that displays a matching pair with text can trigger speech. Two unrelated aligned cats with text between them may look like a valid annotation. Similar icons and recognition errors can falsely match. Detected ambiguity blocks speech, but a missed third cat or partial glyph may go unnoticed. Avoid private material.

The visual thresholds are uncalibrated. Different emoji fonts, sticker artwork, browser substitutions, orange backgrounds, outlines, animation, scaling, clipping, very short text, multi-column content, low contrast and OCR segmentation may all cause misses or errors. The warm component must be approximately 14–150 pixels tall. The detector can also reject cluttered scenes. No guarantee that a given Skydive rendering will match. Both areas use 200/150 ms timing targets and a minimum 40 ms pause after processing. Whole-display pixel scanning and first-use template generation have unmeasured CPU, memory and latency costs.

## Reproducible tests

Run from the source directory. These commands use synthetic data. They never launch the reader, request screen access or play speech.

| Command | Coverage |
| --- | --- |
| `bash test.sh core` | Startup policy, window timeout and retry, consent and Stop ordering, compile-time speech restrictions, simulated dispatch and cancellation, empty captures, stale callbacks, area geometry, synthetic OCR length boundaries, deduplication and light/dark glyph location. Explicitly skips Vision recognition. |
| `bash test.sh all` (default) | Core plus standalone Vision controls and rendered negative and positive OCR cases. Required failures return a nonzero exit code. |
| `bash Tests/BuildFixtures.sh` | Checks help, invalid arguments and the bundle-free source check, rejects a missing SDK override, builds in a path containing spaces with FinderInfo on a disposable input plist, verifies the signature and checks a previous output sentinel. |

Each run gets a fresh temporary directory for caches and outputs. The packaging test removes its own temporary directory on exit to avoid leaving another app with the same identifier. Startup tests simulate attachment and authorization. They cannot exercise SwiftUI window timing, system prompts or live capture.

### Interpreting Vision failures

The full suite reports each rendered case, the error domain and code, and two diagnostic allocations for the same 1024 × 320 420f pixel format. The fast recognition control and pixel-buffer probes are diagnostic only. The app still requires accurate recognition.

In a restricted macOS 26.6.2 test environment, ordinary allocation succeeded while IOSurface-backed allocation and fast Vision returned `-6662` (allocation failed). Accurate Vision returned `Foundation._GenericObjCError.nilError` even for plain text without markers. The empty-pair negative and both valid rendered lines failed during recognition. The empty pair produced an error before classification. A separate normal Terminal run was reported to have zero required failures. The results depend on context, and the cause remains unknown. Compare `bash test.sh all` in the intended macOS desktop environment using the same SDK. Record the compiler, SDK and diagnostic lines. A passing core suite alone does not establish that OCR or live speech works.
