# ProCraft VRAM patch

[中文](README.md)

Lets [ProCraft](https://github.com/bearcraft-studios/procraft) keep more layers on discrete GPUs with 6 GB of memory or more, which reduces stutter in artworks with many layers.

This tool is **unofficial** and not affiliated with ProCraft's authors. Back up your artworks before using it. Its messages are in Chinese.

## Supported versions

All Windows x64:

- Official 0.0.8-beta portable
- Official 0.0.9-beta portable
- A7 Chinese portable build (based on 0.0.8-beta)

The tool refuses any other version and changes nothing. Installed (non-portable) builds are untested.

## Usage

1. Download `ProCraft-VRAM-Patch.zip` from [Releases](../../releases/latest) and unzip it.
2. Close ProCraft and drag your `ProCraft.exe` onto `ProCraft-VRAM-Patch.cmd`.
3. Open the new `ProCraft-显存优化版.exe` that appears next to the original.

The original program is not modified. To go back, use the original `ProCraft.exe` and delete the new file. Both open the same artworks, so don't run them at the same time.

The tool doesn't use the network or need Python. It is unsigned, so Windows or antivirus software may warn about it. All of its code is in the `.cmd` file, which opens in any text editor.

## Why it stutters

On a discrete GPU, ProCraft uses at most 2 GB for layers, however large the card is. Layers that don't fit are kept compressed in system memory and copied back when you show or hide layers, which drops frames.

The tool raises the limit to the smaller of "VRAM − 3 GB" and "70% of VRAM": 3 GB on a 6 GB card, 5 GB on 8 GB, 8.25 GB on 12 GB. It refuses cards under 6 GB.

## Measurements

Laptop RTX 5060 (8 GB), Vulkan, one 2389×4560 artwork with 86–88 paint layers, showing and hiding layers and groups with a mouse:

| Version | Layers that don't fit | Cache remake per toggle |
|---|---|---|
| A7 original | 44 | 298–547 ms |
| A7 patched | 0 | 9–63 ms |
| Official 0.0.9 original | 46 | 85–326 ms |
| Official 0.0.9 patched | 0 | no remakes or slow frames logged |
| Official 0.0.8 patched | 0 | no remakes or slow frames logged |

For the original official 0.0.8, only the 2 GB limit was confirmed; toggles were not timed.

The patched A7 build was also used for about half an hour of real pen drawing, with 2 frames over 100 ms. The official builds only had the short test above.

**The cost is higher GPU memory use**: about 6.4 GB in total on the card with this artwork open, against about 2.2 GB for the original 0.0.9. Keep that in mind when running games, screen recorders or other GPU-heavy software alongside it.

AMD and Intel discrete GPUs, other memory sizes and DirectX 12 are untested.

## For developers

[`layers-on-card.patch`](layers-on-card.patch) is the equivalent source change, made against upstream main `0c29d4d1`; apply it with `git apply`. It applies cleanly but **has not been compiled, and its tests have not been run**.

The tool searches for a machine-code pattern, patches only if there is exactly one match, and keeps the length unchanged. The patterns and replacements for each version are in the `.cmd` file.
