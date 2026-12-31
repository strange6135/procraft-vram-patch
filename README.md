# ProCraft 显存助手

[English](README.en.md)

让 [ProCraft](https://github.com/bearcraft-studios/procraft) 用上显卡空闲的显存来放图层，减少图层很多时的卡顿。直播、录屏或别的软件占用显存时，它会自动让出来。

这是**非官方**工具，和 ProCraft 作者无关。使用前请先备份作品。

## 怎么用

1. 在 [Releases](../../releases/latest) 下载并解压。
2. 把 `ProCraft.exe` 拖到 `ProCraft-VRAM-Helper.cmd` 上，ProCraft 会和助手一起打开。以后直接双击 `.cmd` 就行。
3. 想更方便，右键点屏幕右下角的托盘图标，选“在桌面放一个快捷方式”。

ProCraft 已经开着时，双击 `.cmd` 也能接上。任务栏里会有一个最小化的助手窗口，别关它；ProCraft 关闭后它会自己退出。

要直播时，如果觉得显存还是紧，在托盘图标里把“直播、录屏时多留显存”调成再多留 1 GB 或 2 GB。

## 它做了什么

- **不改 ProCraft 的程序文件，不读写作品，不联网**，只在 ProCraft 运行时调节它的显存设置。退出助手，上限就恢复原样。
- **动态上限**：ProCraft 原本最多用 2 GB 显存放图层。助手每秒看一次显存，按空闲量调节上限：别的程序要用时约 1～3 秒内降低，对方退出约 30 秒后再升回来，最低不少于 2 GB。
- **始终留余量**：总显存的 12% 不去占用（最少 768 MB，最多 2 GB），另外再给 ProCraft 的界面和笔刷留一份。
- **减少浪费**：ProCraft 每次按 64 MB 一块申请显存，大图层装不满，白占一截。助手让大图层按实际大小申请。

## 支持的版本

不按版本号判断，而是在程序里找显存设置的位置，找不到就什么都不改。已确认能用（Windows 64 位）：

- 官方 0.0.8-beta、0.0.9-beta、0.0.9 每夜版 20261224
- A7 中文便携版（基于 0.0.8-beta）
- A10、A11 中文便携版（基于 0.0.9-beta，A11 需要助手 v2.0.1 或更新）

A11 自带了放宽的显存上限（8 GB 显卡上是 4827 MB），平时可以不用助手。但那个上限是启动时定好的，不会随别的程序占用而变；直播、录屏时想让它自动让出显存，再配合助手用。A11 上试过连接、调高上限和识别打开的画，还没有做过别的程序抢显存的测试。

0.0.7 及更早的版本不支持。以后的新版本多半能直接用，但作者如果改了这部分代码，就需要更新助手。显存不到 4 GB 的显卡保持原样。

## 实测

RTX 5060 笔记本（8 GB）、Vulkan，画布 2389×4560。

| 情形 | 结果 |
|---|---|
| 88 层，只放宽上限 | 整张显卡占用 6.6 GB |
| 88 层，用助手 | 整张显卡占用 4.5 GB，图层全部留在显卡里 |
| 88 层，另有程序占约 0.9 GB | 图层仍全部留在显卡里，没有卡顿记录 |
| 130 层，另有程序占约 2.1 GB | 上限从 5.4 GB 降到 3.4～3.5 GB，对方退出后恢复 |

130 层的测试在官方 0.0.8、0.0.9 和 A7 上各做了一遍。官方两个版本调节前后画面逐像素一致；A7 有一处 5×5 像素的差异，是模拟的撤回点击没生效留下的笔点，不开助手时也会出现。

**还没试过**：真实的 OBS 直播、数位笔长时间作画、AMD 和 Intel 显卡、其他显存大小、DirectX 12。

## 要知道的

- 图层实在太多、放不下时，开关图层仍会卡，和原版一样要搬运图层。
- 上限降低后，ProCraft 要等下一次画面更新（落笔、移动画布）才真正让出显存。
- 先开画、后开助手时，个别尺寸的画（如 4096×4096）认不出来，重新打开那幅画即可。
- 没有数字签名，杀毒软件可能会提醒。代码都在 `.cmd` 里，可以用记事本打开看。

## 参考的项目

思路来自下面几个项目，代码是重新写的：

- [patternsleuth](https://github.com/trumank/patternsleuth)：靠程序里的文字找到代码位置，不依赖版本
- [comfy-aimdo](https://github.com/Comfy-Org/comfy-aimdo)：定时查看显存并留出余量
- [VulkanMemoryAllocator](https://github.com/GPUOpen-LibrariesAndSDKs/VulkanMemoryAllocator)：显存预算的取值
- [gpu-allocator](https://github.com/Traverse-Research/gpu-allocator)、[wgpu](https://github.com/gfx-rs/wgpu)：ProCraft 用的显存分配库，块大小的问题是读它们的源码找到的

## 旧工具

`ProCraft-VRAM-Patch.cmd` 是 v1：另存一个上限固定的 ProCraft，不会动态调节。建议改用助手。助手也能配合 v1 生成的程序使用。

[`layers-on-card.patch`](layers-on-card.patch) 是 v1 对应的源码改法，基于官方 main 的 `0c29d4d1`，还没有编译和测试。

## 许可证

[MIT](LICENSE)：可以自由使用、修改和分享，保留版权声明即可。`layers-on-card.patch` 含有 ProCraft 的少量源码，那部分沿用 ProCraft 自己的许可证（MIT 或 Apache-2.0）。
