@setlocal DisableDelayedExpansion & set "PV_SELF=%~f0" & set "PV_EXE=%~1" & start "ProCraft VRAM helper" /min powershell -NoProfile -Command "$t=[IO.File]::ReadAllText($env:PV_SELF,[Text.Encoding]::UTF8); $i=$t.LastIndexOf('#PS'+'START'); $j=$t.LastIndexOf('#CS'+'START'); $code=$t.Substring($j+8); . ([ScriptBlock]::Create($t.Substring($i,$j-$i)))" & exit /b
#PSSTART
# ProCraft 显存助手（非官方）/ ProCraft VRAM helper (unofficial)
# 和 ProCraft 一起运行，按显卡当前的空闲显存，随时调节 ProCraft 能用来放图层的显存。
# 不改动 ProCraft 的程序文件，不读写作品，不联网。只写自己的设置和记录：%APPDATA%\ProCraft-VRAM-Helper
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$zh = "$([Globalization.CultureInfo]::InstalledUICulture.Name) $([Globalization.CultureInfo]::CurrentUICulture.Name)" -match 'zh'
function L($a, $b) { if ($zh) { $a } else { $b } }
$name = L 'ProCraft 显存助手' 'ProCraft VRAM helper'
$Host.UI.RawUI.WindowTitle = $name
Write-Host (L "ProCraft 显存助手正在运行。`n`n这个窗口最小化放着就行，关掉它助手就停了。ProCraft 关闭后它会自己退出。`n状态和设置在屏幕右下角的托盘图标里（点右键）。" "The ProCraft VRAM helper is running.`n`nLeave this window minimised: closing it stops the helper. It leaves by itself when ProCraft closes.`nStatus and settings are in its tray icon (right click).")
function Say($text) { $top = New-Object Windows.Forms.Form -Property @{ TopMost = $true }; [void][Windows.Forms.MessageBox]::Show($top, $text, $name) }
try {
    $home2 = $env:PV_HOME; if (-not $home2) { $home2 = Join-Path $env:APPDATA 'ProCraft-VRAM-Helper' }
    [void][IO.Directory]::CreateDirectory($home2)
    $keep = Join-Path $home2 'exe.txt'
    function Find-Running($path) {
        Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like '*procraft*' -and $_.Path -and (-not $path -or $_.Path -eq $path) } | Select-Object -First 1
    }

    # 用哪个 ProCraft：拖上来的 > 正在运行的 > 上次用的 > 同一文件夹里的 > 自己选
    $exe = $env:PV_EXE
    if ($exe -and [IO.Path]::GetExtension($exe) -eq '.lnk') { $exe = (New-Object -ComObject WScript.Shell).CreateShortcut($exe).TargetPath }
    if (-not $exe) { $p = Find-Running $null; if ($p) { $exe = $p.Path } }
    if (-not $exe -and (Test-Path -LiteralPath $keep)) { $exe = [IO.File]::ReadAllText($keep).Trim() }
    if (-not $exe -or -not (Test-Path -LiteralPath $exe -PathType Leaf)) { $exe = Join-Path ([IO.Path]::GetDirectoryName($env:PV_SELF)) 'ProCraft.exe' }
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
        $d = New-Object Windows.Forms.OpenFileDialog
        $d.Title = L '请选择你的 ProCraft.exe' 'Choose your ProCraft.exe'; $d.Filter = 'ProCraft|*.exe'
        if ($d.ShowDialog() -ne 'OK') { return }
        $exe = $d.FileName
    }
    $exe = (Get-Item -LiteralPath $exe).FullName
    if ([IO.Path]::GetExtension($exe) -ne '.exe') { Say (L '请把 ProCraft.exe 拖上来，不是压缩包。' 'Please drop ProCraft.exe itself, not an archive.'); return }

    Add-Type -TypeDefinition $code -ReferencedAssemblies System.Windows.Forms, System.Drawing
    $at = [ProCraftVram.Helper]::Locate($exe)
    $p = Find-Running $exe
    if ($at -eq 0) {
        Say (L "没在这个程序里认出 ProCraft 的显存设置，助手不会改动任何东西。`n`n$exe`n`n如果它确实是 ProCraft，可能是 0.0.7 或更早的版本，也可能是助手还不认识的新版本。" "ProCraft's VRAM setting was not recognised in this program, so nothing will be changed.`n`n$exe`n`nIf it is ProCraft, it may be 0.0.7 or older, or a newer build this helper does not know yet.")
        return
    }
    [IO.File]::WriteAllText($keep, $exe)
    if (-not $p) { $p = Start-Process -FilePath $exe -WorkingDirectory ([IO.Path]::GetDirectoryName($exe)) -PassThru }
    [ProCraftVram.Helper]::Run($p.Id, $exe, $at, $home2, $env:PV_SELF, $false)
}
catch { Say ((L '出错了，ProCraft 不受影响：' 'Something went wrong; ProCraft is not affected: ') + "`n`n" + $_) }
#CSSTART
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;

namespace ProCraftVram
{
    static class Native
    {
        [DllImport("kernel32.dll", SetLastError = true)] public static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
        [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
        [DllImport("kernel32.dll", SetLastError = true)] public static extern bool ReadProcessMemory(IntPtr p, IntPtr at, [Out] ulong[] to, IntPtr size, out IntPtr done);
        [DllImport("kernel32.dll", SetLastError = true)] public static extern bool WriteProcessMemory(IntPtr p, IntPtr at, ulong[] from, IntPtr size, out IntPtr done);
        [DllImport("kernel32.dll")] public static extern IntPtr VirtualQueryEx(IntPtr p, IntPtr at, out Region r, IntPtr size);

        [StructLayout(LayoutKind.Sequential)]
        public struct Region { public IntPtr Base; public IntPtr AllocBase; public uint AllocProtect; public uint Pad1; public IntPtr Size; public uint State; public uint Protect; public uint Type; public uint Pad2; }

        [DllImport("pdh.dll", CharSet = CharSet.Unicode)] public static extern int PdhOpenQueryW(string src, IntPtr user, out IntPtr query);
        [DllImport("pdh.dll", CharSet = CharSet.Unicode)] public static extern int PdhAddEnglishCounterW(IntPtr query, string path, IntPtr user, out IntPtr counter);
        [DllImport("pdh.dll")] public static extern int PdhCollectQueryData(IntPtr query);
        [DllImport("pdh.dll", CharSet = CharSet.Unicode)] public static extern int PdhGetFormattedCounterArrayW(IntPtr counter, uint format, ref uint size, out uint count, IntPtr buffer);


        [DllImport("dxgi.dll")] public static extern int CreateDXGIFactory1(ref Guid iid, out IntPtr factory);
    }

    /// 显卡的总显存，按 LUID 查。DXGI 对所有品牌通用。
    static class Cards
    {
        [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int EnumAdapters1(IntPtr self, uint i, out IntPtr adapter);
        [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int GetDesc1(IntPtr self, IntPtr desc);

        public static Dictionary<string, KeyValuePair<string, long>> List()
        {
            var cards = new Dictionary<string, KeyValuePair<string, long>>();
            Guid iid = new Guid("770aae78-f26f-4dba-a829-253c83d1b387");
            IntPtr f;
            if (Native.CreateDXGIFactory1(ref iid, out f) != 0) return cards;
            IntPtr mem = Marshal.AllocHGlobal(512);
            try
            {
                var next = (EnumAdapters1)Marshal.GetDelegateForFunctionPointer(Slot(f, 12), typeof(EnumAdapters1));
                for (uint i = 0; i < 32; i++)
                {
                    IntPtr a;
                    if (next(f, i, out a) != 0) break;
                    var desc = (GetDesc1)Marshal.GetDelegateForFunctionPointer(Slot(a, 10), typeof(GetDesc1));
                    if (desc(a, mem) == 0)
                    {
                        // WCHAR[128]，4 个 UINT，3 个 SIZE_T，LUID
                        string name = Marshal.PtrToStringUni(mem);
                        long dedicated = Marshal.ReadInt64(mem, 272);
                        string luid = string.Format("0x{1:x8}_0x{0:x8}", Marshal.ReadInt32(mem, 296), Marshal.ReadInt32(mem, 300));
                        cards[luid] = new KeyValuePair<string, long>(name, dedicated);
                    }
                    Marshal.Release(a);
                }
            }
            finally { Marshal.FreeHGlobal(mem); Marshal.Release(f); }
            return cards;
        }

        static IntPtr Slot(IntPtr obj, int i) { return Marshal.ReadIntPtr(Marshal.ReadIntPtr(obj), i * IntPtr.Size); }
    }

    /// 任务管理器用的同一组计数器：整张卡和每个程序各占多少专用显存。
    class Usage
    {
        IntPtr query, whole, each;
        public bool Ok;

        public Usage()
        {
            Ok = Native.PdhOpenQueryW(null, IntPtr.Zero, out query) == 0
                && Native.PdhAddEnglishCounterW(query, "\\GPU Adapter Memory(*)\\Dedicated Usage", IntPtr.Zero, out whole) == 0
                && Native.PdhAddEnglishCounterW(query, "\\GPU Process Memory(*)\\Dedicated Usage", IntPtr.Zero, out each) == 0;
        }

        static Dictionary<string, long> Values(IntPtr counter)
        {
            var all = new Dictionary<string, long>();
            uint size = 0, count;
            Native.PdhGetFormattedCounterArrayW(counter, 0x400, ref size, out count, IntPtr.Zero);
            if (size == 0) return all;
            IntPtr mem = Marshal.AllocHGlobal((int)size);
            try
            {
                if (Native.PdhGetFormattedCounterArrayW(counter, 0x400, ref size, out count, mem) != 0) return all;
                for (int i = 0; i < count; i++)
                {
                    IntPtr item = new IntPtr(mem.ToInt64() + i * 24);
                    if (Marshal.ReadInt32(item, 8) > 1) continue;
                    all[Marshal.PtrToStringUni(Marshal.ReadIntPtr(item)).ToLowerInvariant()] = Marshal.ReadInt64(item, 16);
                }
            }
            finally { Marshal.FreeHGlobal(mem); }
            return all;
        }

        /// 找到这个程序所在的显卡，给出整张卡的占用和它自己的占用。
        public bool Read(int pid, out string luid, out long used, out long own)
        {
            luid = null; used = 0; own = -1;
            if (!Ok || Native.PdhCollectQueryData(query) != 0) return false;
            string mine = "pid_" + pid + "_luid_";
            foreach (var v in Values(each))
                if (v.Key.StartsWith(mine) && v.Value > own)
                {
                    own = v.Value;
                    string rest = v.Key.Substring(mine.Length);
                    luid = rest.Substring(0, rest.IndexOf("_phys"));
                }
            if (luid == null) return false;
            foreach (var v in Values(whole)) if (v.Key.StartsWith("luid_" + luid)) used += v.Value;
            return used > 0;
        }
    }

    /// 在程序文件里找“图层显存上限”这个变量的位置。只认日志里那句话和用到它的代码，不认版本。
    static class Locator
    {
        class Section { public uint Va, Size, Raw, RawSize, Flags; }

        public static uint Find(string exe)
        {
            using (var f = new FileStream(exe, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
            {
                byte[] head = Part(f, 0, 4096);
                int pe = BitConverter.ToInt32(head, 0x3c);
                if (head[0] != 'M' || pe < 0 || pe > 3000 || BitConverter.ToUInt16(head, pe + 4) != 0x8664) return 0;
                ulong image = BitConverter.ToUInt64(head, pe + 48);
                int n = BitConverter.ToUInt16(head, pe + 6), at = pe + 24 + BitConverter.ToUInt16(head, pe + 20);
                var sections = new List<Section>();
                for (int i = 0; i < n && at + 40 <= head.Length; i++, at += 40)
                    sections.Add(new Section { Size = Math.Max(BitConverter.ToUInt32(head, at + 8), BitConverter.ToUInt32(head, at + 16)), Va = BitConverter.ToUInt32(head, at + 12), RawSize = BitConverter.ToUInt32(head, at + 16), Raw = BitConverter.ToUInt32(head, at + 20), Flags = BitConverter.ToUInt32(head, at + 36) });

                byte[] words = Encoding.ASCII.GetBytes("the layers' textures may take ");
                var wanted = new HashSet<long>();
                foreach (var s in sections)
                {
                    if ((s.Flags & 0x20000000) != 0) continue;
                    byte[] d = Part(f, s.Raw, s.RawSize);
                    for (int i = Next(d, words, 0); i >= 0; i = Next(d, words, i + 1)) { wanted.Add((long)s.Va + i); wanted.Add((long)s.Va + i - 1); }
                }
                if (wanted.Count == 0) return 0;
                // 旧编译器会多一张指向这句话的表
                var tables = new List<long>();
                foreach (var s in sections)
                {
                    if ((s.Flags & 0x20000000) != 0 || s.RawSize > (64u << 20)) continue;
                    byte[] d = Part(f, s.Raw, s.RawSize);
                    for (int i = 0; i + 8 <= d.Length; i += 8) { long v = (long)(BitConverter.ToUInt64(d, i) - image); if (v > 0 && wanted.Contains(v)) tables.Add((long)s.Va + i); }
                }
                foreach (long t in tables) wanted.Add(t);

                var found = new HashSet<uint>();
                foreach (var s in sections)
                {
                    if ((s.Flags & 0x20000000) == 0) continue;
                    byte[] d = Part(f, s.Raw, s.RawSize);
                    for (int i = 0; i + 7 <= d.Length; i++)
                    {
                        if (d[i + 1] != 0x8d || !RipOperand(d, i) || !wanted.Contains((long)s.Va + i + 7 + BitConverter.ToInt32(d, i + 3))) continue;
                        // 写完日志，紧接着就把上限存进全局变量：mov [rip+x], r64
                        // 有的版本（如 A11）把这一步单独编成一个小函数：call 过去，开头就是 mov [rip+x], rcx; ret
                        for (int j = i + 7; j < i + 0x400 && j + 7 <= d.Length; j++)
                        {
                            int k = j;
                            if (d[j] == 0xe8)
                            {
                                long into = (long)j + 5 + BitConverter.ToInt32(d, j + 1);
                                if (into < 0 || into + 8 > d.Length) continue;
                                k = (int)into;
                                if (d[k] != 0x48 || d[k + 1] != 0x89 || d[k + 2] != 0x0d || d[k + 7] != 0xc3) continue;
                            }
                            else if (d[j + 1] != 0x89 || !RipOperand(d, j)) continue;
                            long to = (long)s.Va + k + 7 + BitConverter.ToInt32(d, k + 3);
                            Section w = sections.Find(x => to >= x.Va && to + 8 <= (long)x.Va + x.Size);
                            if (w != null && (w.Flags & 0x80000000) != 0 && to % 8 == 0) { found.Add((uint)to); break; }
                        }
                    }
                }
                if (found.Count != 1) return 0;
                foreach (uint v in found) return v;
                return 0;
            }
        }

        static bool RipOperand(byte[] d, int i) { return (d[i] == 0x48 || d[i] == 0x4c) && (d[i + 2] & 0xc7) == 5; }

        static byte[] Part(FileStream f, long at, long size)
        {
            size = Math.Max(0, Math.Min(size, f.Length - at));
            byte[] d = new byte[size]; f.Position = at; int got = 0, r;
            while (got < d.Length && (r = f.Read(d, got, d.Length - got)) > 0) got += r;
            return d;
        }

        static int Next(byte[] d, byte[] what, int from)
        {
            while (from >= 0 && from + what.Length <= d.Length)
            {
                int i = Array.IndexOf(d, what[0], from); if (i < 0 || i + what.Length > d.Length) return -1;
                int k = 1; while (k < what.Length && d[i + k] == what[k]) k++;
                if (k == what.Length) return i;
                from = i + 1;
            }
            return -1;
        }
    }

    /// 一个正在运行的 ProCraft。
    class Target : IDisposable
    {
        public const ulong Tag = 0x2B5A400;        // 我们写进去的上限都带这个尾数（约 43 MB），内存里别的数不会碰巧长成这样
        const int Most = 4;
        const int Near = 256;                      // 画布的上限和宽高在同一个结构里，相距不到 2 KB
        const ulong Others = 7 * 4;                // 画布自己另占 7 层的量，每像素 4 字节（ProCraft 的 CANVAS_LAYERS）

        class Spot { public long At; public ulong Value; public long SizeAt; public ulong Size; }

        public readonly Process P;
        readonly IntPtr h;
        readonly long global;
        readonly List<Spot> spots = new List<Spot>();
        readonly List<ulong> budgets = new List<ulong>();
        /// 显存分配库（gpu-allocator）按最大 64 MB 一块要显存，41.6 MB 的图层一块只放得下一层，白占三分之一。
        /// 块的上限改成 8 MB 后，大图层都按实际大小单独申请。四个数必须一字不差才改。
        static readonly ulong[] Blocks = { 8ul << 20, 64ul << 20, 4ul << 20, 32ul << 20 };
        public bool Compact;
        public ulong Original;                     // ProCraft 自己定的上限
        public ulong Now;
        public int Canvases { get { return spots.Count; } }

        public Target(Process p, uint rva)
        {
            P = p;
            h = Native.OpenProcess(0x0010 | 0x0020 | 0x0008 | 0x0400, false, p.Id);
            if (h == IntPtr.Zero) throw new UnauthorizedAccessException();
            global = p.MainModule.BaseAddress.ToInt64() + rva;
        }

        public void Dispose() { Native.CloseHandle(h); }

        bool Peek(long at, out ulong v)
        {
            var b = new ulong[1]; IntPtr n;
            bool ok = Native.ReadProcessMemory(h, new IntPtr(at), b, new IntPtr(8), out n) && n.ToInt64() == 8;
            v = b[0]; return ok;
        }

        bool Poke(long at, ulong v) { IntPtr n; return Native.WriteProcessMemory(h, new IntPtr(at), new[] { v }, new IntPtr(8), out n) && n.ToInt64() == 8; }

        /// ProCraft 准备好了没有（它启动时会先放初始值，显卡就绪后再定一次）。
        public bool Ready()
        {
            ulong v;
            if (!Peek(global, out v)) return false;
            if (v == Now && v != 0) return true;
            if (v < (256ul << 20) || v > (64ul << 30)) return false;
            if (!Ours(v)) { Original = v; Now = 0; }
            Remember(v);
            return true;
        }

        static bool Ours(ulong v) { return (v & 0x7FFFFFF) == Tag; }      // 上限都按 128 MB 取整再加尾数

        void Remember(ulong v) { budgets.Remove(v); budgets.Add(v); if (budgets.Count > 12) budgets.RemoveAt(0); }

        /// 把上限改成 budget，已经打开的画也一起改。返回还有没有画跟丢了。
        public bool Set(ulong budget)
        {
            bool lost = false;
            for (int i = spots.Count - 1; i >= 0; i--)
            {
                Spot s = spots[i]; ulong v, z;
                // 画关掉后那块内存会挪作他用：数值和画布尺寸都还对得上才写
                if (!Peek(s.At, out v) || v != s.Value || !Peek(s.SizeAt, out z) || z != s.Size) { spots.RemoveAt(i); lost = true; continue; }
                ulong area = (s.Size & 0xffffffff) * (s.Size >> 32), rest = area * Others;
                ulong want = Math.Max(budget > rest ? budget - rest : 0, area * 4);
                if (want != v && Poke(s.At, want)) s.Value = want;
            }
            if (budget != Now && Poke(global, budget)) { Now = budget; Remember(budget); }
            return lost;
        }

        /// 找出已经打开的画各自记着的上限：数值必须正好等于“上限 − 7 层”，并且旁边就放着这幅画的宽和高。
        public int Scan()
        {
            ulong top = 0; foreach (ulong b in budgets) top = Math.Max(top, b);
            var known = budgets.ToArray();
            long at = 0; var r = new Native.Region(); IntPtr rs = new IntPtr(Marshal.SizeOf(typeof(Native.Region)));
            const int Words = 1 << 20;
            var buf = new ulong[Words + 2 * Near];
            var stacks = new HashSet<long>(); var regions = new List<Native.Region>();
            while (Native.VirtualQueryEx(h, new IntPtr(at), out r, rs) != IntPtr.Zero)
            {
                if ((r.Protect & 0x100) != 0) stacks.Add(r.AllocBase.ToInt64());
                else if (r.State == 0x1000 && r.Type == 0x20000 && r.Protect == 4 && r.Size.ToInt64() <= (256L << 20)) regions.Add(r);
                long next = r.Base.ToInt64() + r.Size.ToInt64(); if (next <= at) break; at = next;
            }
            var hits = new List<Spot>(); var blocks = new List<long>();
            foreach (var g in regions)
            {
                if (stacks.Contains(g.AllocBase.ToInt64())) continue;
                long start = g.Base.ToInt64(), words = g.Size.ToInt64() / 8;
                for (long from = 0; from < words; from += Words)
                {
                    long lo = Math.Max(0, from - Near), hi = Math.Min(words, from + Words + Near); IntPtr n;
                    if (!Native.ReadProcessMemory(h, new IntPtr(start + lo * 8), buf, new IntPtr((hi - lo) * 8), out n)) continue;
                    int a = (int)(from - lo), z = (int)(Math.Min(words, from + Words) - lo), len = (int)(hi - lo);
                    for (int i = a; i < z; i++)
                    {
                        ulong v = buf[i];
                        if (v == Blocks[0] && i + 3 < len && buf[i + 1] == Blocks[1] && buf[i + 2] == Blocks[2] && buf[i + 3] == Blocks[3]) blocks.Add(start + (lo + i + 1) * 8);
                        if (v >= top || v < (1ul << 21)) continue;
                        foreach (ulong b in known)
                        {
                            if (v >= b) continue;
                            ulong d = b - v; if (d % Others != 0) continue;
                            ulong area = d / Others; if (area < 500000 || area > (1ul << 30)) continue;
                            // 助手启动前打开的画没有尾数可认：整 MB 的数到处都有，一律不碰
                            if (!Ours(b) && (v & 0xFFFFF) == 0) continue;
                            int k = SizeNear(buf, i, len, area); if (k < 0) continue;
                            long spot = start + (lo + i) * 8;
                            if (spots.Exists(x => x.At == spot)) break;
                            // 宽和高可能不在 8 字节边界上，记它的真实地址
                            long sizeAt = start + lo * 8 + (long)k * 4; ulong size;
                            if (Peek(sizeAt, out size)) hits.Add(new Spot { At = spot, Value = v, SizeAt = sizeAt, Size = size });
                            break;
                        }
                    }
                }
            }
            if (blocks.Count > 0 && blocks.Count <= 3) foreach (long b in blocks) { ulong was; if (Peek(b, out was) && was == Blocks[1] && Poke(b, Blocks[0])) Compact = true; }
            // 一幅画只有一两处；多了说明认错了，宁可一处都不改
            if (hits.Count > Most) return -hits.Count;
            spots.AddRange(hits);
            return hits.Count;
        }

        static uint Half(ulong[] b, int k) { return (uint)(b[k >> 1] >> ((k & 1) * 32)); }

        /// 离得最近的一对“宽、高”，乘起来正好是 area。
        static int SizeNear(ulong[] b, int i, int len, ulong area)
        {
            int lo = Math.Max(0, i - Near) * 2, hi = Math.Min(len, i + Near) * 2 - 1, mid = i * 2;
            for (int far = 0; far <= 2 * Near; far++)
            {
                if (mid + far < hi && Pair(b, mid + far, area)) return mid + far;
                if (mid - far >= lo && Pair(b, mid - far, area)) return mid - far;
            }
            return -1;
        }

        static bool Pair(ulong[] b, int k, ulong area)
        {
            uint w = Half(b, k); if (w < 256 || w > 32768) return false;
            uint h = Half(b, k + 1); return h >= 256 && h <= 32768 && (ulong)w * h == area;
        }
    }

    /// 上限定多少。
    class Policy
    {
        public const long MB = 1 << 20, GB = 1 << 30;
        public long Extra;                          // 用户要求多留的
        long shown, penalty, othersThen, ownThen; DateTime roomySince = DateTime.MaxValue, tightSince = DateTime.MaxValue, calmSince = DateTime.MaxValue;

        /// 始终空着不用的显存：总量的 12%，最少 768 MB，最多 2 GB。
        public static long Spare(long total) { return Math.Max(768 * MB, Math.Min(2 * GB, total * 12 / 100)); }

        /// 返回新的上限；0 表示保持 ProCraft 自己的。
        public ulong Next(long total, long used, long own, ulong original, bool compact, DateTime now)
        {
            if (total < 4000 * MB) return 0;        // 核显和小显存：不插手
            long spare = Spare(total), others = Math.Max(0, used - own), free = total - used;
            // 上限只管图层，显卡驱动按整块分配，实际会多占一些；真的快满了就再让一些
            // 每次等 ProCraft 真的让出来了再看，它停着没画时占用不会变
            if (free < spare / 2)
            {
                if (penalty == 0 || Math.Abs(own - ownThen) > 64 * MB && (now - calmSince).TotalSeconds >= 5) { penalty = Math.Min(3 * GB, penalty + 256 * MB); ownThen = own; othersThen = others; calmSince = now; }
            }
            else if (penalty > 0 && others < othersThen - 256 * MB) penalty = 0;       // 别的程序走了
            else if (penalty > 0 && free > spare + 512 * MB && (now - calmSince).TotalMinutes >= 5) { penalty -= 256 * MB; calmSince = now; }
            long least = (long)Math.Min(original, 2ul << 30);              // 再挤也不比官方版差
            long want = total - others - spare - Extra - (compact ? 800 : 1600) * MB - penalty;   // 界面、笔刷和上传时要用的；没省下碎块时要多算
            want = Math.Max(least, Math.Min(total * 7 / 10, want)) / (128 * MB) * (128 * MB);
            if (shown == 0) shown = want;
            else if (want < shown)
            {
                roomySince = DateTime.MaxValue;
                if (tightSince == DateTime.MaxValue) tightSince = now;
                // 让得快，拿回来慢，免得来回折腾
                if ((now - tightSince).TotalSeconds >= 2 || shown - want >= 512 * MB) { shown = want; tightSince = DateTime.MaxValue; }
            }
            else if (want >= shown + 256 * MB)
            {
                tightSince = DateTime.MaxValue;
                if (roomySince == DateTime.MaxValue) roomySince = now;
                if ((now - roomySince).TotalSeconds >= 30) { shown = want; roomySince = DateTime.MaxValue; }
            }
            else { roomySince = DateTime.MaxValue; tightSince = DateTime.MaxValue; }
            return (ulong)shown + Target.Tag;
        }
    }

    public static class Helper
    {
        static string home; static NotifyIcon icon; static volatile bool stop;
        static readonly bool chinese = (System.Globalization.CultureInfo.InstalledUICulture.Name + System.Globalization.CultureInfo.CurrentUICulture.Name).Contains("zh");
        static string L(string zh, string en) { return chinese ? zh : en; }
        static volatile string status = L("正在等 ProCraft 准备好…", "Waiting for ProCraft…");
        static readonly Policy policy = new Policy();

        static void Log(string text)
        {
            try
            {
                string f = Path.Combine(home, "helper.log");
                if (File.Exists(f) && new FileInfo(f).Length > 512 * 1024) File.Delete(f);
                File.AppendAllText(f, DateTime.Now.ToString("MM-dd HH:mm:ss ") + text + "\r\n", Encoding.UTF8);
            }
            catch { }
        }

        static void Say(string text) { if (icon != null) using (var top = new Form { TopMost = true }) MessageBox.Show(top, text, Name); }
        static readonly string Name = L("ProCraft 显存助手", "ProCraft VRAM helper");

        /// 桌面快捷方式：以后双击它，ProCraft 和助手一起打开。
        static void Shortcut(string self, string exe)
        {
            try
            {
                string kept = Path.Combine(home, "ProCraft-VRAM-Helper.cmd");
                if (!string.Equals(Path.GetFullPath(self), Path.GetFullPath(kept), StringComparison.OrdinalIgnoreCase)) File.Copy(self, kept, true);
                string at = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), L("ProCraft（显存助手）", "ProCraft (VRAM helper)") + ".lnk");
                Type shell = Type.GetTypeFromProgID("WScript.Shell"); object s = Activator.CreateInstance(shell);
                object link = shell.InvokeMember("CreateShortcut", System.Reflection.BindingFlags.InvokeMethod, null, s, new object[] { at });
                Action<string, object> set = (n, v) => link.GetType().InvokeMember(n, System.Reflection.BindingFlags.SetProperty, null, link, new[] { v });
                set("TargetPath", kept); set("Arguments", "\"" + exe + "\""); set("WorkingDirectory", Path.GetDirectoryName(exe)); set("IconLocation", exe + ",0"); set("WindowStyle", 7);
                link.GetType().InvokeMember("Save", System.Reflection.BindingFlags.InvokeMethod, null, link, null);
                Tell(L("桌面上已放好快捷方式。以后双击它，ProCraft 和助手会一起打开。", "Shortcut placed on the desktop. It opens ProCraft together with the helper."));
            }
            catch (Exception e) { Log(e.ToString()); Say(L("快捷方式没建成：", "The shortcut could not be made: ") + e.Message); }
        }

        public static uint Locate(string exe) { return Locator.Find(exe); }

        static string G(double bytes) { return (bytes / Policy.GB).ToString("0.0"); }

        static void Watch(int pid, string exe, uint rva)
        {
            var usage = new Usage(); var cards = Cards.List();
            if (!usage.Ok) Log("读不到显存占用");
            while (!stop)
            {
                try
                {
                    // 一个 ProCraft 只归一个助手管，两个一起改会互相打架
                    bool first;
                    using (var only = new Mutex(true, "ProCraftVramHelper_" + pid, out first))
                    {
                        if (!first) { Log("已经有一个助手在管 pid " + pid + "，这个退出"); Say(L("助手已经在运行了，看屏幕右下角的托盘图标。", "The helper is already running: see its tray icon.")); return; }
                        using (var p = Process.GetProcessById(pid))
                        using (var t = new Target(p, rva))
                        {
                            Follow(t, usage, cards);
                            // 手动退出助手：没人盯着了，把上限还给 ProCraft 原来的值
                            if (stop && !p.HasExited && t.Now != 0) { t.Set(t.Original == 0 ? 2ul << 30 : t.Original); Log("已退出，上限恢复成 " + (t.Now >> 20) + " MB"); }
                        }
                    }
                }
                catch (UnauthorizedAccessException) { Log("没有权限"); Say(L("没有权限调节 ProCraft。如果它是用管理员身份打开的，请改成普通方式打开。", "No permission to adjust ProCraft. If it runs as administrator, start it normally instead.")); return; }
                catch (Exception e) { Log(e.ToString()); }
                if (stop) return;
                // ProCraft 换显卡接口时会自己重开一次
                int next = 0;
                for (int i = 0; i < 10 && next == 0 && !stop; i++) { Thread.Sleep(500); next = Running(exe); }
                if (next == 0) { Log("ProCraft 已关闭"); return; }
                pid = next; Log("ProCraft 重新启动了，pid " + pid);
            }
        }

        static void Follow(Target t, Usage usage, Dictionary<string, KeyValuePair<string, long>> cards)
        {
            string title = null; DateTime scanAt = DateTime.MinValue; int tries = 0; bool told = false; string last = "";
            DateTime early = DateTime.UtcNow.AddSeconds(20);
            while (!stop && !t.P.HasExited)
            {
                if (!t.Compact && DateTime.UtcNow < early)
                {
                    t.Scan(); if (t.Compact) Log("显存分配块已改小");
                }
                if (!t.Ready()) { Thread.Sleep(100); continue; }
                DateTime now = DateTime.UtcNow; string luid; long used, own;
                t.P.Refresh(); string shown = t.P.MainWindowTitle;
                if (shown != "" && shown != title) { bool begun = title != null; title = shown; tries = 0; if (begun) scanAt = now.AddSeconds(1.5); }
                if (usage.Read(t.P.Id, out luid, out used, out own) && cards.ContainsKey(luid))
                {
                    long total = cards[luid].Value; ulong was = t.Now;
                    ulong budget = policy.Next(total, used, own, t.Original == 0 ? 2ul << 30 : t.Original, t.Compact, now);
                    if (budget == 0) status = L("这块显卡显存不足 4 GB，保持 ProCraft 原来的设置", "Less than 4 GB of VRAM: ProCraft's own limit is kept");
                    else
                    {
                        if (t.Set(budget)) { tries = 0; scanAt = now; }
                        status = string.Format(L("图层上限 {0} GB｜其他程序 {1} GB｜空闲 {2} GB", "Layers {0} GB | others {1} GB | free {2} GB"), G(t.Now), G(Math.Max(0, used - own)), G(total - used));
                        if (t.Now != was) Log("上限 " + (was >> 20) + " -> " + (t.Now >> 20) + " MB；其他 " + (Math.Max(0, used - own) >> 20) + "，ProCraft " + (own >> 20) + "，空闲 " + ((total - used) >> 20) + " MB，画 " + t.Canvases);
                        if (!told) { told = true; Log(cards[luid].Key + " " + (total >> 20) + " MB，ProCraft 原来的上限 " + (t.Original >> 20) + " MB"); Tell(L("已开始自动调节显存。", "Adjusting VRAM automatically. ") + status); }
                    }
                    if (budget != 0 && now >= scanAt)
                    {
                        var w = Stopwatch.StartNew(); int n = t.Scan();
                        Log((n < 0 ? "匹配到 " + -n + " 处，不可靠，已放弃" : "找已打开的画：新找到 " + n) + "，共 " + t.Canvases + (t.Compact ? "，已省碎块" : "") + "，用时 " + w.ElapsedMilliseconds + " ms");
                        t.Set(budget);
                        // 大画打开要几秒：没找到就再找几次
                        int[] wait = { 3, 6, 12, 30, 60 };
                        scanAt = t.Canvases == 0 && tries < wait.Length ? DateTime.UtcNow.AddSeconds(wait[tries++]) : DateTime.MaxValue;
                    }
                }
                if (status != last) { last = status; Show(status); }
                Thread.Sleep(!t.Compact && DateTime.UtcNow < early ? 150 : 1000);
            }
        }

        static int Running(string exe)
        {
            foreach (var p in Process.GetProcessesByName(Path.GetFileNameWithoutExtension(exe)))
                using (p) try { if (string.Equals(p.MainModule.FileName, exe, StringComparison.OrdinalIgnoreCase)) return p.Id; } catch { }
            return 0;
        }

        static void Show(string text) { try { if (icon != null) icon.Text = text.Length > 63 ? text.Substring(0, 63) : text; } catch { } }
        static void Tell(string text) { try { if (icon != null) icon.ShowBalloonTip(5000, Name, text, ToolTipIcon.Info); } catch { } }

        /// 没有窗口，只有一个托盘图标；ProCraft 关掉后自己退出。
        public static void Run(int pid, string exe, uint rva, string folder, string self, bool quiet)
        {
            home = folder; Directory.CreateDirectory(home);
            string keep = Path.Combine(home, "extra.txt"); long gb = 0;
            try { if (File.Exists(keep)) long.TryParse(File.ReadAllText(keep).Trim(), out gb); } catch { }
            policy.Extra = Math.Max(0, Math.Min(4, gb)) * Policy.GB;
            Log("开始：pid " + pid + "，变量 0x" + rva.ToString("x") + "，多留 " + gb + " GB");
            if (quiet) { Watch(pid, exe, rva); return; }

            Application.EnableVisualStyles();
            var menu = new ContextMenuStrip(); var state = new ToolStripMenuItem(status) { Enabled = false }; menu.Items.Add(state); menu.Items.Add(new ToolStripSeparator());
            var more = new ToolStripMenuItem(L("直播、录屏时多留显存", "Leave more VRAM for streaming")); menu.Items.Add(more);
            string[] names = { L("自动（默认）", "Automatic (default)"), L("再多留 1 GB", "1 GB more"), L("再多留 2 GB", "2 GB more") };
            for (int i = 0; i < names.Length; i++)
            {
                int n = i; var item = new ToolStripMenuItem(names[i]) { Checked = policy.Extra == n * Policy.GB };
                item.Click += delegate
                {
                    policy.Extra = n * Policy.GB; foreach (ToolStripMenuItem x in more.DropDownItems) x.Checked = x == item;
                    try { File.WriteAllText(keep, n.ToString()); } catch { }
                };
                more.DropDownItems.Add(item);
            }
            menu.Items.Add(L("在桌面放一个快捷方式", "Put a shortcut on the desktop"), null, delegate { Shortcut(self, exe); });
            menu.Items.Add(L("打开记录文件夹", "Open the log folder"), null, delegate { try { Process.Start(home); } catch { } });
            menu.Items.Add(L("退出助手（ProCraft 恢复原来的上限）", "Quit the helper (ProCraft gets its own limit back)"), null, delegate { stop = true; });
            menu.Opening += delegate { state.Text = status; };
            Icon picture; try { picture = Icon.ExtractAssociatedIcon(exe); } catch { picture = SystemIcons.Application; }
            icon = new NotifyIcon { Icon = picture, Text = Name, ContextMenuStrip = menu, Visible = true };
            var work = new Thread(delegate() { try { Watch(pid, exe, rva); } catch (Exception e) { Log(e.ToString()); } finally { stop = true; } }) { IsBackground = true, Priority = ThreadPriority.BelowNormal };
            work.Start();
            var tick = new System.Windows.Forms.Timer { Interval = 300 }; tick.Tick += delegate { if (stop) Application.ExitThread(); }; tick.Start();
            Application.Run(); work.Join(5000);
            icon.Visible = false; icon.Dispose();
        }
    }
}
