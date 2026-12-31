# ProCraft VRAM helper

[中文](README.md)

Lets [ProCraft](https://github.com/bearcraft-studios/procraft) keep layers in the VRAM your graphics card has free, so artworks with many layers stutter less. When streaming, recording or another program needs the VRAM, it gives it back by itself.

This is an **unofficial** tool, not connected with ProCraft's author. Back up your artworks first.

## How to use

1. Download it from [Releases](../../releases/latest) and unzip.
2. Drop `ProCraft.exe` onto `ProCraft-VRAM-Helper.cmd`. ProCraft opens together with the helper. After that, just double-click the `.cmd`.
3. For convenience, right-click the tray icon and choose "Put a shortcut on the desktop".

It also attaches to a ProCraft that is already open. Leave its minimised window in the taskbar alone; it leaves by itself when ProCraft closes.

If VRAM is still tight while streaming, use "Leave more VRAM for streaming" in the tray icon (1 or 2 GB more).

## What it does

- **It does not change ProCraft's program file, touch artworks or use the network.** It adjusts ProCraft's VRAM setting while it runs. Quit the helper and the original limit returns.
- **A moving limit**: ProCraft uses at most 2 GB for layers. The helper looks at the VRAM every second and lowers the limit within about 1 to 3 seconds when others need it, raises it again about 30 seconds after they leave, and never goes below 2 GB.
- **Headroom**: 12% of the VRAM (768 MB to 2 GB) is left alone, plus a share for ProCraft's interface and brushes.
- **Less waste**: ProCraft asks for VRAM in 64 MB blocks, which large layers do not fill. The helper makes large layers take only their own size.

## Versions

It does not check version numbers: it looks for the VRAM setting inside the program and changes nothing if it is not found. Confirmed on 64-bit Windows:

- official 0.0.8-beta, 0.0.9-beta and the 0.0.9 nightly 20261224
- the A7 Chinese portable build (based on 0.0.8-beta)
- the A10 and A11 Chinese portable builds (based on 0.0.9-beta; A11 needs helper v2.0.1 or later)

A11 has a higher limit built in (4827 MB on an 8 GB card), so you can normally do without the helper. That limit is set once at startup and does not change when other programs need VRAM; use the helper with it if you want ProCraft to give VRAM back while you stream or record. On A11, attaching, raising the limit and finding an open artwork were tested; competing for VRAM with another program was not.

0.0.7 and older are not supported. Later versions will probably work, but the helper needs an update if this part of ProCraft changes. Cards under 4 GB are left as they are.

## Measured

RTX 5060 laptop (8 GB), Vulkan, 2389×4560 canvas.

| Case | Result |
|---|---|
| 88 layers, only a higher limit | 6.6 GB in use on the card |
| 88 layers, with the helper | 4.5 GB in use, every layer on the card |
| 88 layers, another program taking about 0.9 GB | every layer still on the card, no slow frames logged |
| 130 layers, another program taking about 2.1 GB | limit went from 5.4 GB to 3.4–3.5 GB and back |

The 130-layer test was run on the official 0.0.8, 0.0.9 and A7. On both official versions the picture was identical pixel for pixel before and after. A7 showed one 5×5 pixel difference: a dab whose simulated undo click was missed, which also happens without the helper.

**Not tried yet**: a real OBS stream, long sessions with a pen, AMD and Intel cards, other VRAM sizes, DirectX 12.

## Good to know

- If the layers really do not fit, toggling them still stutters, as in the original.
- After the limit drops, ProCraft releases the VRAM at its next redraw (a stroke or moving the canvas).
- If an artwork was open before the helper started, a few canvas sizes (such as 4096×4096) are not recognised. Reopen the artwork.
- It is not signed, so antivirus software may ask. All the code is in the `.cmd`; open it in a text editor.

## Projects it learned from

The ideas come from these; the code was written anew:

- [patternsleuth](https://github.com/trumank/patternsleuth): finding code through the text it uses, whatever the version
- [comfy-aimdo](https://github.com/Comfy-Org/comfy-aimdo): polling VRAM and keeping headroom
- [VulkanMemoryAllocator](https://github.com/GPUOpen-LibrariesAndSDKs/VulkanMemoryAllocator): choosing a VRAM budget
- [gpu-allocator](https://github.com/Traverse-Research/gpu-allocator) and [wgpu](https://github.com/gfx-rs/wgpu): the libraries ProCraft allocates with; reading them showed the block size problem

## The older tool

`ProCraft-VRAM-Patch.cmd` is v1: it saves a copy of ProCraft with a fixed higher limit and does not adapt. The helper is recommended, and also works with a program made by v1.

[`layers-on-card.patch`](layers-on-card.patch) is the source change for v1, based on `0c29d4d1` of the official main. It has not been compiled or tested.

## Licence

[MIT](LICENSE): use, change and share it freely, keeping the copyright notice. `layers-on-card.patch` contains a little of ProCraft's source, which stays under ProCraft's own licence (MIT or Apache-2.0).
