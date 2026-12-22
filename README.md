# TyporaClip

A small macOS menu-bar app that turns a clipboard image into a self-contained Markdown image in Typora. Send the `.md` file on its own. No image folder, browser, upload service or account is required.

## Install

Download the universal Mac zip from [Releases](https://github.com/Lorre-Ramon/TyporaClip/releases/latest), extract it, and put TyporaClip in Applications before launching. Requires macOS 13 or later on Apple silicon or Intel. The release uses a local ad hoc signature and is not notarized by Apple. If macOS blocks the download, build from the source below.

## Use

1. Copy an image. For a screenshot of a region, press **Control + Shift + Command + 4** and drag.
2. Put your cursor in a blank paragraph in Typora. Press **Option + Command + V**.
3. If the app says **Copied**, press **Command + V**. Move to the next paragraph to see the rendered image.

For one-step paste, click **Enable direct paste…** and grant Accessibility to TyporaClip in System Settings. This is optional. The app checks for permission before sending Command + V to the active Typora process. Reopen the app if macOS asks you to. To revoke access, go to System Settings → Privacy & Security → Accessibility.

Closing the window leaves the app running. Use its photo icon in the menu bar to reopen it, copy Markdown from another app, select an image file, or quit. The shortcut is registered only while Typora is frontmost. If it conflicts with another app, use **Copy as Markdown**, then paste manually.

## What happens to the image

- The longest side is limited to 1,920 pixels without enlarging small images. The app converts to sRGB, applies orientation, and encodes a fresh raster.
- The entire Markdown snippet is capped at 90,000 bytes. In Typora 1.3.7, a 90,000-character Base64 payload previewed but a 110,000-character one displayed as text. See [Typora issue #6057](https://github.com/typora/typora-issues/issues/6057). This is a per-image budget, not a guarantee for long documents.
- Transparent images stay PNG. For opaque images, the app tries JPEG quality 0.85, 0.74 and 0.62, preferring PNG when it fits and savings are small. If necessary it scales down further from the original. Lossy compression can soften small text. Crop dense screenshots before copying.
- The result is plain text in the form `![Image](data:image/png;base64,…)`. Base64 adds about one third to the encoded image size. Compression does not guarantee a smaller file than the original.
- The file picker supports still PNG, JPEG, TIFF, HEIC, WebP, GIF and BMP images that Image I/O can decode. Use the picker for a file copied in Finder. Image data is limited to 64 MiB and 100 megapixels. Multi-frame inputs are rejected when detected. Some apps copy only a single frame.
- Some Markdown readers block data URLs, and large documents can slow editing. Check your recipient’s reader or share a self-contained HTML export. Retain the original for full fidelity.

## Privacy

Conversion happens locally when invoked. No clipboard polling, network calls, tracking or image history. Success replaces the clipboard with Markdown, which contains the image itself. Clipboard managers and Universal Clipboard can still see it. The app checks the clipboard change count before writing and cancels shortcut conversion if Typora has lost focus. Direct paste uses the current insertion point, so keep the intended document active until conversion completes.

## Build and test

With a recent Xcode or Xcode Command Line Tools installation, run the following from this directory on macOS.

```sh
./build.sh test
./build.sh
open .build/TyporaClip.app
```

The build uses Swift, AppKit, Image I/O and the Carbon hotkey API. No packages to install. Tests use generated images and a private test pasteboard. A rebuild can require reauthorizing Accessibility because the app is ad hoc signed.

Independent project. No affiliation with Typora.

## Credits

[Lorre-Ramon](https://github.com/Lorre-Ramon) conceived TyporaClip, defined the workflow, and tested it in Typora. [OpenAI Codex](https://openai.com/codex/) implemented the Swift app, wrote the automated tests, investigated Typora’s image preview limit, and prepared the macOS release.

## License

Copyright © 2026 Lorre-Ramon. TyporaClip uses the [MIT + NO ANTHROPIC License (MITNA-1.0)](LICENSE). Section 2 excludes Anthropic and specified related parties and restricts processing the project with Claude or other Anthropic services.

The [upstream license template](https://github.com/Learnmore-smart/mitna/blob/8aa90e8bf7b7dfa25a3311cc9b0eb29ea1aeee5c/LICENSE) is maintained by Learnmore-smart.
