param(
    [string]$Action = '',
    [switch]$Worker
)

# Thrown by Respond/Fail so a worker request unwinds without ending the process.
class WorkerDone : System.Exception {
    WorkerDone() : base('worker request finished') { }
}

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::InputEncoding = [System.Text.Encoding]::UTF8

Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

$nativeSource = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public static class NativeMethods
{
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
    [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT lpPoint);
    [DllImport("user32.dll")] public static extern void mouse_event(uint dwFlags, int dx, int dy, uint dwData, IntPtr dwExtraInfo);
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);
    [DllImport("user32.dll")] public static extern void SwitchToThisWindow(IntPtr hWnd, bool fAltTab);
    [DllImport("user32.dll")] public static extern int GetSystemMetrics(int nIndex);
    [DllImport("user32.dll", SetLastError = true)] public static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);
    [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);
    [DllImport("user32.dll")] public static extern IntPtr SetActiveWindow(IntPtr hWnd);
    [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr hwnd, int attribute, out RECT rect, int size);
    [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr hwnd, int attribute, out int value, int size);
    [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern uint GetDpiForSystem();
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool GetMonitorInfo(IntPtr hMonitor, ref MONITORINFOEX lpmi);
    [DllImport("user32.dll")] public static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr lprcClip, MonitorEnumProc lpfnEnum, IntPtr dwData);
    [DllImport("Shcore.dll")] public static extern int GetDpiForMonitor(IntPtr hmonitor, int dpiType, out uint dpiX, out uint dpiY);
    [DllImport("user32.dll", SetLastError = true)] public static extern IntPtr SetWindowsHookEx(int idHook, LowLevelProc lpfn, IntPtr hMod, uint dwThreadId);
    [DllImport("user32.dll", SetLastError = true)] public static extern bool UnhookWindowsHookEx(IntPtr hhk);
    [DllImport("user32.dll")] public static extern IntPtr CallNextHookEx(IntPtr hhk, int nCode, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll")] public static extern int GetMessage(out MSG lpMsg, IntPtr hWnd, uint wMsgFilterMin, uint wMsgFilterMax);
    [DllImport("user32.dll")] public static extern bool TranslateMessage(ref MSG lpMsg);
    [DllImport("user32.dll")] public static extern IntPtr DispatchMessage(ref MSG lpMsg);
    [DllImport("user32.dll")] public static extern bool PostThreadMessage(uint idThread, uint Msg, IntPtr wParam, IntPtr lParam);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("kernel32.dll", CharSet = CharSet.Auto)] public static extern IntPtr GetModuleHandle(string lpModuleName);
    [DllImport("winmm.dll")] public static extern uint timeBeginPeriod(uint uPeriod);
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vKey);
    [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr hWnd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern short VkKeyScan(char ch);

    public delegate IntPtr LowLevelProc(int nCode, IntPtr wParam, IntPtr lParam);
    public delegate bool MonitorEnumProc(IntPtr hMonitor, IntPtr hdcMonitor, ref RECT lprcMonitor, IntPtr dwData);

    public const int SW_RESTORE = 9;
    public const int SW_SHOW = 5;
    public const uint SWP_NOZORDER = 0x0004;
    public const uint SWP_NOACTIVATE = 0x0010;
    public const uint WM_CLOSE = 0x0010;
    public const int DWMWA_EXTENDED_FRAME_BOUNDS = 9;
    public const int DWMWA_CLOAKED = 14;
    public const int WH_KEYBOARD_LL = 13;
    public const int WH_MOUSE_LL = 14;
    public const int WM_KEYDOWN = 0x0100;
    public const int WM_SYSKEYDOWN = 0x0104;
    public const int WM_MOUSEMOVE = 0x0200;
    public const int WM_LBUTTONDOWN = 0x0201;
    public const int WM_LBUTTONUP = 0x0202;
    public const int WM_RBUTTONDOWN = 0x0204;
    public const int WM_RBUTTONUP = 0x0205;
    public const int WM_MBUTTONDOWN = 0x0207;
    public const int WM_MBUTTONUP = 0x0208;
    public const int WM_MOUSEWHEEL = 0x020A;
    public const int WM_MOUSEHWHEEL = 0x020E;
    public const uint LLKHF_INJECTED = 0x00000010;
    public const uint LLMHF_INJECTED = 0x00000001;
    public const uint WM_QUIT = 0x0012;

    public static bool IsCloaked(IntPtr hwnd)
    {
        int cloaked = 0;
        int hr = DwmGetWindowAttribute(hwnd, DWMWA_CLOAKED, out cloaked, sizeof(int));
        return hr == 0 && cloaked != 0;
    }

    [DllImport("user32.dll")] public static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);
    [DllImport("kernel32.dll")] public static extern uint GetTickCount();

    [StructLayout(LayoutKind.Sequential)]
    public struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }

    public static long GetIdleMilliseconds()
    {
        LASTINPUTINFO info = new LASTINPUTINFO();
        info.cbSize = (uint)Marshal.SizeOf(typeof(LASTINPUTINFO));
        if (!GetLastInputInfo(ref info)) return -1;
        uint now = GetTickCount();
        return (long)unchecked(now - info.dwTime);
    }

    public static long GetLastInputTick()
    {
        LASTINPUTINFO info = new LASTINPUTINFO();
        info.cbSize = (uint)Marshal.SizeOf(typeof(LASTINPUTINFO));
        if (!GetLastInputInfo(ref info)) return -1;
        return (long)info.dwTime;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }

    [StructLayout(LayoutKind.Sequential)]
    public struct POINT { public int X; public int Y; }

    [StructLayout(LayoutKind.Sequential)]
    public struct MSG { public IntPtr hwnd; public uint message; public IntPtr wParam; public IntPtr lParam; public uint time; public POINT pt; }

    [StructLayout(LayoutKind.Sequential)]
    public struct KBDLLHOOKSTRUCT { public uint vkCode; public uint scanCode; public uint flags; public uint time; public IntPtr dwExtraInfo; }

    [StructLayout(LayoutKind.Sequential)]
    public struct MSLLHOOKSTRUCT { public POINT pt; public uint mouseData; public uint flags; public uint time; public IntPtr dwExtraInfo; }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct MONITORINFOEX
    {
        public int cbSize;
        public RECT rcMonitor;
        public RECT rcWork;
        public uint dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string szDevice;
    }

    public class MonitorData
    {
        public int Index;
        public IntPtr Handle;
        public string Device;
        public bool Primary;
        public int X;
        public int Y;
        public int Width;
        public int Height;
        public int WorkX;
        public int WorkY;
        public int WorkWidth;
        public int WorkHeight;
        public uint DpiX;
        public uint DpiY;
        public double Scale;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct INPUT { public uint type; public InputUnion U; }

    [StructLayout(LayoutKind.Explicit)]
    public struct InputUnion
    {
        [FieldOffset(0)] public MOUSEINPUT mi;
        [FieldOffset(0)] public KEYBDINPUT ki;
        [FieldOffset(0)] public HARDWAREINPUT hi;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct MOUSEINPUT { public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }

    [StructLayout(LayoutKind.Sequential)]
    public struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }

    [StructLayout(LayoutKind.Sequential)]
    public struct HARDWAREINPUT { public uint uMsg; public ushort wParamL; public ushort wParamH; }

    const uint INPUT_MOUSE = 0;
    const uint INPUT_KEYBOARD = 1;
    const uint KEYEVENTF_KEYUP = 0x0002;
    const uint KEYEVENTF_UNICODE = 0x0004;
    const uint KEYEVENTF_EXTENDEDKEY = 0x0001;
    const uint MOUSEEVENTF_MOVE = 0x0001;
    const uint MOUSEEVENTF_LEFTDOWN = 0x0002;
    const uint MOUSEEVENTF_LEFTUP = 0x0004;
    const uint MOUSEEVENTF_RIGHTDOWN = 0x0008;
    const uint MOUSEEVENTF_RIGHTUP = 0x0010;
    const uint MOUSEEVENTF_MIDDLEDOWN = 0x0020;
    const uint MOUSEEVENTF_MIDDLEUP = 0x0040;
    const uint MOUSEEVENTF_WHEEL = 0x0800;
    const uint MOUSEEVENTF_HWHEEL = 0x1000;
    const uint MOUSEEVENTF_ABSOLUTE = 0x8000;
    const uint MOUSEEVENTF_VIRTUALDESK = 0x4000;

    public static readonly IntPtr InputTag = new IntPtr(unchecked((int)0x5A5A4D43));
    static readonly object heldLock = new object();
    static readonly HashSet<ushort> heldKeys = new HashSet<ushort>();
    static readonly HashSet<string> heldButtons = new HashSet<string>();
    static readonly Random rng = new Random();

    static bool IsExtended(ushort vk)
    {
        switch (vk)
        {
            case 0x21: case 0x22: case 0x23: case 0x24:
            case 0x25: case 0x26: case 0x27: case 0x28:
            case 0x2D: case 0x2E: case 0x90: case 0x2C:
                return true;
        }
        return false;
    }

    static void KeyEvent(ushort vk, bool up, bool unicode, char scan)
    {
        INPUT input = new INPUT();
        input.type = INPUT_KEYBOARD;
        input.U.ki.wVk = unicode ? (ushort)0 : vk;
        input.U.ki.wScan = unicode ? (ushort)scan : (ushort)0;
        input.U.ki.dwFlags = (up ? KEYEVENTF_KEYUP : 0) | (unicode ? KEYEVENTF_UNICODE : 0) | (!unicode && IsExtended(vk) ? KEYEVENTF_EXTENDEDKEY : 0);
        input.U.ki.dwExtraInfo = InputTag;
        INPUT[] inputs = new INPUT[] { input };
        SendInput(1, inputs, Marshal.SizeOf(typeof(INPUT)));
        SafetyMonitor.NoteSyntheticInput();
    }

    public static void KeyDown(ushort vk)
    {
        KeyEvent(vk, false, false, '\0');
        lock (heldLock) { heldKeys.Add(vk); }
    }

    public static void KeyUp(ushort vk)
    {
        KeyEvent(vk, true, false, '\0');
        lock (heldLock) { heldKeys.Remove(vk); }
    }

    public static void KeyTap(ushort vk, int holdMs)
    {
        KeyDown(vk);
        if (holdMs < 1) holdMs = 35 + rng.Next(46);
        System.Threading.Thread.Sleep(holdMs);
        KeyUp(vk);
    }

    public static void KeyTap(ushort vk) { KeyTap(vk, 0); }

    static void UnicodeTap(char c)
    {
        KeyEvent(0, false, true, c);
        System.Threading.Thread.Sleep(8);
        KeyEvent(0, true, true, c);
    }

    public static bool TypeTextHuman(string text, int minDelayMs, int maxDelayMs)
    {
        if (minDelayMs < 0) minDelayMs = 0;
        if (maxDelayMs < minDelayMs) maxDelayMs = minDelayMs;
        text = text.Replace("\r\n", "\n").Replace('\r', '\n');
        foreach (char c in text)
        {
            if (SafetyMonitor.Interrupted) return false;
            if (c == '\n') { KeyTap(0x0D, 45); }
            else if (c == '\t') { KeyTap(0x09, 30); }
            else { UnicodeTap(c); }

            int delay = minDelayMs;
            if (maxDelayMs > minDelayMs) delay += rng.Next(maxDelayMs - minDelayMs + 1);
            if (c == '.' || c == '!' || c == '?' || c == '\n') delay += 55;
            else if (c == ',' || c == ';' || c == ':') delay += 30;

            int slept = 0;
            while (slept < delay)
            {
                if (SafetyMonitor.Interrupted) return false;
                int chunk = Math.Min(25, delay - slept);
                System.Threading.Thread.Sleep(chunk);
                slept += chunk;
            }
        }
        return true;
    }

    public static void TypeText(string text) { TypeTextHuman(text, 0, 0); }

    public static ushort ParseKey(string name) { bool shift; return ParseKeyEx(name, out shift); }

    // PowerShell cannot pass a C# out parameter reliably, so the shift flag
    // travels as a small int array: { virtual key, 1 when shift is needed }.
    public static int[] KeyInfo(string name)
    {
        bool shift;
        ushort vk = ParseKeyEx(name, out shift);
        return new int[] { (int)vk, shift ? 1 : 0 };
    }

    public static ushort ParseKeyEx(string name, out bool shift)
    {
        shift = false;
        name = name.Trim().ToUpperInvariant();
        switch (name)
        {
            case "ENTER": case "RETURN": return 0x0D;
            case "TAB": return 0x09;
            case "ESC": case "ESCAPE": return 0x1B;
            case "SPACE": return 0x20;
            case "BACKSPACE": case "BACK": return 0x08;
            case "DELETE": case "DEL": return 0x2E;
            case "INSERT": case "INS": return 0x2D;
            case "HOME": return 0x24;
            case "END": return 0x23;
            case "PAGEUP": case "PGUP": return 0x21;
            case "PAGEDOWN": case "PGDN": return 0x22;
            case "UP": return 0x26;
            case "DOWN": return 0x28;
            case "LEFT": return 0x25;
            case "RIGHT": return 0x27;
            case "CTRL": case "CONTROL": return 0x11;
            case "SHIFT": return 0x10;
            case "ALT": return 0x12;
            case "WIN": case "WINDOWS": case "META": return 0x5B;
            case "CAPSLOCK": return 0x14;
            case "NUMLOCK": return 0x90;
            case "PRINTSCREEN": case "PRTSC": return 0x2C;
            case "PAUSE": return 0x13;
            case "APPS": case "MENU": return 0x5D;
            case "PLUS": return 0xBB;
            case "MINUS": return 0xBD;
            case "MULTIPLY": return 0x6A;
            case "ADD": return 0x6B;
            case "SEPARATOR": return 0x6C;
            case "SUBTRACT": return 0x6D;
            case "DECIMAL": return 0x6E;
            case "DIVIDE": return 0x6F;
        }
        // NUMPAD0 ... NUMPAD9
        if (name.Length == 7 && name.StartsWith("NUMPAD") && name[6] >= '0' && name[6] <= '9') return (ushort)(0x60 + (name[6] - '0'));
        if (name.Length == 1)
        {
            char c = name[0];
            if ((c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')) return (ushort)c;
            // Punctuation such as * + - / : ! uses the layout mapping, and the
            // shift bit is remembered so the caller can hold SHIFT around it.
            short scan = VkKeyScan(c);
            if (scan != -1)
            {
                shift = ((scan >> 8) & 0x01) != 0;
                return (ushort)(scan & 0xFF);
            }
        }
        if (name.Length >= 2 && name[0] == 'F')
        {
            int n;
            if (int.TryParse(name.Substring(1), out n) && n >= 1 && n <= 24) return (ushort)(0x70 + n - 1);
        }
        throw new ArgumentException("unknown key name: " + name);
    }

    public static void SendCombo(string combo) { SendCombo(combo, 0); }

    public static void SendCombo(string combo, int holdMs)
    {
        string[] parts = combo.Split('+');
        if (parts.Length == 0) throw new ArgumentException("empty key combo");
        List<ushort> mods = new List<ushort>();
        for (int i = 0; i < parts.Length - 1; i++) mods.Add(ParseKey(parts[i]));
        bool shiftNeeded;
        ushort key = ParseKeyEx(parts[parts.Length - 1], out shiftNeeded);
        if (shiftNeeded && !mods.Contains(0x10)) mods.Add(0x10);
        foreach (ushort m in mods) { KeyDown(m); System.Threading.Thread.Sleep(20 + rng.Next(21)); }
        KeyTap(key, holdMs);
        System.Threading.Thread.Sleep(18 + rng.Next(18));
        for (int i = mods.Count - 1; i >= 0; i--) { KeyUp(mods[i]); System.Threading.Thread.Sleep(12 + rng.Next(10)); }
    }

    static void SendMouseInput(int dx, int dy, uint flags, int data)
    {
        INPUT input = new INPUT();
        input.type = INPUT_MOUSE;
        input.U.mi.dx = dx;
        input.U.mi.dy = dy;
        input.U.mi.mouseData = (uint)data;
        input.U.mi.dwFlags = flags;
        input.U.mi.time = 0;
        input.U.mi.dwExtraInfo = InputTag;
        INPUT[] inputs = new INPUT[] { input };
        SendInput(1, inputs, Marshal.SizeOf(typeof(INPUT)));
        SafetyMonitor.NoteSyntheticInput();
    }

    public static void MoveAbsolute(int x, int y)
    {
        int vx = GetSystemMetrics(76);
        int vy = GetSystemMetrics(77);
        int vw = GetSystemMetrics(78);
        int vh = GetSystemMetrics(79);
        if (vw < 2) vw = 2;
        if (vh < 2) vh = 2;
        long nx = (long)Math.Round((double)(x - vx) * 65535.0 / (vw - 1));
        long ny = (long)Math.Round((double)(y - vy) * 65535.0 / (vh - 1));
        if (nx < 0) nx = 0;
        if (nx > 65535) nx = 65535;
        if (ny < 0) ny = 0;
        if (ny > 65535) ny = 65535;
        SendMouseInput((int)nx, (int)ny, MOUSEEVENTF_MOVE | MOUSEEVENTF_ABSOLUTE | MOUSEEVENTF_VIRTUALDESK, 0);
    }

    public static void MoveRelative(int dx, int dy) { SendMouseInput(dx, dy, MOUSEEVENTF_MOVE, 0); }

    public static bool MoveRelativeSmooth(int dx, int dy, int durationMs, double jitter)
    {
        if (durationMs <= 0)
        {
            MoveRelative(dx, dy);
            return !SafetyMonitor.Interrupted;
        }
        int steps = (int)Math.Round(durationMs / 8.0);
        if (steps < 8) steps = 8;
        if (steps > 120) steps = 120;
        int sentX = 0;
        int sentY = 0;
        for (int i = 1; i <= steps; i++)
        {
            if (SafetyMonitor.Interrupted) return false;
            double t = (double)i / (double)steps;
            double e = t * t * (3.0 - 2.0 * t);
            int targetX = (int)Math.Round(dx * e);
            int targetY = (int)Math.Round(dy * e);
            int mx = targetX - sentX;
            int my = targetY - sentY;
            if (mx != 0 || my != 0)
            {
                if (jitter > 0 && i < steps)
                {
                    mx += (int)Math.Round((rng.NextDouble() * 2.0 - 1.0) * jitter);
                    my += (int)Math.Round((rng.NextDouble() * 2.0 - 1.0) * jitter);
                }
                MoveRelative(mx, my);
                sentX += mx;
                sentY += my;
            }
            System.Threading.Thread.Sleep(Math.Max(1, durationMs / steps));
        }
        if (sentX != dx || sentY != dy) MoveRelative(dx - sentX, dy - sentY);
        return !SafetyMonitor.Interrupted;
    }

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SystemParametersInfo(int uiAction, int uiParam, int[] pvParam, int fWinIni);

    public static int[] GetMouseSpeed()
    {
        int[] values = new int[3];
        try { if (SystemParametersInfo(0x0003, 0, values, 0)) return values; } catch { }
        return new int[] { 0, 0, 0 };
    }

    // SendInput relative motion goes through the Windows pointer curve, so a
    // request for 60 px can move the cursor 122. Measure the real move and
    // correct it in a few passes. A locked cursor (a game) cannot be corrected.
    public static int[] MoveRelativeExact(int dx, int dy, int durationMs, double jitter, bool exact)
    {
        POINT start;
        if (!GetCursorPos(out start)) return new int[] { 0, 0, 0, 0, 1, 0, 0 };
        MoveRelativeSmooth(dx, dy, durationMs, jitter);
        // SendInput is queued, so read the cursor only after the queue drained.
        if (durationMs <= 0) Thread.Sleep(12);
        int passes = 0;
        int locked = 0;
        int clamped = 0;
        int absolute = 0;
        int interrupted = SafetyMonitor.Interrupted ? 1 : 0;
        if (interrupted == 0)
        {
            int vx = GetSystemMetrics(76);
            int vy = GetSystemMetrics(77);
            int vw = GetSystemMetrics(78);
            int vh = GetSystemMetrics(79);
            POINT after;
            if (GetCursorPos(out after))
            {
                int movedX = after.X - start.X;
                int movedY = after.Y - start.Y;
                if (Math.Abs(dx) + Math.Abs(dy) >= 3 && movedX == 0 && movedY == 0)
                {
                    bool atEdge =
                        (dx != 0 && ((dx > 0 && after.X >= vx + vw - 1) || (dx < 0 && after.X <= vx))) ||
                        (dy != 0 && ((dy > 0 && after.Y >= vy + vh - 1) || (dy < 0 && after.Y <= vy)));
                    if (atEdge) clamped = 1; else locked = 1;
                }
                else if (exact && (Math.Abs(dx - movedX) > 1 || Math.Abs(dy - movedY) > 1))
                {
                    // The pointer curve changed the distance. The cursor is free,
                    // so finish with an absolute move: exact, and no curve.
                    MoveAbsolute(start.X + dx, start.Y + dy);
                    Thread.Sleep(6);
                    passes = 1;
                    absolute = 1;
                }
            }
        }
        POINT final;
        if (!GetCursorPos(out final)) return new int[] { 0, 0, passes, locked, interrupted, clamped, absolute };
        return new int[] { final.X - start.X, final.Y - start.Y, passes, locked, interrupted, clamped, absolute };
    }

    public static bool HumanMove(int x, int y, int durationMs, double curve, double jitter)
    {
        POINT start;
        if (!GetCursorPos(out start)) return false;
        double dx = x - start.X;
        double dy = y - start.Y;
        double distance = Math.Sqrt(dx * dx + dy * dy);
        if (distance < 1.0)
        {
            MoveAbsolute(x, y);
            return !SafetyMonitor.Interrupted;
        }
        if (durationMs <= 0) durationMs = (int)Math.Max(160.0, Math.Min(900.0, 140.0 + distance * 0.22));
        if (curve < 0) curve = 0;
        if (curve > 1) curve = 1;
        if (jitter < 0) jitter = 0;
        if (jitter > 1) jitter = 1;
        double ux = dx / distance;
        double uy = dy / distance;
        double px = -uy;
        double py = ux;
        double bend = Math.Min(90.0, Math.Max(5.0, distance * 0.055)) * curve;
        double side = rng.NextDouble() < 0.5 ? -1.0 : 1.0;
        double wobble = 0.7 + rng.NextDouble() * 0.6;
        double cx1 = start.X + dx * 0.33 + px * bend * side * wobble;
        double cy1 = start.Y + dy * 0.33 + py * bend * side * wobble;
        double cx2 = start.X + dx * 0.66 + px * bend * side * wobble * 0.55;
        double cy2 = start.Y + dy * 0.66 + py * bend * side * wobble * 0.55;
        int steps = (int)Math.Round(durationMs / 7.0);
        if (steps < 16) steps = 16;
        if (steps > 180) steps = 180;
        for (int i = 1; i <= steps; i++)
        {
            if (SafetyMonitor.Interrupted) return false;
            double t = (double)i / (double)steps;
            double e = t * t * (3.0 - 2.0 * t);
            double it = 1.0 - e;
            double bx = it * it * it * start.X + 3.0 * it * it * e * cx1 + 3.0 * it * e * e * cx2 + e * e * e * x;
            double by = it * it * it * start.Y + 3.0 * it * it * e * cy1 + 3.0 * it * e * e * cy2 + e * e * e * y;
            if (jitter > 0 && i < steps)
            {
                double n = (rng.NextDouble() * 2.0 - 1.0) * jitter * 1.7 * (1.0 - e);
                bx += px * n;
                by += py * n;
            }
            MoveAbsolute((int)Math.Round(bx), (int)Math.Round(by));
            if (i < steps)
            {
                int sleep = Math.Max(1, durationMs / steps);
                System.Threading.Thread.Sleep(sleep);
            }
        }
        MoveAbsolute(x, y);
        POINT end;
        if (GetCursorPos(out end) && (end.X != x || end.Y != y)) MoveRelative(x - end.X, y - end.Y);
        return !SafetyMonitor.Interrupted;
    }

    public static void MouseButton(string button, bool down)
    {
        uint flag;
        string key = "left";
        if (button == "right") { flag = down ? MOUSEEVENTF_RIGHTDOWN : MOUSEEVENTF_RIGHTUP; key = "right"; }
        else if (button == "middle") { flag = down ? MOUSEEVENTF_MIDDLEDOWN : MOUSEEVENTF_MIDDLEUP; key = "middle"; }
        else { flag = down ? MOUSEEVENTF_LEFTDOWN : MOUSEEVENTF_LEFTUP; }
        SendMouseInput(0, 0, flag, 0);
        lock (heldLock)
        {
            if (down) heldButtons.Add(key);
            else heldButtons.Remove(key);
        }
    }

    public static bool ClickAt(int x, int y, string button, int count, bool smooth, int durationMs, double curve, double jitter)
    {
        if (smooth)
        {
            if (!HumanMove(x, y, durationMs, curve, jitter)) return false;
        }
        else
        {
            MoveAbsolute(x, y);
        }
        System.Threading.Thread.Sleep(30 + rng.Next(25));
        for (int i = 0; i < count; i++)
        {
            if (SafetyMonitor.Interrupted) return false;
            MouseButton(button, true);
            System.Threading.Thread.Sleep(40 + rng.Next(46));
            MouseButton(button, false);
            if (i < count - 1) System.Threading.Thread.Sleep(80 + rng.Next(61));
        }
        return !SafetyMonitor.Interrupted;
    }

    public static void Click(int x, int y, string button, int count)
    {
        ClickAt(x, y, button, count, false, 0, 0.2, 0.2);
    }

    public static bool Drag(int x1, int y1, int x2, int y2, string button, int durationMs)
    {
        if (!HumanMove(x1, y1, Math.Max(180, durationMs / 3), 0.15, 0.25)) return false;
        System.Threading.Thread.Sleep(80 + rng.Next(60));
        MouseButton(button, true);
        System.Threading.Thread.Sleep(60 + rng.Next(50));
        if (!HumanMove(x2, y2, durationMs, 0.12, 0.2))
        {
            MouseButton(button, false);
            return false;
        }
        System.Threading.Thread.Sleep(70 + rng.Next(60));
        MouseButton(button, false);
        return !SafetyMonitor.Interrupted;
    }

    public static void Scroll(int amount, bool horizontal)
    {
        int data = amount * 120;
        SendMouseInput(0, 0, horizontal ? MOUSEEVENTF_HWHEEL : MOUSEEVENTF_WHEEL, data);
    }

    public static POINT GetCursorPosition()
    {
        NativeMethods.POINT point;
        GetCursorPos(out point);
        return point;
    }

    public static void ReleaseAll()
    {
        ushort[] keys;
        string[] buttons;
        lock (heldLock)
        {
            keys = new ushort[heldKeys.Count];
            heldKeys.CopyTo(keys);
            buttons = new string[heldButtons.Count];
            heldButtons.CopyTo(buttons);
            heldKeys.Clear();
            heldButtons.Clear();
        }
        foreach (ushort key in keys) KeyEvent(key, true, false, '\0');
        foreach (string button in buttons)
        {
            if (button == "right") SendMouseInput(0, 0, MOUSEEVENTF_RIGHTUP, 0);
            else if (button == "middle") SendMouseInput(0, 0, MOUSEEVENTF_MIDDLEUP, 0);
            else SendMouseInput(0, 0, MOUSEEVENTF_LEFTUP, 0);
        }
    }

    public static uint GetWindowDpi(IntPtr hwnd)
    {
        try
        {
            uint dpi = GetDpiForWindow(hwnd);
            if (dpi > 0) return dpi;
        }
        catch { }
        try
        {
            uint dpi = GetDpiForSystem();
            if (dpi > 0) return dpi;
        }
        catch { }
        return 96;
    }

    public static MonitorData[] GetMonitors()
    {
        List<MonitorData> monitors = new List<MonitorData>();
        MonitorEnumProc callback = delegate(IntPtr hMonitor, IntPtr hdc, ref RECT rect, IntPtr data)
        {
            MONITORINFOEX info = new MONITORINFOEX();
            info.cbSize = Marshal.SizeOf(typeof(MONITORINFOEX));
            if (GetMonitorInfo(hMonitor, ref info))
            {
                MonitorData monitor = new MonitorData();
                monitor.Index = monitors.Count;
                monitor.Handle = hMonitor;
                monitor.Device = info.szDevice;
                monitor.Primary = (info.dwFlags & 1) != 0;
                monitor.X = info.rcMonitor.Left;
                monitor.Y = info.rcMonitor.Top;
                monitor.Width = info.rcMonitor.Right - info.rcMonitor.Left;
                monitor.Height = info.rcMonitor.Bottom - info.rcMonitor.Top;
                monitor.WorkX = info.rcWork.Left;
                monitor.WorkY = info.rcWork.Top;
                monitor.WorkWidth = info.rcWork.Right - info.rcWork.Left;
                monitor.WorkHeight = info.rcWork.Bottom - info.rcWork.Top;
                uint dpiX = 96;
                uint dpiY = 96;
                try
                {
                    if (GetDpiForMonitor(hMonitor, 0, out dpiX, out dpiY) != 0) { dpiX = 96; dpiY = 96; }
                }
                catch { dpiX = 96; dpiY = 96; }
                if (dpiX == 0) dpiX = 96;
                if (dpiY == 0) dpiY = 96;
                monitor.DpiX = dpiX;
                monitor.DpiY = dpiY;
                monitor.Scale = dpiX / 96.0;
                monitors.Add(monitor);
            }
            return true;
        };
        EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, callback, IntPtr.Zero);
        return monitors.ToArray();
    }

    // SetWindowPos moves and sizes in one call and never raises the window or
    // starts Snap Assist, which the Win+Arrow shortcuts do.
    public static bool MoveResize(IntPtr hwnd, int x, int y, int width, int height)
    {
        if (!IsWindow(hwnd)) return false;
        if (IsWindowVisible(hwnd) && (IsIconic(hwnd) || IsZoomed(hwnd))) ShowWindow(hwnd, SW_RESTORE);
        return SetWindowPos(hwnd, IntPtr.Zero, x, y, width, height, SWP_NOZORDER | SWP_NOACTIVATE);
    }

    public static bool ForceForeground(IntPtr hwnd)
    {
        if (!IsWindow(hwnd)) return false;
        if (IsIconic(hwnd)) ShowWindow(hwnd, SW_RESTORE);
        ShowWindow(hwnd, SW_SHOW);
        if (GetForegroundWindow() == hwnd) return true;
        // Windows refuses SetForegroundWindow to a process that does not own the
        // foreground. Sharing the input queue with the foreground thread lifts
        // that block. No synthetic keys are sent: the user's own input stays
        // untouched.
        IntPtr fg = GetForegroundWindow();
        uint fgThread = 0;
        uint ownerPid = 0;
        if (fg != IntPtr.Zero) fgThread = GetWindowThreadProcessId(fg, out ownerPid);
        uint ourThread = GetCurrentThreadId();
        bool attached = false;
        try
        {
            if (fgThread != 0 && fgThread != ourThread) attached = AttachThreadInput(fgThread, ourThread, true);
            BringWindowToTop(hwnd);
            SetActiveWindow(hwnd);
            SetForegroundWindow(hwnd);
            if (GetForegroundWindow() != hwnd) SwitchToThisWindow(hwnd, true);
            System.Threading.Thread.Sleep(30);
            return GetForegroundWindow() == hwnd;
        }
        finally
        {
            if (attached) AttachThreadInput(fgThread, ourThread, false);
        }
    }
}

public static class SafetyMonitor
{
    static readonly object stateLock = new object();
    static volatile bool interrupted = false;
    static string interruptKind = "";
    static string interruptDetail = "";
    static long lastSyntheticTick = -1;
    static int expectedX = int.MinValue;
    static int expectedY = int.MinValue;
    static volatile bool armed = false;

    // Low-level hooks need a message pump on an interactive thread, which a
    // hidden PowerShell host cannot always provide. Polling the session input
    // tick is just as immediate: any input that this process did not send
    // changes the tick, and any pointer movement that we did not perform moves
    // the cursor away from where we left it.
    public static bool Interrupted { get { return Poll(); } }
    public static bool Running { get { return true; } }
    public static string InterruptKind { get { lock (stateLock) { return interruptKind; } } }
    public static string InterruptDetail { get { lock (stateLock) { return interruptDetail; } } }

    public static bool Start()
    {
        lock (stateLock)
        {
            interrupted = false;
            interruptKind = "";
            interruptDetail = "";
            lastSyntheticTick = NativeMethods.GetLastInputTick();
            NativeMethods.POINT point;
            if (NativeMethods.GetCursorPos(out point)) { expectedX = point.X; expectedY = point.Y; }
            else { expectedX = int.MinValue; expectedY = int.MinValue; }
            armed = true;
        }
        return true;
    }

    public static void Stop()
    {
        // A finished batch disarms the monitor; a stale flag must not make the
        // next standalone click or move report itself as interrupted.
        lock (stateLock)
        {
            armed = false;
            interrupted = false;
            interruptKind = "";
            interruptDetail = "";
            expectedX = int.MinValue;
            expectedY = int.MinValue;
            lastSyntheticTick = -1;
        }
    }

    public static void NoteSyntheticInput()
    {
        if (!armed) return;
        lastSyntheticTick = NativeMethods.GetLastInputTick();
        NativeMethods.POINT point;
        if (NativeMethods.GetCursorPos(out point)) { expectedX = point.X; expectedY = point.Y; }
    }

    static void Mark(string kind, string detail)
    {
        lock (stateLock)
        {
            if (!interrupted)
            {
                interrupted = true;
                interruptKind = kind;
                interruptDetail = detail;
            }
        }
    }

    static bool IsDown(int vk) { return (NativeMethods.GetAsyncKeyState(vk) & 0x8000) != 0; }

    public static bool Poll()
    {
        // A finished batch disarms the monitor; a stale flag must not make the
        // next standalone click or move report itself as interrupted.
        if (!armed) return false;
        if (interrupted) return true;
        if (lastSyntheticTick < 0) return false;

        long tick = NativeMethods.GetLastInputTick();
        if (tick >= 0 && tick != lastSyntheticTick)
        {
            Mark("input", "lastInputTick=" + tick);
            return true;
        }

        NativeMethods.POINT point;
        if (expectedX != int.MinValue && NativeMethods.GetCursorPos(out point))
        {
            int dx = Math.Abs(point.X - expectedX);
            int dy = Math.Abs(point.Y - expectedY);
            if (dx > 3 || dy > 3)
            {
                Mark("mouse", "moved=" + dx + "x" + dy);
                return true;
            }
        }

        if (IsDown(0x11) && IsDown(0x12) && IsDown(0x10) && IsDown(0x58))
        {
            Mark("kill-switch", "ctrl+alt+shift+x");
            return true;
        }
        return false;
    }
}

'@

# Compiling this C# costs about 1.9 s in every call, so the assembly is built
# once per source version and loaded from disk after that.
$nativeDir = Join-Path $env:TEMP 'opencode/windows-desktop'
$nativeStamp = ([System.BitConverter]::ToString(
    [System.Security.Cryptography.SHA256]::Create().ComputeHash([System.Text.Encoding]::UTF8.GetBytes($nativeSource))
) -replace '-', '').Substring(0, 16)
$nativePath = Join-Path $nativeDir "NativeMethods-$nativeStamp.dll"
$nativeLoaded = $false
if (Test-Path -LiteralPath $nativePath) {
    try { Add-Type -Path $nativePath; $nativeLoaded = $true } catch { $nativeLoaded = $false }
}
if (-not $nativeLoaded) {
    try {
        [void][System.IO.Directory]::CreateDirectory($nativeDir)
        $staging = "$nativePath.$PID.tmp.dll"
        Add-Type -TypeDefinition $nativeSource -OutputAssembly $staging
        Move-Item -LiteralPath $staging -Destination $nativePath -Force
        Add-Type -Path $nativePath
    } catch {
        Add-Type -TypeDefinition $nativeSource
    }
}

try { [void][NativeMethods]::SetProcessDpiAwarenessContext([IntPtr](-4)) }
catch { try { [void][NativeMethods]::SetProcessDPIAware() } catch { } }
try { [void][NativeMethods]::timeBeginPeriod(1) } catch { }

function Respond {
    param($Value)
    # Every reply carries the window that owns the foreground, so a caller does
    # not need a second call to learn where its click or key landed.
    if ($Value -is [System.Collections.IDictionary] -and -not $Value.Contains('foreground')) {
        try { $Value['foreground'] = Get-ForegroundInfo } catch { }
    }
    $json = $Value | ConvertTo-Json -Depth 30 -Compress
    if ($script:workerMode) {
        [Console]::Out.Write("`n@@WD@@$json`n")
        [Console]::Out.Flush()
        throw [WorkerDone]::new()
    }
    [Console]::Out.Write($json)
    [Console]::Out.Flush()
    exit 0
}

function Fail {
    param([string]$Message)
    $json = [ordered]@{ ok = $false; error = $Message } | ConvertTo-Json -Compress
    if ($script:workerMode) {
        [Console]::Out.Write("`n@@WD@@$json`n")
        [Console]::Out.Flush()
        throw [WorkerDone]::new()
    }
    [Console]::Out.Write($json)
    [Console]::Out.Flush()
    exit 1
}

function Get-WindowTitle {
    param([IntPtr]$Handle)
    $buffer = New-Object System.Text.StringBuilder 1024
    [void][NativeMethods]::GetWindowText($Handle, $buffer, $buffer.Capacity)
    return $buffer.ToString()
}

function Get-WindowClassName {
    param([IntPtr]$Handle)
    $buffer = New-Object System.Text.StringBuilder 512
    [void][NativeMethods]::GetClassName($Handle, $buffer, $buffer.Capacity)
    return $buffer.ToString()
}

$script:processNameCache = @{}
function Get-ProcessNameForId {
    param([uint32]$ProcessId)
    $key = [int]$ProcessId
    if ($script:processNameCache.ContainsKey($key)) { return $script:processNameCache[$key] }
    $name = ''
    try { $name = (Get-Process -Id $key -ErrorAction Stop).ProcessName } catch { $name = '' }
    $script:processNameCache[$key] = $name
    return $name
}

function Get-WindowRect {
    param([IntPtr]$Handle)
    $rect = New-Object NativeMethods+RECT
    [void][NativeMethods]::GetWindowRect($Handle, [ref]$rect)
    return $rect
}

function Ensure-Foreground {
    param([IntPtr]$Handle, [int]$TimeoutMs = 3000)
    $deadline = (Get-Date).AddMilliseconds($TimeoutMs)
    while ((Get-Date) -lt $deadline) {
        if (-not [NativeMethods]::IsCloaked($Handle) -and [NativeMethods]::GetForegroundWindow() -eq $Handle) { return $true }
        [void][NativeMethods]::ForceForeground($Handle)
        Start-Sleep -Milliseconds 150
    }
    return $false
}

function Get-CaptureRect {
    param([IntPtr]$Handle)
    $rect = New-Object NativeMethods+RECT
    $size = [System.Runtime.InteropServices.Marshal]::SizeOf([type][NativeMethods+RECT])
    $hr = [NativeMethods]::DwmGetWindowAttribute($Handle, [NativeMethods]::DWMWA_EXTENDED_FRAME_BOUNDS, [ref]$rect, $size)
    if ($hr -eq 0 -and ($rect.Right - $rect.Left) -gt 0 -and ($rect.Bottom - $rect.Top) -gt 0) { return $rect }
    return Get-WindowRect $Handle
}

function Get-MonitorList {
    $monitors = @()
    foreach ($monitor in [NativeMethods]::GetMonitors()) {
        $monitors += [ordered]@{
            index = [int]$monitor.Index
            device = [string]$monitor.Device
            primary = [bool]$monitor.Primary
            x = [int]$monitor.X
            y = [int]$monitor.Y
            width = [int]$monitor.Width
            height = [int]$monitor.Height
            workX = [int]$monitor.WorkX
            workY = [int]$monitor.WorkY
            workWidth = [int]$monitor.WorkWidth
            workHeight = [int]$monitor.WorkHeight
            dpiX = [int]$monitor.DpiX
            dpiY = [int]$monitor.DpiY
            scale = [Math]::Round($monitor.Scale, 3)
        }
    }
    return $monitors
}

function Get-WindowDpi {
    param([IntPtr]$Handle)
    return [int][NativeMethods]::GetWindowDpi($Handle)
}

function New-WindowInfo {
    param([IntPtr]$Handle)
    $rect = Get-CaptureRect $Handle
    $processId = [uint32]0
    [void][NativeMethods]::GetWindowThreadProcessId($Handle, [ref]$processId)
    $dpi = Get-WindowDpi $Handle
    return [ordered]@{
        hwnd = $Handle.ToInt64()
        title = Get-WindowTitle $Handle
        process = Get-ProcessNameForId $processId
        pid = [int]$processId
        className = Get-WindowClassName $Handle
        visible = [NativeMethods]::IsWindowVisible($Handle)
        minimized = [NativeMethods]::IsIconic($Handle)
        cloaked = [NativeMethods]::IsCloaked($Handle)
        dpi = $dpi
        scale = [Math]::Round($dpi / 96.0, 3)
        x = $rect.Left
        y = $rect.Top
        width = ($rect.Right - $rect.Left)
        height = ($rect.Bottom - $rect.Top)
    }
}

function Get-ForegroundInfo {
    $handle = [NativeMethods]::GetForegroundWindow()
    if ($handle -eq [IntPtr]::Zero -or -not [NativeMethods]::IsWindow($handle)) { return $null }
    try { return (New-WindowInfo $handle) } catch { return $null }
}

function Get-ActivitySnapshot {
    $idle = [NativeMethods]::GetIdleMilliseconds()
    $foreground = $null
    $foregroundHandle = [NativeMethods]::GetForegroundWindow()
    if ($foregroundHandle -ne [IntPtr]::Zero -and [NativeMethods]::IsWindow($foregroundHandle)) {
        try { $foreground = New-WindowInfo $foregroundHandle } catch { $foreground = $null }
    }
    return [ordered]@{
        idleMs = [int64]$idle
        lastInputTick = [int64][NativeMethods]::GetLastInputTick()
        userActive = ($idle -ge 0 -and $idle -lt 2000)
        foreground = $foreground
        timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    }
}

function Get-TopWindows {
    param([bool]$IncludeInvisible = $false)
    $script:enumHandles = New-Object System.Collections.Generic.List[System.IntPtr]
    $callback = [NativeMethods+EnumWindowsProc]{
        param([System.IntPtr]$handle, [System.IntPtr]$param)
        $script:enumHandles.Add($handle)
        return $true
    }
    [void][NativeMethods]::EnumWindows($callback, [IntPtr]::Zero)

    $windows = New-Object System.Collections.Generic.List[object]
    foreach ($handle in $script:enumHandles) {
        if (-not $IncludeInvisible -and -not [NativeMethods]::IsWindowVisible($handle)) { continue }
        if (-not $IncludeInvisible -and [string]::IsNullOrWhiteSpace((Get-WindowTitle $handle))) { continue }
        # A window on another virtual desktop is cloaked: visible flag set, no
        # pixels anywhere. Listing it made callers target a window they cannot
        # see, so it stays out unless hidden windows were asked for.
        if (-not $IncludeInvisible -and [NativeMethods]::IsCloaked($handle)) { continue }
        $info = New-WindowInfo $handle
        if (-not $IncludeInvisible -and ([int]$info.width -le 0 -or [int]$info.height -le 0)) { continue }
        $windows.Add($info)
    }
    return $windows.ToArray()
}

function Select-BestWindow {
    param($Windows)
    return ($Windows | Sort-Object -Property @{ Expression = { [int64]$_.width * [int64]$_.height } } -Descending | Select-Object -First 1)
}

function Format-Ambiguous {
    param([string]$Needle, $Windows)
    $lines = @($Windows | Select-Object -First 8 | ForEach-Object { "hwnd $($_.hwnd) '$($_.title)' ($($_.process))" })
    return "'$Needle' matched $($Windows.Count) windows: $($lines -join '; '). Use hwnd:<n>, pid:<n>, process:<name>, or a longer title."
}

function Find-Window {
    param($Spec, $Windows)

    $text = [string]$Spec

    if ($text -match '^hwnd:(\d+)$') {
        $handle = [IntPtr][int64]$Matches[1]
        if (-not [NativeMethods]::IsWindow($handle)) { throw "No window with hwnd $($Matches[1])." }
        return (New-WindowInfo $handle)
    }

    if ($text -match '^pid:(\d+)$') {
        $pidValue = [int]$Matches[1]
        $candidates = @($Windows | Where-Object { $_.pid -eq $pidValue })
        if ($candidates.Count -eq 0) { return $null }
        return (Select-BestWindow $candidates)
    }

    if ($text -match '^process:(.+)$') {
        $processName = $Matches[1].Trim() -replace '\.exe$', ''
        $candidates = @($Windows | Where-Object { $_.process -ieq $processName })
        if ($candidates.Count -eq 0) { return $null }
        return (Select-BestWindow $candidates)
    }

    $needle = $text
    if ($text -match '^title:(.+)$') { $needle = $Matches[1] }

    $exact = @($Windows | Where-Object { $_.title -ieq $needle })
    if ($exact.Count -eq 1) { return $exact[0] }
    if ($exact.Count -gt 1) { throw (Format-Ambiguous $needle $exact) }

    # An exact process name is a stronger signal than a title substring, because
    # an app can own helper windows whose titles contain its name (Discord's
    # overlay, for example). Prefer the process, then the biggest window.
    $byProcess = @($Windows | Where-Object { $_.process -ieq ($needle -replace '\.exe$', '') })
    if ($byProcess.Count -eq 1) { return $byProcess[0] }
    if ($byProcess.Count -gt 1) { return (Select-BestWindow $byProcess) }

    $partial = @($Windows | Where-Object { $_.title.IndexOf($needle, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 })
    if ($partial.Count -eq 1) { return $partial[0] }
    if ($partial.Count -gt 1) { throw (Format-Ambiguous $needle $partial) }

    $numeric = [int64]0
    if ([int64]::TryParse($text, [ref]$numeric)) {
        $handle = [IntPtr]$numeric
        if ([NativeMethods]::IsWindow($handle)) { return (New-WindowInfo $handle) }
    }

    return $null
}

function Resolve-Window {
    param($Spec)

    if ($null -eq $Spec -or [string]::IsNullOrWhiteSpace([string]$Spec)) {
        $foreground = [NativeMethods]::GetForegroundWindow()
        if ($foreground -eq [IntPtr]::Zero) { throw 'No window was given and there is no foreground window.' }
        return (New-WindowInfo $foreground)
    }

    $match = Find-Window $Spec @(Get-TopWindows)
    if ($null -eq $match) {
        # Some apps keep a hidden top-level window that still owns their UI
        # (Chrome behind a full-screen game), so retry with every window.
        $match = Find-Window $Spec @(Get-TopWindows $true)
    }
    if ($null -eq $match) {
        throw "No window matched '$([string]$Spec)'. Call windows_list_windows to see titles and processes."
    }
    return $match
}

function Send-KeyAction {
    param([uint16]$Vk, [string]$KeyAction, [int]$HoldMs, [bool]$Shift)
    # A punctuation key such as * needs SHIFT on most layouts.
    if ($Shift) { [NativeMethods]::KeyDown(0x10); Start-Sleep -Milliseconds 15 }
    try {
        if ($KeyAction -eq 'down') { [NativeMethods]::KeyDown($Vk) }
        elseif ($KeyAction -eq 'up') { [NativeMethods]::KeyUp($Vk) }
        elseif ($KeyAction -eq 'hold') {
            if ($HoldMs -le 0) { $HoldMs = 500 }
            [NativeMethods]::KeyDown($Vk)
            $elapsed = 0
            while ($elapsed -lt $HoldMs) {
                if ([SafetyMonitor]::Interrupted) { break }
                $chunk = [Math]::Min(25, $HoldMs - $elapsed)
                Start-Sleep -Milliseconds $chunk
                $elapsed += $chunk
            }
            [NativeMethods]::KeyUp($Vk)
        } else { [NativeMethods]::KeyTap($Vk, $HoldMs) }
    } finally {
        if ($Shift) { [NativeMethods]::KeyUp(0x10) }
    }
}

function Invoke-CapturedShell {
    param([string]$Command, [int]$TimeoutMs = 60000, [string]$WorkingDirectory, [int]$MaxChars = 40000)

    if (-not [string]::IsNullOrWhiteSpace($WorkingDirectory)) {
        if (-not [System.IO.Directory]::Exists($WorkingDirectory)) { throw "Working directory does not exist: $WorkingDirectory" }
    }
    $shell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (-not [System.IO.File]::Exists($shell)) { $shell = 'powershell.exe' }

    # The command goes to a temporary .ps1 file instead of stdin: stdin text
    # arrives with a byte order mark, and PowerShell then reads the first word
    # of the command as an unknown name.
    $shellDir = Join-Path $env:TEMP 'opencode\windows-desktop\shell'
    if (-not [System.IO.Directory]::Exists($shellDir)) { [void][System.IO.Directory]::CreateDirectory($shellDir) }
    $scriptPath = Join-Path $shellDir ("shell-{0}.ps1" -f [guid]::NewGuid().ToString('n'))
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($scriptPath, $Command + "`n", $utf8)

    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $shell
    $info.Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$scriptPath`""
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    try { $info.StandardOutputEncoding = $utf8; $info.StandardErrorEncoding = $utf8 } catch { }
    if (-not [string]::IsNullOrWhiteSpace($WorkingDirectory)) { $info.WorkingDirectory = $WorkingDirectory }

    $started = Get-Date
    $process = [System.Diagnostics.Process]::Start($info)
    $timedOut = $false
    $exitCode = $null
    $stdout = ''
    $stderr = ''
    try {
        $outTask = $process.StandardOutput.ReadToEndAsync()
        $errTask = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutMs)) {
            $timedOut = $true
            try { $process.Kill() } catch { }
            try { [void]$process.WaitForExit(2000) } catch { }
        }
        try { $stdout = [string]$outTask.GetAwaiter().GetResult() } catch { }
        try { $stderr = [string]$errTask.GetAwaiter().GetResult() } catch { }
        if (-not $timedOut) { try { $process.Refresh(); $exitCode = [int]$process.ExitCode } catch { $exitCode = $null } }
    } finally {
        try { $process.Dispose() } catch { }
        try { [System.IO.File]::Delete($scriptPath) } catch { }
    }

    $stdoutTruncated = $false
    $stderrTruncated = $false
    if ($stdout.Length -gt $MaxChars) { $stdout = $stdout.Substring(0, $MaxChars); $stdoutTruncated = $true }
    if ($stderr.Length -gt $MaxChars) { $stderr = $stderr.Substring(0, $MaxChars); $stderrTruncated = $true }

    return [ordered]@{
        exitCode = $exitCode
        timedOut = $timedOut
        durationMs = [int]((Get-Date) - $started).TotalMilliseconds
        stdout = $stdout.TrimEnd()
        stderr = $stderr.TrimEnd()
        stdoutTruncated = $stdoutTruncated
        stderrTruncated = $stderrTruncated
    }
}

function Get-BitmapHash {
    param([System.Drawing.Bitmap]$Bitmap)
    $rect = New-Object System.Drawing.Rectangle(0, 0, $Bitmap.Width, $Bitmap.Height)
    $data = $Bitmap.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try {
        $size = [Math]::Abs($data.Stride) * $data.Height
        $bytes = New-Object byte[] $size
        [System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $bytes, 0, $size)
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try { $hash = $sha.ComputeHash($bytes) }
        finally { $sha.Dispose() }
        return ([System.BitConverter]::ToString($hash) -replace '-', '').ToLowerInvariant()
    } finally {
        $Bitmap.UnlockBits($data)
    }
}

function Get-RegionBitmap {
    param([int]$X, [int]$Y, [int]$Width, [int]$Height)
    $bitmap = New-Object System.Drawing.Bitmap($Width, $Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.CopyFromScreen($X, $Y, 0, 0, (New-Object System.Drawing.Size($Width, $Height)))
    } finally {
        $graphics.Dispose()
    }
    return $bitmap
}

function Get-RegionHash {
    param([int]$X, [int]$Y, [int]$Width, [int]$Height)
    $bitmap = Get-RegionBitmap -X $X -Y $Y -Width $Width -Height $Height
    try { return (Get-BitmapHash $bitmap) }
    finally { $bitmap.Dispose() }
}

# A coarse luminance grid. A pixel-exact hash changes for a blinking caret or a
# taskbar clock, so a screen that is really still would never settle. The grid
# keeps the layout and drops those single-cell changes.
function Get-RegionSignature {
    param([int]$X, [int]$Y, [int]$Width, [int]$Height, [int]$Cols = 24, [int]$Rows = 14)
    $bitmap = Get-RegionBitmap -X $X -Y $Y -Width $Width -Height $Height
    $small = New-Object System.Drawing.Bitmap($Cols, $Rows, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($small)
    try {
        $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $graphics.DrawImage($bitmap, 0, 0, $Cols, $Rows)
    } finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
    try {
        $values = New-Object int[] ($Cols * $Rows)
        for ($row = 0; $row -lt $Rows; $row++) {
            for ($col = 0; $col -lt $Cols; $col++) {
                $pixel = $small.GetPixel($col, $row)
                $values[($row * $Cols) + $col] = [int][Math]::Round(($pixel.R + $pixel.G + $pixel.B) / 3.0)
            }
        }
        return ,$values
    } finally {
        $small.Dispose()
    }
}

function Get-SignatureChange {
    param([int[]]$First, [int[]]$Second, [int]$Tolerance = 10)
    if ($null -eq $First -or $null -eq $Second -or $First.Length -ne $Second.Length) { return 1.0 }
    $changed = 0
    for ($index = 0; $index -lt $First.Length; $index++) {
        if ([Math]::Abs($First[$index] - $Second[$index]) -gt $Tolerance) { $changed += 1 }
    }
    return ($changed / [double]$First.Length)
}

$script:FrameStatePath = Join-Path $env:TEMP 'opencode\windows-desktop\frame-state.json'

function Update-FrameState {
    param([string]$Key, [string]$Hash)

    $state = @{}
    if ([System.IO.File]::Exists($script:FrameStatePath)) {
        try {
            $json = [System.IO.File]::ReadAllText($script:FrameStatePath)
            if (-not [string]::IsNullOrWhiteSpace($json)) {
                $parsed = $json | ConvertFrom-Json
                foreach ($property in $parsed.PSObject.Properties) { $state[$property.Name] = $property.Value }
            }
        } catch { $state = @{} }
    }

    $previous = $null
    $unchanged = 0
    if ($state.ContainsKey($Key)) {
        $entry = $state[$Key]
        if ($null -ne $entry.hash) {
            $previous = [string]$entry.hash
            if ($previous -eq $Hash) { $unchanged = [int]$entry.unchanged + 1 }
        }
    }

    $state[$Key] = [pscustomobject]@{
        hash = $Hash
        unchanged = $unchanged
        lastSeen = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    }

    if ($state.Count -gt 64) {
        $keep = @($state.GetEnumerator() | Sort-Object { [int64]$_.Value.lastSeen } -Descending | Select-Object -First 64)
        $trimmed = @{}
        foreach ($item in $keep) { $trimmed[$item.Key] = $item.Value }
        $state = $trimmed
    }

    try {
        $directory = [System.IO.Path]::GetDirectoryName($script:FrameStatePath)
        if (-not [System.IO.Directory]::Exists($directory)) { [void][System.IO.Directory]::CreateDirectory($directory) }
        $json = $state | ConvertTo-Json -Depth 6 -Compress
        [System.IO.File]::WriteAllText($script:FrameStatePath, $json, (New-Object System.Text.UTF8Encoding($false)))
    } catch { }

    return [ordered]@{
        hash = $Hash
        previousHash = $previous
        changed = $(if ($null -eq $previous) { $null } else { $previous -ne $Hash })
        first = ($null -eq $previous)
        consecutiveUnchanged = $unchanged
    }
}

function Save-Capture {
    param([int]$X, [int]$Y, [int]$Width, [int]$Height, [string]$Path, [int]$MaxWidth)

    $directory = [System.IO.Path]::GetDirectoryName($Path)
    if (-not [string]::IsNullOrWhiteSpace($directory) -and -not [System.IO.Directory]::Exists($directory)) {
        [void][System.IO.Directory]::CreateDirectory($directory)
    }

    $bitmap = New-Object System.Drawing.Bitmap($Width, $Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.CopyFromScreen($X, $Y, 0, 0, (New-Object System.Drawing.Size($Width, $Height)))
    } finally {
        $graphics.Dispose()
    }
    $hash = Get-BitmapHash $bitmap

    $outputWidth = $Width
    $outputHeight = $Height
    $result = $bitmap
    try {
        if ($MaxWidth -gt 0 -and $Width -gt $MaxWidth) {
            $outputWidth = $MaxWidth
            $outputHeight = [int][Math]::Round($Height * ($MaxWidth / [double]$Width))
            $resized = New-Object System.Drawing.Bitmap($outputWidth, $outputHeight)
            $resizeGraphics = [System.Drawing.Graphics]::FromImage($resized)
            try {
                $resizeGraphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $resizeGraphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                $resizeGraphics.DrawImage($bitmap, 0, 0, $outputWidth, $outputHeight)
            } finally {
                $resizeGraphics.Dispose()
            }
            $result = $resized
        }
        $result.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
        return [ordered]@{
            width = $outputWidth
            height = $outputHeight
            sourceWidth = $Width
            sourceHeight = $Height
            hash = $hash
        }
    } finally {
        if (-not [object]::ReferenceEquals($result, $bitmap)) { $result.Dispose() }
        $bitmap.Dispose()
    }
}

function Get-DefaultScreenshotPath {
    $folder = Join-Path $env:TEMP 'opencode\windows-desktop'
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    return (Join-Path $folder "shot-$stamp.png")
}

$script:controlTypeMap = @{
    'Button' = [System.Windows.Automation.ControlType]::Button
    'Calendar' = [System.Windows.Automation.ControlType]::Calendar
    'CheckBox' = [System.Windows.Automation.ControlType]::CheckBox
    'ComboBox' = [System.Windows.Automation.ControlType]::ComboBox
    'Custom' = [System.Windows.Automation.ControlType]::Custom
    'DataGrid' = [System.Windows.Automation.ControlType]::DataGrid
    'DataItem' = [System.Windows.Automation.ControlType]::DataItem
    'Document' = [System.Windows.Automation.ControlType]::Document
    'Edit' = [System.Windows.Automation.ControlType]::Edit
    'Group' = [System.Windows.Automation.ControlType]::Group
    'Header' = [System.Windows.Automation.ControlType]::Header
    'HeaderItem' = [System.Windows.Automation.ControlType]::HeaderItem
    'Hyperlink' = [System.Windows.Automation.ControlType]::Hyperlink
    'Image' = [System.Windows.Automation.ControlType]::Image
    'List' = [System.Windows.Automation.ControlType]::List
    'ListItem' = [System.Windows.Automation.ControlType]::ListItem
    'Menu' = [System.Windows.Automation.ControlType]::Menu
    'MenuBar' = [System.Windows.Automation.ControlType]::MenuBar
    'MenuItem' = [System.Windows.Automation.ControlType]::MenuItem
    'Pane' = [System.Windows.Automation.ControlType]::Pane
    'ProgressBar' = [System.Windows.Automation.ControlType]::ProgressBar
    'RadioButton' = [System.Windows.Automation.ControlType]::RadioButton
    'ScrollBar' = [System.Windows.Automation.ControlType]::ScrollBar
    'Separator' = [System.Windows.Automation.ControlType]::Separator
    'Slider' = [System.Windows.Automation.ControlType]::Slider
    'Spinner' = [System.Windows.Automation.ControlType]::Spinner
    'SplitButton' = [System.Windows.Automation.ControlType]::SplitButton
    'StatusBar' = [System.Windows.Automation.ControlType]::StatusBar
    'Tab' = [System.Windows.Automation.ControlType]::Tab
    'TabItem' = [System.Windows.Automation.ControlType]::TabItem
    'Table' = [System.Windows.Automation.ControlType]::Table
    'Text' = [System.Windows.Automation.ControlType]::Text
    'Thumb' = [System.Windows.Automation.ControlType]::Thumb
    'TitleBar' = [System.Windows.Automation.ControlType]::TitleBar
    'ToolBar' = [System.Windows.Automation.ControlType]::ToolBar
    'ToolTip' = [System.Windows.Automation.ControlType]::ToolTip
    'Tree' = [System.Windows.Automation.ControlType]::Tree
    'TreeItem' = [System.Windows.Automation.ControlType]::TreeItem
    'Window' = [System.Windows.Automation.ControlType]::Window
}

function Get-ControlType {
    param([string]$Name)
    $key = $Name -replace '^ControlType\.', ''
    if ($script:controlTypeMap.ContainsKey($key)) { return $script:controlTypeMap[$key] }
    throw "Unknown controlType '$Name'. Use a UI Automation name such as Button, Edit, Text, ListItem, MenuItem, TabItem, CheckBox, ComboBox, TreeItem, Window, or Pane."
}

function Get-UiaRoot {
    param($Window)

    $handle = [IntPtr]$Window.hwnd
    if (-not [NativeMethods]::IsWindow($handle)) {
        throw "The window '$($Window.title)' is no longer open."
    }
    try {
        $root = [System.Windows.Automation.AutomationElement]::FromHandle($handle)
    } catch {
        throw "UI Automation could not attach to '$($Window.title)': $($_.Exception.Message)"
    }
    if ($null -eq $root) { throw "UI Automation returned no element for '$($Window.title)'." }
    return $root
}

$script:uiaCalibration = $null

function Get-UiaCalibration {
    param($Window)
    $calibration = [pscustomobject]@{
        applied = $false
        scaleX = 1.0
        scaleY = 1.0
        frameX = 0
        frameY = 0
        rootX = 0
        rootY = 0
        dpi = 96
    }
    try {
        $root = Get-UiaRoot $Window
        $rootRect = $root.Current.BoundingRectangle
        $frame = Get-CaptureRect ([IntPtr]$Window.hwnd)
        $frameWidth = $frame.Right - $frame.Left
        $frameHeight = $frame.Bottom - $frame.Top
        $dpi = Get-WindowDpi ([IntPtr]$Window.hwnd)
        $calibration.dpi = $dpi
        if (-not $rootRect.IsEmpty -and $rootRect.Width -gt 0 -and $rootRect.Height -gt 0 -and $frameWidth -gt 0 -and $frameHeight -gt 0) {
            $scaleX = $frameWidth / $rootRect.Width
            $scaleY = $frameHeight / $rootRect.Height
            $expected = $dpi / 96.0
            if ($expected -gt 1.02 -and
                [Math]::Abs($scaleX - $expected) -le 0.08 -and
                [Math]::Abs($scaleY - $expected) -le 0.08) {
                $calibration.applied = $true
                $calibration.scaleX = $scaleX
                $calibration.scaleY = $scaleY
                $calibration.frameX = $frame.Left
                $calibration.frameY = $frame.Top
                $calibration.rootX = $rootRect.X
                $calibration.rootY = $rootRect.Y
            }
        }
    } catch { }
    return $calibration
}

function Get-UiaPhysicalBounds {
    param($Rect, $Calibration)
    if ($null -eq $Rect -or $Rect.IsEmpty) { return $null }
    $x = $Rect.X
    $y = $Rect.Y
    $width = $Rect.Width
    $height = $Rect.Height
    if ($null -ne $Calibration -and $Calibration.applied) {
        $x = $Calibration.frameX + ($x - $Calibration.rootX) * $Calibration.scaleX
        $y = $Calibration.frameY + ($y - $Calibration.rootY) * $Calibration.scaleY
        $width = $width * $Calibration.scaleX
        $height = $height * $Calibration.scaleY
    }
    return [ordered]@{
        x = [int][Math]::Round($x)
        y = [int][Math]::Round($y)
        width = [int][Math]::Round($width)
        height = [int][Math]::Round($height)
    }
}

function New-UiaInfo {
    param($Element, [int]$Index)
    $controlType = 'Unknown'
    $name = ''
    $automationId = ''
    $className = ''
    $enabled = $null
    $offscreen = $null
    $bounds = $null
    try { $controlType = $Element.Current.ControlType.ProgrammaticName -replace '^ControlType\.', '' } catch { }
    try { $name = [string]$Element.Current.Name } catch { }
    try { $automationId = [string]$Element.Current.AutomationId } catch { }
    try { $className = [string]$Element.Current.ClassName } catch { }
    try { $enabled = [bool]$Element.Current.IsEnabled } catch { }
    try { $offscreen = [bool]$Element.Current.IsOffscreen } catch { }
    try {
        $rect = $Element.Current.BoundingRectangle
        $bounds = Get-UiaPhysicalBounds -Rect $rect -Calibration $script:uiaCalibration
    } catch { }
    return [ordered]@{
        index = $Index
        controlType = $controlType
        name = $name
        automationId = $automationId
        className = $className
        bounds = $bounds
        enabled = $enabled
        offscreen = $offscreen
        Element = $Element
    }
}

function Get-UiaNode {
    param($Element, [int]$Depth, [int]$MaxDepth, [int]$MaxNodes, [bool]$IncludeOffscreen, [bool]$IncludePatterns)

    if ($script:uiaCount -ge $MaxNodes) { $script:uiaTruncated = $true; return $null }
    $script:uiaCount++

    $info = New-UiaInfo -Element $Element -Index ($script:uiaCount - 1)
    $node = [ordered]@{
        controlType = $info.controlType
        name = $info.name
        automationId = $info.automationId
        className = $info.className
    }
    if ($null -ne $info.bounds) { $node.bounds = $info.bounds }
    if ($null -ne $info.enabled) { $node.enabled = $info.enabled }
    if ($null -ne $info.offscreen) { $node.offscreen = $info.offscreen }

    if (-not $IncludeOffscreen -and $node.offscreen -eq $true) { return $null }

    if ($IncludePatterns) {
        $patterns = @()
        try {
            foreach ($pattern in $Element.GetSupportedPatterns()) {
                $patterns += ($pattern.ProgrammaticName -replace 'PatternIdentifiers\.Pattern$', '')
            }
        } catch { }
        $node.patterns = $patterns
    }

    if ($Depth -lt $MaxDepth) {
        $children = New-Object System.Collections.Generic.List[object]
        try {
            $walker = [System.Windows.Automation.TreeWalker]::ControlViewWalker
            $child = $walker.GetFirstChild($Element)
            while ($null -ne $child) {
                if ($script:uiaCount -ge $MaxNodes) { $script:uiaTruncated = $true; break }
                $childNode = Get-UiaNode -Element $child -Depth ($Depth + 1) -MaxDepth $MaxDepth -MaxNodes $MaxNodes -IncludeOffscreen $IncludeOffscreen -IncludePatterns $IncludePatterns
                if ($null -ne $childNode) { $children.Add($childNode) }
                $child = $walker.GetNextSibling($child)
            }
        } catch { }
        if ($children.Count -gt 0) { $node.children = @($children.ToArray()) }
    }
    return $node
}

function Test-UiaCriteria {
    param($Element, $Criteria)
    try {
        if ($null -ne $Criteria.name -and -not [string]::IsNullOrEmpty([string]$Criteria.name)) {
            $name = [string]$Element.Current.Name
            $mode = 'contains'
            if ($null -ne $Criteria.nameMatch -and -not [string]::IsNullOrEmpty([string]$Criteria.nameMatch)) { $mode = [string]$Criteria.nameMatch }
            if ($mode -eq 'exact') {
                if (-not [string]::Equals($name, [string]$Criteria.name, [System.StringComparison]::OrdinalIgnoreCase)) { return $false }
            } elseif ($mode -eq 'regex') {
                if (-not [regex]::IsMatch($name, [string]$Criteria.name, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) { return $false }
            } else {
                if ($name.IndexOf([string]$Criteria.name, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) { return $false }
            }
        }
        if ($null -ne $Criteria.automationId -and -not [string]::IsNullOrEmpty([string]$Criteria.automationId)) {
            if (-not [string]::Equals([string]$Element.Current.AutomationId, [string]$Criteria.automationId, [System.StringComparison]::Ordinal)) { return $false }
        }
        if ($null -ne $Criteria.className -and -not [string]::IsNullOrEmpty([string]$Criteria.className)) {
            if (-not [string]::Equals([string]$Element.Current.ClassName, [string]$Criteria.className, [System.StringComparison]::Ordinal)) { return $false }
        }
        if ($null -ne $Criteria.controlType -and -not [string]::IsNullOrEmpty([string]$Criteria.controlType)) {
            $actual = $Element.Current.ControlType.ProgrammaticName -replace '^ControlType\.', ''
            $wanted = ([string]$Criteria.controlType) -replace '^ControlType\.', ''
            if (-not [string]::Equals($actual, $wanted, [System.StringComparison]::OrdinalIgnoreCase)) { return $false }
        }
        return $true
    } catch {
        return $false
    }
}

function Find-UiaElements {
    param($Root, $Criteria, [int]$MaxNodes = 3000)
    $results = New-Object System.Collections.Generic.List[object]
    $index = 0

    if (Test-UiaCriteria -Element $Root -Criteria $Criteria) {
        $results.Add((New-UiaInfo -Element $Root -Index $index))
        $index++
    }

    $all = $null
    try { $all = $Root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition) }
    catch { throw "UI Automation could not read this window: $($_.Exception.Message)" }

    foreach ($element in $all) {
        if ($index -ge $MaxNodes) { break }
        if (Test-UiaCriteria -Element $element -Criteria $Criteria) {
            $results.Add((New-UiaInfo -Element $element -Index $index))
        }
        $index++
    }
    return $results.ToArray()
}

function Get-UiaTarget {
    param($Payload)
    $window = Resolve-Window $Payload.window
    $script:uiaCalibration = Get-UiaCalibration $window
    $root = Get-UiaRoot $window
    $criteria = [pscustomobject]@{
        name = $Payload.name
        nameMatch = $Payload.nameMatch
        automationId = $Payload.automationId
        className = $Payload.className
        controlType = $Payload.controlType
    }
    $hasCriterion = $false
    foreach ($value in @($criteria.name, $criteria.automationId, $criteria.className, $criteria.controlType)) {
        if ($null -ne $value -and -not [string]::IsNullOrEmpty([string]$value)) { $hasCriterion = $true }
    }
    if (-not $hasCriterion) { throw 'Give at least one of name, automationId, className, or controlType.' }

    $matches = @(Find-UiaElements -Root $root -Criteria $criteria)
    if ($matches.Count -eq 0) { throw 'No UI element matched. Call windows_ui_tree to inspect the window.' }

    $selectedIndex = 0
    if ($null -ne $Payload.index) { $selectedIndex = [int]$Payload.index }
    if ($selectedIndex -lt 0 -or $selectedIndex -ge $matches.Count) {
        throw "index $selectedIndex is out of range; there are $($matches.Count) matches."
    }
    if ($matches.Count -gt 1 -and $null -eq $Payload.index) {
        $sample = @($matches | Select-Object -First 6 | ForEach-Object { "[$($_.index)] $($_.controlType) '$($_.name)'" })
        throw "$($matches.Count) elements matched; pass index 0..$($matches.Count - 1). First matches: $($sample -join '; ')"
    }
    return [pscustomobject]@{ Window = $window; Match = $matches[$selectedIndex] }
}

function Invoke-UiaElement {
    param($Element, $Window, [string]$Button = 'left')
    try {
        $pattern = $Element.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
        $pattern.Invoke()
        return [pscustomobject]@{ via = 'InvokePattern'; x = $null; y = $null }
    } catch { }
    try {
        $pattern = $Element.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern)
        $pattern.Toggle()
        return [pscustomobject]@{ via = 'TogglePattern'; x = $null; y = $null }
    } catch { }
    try {
        $pattern = $Element.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
        $pattern.Select()
        return [pscustomobject]@{ via = 'SelectionItemPattern'; x = $null; y = $null }
    } catch { }
    try {
        $pattern = $Element.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
        $pattern.Expand()
        return [pscustomobject]@{ via = 'ExpandCollapsePattern'; x = $null; y = $null }
    } catch { }

    $rect = $Element.Current.BoundingRectangle
    if ($rect.IsEmpty -or $rect.Width -le 0 -or $rect.Height -le 0) { throw 'The element supports no clickable pattern and has no bounds.' }
    if (-not (Ensure-Foreground ([IntPtr]$Window.hwnd) 4000)) { throw "Could not bring '$($Window.title)' to the foreground." }
    $bounds = Get-UiaPhysicalBounds -Rect $rect -Calibration $script:uiaCalibration
    $x = [int][Math]::Round($bounds.x + ($bounds.width / 2.0))
    $y = [int][Math]::Round($bounds.y + ($bounds.height / 2.0))
    $clicked = [NativeMethods]::ClickAt($x, $y, $Button, 1, $true, 0, 0.18, 0.2)
    if (-not $clicked) { throw 'The click was interrupted.' }
    return [pscustomobject]@{ via = 'MouseClick'; x = $x; y = $y }
}

function ConvertTo-ArgString {
    param([string[]]$Items)
    $parts = @()
    foreach ($item in $Items) {
        if ($null -eq $item) { continue }
        if ($item -eq '') { $parts += '""'; continue }
        if ($item -notmatch '[\s"]') { $parts += $item; continue }
        $escaped = $item -replace '(\\+)"', '$1$1\"'
        $escaped = $escaped -replace '(\\+)$', '$1$1'
        $parts += ('"' + $escaped + '"')
    }
    return ($parts -join ' ')
}

function Invoke-Screenshot {
    param($Capture, [switch]$SkipForeground)

    $screen = $false
    if ($null -ne $Capture.screen) { $screen = [bool]$Capture.screen }
    $hasWindow = $null -ne $Capture.window -and -not [string]::IsNullOrWhiteSpace([string]$Capture.window)
    $monitorIndex = $null
    if ($null -ne $Capture.monitor) { $monitorIndex = [int]$Capture.monitor }
    if ($hasWindow -and ($screen -or $null -ne $monitorIndex)) { throw 'Use only one of window, monitor, or screen.' }
    if ($screen -and $null -ne $monitorIndex) { throw 'Use only one of monitor or screen.' }

    $maxWidth = 1920
    if ($null -ne $Capture.maxWidth) { $maxWidth = [int]$Capture.maxWidth }
    $delayMs = 400
    if ($null -ne $Capture.delayMs) { $delayMs = [int]$Capture.delayMs }
    $path = ''
    if ($null -ne $Capture.path -and -not [string]::IsNullOrWhiteSpace([string]$Capture.path)) { $path = [string]$Capture.path }
    else { $path = Get-DefaultScreenshotPath }
    if (-not [System.IO.Path]::IsPathRooted($path)) { throw 'path must be an absolute path.' }

    $kind = 'window'
    $windowInfo = $null
    $monitorInfo = $null
    $foregroundOk = $null
    $dpi = 96
    $scale = 1.0

    if ($null -ne $monitorIndex) {
        $kind = 'monitor'
        $monitors = @(Get-MonitorList)
        if ($monitorIndex -lt 0 -or $monitorIndex -ge $monitors.Count) {
            throw "monitor $monitorIndex is out of range; there are $($monitors.Count) monitors (0..$($monitors.Count - 1))."
        }
        $monitorInfo = $monitors[$monitorIndex]
        $capX = [int]$monitorInfo.x
        $capY = [int]$monitorInfo.y
        $capW = [int]$monitorInfo.width
        $capH = [int]$monitorInfo.height
        $dpi = [int]$monitorInfo.dpiX
        if ($dpi -le 0) { $dpi = 96 }
        $scale = [double]$monitorInfo.scale
    } elseif ($screen) {
        $kind = 'screen'
        $capX = [NativeMethods]::GetSystemMetrics(76)
        $capY = [NativeMethods]::GetSystemMetrics(77)
        $capW = [NativeMethods]::GetSystemMetrics(78)
        $capH = [NativeMethods]::GetSystemMetrics(79)
        try { $dpi = [int][NativeMethods]::GetDpiForSystem() } catch { $dpi = 96 }
        if ($dpi -le 0) { $dpi = 96 }
        $scale = [Math]::Round($dpi / 96.0, 3)
    } else {
        $kind = 'window'
        $windowInfo = Resolve-Window $Capture.window
        $handle = [IntPtr]$windowInfo.hwnd
        if (-not [NativeMethods]::IsWindow($handle)) { throw "The window '$($windowInfo.title)' is no longer open." }
        if (-not $SkipForeground) {
            if (-not (Ensure-Foreground $handle 4000)) {
                $foregroundNow = [NativeMethods]::GetForegroundWindow().ToInt64()
                throw "Could not bring '$($windowInfo.title)' (hwnd $($handle.ToInt64()), cloaked $([NativeMethods]::IsCloaked($handle))) to the foreground; the foreground window is $foregroundNow. Refusing to capture a different desktop."
            }
            Start-Sleep -Milliseconds $delayMs
            if (-not [NativeMethods]::IsWindow($handle)) { throw "The window '$($windowInfo.title)' closed before the capture." }
            if ([NativeMethods]::IsCloaked($handle)) { throw 'The window is on another virtual desktop and did not uncloak in time.' }
            if ([NativeMethods]::GetForegroundWindow() -ne $handle -and -not (Ensure-Foreground $handle 1500)) {
                throw 'The window lost the foreground before the capture; refusing to grab the desktop behind it.'
            }
            $windowInfo = New-WindowInfo $handle
            if ($windowInfo.minimized) { throw 'The window is minimized and could not be restored.' }
            $foregroundOk = $true
            $rect = Get-CaptureRect $handle
            $capX = $rect.Left
            $capY = $rect.Top
            $capW = $rect.Right - $rect.Left
            $capH = $rect.Bottom - $rect.Top
            $dpi = [int]$windowInfo.dpi
            $scale = [double]$windowInfo.scale
        } else {
            $windowInfo = New-WindowInfo $handle
            $foregroundOk = ([NativeMethods]::GetForegroundWindow() -eq $handle)
            if ($windowInfo.cloaked -or $windowInfo.minimized) {
                $kind = 'screen'
                $capX = [NativeMethods]::GetSystemMetrics(76)
                $capY = [NativeMethods]::GetSystemMetrics(77)
                $capW = [NativeMethods]::GetSystemMetrics(78)
                $capH = [NativeMethods]::GetSystemMetrics(79)
                try { $dpi = [int][NativeMethods]::GetDpiForSystem() } catch { $dpi = 96 }
                if ($dpi -le 0) { $dpi = 96 }
                $scale = [Math]::Round($dpi / 96.0, 3)
            } else {
                $rect = Get-CaptureRect $handle
                $capX = $rect.Left
                $capY = $rect.Top
                $capW = $rect.Right - $rect.Left
                $capH = $rect.Bottom - $rect.Top
                $dpi = [int]$windowInfo.dpi
                $scale = [double]$windowInfo.scale
            }
        }
    }

    if ($capW -le 0 -or $capH -le 0) { throw 'The capture area is empty.' }

    $roiRequested = $null
    $roiApplied = $null
    $x = $capX
    $y = $capY
    $w = $capW
    $h = $capH

    if ($null -ne $Capture.roi) {
        $roiRequested = [ordered]@{
            x = [int]$Capture.roi.x
            y = [int]$Capture.roi.y
            width = [int]$Capture.roi.width
            height = [int]$Capture.roi.height
        }
        if ($roiRequested.width -le 0 -or $roiRequested.height -le 0) { throw 'roi width and height must be positive.' }
        $rx = $capX + $roiRequested.x
        $ry = $capY + $roiRequested.y
        $left = [Math]::Max($rx, $capX)
        $top = [Math]::Max($ry, $capY)
        $right = [Math]::Min($rx + $roiRequested.width, $capX + $capW)
        $bottom = [Math]::Min($ry + $roiRequested.height, $capY + $capH)
        if ($right -le $left -or $bottom -le $top) { throw 'The requested ROI lies outside the capture area.' }
        $roiApplied = [ordered]@{
            x = $left - $capX
            y = $top - $capY
            width = $right - $left
            height = $bottom - $top
            clipped = ($left -ne $rx -or $top -ne $ry -or $right -ne ($rx + $roiRequested.width) -or $bottom -ne ($ry + $roiRequested.height))
        }
        $x = $left
        $y = $top
        $w = $right - $left
        $h = $bottom - $top
    }

    $vx = [NativeMethods]::GetSystemMetrics(76)
    $vy = [NativeMethods]::GetSystemMetrics(77)
    $vw = [NativeMethods]::GetSystemMetrics(78)
    $vh = [NativeMethods]::GetSystemMetrics(79)
    $left = [Math]::Max($x, $vx)
    $top = [Math]::Max($y, $vy)
    $right = [Math]::Min($x + $w, $vx + $vw)
    $bottom = [Math]::Min($y + $h, $vy + $vh)
    $clipped = ($left -ne $x -or $top -ne $y -or $right -ne ($x + $w) -or $bottom -ne ($y + $h))
    $x = $left
    $y = $top
    $w = $right - $left
    $h = $bottom - $top
    if ($w -le 0 -or $h -le 0) { throw 'The capture area is entirely off screen.' }

    $capture = Save-Capture -X $x -Y $y -Width $w -Height $h -Path $path -MaxWidth $maxWidth

    if ($kind -eq 'window') {
        $frameKey = 'window:' + $windowInfo.pid + ':' + $windowInfo.hwnd + ':' + $w + 'x' + $h
    } elseif ($kind -eq 'monitor') {
        $frameKey = 'monitor:' + $monitorInfo.index + ':' + $w + 'x' + $h
    } else {
        $frameKey = 'screen:' + $w + 'x' + $h
    }
    if ($null -ne $roiApplied) {
        $frameKey += ':roi=' + $roiApplied.x + ',' + $roiApplied.y + ',' + $roiApplied.width + ',' + $roiApplied.height
    } else {
        $frameKey += ':full'
    }
    $frame = Update-FrameState -Key $frameKey -Hash $capture.hash

    return [ordered]@{
        path = $path
        width = $capture.width
        height = $capture.height
        sourceWidth = $capture.sourceWidth
        sourceHeight = $capture.sourceHeight
        x = $x
        y = $y
        clipped = $clipped
        screen = ($kind -eq 'screen')
        capture = $kind
        foreground = $foregroundOk
        monitor = $monitorInfo
        window = $windowInfo
        roi = $roiRequested
        roiApplied = $roiApplied
        dpi = $dpi
        scale = $scale
        frame = $frame
        timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    }
}

function Get-ActionPoint {
    param($Spec)
    if ($null -eq $Spec.x -or $null -eq $Spec.y) { throw 'x and y are required.' }
    $x = [int]$Spec.x
    $y = [int]$Spec.y
    $windowInfo = $null
    if ($null -ne $Spec.window -and -not [string]::IsNullOrWhiteSpace([string]$Spec.window)) {
        $windowInfo = Resolve-Window $Spec.window
        if ([string]$Spec.space -eq 'window') {
            $x = [int]($windowInfo.x + $x)
            $y = [int]($windowInfo.y + $y)
        }
    }
    return [pscustomobject]@{ x = $x; y = $y; window = $windowInfo }
}

function Convert-HexColor {
    param([string]$Value)
    $hex = $Value.Trim().TrimStart('#')
    if ($hex.Length -eq 3) { $hex = '' + $hex[0] + $hex[0] + $hex[1] + $hex[1] + $hex[2] + $hex[2] }
    if ($hex -notmatch '^[0-9a-fA-F]{6}$') { throw "Invalid color '$Value'; use #RRGGBB." }
    return [ordered]@{
        r = [Convert]::ToInt32($hex.Substring(0, 2), 16)
        g = [Convert]::ToInt32($hex.Substring(2, 2), 16)
        b = [Convert]::ToInt32($hex.Substring(4, 2), 16)
        hex = ('#' + $hex.ToUpperInvariant())
    }
}

function Get-ScreenPixel {
    param([int]$X, [int]$Y)
    $bitmap = Get-RegionBitmap -X $X -Y $Y -Width 1 -Height 1
    try {
        $color = $bitmap.GetPixel(0, 0)
        return [ordered]@{
            r = [int]$color.R
            g = [int]$color.G
            b = [int]$color.B
            hex = ('#{0:X2}{1:X2}{2:X2}' -f $color.R, $color.G, $color.B)
        }
    } finally { $bitmap.Dispose() }
}

function Invoke-BatchStep {
    param($Step)
    $type = [string]$Step.type
    switch ($type) {
        'focus' {
            $windowInfo = Resolve-Window $Step.window
            if (-not (Ensure-Foreground ([IntPtr]$windowInfo.hwnd) 4000)) { throw "Could not bring '$($windowInfo.title)' to the foreground." }
            $windowInfo = New-WindowInfo ([IntPtr]$windowInfo.hwnd)
            $script:batchContext.window = $windowInfo
            return [ordered]@{ focused = $true; window = $windowInfo }
        }
        'move' {
            $point = Get-ActionPoint $Step
            $duration = 0
            if ($null -ne $Step.durationMs) { $duration = [Math]::Max(0, [int]$Step.durationMs) }
            $curve = 0.18
            if ($null -ne $Step.curve) { $curve = [Math]::Max(0, [Math]::Min(1, [double]$Step.curve)) }
            $jitter = 0.2
            if ($null -ne $Step.jitter) { $jitter = [Math]::Max(0, [Math]::Min(1, [double]$Step.jitter)) }
            $moved = [NativeMethods]::HumanMove($point.x, $point.y, $duration, $curve, $jitter)
            if (-not $moved) { return [ordered]@{ interrupted = $true } }
            $cursor = [NativeMethods]::GetCursorPosition()
            return [ordered]@{ x = $point.x; y = $point.y; cursor = [ordered]@{ x = $cursor.X; y = $cursor.Y } }
        }
        'move_relative' {
            if ($null -eq $Step.dx -or $null -eq $Step.dy) { throw 'dx and dy are required for move_relative.' }
            $duration = 0
            if ($null -ne $Step.durationMs) { $duration = [Math]::Max(0, [int]$Step.durationMs) }
            $jitter = 0.15
            if ($null -ne $Step.jitter) { $jitter = [Math]::Max(0, [Math]::Min(1, [double]$Step.jitter)) }
            $wantExact = $true
            if ($null -ne $Step.exact) { $wantExact = [bool]$Step.exact }
            $moveResult = [NativeMethods]::MoveRelativeExact([int]$Step.dx, [int]$Step.dy, $duration, $jitter, $wantExact)
            if ($moveResult[4] -eq 1) { return [ordered]@{ interrupted = $true } }
            $cursor = [NativeMethods]::GetCursorPosition()
            return [ordered]@{
                dx = [int]$Step.dx
                dy = [int]$Step.dy
                actualDx = $moveResult[0]
                actualDy = $moveResult[1]
                correctionPasses = $moveResult[2]
                cursorLocked = ($moveResult[3] -eq 1)
                cursorClamped = ($moveResult[5] -eq 1)
                absoluteCorrection = ($moveResult[6] -eq 1)
                cursor = [ordered]@{ x = $cursor.X; y = $cursor.Y }
            }
        }
        'click' {
            # A click step may name a UI Automation element instead of coordinates.
            # Patterns are used first, so the click works even when another window
            # covers the target; the calibrated pixel click is the fallback.
            if (($null -eq $Step.x -or $null -eq $Step.y) -and $null -ne $Step.automationId -and -not [string]::IsNullOrWhiteSpace([string]$Step.automationId)) {
                $criteria = [pscustomobject]@{
                    window = $Step.window
                    name = $Step.name
                    nameMatch = $Step.nameMatch
                    automationId = [string]$Step.automationId
                    className = $Step.className
                    controlType = $Step.controlType
                    index = $Step.index
                }
                if ($null -eq $criteria.window -or [string]::IsNullOrWhiteSpace([string]$criteria.window)) {
                    if ($null -ne $script:batchContext.window) { $criteria.window = 'hwnd:' + ([IntPtr]$script:batchContext.window.hwnd).ToInt64() }
                }
                $elementTarget = Get-UiaTarget $criteria
                $thisClick = Invoke-UiaElement -Element $elementTarget.Match.Element -Window $elementTarget.Window
                if ($null -eq $script:batchContext.window) { $script:batchContext.window = $elementTarget.Window }
                return [ordered]@{
                    automationId = [string]$Step.automationId
                    via = $thisClick.via
                    x = $thisClick.x
                    y = $thisClick.y
                    element = [ordered]@{
                        controlType = $elementTarget.Match.controlType
                        name = $elementTarget.Match.name
                        bounds = $elementTarget.Match.bounds
                    }
                }
            }
            $point = Get-ActionPoint $Step
            if ($null -ne $point.window -and ($null -eq $Step.focus -or [bool]$Step.focus)) {
                if (-not (Ensure-Foreground ([IntPtr]$point.window.hwnd) 4000)) { throw "Could not bring '$($point.window.title)' to the foreground." }
            }
            $button = 'left'
            if ($null -ne $Step.button -and -not [string]::IsNullOrWhiteSpace([string]$Step.button)) { $button = [string]$Step.button }
            $count = 1
            if ($null -ne $Step.double -and [bool]$Step.double) { $count = 2 }
            $smooth = $true
            if ($null -ne $Step.smooth) { $smooth = [bool]$Step.smooth }
            $duration = 0
            if ($null -ne $Step.durationMs) { $duration = [Math]::Max(0, [int]$Step.durationMs) }
            $curve = 0.18
            if ($null -ne $Step.curve) { $curve = [Math]::Max(0, [Math]::Min(1, [double]$Step.curve)) }
            $jitter = 0.2
            if ($null -ne $Step.jitter) { $jitter = [Math]::Max(0, [Math]::Min(1, [double]$Step.jitter)) }
            $clicked = [NativeMethods]::ClickAt($point.x, $point.y, $button, $count, $smooth, $duration, $curve, $jitter)
            if (-not $clicked) { return [ordered]@{ interrupted = $true } }
            return [ordered]@{ x = $point.x; y = $point.y; button = $button; count = $count }
        }
        'drag' {
            if ($null -eq $Step.x1 -or $null -eq $Step.y1 -or $null -eq $Step.x2 -or $null -eq $Step.y2) { throw 'x1, y1, x2, and y2 are required for drag.' }
            $x1 = [int]$Step.x1; $y1 = [int]$Step.y1
            $x2 = [int]$Step.x2; $y2 = [int]$Step.y2
            if ($null -ne $Step.window -and -not [string]::IsNullOrWhiteSpace([string]$Step.window)) {
                $windowInfo = Resolve-Window $Step.window
                if (-not (Ensure-Foreground ([IntPtr]$windowInfo.hwnd) 4000)) { throw "Could not bring '$($windowInfo.title)' to the foreground." }
                if ([string]$Step.space -eq 'window') {
                    $x1 += [int]$windowInfo.x; $y1 += [int]$windowInfo.y
                    $x2 += [int]$windowInfo.x; $y2 += [int]$windowInfo.y
                }
            }
            $button = 'left'
            if ($null -ne $Step.button -and -not [string]::IsNullOrWhiteSpace([string]$Step.button)) { $button = [string]$Step.button }
            $duration = 600
            if ($null -ne $Step.durationMs) { $duration = [Math]::Max(100, [int]$Step.durationMs) }
            $dragged = [NativeMethods]::Drag($x1, $y1, $x2, $y2, $button, $duration)
            if (-not $dragged) { return [ordered]@{ interrupted = $true } }
            return [ordered]@{ from = [ordered]@{ x = $x1; y = $y1 }; to = [ordered]@{ x = $x2; y = $y2 }; button = $button }
        }
        'scroll' {
            if ($null -eq $Step.amount) { throw 'amount is required for scroll.' }
            $horizontal = $false
            if ($null -ne $Step.horizontal) { $horizontal = [bool]$Step.horizontal }
            if ($null -ne $Step.x -and $null -ne $Step.y) {
                $point = Get-ActionPoint $Step
                $moved = [NativeMethods]::HumanMove($point.x, $point.y, 0, 0.15, 0.15)
                if (-not $moved) { return [ordered]@{ interrupted = $true } }
                Start-Sleep -Milliseconds 70
            }
            [NativeMethods]::Scroll([int]$Step.amount, $horizontal)
            return [ordered]@{ amount = [int]$Step.amount; horizontal = $horizontal }
        }
        'key' {
            if ($null -eq $Step.key -or [string]::IsNullOrWhiteSpace([string]$Step.key)) { throw 'key is required.' }
            $keyInfo = [NativeMethods]::KeyInfo([string]$Step.key)
            $vk = [uint16]$keyInfo[0]
            $needsShift = ($keyInfo[1] -eq 1)
            $keyAction = 'press'
            if ($null -ne $Step.keyAction -and -not [string]::IsNullOrWhiteSpace([string]$Step.keyAction)) { $keyAction = [string]$Step.keyAction }
            elseif ($null -ne $Step.action -and -not [string]::IsNullOrWhiteSpace([string]$Step.action)) { $keyAction = [string]$Step.action }
            $holdMs = 0
            if ($null -ne $Step.holdMs) { $holdMs = [Math]::Max(0, [int]$Step.holdMs) }
            Send-KeyAction -Vk $vk -KeyAction $keyAction -HoldMs $holdMs -Shift $needsShift
            if ($keyAction -ne 'down' -and [SafetyMonitor]::Interrupted) { return [ordered]@{ interrupted = $true } }
            return [ordered]@{ key = [string]$Step.key; action = $keyAction; holdMs = $holdMs; shift = $needsShift }
        }
        'keys' {
            if ($null -eq $Step.keys -or [string]::IsNullOrWhiteSpace([string]$Step.keys)) { throw 'keys is required.' }
            $holdMs = 0
            if ($null -ne $Step.holdMs) { $holdMs = [Math]::Max(0, [int]$Step.holdMs) }
            $sent = @()
            foreach ($combo in ([string]$Step.keys -split ',')) {
                if ([string]::IsNullOrWhiteSpace($combo)) { continue }
                if ([SafetyMonitor]::Interrupted) { return [ordered]@{ interrupted = $true; combos = $sent } }
                [NativeMethods]::SendCombo($combo.Trim(), $holdMs)
                $sent += $combo.Trim()
                Start-Sleep -Milliseconds 90
            }
            return [ordered]@{ combos = $sent }
        }
        'type' {
            if ($null -eq $Step.text) { throw 'text is required for type.' }
            $minDelay = 12
            $maxDelay = 35
            if ($null -ne $Step.intervalMs) {
                $minDelay = [Math]::Max(0, [int]$Step.intervalMs)
                $maxDelay = $minDelay
            }
            $typed = [NativeMethods]::TypeTextHuman([string]$Step.text, $minDelay, $maxDelay)
            if (-not $typed) { return [ordered]@{ interrupted = $true } }
            return [ordered]@{ chars = ([string]$Step.text).Length; minDelayMs = $minDelay; maxDelayMs = $maxDelay }
        }
        'wait' {
            $waitMs = 0
            if ($null -ne $Step.ms) { $waitMs = [Math]::Max(0, [int]$Step.ms) }
            $elapsed = 0
            while ($elapsed -lt $waitMs) {
                if ([SafetyMonitor]::Interrupted) { return [ordered]@{ interrupted = $true; waitedMs = $elapsed } }
                $chunk = [Math]::Min(25, $waitMs - $elapsed)
                Start-Sleep -Milliseconds $chunk
                $elapsed += $chunk
            }
            return [ordered]@{ waitedMs = $waitMs }
        }
        'wait_stable' {
            # Returns as soon as the watched pixels stop changing, so a caller no
            # longer has to guess a fixed wait that either stalls too long or
            # returns before the app is ready.
            $x = 0; $y = 0; $width = 0; $height = 0
            if ($null -ne $Step.x) { $x = [int]$Step.x }
            if ($null -ne $Step.y) { $y = [int]$Step.y }
            if ($null -ne $Step.width) { $width = [int]$Step.width }
            if ($null -ne $Step.height) { $height = [int]$Step.height }
            if ($width -le 0 -or $height -le 0) {
                $targetWindow = $null
                if ($null -ne $Step.window -and -not [string]::IsNullOrWhiteSpace([string]$Step.window)) {
                    $targetWindow = Resolve-Window $Step.window
                } elseif ($null -ne $script:batchContext.window) {
                    $targetWindow = $script:batchContext.window
                }
                if ($null -ne $targetWindow) {
                    $rect = Get-CaptureRect ([IntPtr]$targetWindow.hwnd)
                    $x = $rect.Left; $y = $rect.Top
                    $width = $rect.Right - $rect.Left
                    $height = $rect.Bottom - $rect.Top
                } else {
                    $x = [NativeMethods]::GetSystemMetrics(76)
                    $y = [NativeMethods]::GetSystemMetrics(77)
                    $width = [NativeMethods]::GetSystemMetrics(78)
                    $height = [NativeMethods]::GetSystemMetrics(79)
                }
            }
            if ($width -le 0 -or $height -le 0) { throw 'The watched area is empty.' }
            $settleMs = 400
            if ($null -ne $Step.settleMs) { $settleMs = [Math]::Max(50, [int]$Step.settleMs) }
            $timeout = 15000
            if ($null -ne $Step.timeoutMs) { $timeout = [Math]::Max(100, [int]$Step.timeoutMs) }
            $pollMs = 60
            if ($null -ne $Step.pollMs) { $pollMs = [Math]::Max(20, [int]$Step.pollMs) }
            # A still screen measured a delta of at most 2, so 5 catches one thin
            # line of new text and still ignores capture noise.
            $tolerance = 5
            if ($null -ne $Step.tolerance) { $tolerance = [Math]::Max(0, [int]$Step.tolerance) }
            # A blinking caret moves a single cell. Real work moves more than one.
            $minChangedCells = 2
            if ($null -ne $Step.minChangedCells) { $minChangedCells = [Math]::Max(1, [int]$Step.minChangedCells) }
            # One changed cell in a 30x15 grid is already 0.22%, and a short line
            # of new text moves only a few cells, so the bar has to be low.
            $changedPercent = 0.3
            if ($null -ne $Step.changedPercent) { $changedPercent = [Math]::Max(0.01, [double]$Step.changedPercent) }
            # One grid cell is about 48 px, so one typed character is visible and
            # a whole-screen watch does not sample millions of pixels.
            $cols = [Math]::Min(64, [Math]::Max(24, [int][Math]::Round($width / 48.0)))
            $rows = [Math]::Min(36, [Math]::Max(14, [int][Math]::Round($height / 48.0)))
            $watchStarted = Get-Date
            $deadline = $watchStarted.AddMilliseconds($timeout)
            $previousSignature = $null
            $stableSince = $null
            $lastChange = 0.0
            while ((Get-Date) -lt $deadline) {
                if ([SafetyMonitor]::Interrupted) { return [ordered]@{ interrupted = $true } }
                $currentSignature = Get-RegionSignature -X $x -Y $y -Width $width -Height $height -Cols $cols -Rows $rows
                if ($null -eq $previousSignature) {
                    $previousSignature = $currentSignature
                    $stableSince = Get-Date
                    Start-Sleep -Milliseconds $pollMs
                    continue
                }
                $lastChange = Get-SignatureChange -First $previousSignature -Second $currentSignature -Tolerance $tolerance
                $previousSignature = $currentSignature
                $now = Get-Date
                # $lastChange is a fraction; changedPercent is a percentage.
                $changedCellsNow = [int][Math]::Round($lastChange * $cols * $rows)
                $moved = ($changedCellsNow -ge $minChangedCells) -and (($lastChange * 100.0) -ge $changedPercent)
                if (-not $moved) {
                    if (($now - $stableSince).TotalMilliseconds -ge $settleMs) {
                        return [ordered]@{
                            settled = $true
                            timedOut = $false
                            waitedMs = [int](($now - $watchStarted).TotalMilliseconds)
                            changePercent = [Math]::Round($lastChange * 100, 3)
                            changedCells = [int][Math]::Round($lastChange * $cols * $rows)
                            grid = "$cols x $rows"
                            region = [ordered]@{ x = $x; y = $y; width = $width; height = $height }
                        }
                    }
                } else {
                    $stableSince = $now
                }
                Start-Sleep -Milliseconds $pollMs
            }
            return [ordered]@{
                settled = $false
                timedOut = $true
                waitedMs = $timeout
                changePercent = [Math]::Round($lastChange * 100, 3)
                changedCells = [int][Math]::Round($lastChange * $cols * $rows)
                grid = "$cols x $rows"
                region = [ordered]@{ x = $x; y = $y; width = $width; height = $height }
            }
        }
        'verify_window' {
            $timeout = 5000
            if ($null -ne $Step.timeoutMs) { $timeout = [Math]::Max(100, [int]$Step.timeoutMs) }
            $deadline = (Get-Date).AddMilliseconds($timeout)
            $spec = $Step.window
            if ($null -eq $spec -or [string]::IsNullOrWhiteSpace([string]$spec)) {
                if ($null -ne $Step.title -and -not [string]::IsNullOrWhiteSpace([string]$Step.title)) { $spec = 'title:' + [string]$Step.title }
                elseif ($null -ne $Step.process -and -not [string]::IsNullOrWhiteSpace([string]$Step.process)) { $spec = 'process:' + [string]$Step.process }
            }
            while ((Get-Date) -lt $deadline) {
                if ([SafetyMonitor]::Interrupted) { return [ordered]@{ interrupted = $true } }
                try {
                    $windowInfo = Resolve-Window $spec
                    if ($null -ne $Step.foreground -and [bool]$Step.foreground) {
                        if (-not (Ensure-Foreground ([IntPtr]$windowInfo.hwnd) 2000)) {
                            Start-Sleep -Milliseconds 100
                            continue
                        }
                    }
                    $windowInfo = New-WindowInfo ([IntPtr]$windowInfo.hwnd)
                    $script:batchContext.window = $windowInfo
                    return [ordered]@{ matched = $true; window = $windowInfo; foreground = ([NativeMethods]::GetForegroundWindow() -eq [IntPtr]$windowInfo.hwnd) }
                } catch {
                    Start-Sleep -Milliseconds 100
                }
            }
            throw "verify_window timed out after ${timeout}ms."
        }
        'verify_pixel' {
            if ($null -eq $Step.x -or $null -eq $Step.y -or [string]::IsNullOrWhiteSpace([string]$Step.color)) { throw 'x, y, and color are required for verify_pixel.' }
            $expected = Convert-HexColor ([string]$Step.color)
            $tolerance = 0
            if ($null -ne $Step.tolerance) { $tolerance = [Math]::Max(0, [int]$Step.tolerance) }
            $timeout = 2000
            if ($null -ne $Step.timeoutMs) { $timeout = [Math]::Max(100, [int]$Step.timeoutMs) }
            $deadline = (Get-Date).AddMilliseconds($timeout)
            while ((Get-Date) -lt $deadline) {
                if ([SafetyMonitor]::Interrupted) { return [ordered]@{ interrupted = $true } }
                $actual = Get-ScreenPixel -X ([int]$Step.x) -Y ([int]$Step.y)
                $delta = [Math]::Max([Math]::Abs($actual.r - $expected.r), [Math]::Max([Math]::Abs($actual.g - $expected.g), [Math]::Abs($actual.b - $expected.b)))
                if ($delta -le $tolerance) {
                    return [ordered]@{ matched = $true; expected = $expected.hex; actual = $actual.hex; delta = $delta }
                }
                Start-Sleep -Milliseconds 70
            }
            throw "verify_pixel timed out after ${timeout}ms."
        }
        'verify_change' {
            if ($null -eq $Step.x -or $null -eq $Step.y -or $null -eq $Step.width -or $null -eq $Step.height) { throw 'x, y, width, and height are required for verify_change.' }
            $width = [int]$Step.width
            $height = [int]$Step.height
            if ($width -le 0 -or $height -le 0) { throw 'width and height must be positive.' }
            # baseline lets a caller pass a hash taken before the action ran, so a
            # batch can prove that an earlier click or key press changed these pixels.
            $baseline = $null
            if ($null -ne $Step.baseline -and -not [string]::IsNullOrWhiteSpace([string]$Step.baseline)) { $baseline = [string]$Step.baseline }
            if ($null -eq $baseline) { $baseline = Get-RegionHash -X ([int]$Step.x) -Y ([int]$Step.y) -Width $width -Height $height }
            $timeout = 3000
            if ($null -ne $Step.timeoutMs) { $timeout = [Math]::Max(100, [int]$Step.timeoutMs) }
            $deadline = (Get-Date).AddMilliseconds($timeout)
            while ((Get-Date) -lt $deadline) {
                if ([SafetyMonitor]::Interrupted) { return [ordered]@{ interrupted = $true } }
                $current = Get-RegionHash -X ([int]$Step.x) -Y ([int]$Step.y) -Width $width -Height $height
                if ($current -ne $baseline) {
                    return [ordered]@{ changed = $true; baselineHash = $baseline; hash = $current }
                }
                Start-Sleep -Milliseconds 80
            }
            throw "verify_change timed out after ${timeout}ms."
        }
        default { throw "Unknown batch action '$type'." }
    }
}

function Invoke-BatchRunner {
    param(
        $Steps,
        [int]$StepGapMs = 30,
        [int]$YieldMs = 150,
        [switch]$WithScreenshot,
        [int]$MaxWidth = 1920,
        [bool]$Guard = $true,
        $DefaultWindow = $null
    )

    $script:batchContext = [pscustomobject]@{ window = $null }
    $safetyActive = $false
    if ($Guard) {
        try { $safetyActive = [SafetyMonitor]::Start() } catch { $safetyActive = $false }
    }

    $started = Get-Date
    $results = New-Object System.Collections.Generic.List[object]
    $aborted = $false
    $failedIndex = $null
    $failure = $null
    $interruptKind = $null
    $interruptDetail = $null

    try {
        for ($index = 0; $index -lt $Steps.Count; $index++) {
            if ($safetyActive -and [SafetyMonitor]::Interrupted) {
                $aborted = $true
                $interruptKind = [SafetyMonitor]::InterruptKind
                $interruptDetail = [SafetyMonitor]::InterruptDetail
                break
            }
            $step = $Steps[$index]
            if ($null -eq $step -or [string]::IsNullOrWhiteSpace([string]$step.type)) { throw "Step $index has no type." }
            if ([string]$step.type -eq 'focus' -and ($null -eq $step.window -or [string]::IsNullOrWhiteSpace([string]$step.window)) -and $null -ne $DefaultWindow) {
                $step | Add-Member -NotePropertyName window -NotePropertyValue ('hwnd:' + ([IntPtr]$DefaultWindow.hwnd).ToInt64()) -Force
            }
            $stepResult = $null
            try {
                $stepResult = Invoke-BatchStep $step
            } catch {
                $failedIndex = $index
                $failure = $_.Exception.Message
                break
            }
            $stepInterrupted = ($null -ne $stepResult -and $null -ne $stepResult.interrupted -and [bool]$stepResult.interrupted)
            $results.Add([ordered]@{
                index = $index
                type = [string]$step.type
                interrupted = $stepInterrupted
                result = $stepResult
            })
            if ($stepInterrupted) {
                $aborted = $true
                if ($safetyActive) {
                    $interruptKind = [SafetyMonitor]::InterruptKind
                    $interruptDetail = [SafetyMonitor]::InterruptDetail
                }
                break
            }
            if ($index -lt $Steps.Count - 1 -and $StepGapMs -gt 0) { Start-Sleep -Milliseconds $StepGapMs }
        }

        # A short pause after the last step gives the user a window to take the
        # mouse back before the batch reports success.
        if (-not $aborted -and $null -eq $failure -and $YieldMs -gt 0) {
            $elapsed = 0
            while ($elapsed -lt $YieldMs) {
                if ($safetyActive -and [SafetyMonitor]::Interrupted) {
                    $aborted = $true
                    $interruptKind = [SafetyMonitor]::InterruptKind
                    $interruptDetail = [SafetyMonitor]::InterruptDetail
                    break
                }
                $chunk = [Math]::Min(25, $YieldMs - $elapsed)
                Start-Sleep -Milliseconds $chunk
                $elapsed += $chunk
            }
        }
    } finally {
        if ($safetyActive -and $null -eq $interruptKind) { $interruptKind = [SafetyMonitor]::InterruptKind }
        if ($safetyActive -and $null -eq $interruptDetail) { $interruptDetail = [SafetyMonitor]::InterruptDetail }
        [NativeMethods]::ReleaseAll()
        if ($safetyActive) { [SafetyMonitor]::Stop() }
    }

    $screenshot = $null
    if ($WithScreenshot -and $null -eq $failure) {
        try {
            $windowSpec = $null
            if ($null -ne $script:batchContext.window) {
                $targetHandle = [IntPtr]$script:batchContext.window.hwnd
                if ([NativeMethods]::IsWindow($targetHandle)) { $windowSpec = 'hwnd:' + $targetHandle.ToInt64() }
            } elseif ($null -ne $DefaultWindow -and [NativeMethods]::IsWindow([IntPtr]$DefaultWindow.hwnd)) {
                $windowSpec = 'hwnd:' + ([IntPtr]$DefaultWindow.hwnd).ToInt64()
            }
            $capture = [pscustomobject]@{
                window = $windowSpec
                screen = ($null -eq $windowSpec)
                path = (Get-DefaultScreenshotPath)
                maxWidth = $MaxWidth
                delayMs = 0
            }
            $screenshot = Invoke-Screenshot -Capture $capture -SkipForeground
        } catch {
            $screenshot = [ordered]@{ error = $_.Exception.Message }
        }
    }

    $cursor = [NativeMethods]::GetCursorPosition()
    return [ordered]@{
        completed = (-not $aborted -and $null -eq $failure)
        interrupted_by_user = $aborted
        interrupt = $(if ($aborted) { [ordered]@{ kind = $interruptKind; detail = $interruptDetail } } else { $null })
        safety = $safetyActive
        stepCount = $Steps.Count
        executed = $results.Count
        remaining = [Math]::Max(0, $Steps.Count - $results.Count)
        failedStep = $failedIndex
        error = $failure
        elapsedMs = [int]((Get-Date) - $started).TotalMilliseconds
        steps = $results.ToArray()
        window = $script:batchContext.window
        cursor = [ordered]@{ x = $cursor.X; y = $cursor.Y }
        screenshot = $screenshot
    }
}

$script:workerMode = [bool]$Worker

function Invoke-Request {
    param([string]$Action, $payload)

    $script:batchContext = [pscustomobject]@{ window = $null }

    try {
        switch ($Action) {

        'list_windows' {
            $includeInvisible = $false
            if ($null -ne $payload.includeInvisible) { $includeInvisible = [bool]$payload.includeInvisible }
            $windows = @(Get-TopWindows -IncludeInvisible $includeInvisible)
            if ($null -ne $payload.process -and -not [string]::IsNullOrWhiteSpace([string]$payload.process)) {
                $processName = ([string]$payload.process).Trim() -replace '\.exe$', ''
                $windows = @($windows | Where-Object { $_.process -ieq $processName })
            }
            Respond ([ordered]@{ ok = $true; count = $windows.Count; windows = $windows })
        }

        'list_monitors' {
            $monitors = @(Get-MonitorList)
            Respond ([ordered]@{ ok = $true; count = $monitors.Count; monitors = $monitors })
        }

        'shell' {
            # A silent child PowerShell: the caller reads files and folders with
            # one call instead of opening a console window and reading a file.
            if ($null -eq $payload.command -or [string]::IsNullOrWhiteSpace([string]$payload.command)) { throw 'command is required.' }
            $timeoutMs = 60000
            if ($null -ne $payload.timeoutMs) { $timeoutMs = [Math]::Min(600000, [Math]::Max(100, [int]$payload.timeoutMs)) }
            $maxChars = 40000
            if ($null -ne $payload.maxChars) { $maxChars = [Math]::Min(200000, [Math]::Max(200, [int]$payload.maxChars)) }
            $result = Invoke-CapturedShell -Command ([string]$payload.command) -TimeoutMs $timeoutMs -WorkingDirectory ([string]$payload.workingDirectory) -MaxChars $maxChars
            $result['ok'] = $true
            Respond $result
        }

        'clipboard_get' {
            $text = ''
            try { $text = [string](Get-Clipboard -Raw -ErrorAction Stop) }
            catch { throw "The clipboard could not be read: $($_.Exception.Message)" }
            if ($null -eq $text) { $text = '' }
            $text = $text -replace "`r`n", "`n"
            Respond ([ordered]@{ ok = $true; chars = $text.Length; lines = @($text -split "`n").Count; text = $text })
        }

        'clipboard_set' {
            if ($null -eq $payload.text) { throw 'text is required.' }
            $text = [string]$payload.text
            try { Set-Clipboard -Value $text -ErrorAction Stop }
            catch { throw "The clipboard could not be written: $($_.Exception.Message)" }
            $readBack = ''
            try { $readBack = [string](Get-Clipboard -Raw -ErrorAction Stop) } catch { }
            Respond ([ordered]@{ ok = $true; chars = $text.Length; verified = ($readBack -eq $text) })
        }

        'window_set_rect' {
            $windowInfo = Resolve-Window $payload.window
            $handle = [IntPtr]$windowInfo.hwnd
            $rect = Get-WindowRect $handle
            $x = $rect.Left; $y = $rect.Top
            $width = $rect.Right - $rect.Left; $height = $rect.Bottom - $rect.Top
            if ($null -ne $payload.x) { $x = [int]$payload.x }
            if ($null -ne $payload.y) { $y = [int]$payload.y }
            if ($null -ne $payload.width) { $width = [int]$payload.width }
            if ($null -ne $payload.height) { $height = [int]$payload.height }
            if ($width -lt 120 -or $height -lt 80) { throw 'width must be at least 120 and height at least 80.' }
            # SetWindowPos works on the window rectangle, which includes the
            # invisible resize border (about 8 px) that DWM leaves out of the
            # visible frame. Compensate, so the pixels the caller asked for are
            # the pixels the user sees.
            $frame = Get-WindowRect $handle
            $visible = Get-CaptureRect $handle
            $leftPad = $visible.Left - $frame.Left
            $topPad = $visible.Top - $frame.Top
            $rightPad = $frame.Right - $visible.Right
            $bottomPad = $frame.Bottom - $visible.Bottom
            $targetX = $x - $leftPad
            $targetY = $y - $topPad
            $targetWidth = $width + $leftPad + $rightPad
            $targetHeight = $height + $topPad + $bottomPad
            if (-not [NativeMethods]::MoveResize($handle, $targetX, $targetY, $targetWidth, $targetHeight)) { throw "Windows refused to move or resize '$($windowInfo.title)'." }
            $focus = $false
            if ($null -ne $payload.focus) { $focus = [bool]$payload.focus }
            if ($focus) { [void](Ensure-Foreground $handle 2000) }
            Start-Sleep -Milliseconds 60
            $frameAfter = Get-WindowRect $handle
            Respond ([ordered]@{
                ok = $true
                requested = [ordered]@{ x = $x; y = $y; width = $width; height = $height }
                window = (New-WindowInfo $handle)
                frame = [ordered]@{ x = $frameAfter.Left; y = $frameAfter.Top; width = ($frameAfter.Right - $frameAfter.Left); height = ($frameAfter.Bottom - $frameAfter.Top) }
                focused = $focus
            })
        }

        'screenshot' {
            $result = Invoke-Screenshot -Capture $payload
            $result['ok'] = $true
            Respond $result
        }

        'zoom' {
            # A crop at native resolution: small image, sharp text, and no loss
            # from downscaling the whole screen.
            if ($null -eq $payload.roi) { throw 'roi is required: give x, y, width and height.' }
            $capture = [pscustomobject]@{
                window = $payload.window
                screen = $payload.screen
                monitor = $payload.monitor
                roi = $payload.roi
                delayMs = $payload.delayMs
                path = $payload.path
                maxWidth = 0
            }
            if ($null -ne $payload.maxWidth) { $capture.maxWidth = [Math]::Max(0, [int]$payload.maxWidth) }
            $result = Invoke-Screenshot -Capture $capture
            $result['ok'] = $true
            Respond $result
        }

        'focus_window' {
            $windowInfo = Resolve-Window $payload.window
            $focused = Ensure-Foreground ([IntPtr]$windowInfo.hwnd) 4000
            Respond ([ordered]@{ ok = $true; focused = $focused; cloaked = [NativeMethods]::IsCloaked([IntPtr]$windowInfo.hwnd); window = (New-WindowInfo ([IntPtr]$windowInfo.hwnd)) })
        }

        'click' {
            $point = Get-ActionPoint $payload
            if ($null -ne $point.window -and $null -ne $payload.focus -and -not [bool]$payload.focus) { }
            elseif ($null -ne $point.window) {
                if (-not (Ensure-Foreground ([IntPtr]$point.window.hwnd) 4000)) { throw "Could not bring '$($point.window.title)' to the foreground." }
            }
            $button = 'left'
            if ($null -ne $payload.button -and -not [string]::IsNullOrWhiteSpace([string]$payload.button)) { $button = [string]$payload.button }
            $count = 1
            if ($null -ne $payload.double -and [bool]$payload.double) { $count = 2 }
            $smooth = $true
            if ($null -ne $payload.smooth) { $smooth = [bool]$payload.smooth }
            $durationMs = 0
            if ($null -ne $payload.durationMs) { $durationMs = [Math]::Max(0, [int]$payload.durationMs) }
            $curve = 0.18
            if ($null -ne $payload.curve) { $curve = [Math]::Max(0, [Math]::Min(1, [double]$payload.curve)) }
            $jitter = 0.2
            if ($null -ne $payload.jitter) { $jitter = [Math]::Max(0, [Math]::Min(1, [double]$payload.jitter)) }
            $started = Get-Date
            $clicked = [NativeMethods]::ClickAt($point.x, $point.y, $button, $count, $smooth, $durationMs, $curve, $jitter)
            if (-not $clicked) { throw 'The click was interrupted.' }
            $elapsed = [int]((Get-Date) - $started).TotalMilliseconds
            Respond ([ordered]@{ ok = $true; x = $point.x; y = $point.y; button = $button; count = $count; smooth = $smooth; durationMs = $elapsed; via = 'SendInput' })
        }

        'move_relative' {
            if ($null -eq $payload.dx -or $null -eq $payload.dy) { throw 'dx and dy are required.' }
            $dx = [int]$payload.dx
            $dy = [int]$payload.dy
            $durationMs = 0
            if ($null -ne $payload.durationMs) { $durationMs = [Math]::Max(0, [int]$payload.durationMs) }
            $jitter = 0.15
            if ($null -ne $payload.jitter) { $jitter = [Math]::Max(0, [Math]::Min(1, [double]$payload.jitter)) }
            $before = [NativeMethods]::GetCursorPosition()
            $wantExact = $true
            if ($null -ne $payload.exact) { $wantExact = [bool]$payload.exact }
            $moveResult = [NativeMethods]::MoveRelativeExact($dx, $dy, $durationMs, $jitter, $wantExact)
            if ($moveResult[4] -eq 1) { throw 'The move was interrupted.' }
            $cursor = [NativeMethods]::GetCursorPosition()
            $mouseSpeed = [NativeMethods]::GetMouseSpeed()
            Respond ([ordered]@{
                ok = $true
                dx = $dx
                dy = $dy
                cursorBefore = [ordered]@{ x = $before.X; y = $before.Y }
                cursor = [ordered]@{ x = $cursor.X; y = $cursor.Y }
                actualDx = $moveResult[0]
                actualDy = $moveResult[1]
                correctionPasses = $moveResult[2]
                cursorLocked = ($moveResult[3] -eq 1)
                cursorClamped = ($moveResult[5] -eq 1)
                absoluteCorrection = ($moveResult[6] -eq 1)
                pointerAcceleration = [ordered]@{ threshold1 = $mouseSpeed[0]; threshold2 = $mouseSpeed[1]; acceleration = $mouseSpeed[2] }
                via = 'SendInput'
            })
        }

        'drag' {
            if ($null -eq $payload.x1 -or $null -eq $payload.y1 -or $null -eq $payload.x2 -or $null -eq $payload.y2) { throw 'x1, y1, x2, and y2 are required.' }
            $x1 = [int]$payload.x1
            $y1 = [int]$payload.y1
            $x2 = [int]$payload.x2
            $y2 = [int]$payload.y2
            if ($null -ne $payload.window -and -not [string]::IsNullOrWhiteSpace([string]$payload.window)) {
                $windowInfo = Resolve-Window $payload.window
                if (-not (Ensure-Foreground ([IntPtr]$windowInfo.hwnd) 4000)) { throw "Could not bring '$($windowInfo.title)' to the foreground." }
                if ([string]$payload.space -eq 'window') {
                    $x1 += [int]$windowInfo.x; $y1 += [int]$windowInfo.y
                    $x2 += [int]$windowInfo.x; $y2 += [int]$windowInfo.y
                }
            }
            $button = 'left'
            if ($null -ne $payload.button -and -not [string]::IsNullOrWhiteSpace([string]$payload.button)) { $button = [string]$payload.button }
            $durationMs = 600
            if ($null -ne $payload.durationMs) { $durationMs = [Math]::Max(100, [int]$payload.durationMs) }
            $dragged = [NativeMethods]::Drag($x1, $y1, $x2, $y2, $button, $durationMs)
            if (-not $dragged) { throw 'The drag was interrupted.' }
            Respond ([ordered]@{ ok = $true; from = [ordered]@{ x = $x1; y = $y1 }; to = [ordered]@{ x = $x2; y = $y2 }; button = $button; via = 'SendInput' })
        }

        'scroll' {
            if ($null -eq $payload.amount) { throw 'amount is required.' }
            $amount = [int]$payload.amount
            $horizontal = $false
            if ($null -ne $payload.horizontal) { $horizontal = [bool]$payload.horizontal }
            if ($null -ne $payload.x -and $null -ne $payload.y) {
                $point = Get-ActionPoint $payload
                $moved = [NativeMethods]::HumanMove($point.x, $point.y, 0, 0.15, 0.15)
                if (-not $moved) { throw 'The move was interrupted.' }
                Start-Sleep -Milliseconds 80
            }
            [NativeMethods]::Scroll($amount, $horizontal)
            Respond ([ordered]@{ ok = $true; amount = $amount; horizontal = $horizontal; via = 'SendInput' })
        }

        'key' {
            if ($null -eq $payload.key -or [string]::IsNullOrWhiteSpace([string]$payload.key)) { throw 'key is required.' }
            $keyInfo = [NativeMethods]::KeyInfo([string]$payload.key)
            $vk = [uint16]$keyInfo[0]
            $needsShift = ($keyInfo[1] -eq 1)
            $keyAction = 'press'
            if ($null -ne $payload.keyAction -and -not [string]::IsNullOrWhiteSpace([string]$payload.keyAction)) { $keyAction = [string]$payload.keyAction }
            elseif ($null -ne $payload.action -and -not [string]::IsNullOrWhiteSpace([string]$payload.action)) { $keyAction = [string]$payload.action }
            $holdMs = 0
            if ($null -ne $payload.holdMs) { $holdMs = [Math]::Max(0, [int]$payload.holdMs) }
            Send-KeyAction -Vk $vk -KeyAction $keyAction -HoldMs $holdMs -Shift $needsShift
            Respond ([ordered]@{ ok = $true; key = [string]$payload.key; action = $keyAction; holdMs = $holdMs; shift = $needsShift; via = 'SendInput' })
        }

        'type' {
            if ($null -eq $payload.text) { throw 'text is required.' }
            $text = [string]$payload.text
            if ($null -ne $payload.window -and -not [string]::IsNullOrWhiteSpace([string]$payload.window)) {
                $windowInfo = Resolve-Window $payload.window
                if (-not (Ensure-Foreground ([IntPtr]$windowInfo.hwnd) 4000)) { throw "Could not bring '$($windowInfo.title)' to the foreground." }
            }
            $minDelay = 26
            $maxDelay = 72
            if ($null -ne $payload.intervalMs) {
                $minDelay = [Math]::Max(0, [int]$payload.intervalMs)
                $maxDelay = $minDelay
            }
            $typed = [NativeMethods]::TypeTextHuman($text, $minDelay, $maxDelay)
            if (-not $typed) { throw 'The typing was interrupted.' }
            Respond ([ordered]@{ ok = $true; chars = $text.Length; minDelayMs = $minDelay; maxDelayMs = $maxDelay })
        }

        'keys' {
            if ($null -eq $payload.keys -or [string]::IsNullOrWhiteSpace([string]$payload.keys)) { throw 'keys is required.' }
            $keys = [string]$payload.keys
            if ($null -ne $payload.window -and -not [string]::IsNullOrWhiteSpace([string]$payload.window)) {
                $windowInfo = Resolve-Window $payload.window
                if (-not (Ensure-Foreground ([IntPtr]$windowInfo.hwnd) 4000)) { throw "Could not bring '$($windowInfo.title)' to the foreground." }
            }
            $holdMs = 0
            if ($null -ne $payload.holdMs) { $holdMs = [Math]::Max(0, [int]$payload.holdMs) }
            $sent = @()
            foreach ($combo in ($keys -split ',')) {
                if ([string]::IsNullOrWhiteSpace($combo)) { continue }
                [NativeMethods]::SendCombo($combo.Trim(), $holdMs)
                $sent += $combo.Trim()
                Start-Sleep -Milliseconds 120
            }
            Respond ([ordered]@{ ok = $true; combos = $sent; holdMs = $holdMs })
        }

        'ui_tree' {
            $windowInfo = Resolve-Window $payload.window
            $script:uiaCalibration = Get-UiaCalibration $windowInfo
            $root = Get-UiaRoot $windowInfo
            $maxDepth = 8
            if ($null -ne $payload.maxDepth) { $maxDepth = [Math]::Min(30, [Math]::Max(1, [int]$payload.maxDepth)) }
            $maxNodes = 400
            if ($null -ne $payload.maxNodes) { $maxNodes = [Math]::Min(5000, [Math]::Max(1, [int]$payload.maxNodes)) }
            $includeOffscreen = $false
            if ($null -ne $payload.includeOffscreen) { $includeOffscreen = [bool]$payload.includeOffscreen }
            $includePatterns = $false
            if ($null -ne $payload.includePatterns) { $includePatterns = [bool]$payload.includePatterns }
            $script:uiaCount = 0
            $script:uiaTruncated = $false
            $tree = Get-UiaNode -Element $root -Depth 0 -MaxDepth $maxDepth -MaxNodes $maxNodes -IncludeOffscreen $includeOffscreen -IncludePatterns $includePatterns
            $nestedCount = $script:uiaCount

            # Chromium and Electron windows expose their web content through
            # UIA FindAll but not through tree navigation. When the nested walk
            # comes back nearly empty, return the flat element list instead.
            $elements = $null
            $elementCount = 0
            if ($nestedCount -le 12) {
                $flat = New-Object System.Collections.Generic.List[object]
                $all = $null
                try { $all = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition) }
                catch { $all = $null }
                if ($null -ne $all) {
                    foreach ($element in $all) {
                        if ($elementCount -ge $maxNodes) { $script:uiaTruncated = $true; break }
                        $info = New-UiaInfo -Element $element -Index $elementCount
                        if (-not $includeOffscreen -and $info.offscreen -eq $true) { $elementCount++; continue }
                        $flat.Add([ordered]@{
                            index = $info.index
                            controlType = $info.controlType
                            name = $info.name
                            automationId = $info.automationId
                            className = $info.className
                            bounds = $info.bounds
                            enabled = $info.enabled
                            offscreen = $info.offscreen
                        })
                        $elementCount++
                    }
                }
                $elements = $flat.ToArray()
            }

            Respond ([ordered]@{
                ok = $true
                window = $windowInfo
                calibration = $script:uiaCalibration
                nodeCount = $nestedCount
                elementCount = $elementCount
                truncated = $script:uiaTruncated
                flat = ($null -ne $elements)
                tree = $tree
                elements = $elements
            })
        }

        'ui_find' {
            $windowInfo = Resolve-Window $payload.window
            $script:uiaCalibration = Get-UiaCalibration $windowInfo
            $root = Get-UiaRoot $windowInfo
            $criteria = [pscustomobject]@{
                name = $payload.name
                nameMatch = $payload.nameMatch
                automationId = $payload.automationId
                className = $payload.className
                controlType = $payload.controlType
            }
            $maxResults = 20
            if ($null -ne $payload.maxResults) { $maxResults = [Math]::Min(200, [Math]::Max(1, [int]$payload.maxResults)) }
            $matches = @(Find-UiaElements -Root $root -Criteria $criteria -MaxNodes 4000)
            $public = @($matches | Select-Object -First $maxResults | ForEach-Object {
                [ordered]@{
                    index = $_.index
                    controlType = $_.controlType
                    name = $_.name
                    automationId = $_.automationId
                    className = $_.className
                    bounds = $_.bounds
                    enabled = $_.enabled
                    offscreen = $_.offscreen
                }
            })
            Respond ([ordered]@{ ok = $true; window = $windowInfo; calibration = $script:uiaCalibration; count = $matches.Count; returned = $public.Count; truncated = ($matches.Count -gt $public.Count); matches = $public })
        }

        'ui_click' {
            $target = Get-UiaTarget $payload
            $click = Invoke-UiaElement -Element $target.Match.Element -Window $target.Window
            Start-Sleep -Milliseconds 120
            $info = $target.Match
            Respond ([ordered]@{
                ok = $true
                via = $click.via
                point = $(if ($null -ne $click.x) { [ordered]@{ x = $click.x; y = $click.y } } else { $null })
                calibration = $script:uiaCalibration
                window = $target.Window
                element = [ordered]@{
                    index = $info.index
                    controlType = $info.controlType
                    name = $info.name
                    automationId = $info.automationId
                    className = $info.className
                    bounds = $info.bounds
                    enabled = $info.enabled
                    offscreen = $info.offscreen
                }
            })
        }

        'ui_set_value' {
            if ($null -eq $payload.value) { throw 'value is required.' }
            $target = Get-UiaTarget $payload
            $element = $target.Match.Element
            $pattern = $null
            try { $pattern = $element.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern) } catch { }
            if ($null -ne $pattern) {
                if ($pattern.Current.IsReadOnly) { throw 'The element is read-only.' }
                $previous = $pattern.Current.Value
                $pattern.SetValue([string]$payload.value)
                Respond ([ordered]@{ ok = $true; via = 'ValuePattern'; previous = $previous; value = [string]$payload.value; window = $target.Window })
            }

            if (-not (Ensure-Foreground ([IntPtr]$target.Window.hwnd) 4000)) { throw "Could not bring '$($target.Window.title)' to the foreground." }
            $focused = $false
            try { $element.SetFocus(); Start-Sleep -Milliseconds 80; $focused = $element.Current.HasKeyboardFocus } catch { }
            if (-not $focused) {
                $rect = $element.Current.BoundingRectangle
                $bounds = Get-UiaPhysicalBounds -Rect $rect -Calibration $script:uiaCalibration
                if ($null -ne $bounds -and $bounds.width -gt 0 -and $bounds.height -gt 0) {
                    $clicked = [NativeMethods]::ClickAt(
                        [int][Math]::Round($bounds.x + $bounds.width / 2.0),
                        [int][Math]::Round($bounds.y + $bounds.height / 2.0),
                        'left', 1, $true, 0, 0.15, 0.2)
                    if (-not $clicked) { throw 'The click was interrupted.' }
                    Start-Sleep -Milliseconds 100
                }
            }
            [NativeMethods]::SendCombo('CTRL+A', 45)
            Start-Sleep -Milliseconds 60
            $typed = [NativeMethods]::TypeTextHuman([string]$payload.value, 8, 22)
            if (-not $typed) { throw 'The typing was interrupted.' }
            Respond ([ordered]@{ ok = $true; via = 'FocusType'; previous = $null; value = [string]$payload.value; window = $target.Window })
        }

        'ui_focus' {
            $target = Get-UiaTarget $payload
            if (-not (Ensure-Foreground ([IntPtr]$target.Window.hwnd) 4000)) { throw "Could not bring '$($target.Window.title)' to the foreground." }
            $target.Match.Element.SetFocus()
            Respond ([ordered]@{ ok = $true; window = $target.Window; controlType = $target.Match.controlType; name = $target.Match.name })
        }

        'ui_wait' {
            $timeoutMs = 15000
            if ($null -ne $payload.timeoutMs) { $timeoutMs = [Math]::Min(300000, [Math]::Max(100, [int]$payload.timeoutMs)) }
            $pollMs = 100
            if ($null -ne $payload.pollMs) { $pollMs = [Math]::Min(2000, [Math]::Max(20, [int]$payload.pollMs)) }
            $state = 'appear'
            if ($null -ne $payload.state -and -not [string]::IsNullOrWhiteSpace([string]$payload.state)) { $state = [string]$payload.state }
            if ($state -ne 'appear' -and $state -ne 'disappear') { throw 'state must be appear or disappear.' }
            # A window that is not in front reports its controls as off screen, so
            # counting them as present is the useful default. windows_ui_find does
            # the same, and both then agree on what exists.
            $includeOffscreen = $true
            if ($null -ne $payload.includeOffscreen) { $includeOffscreen = [bool]$payload.includeOffscreen }
            $criteria = [pscustomobject]@{
                name = $payload.name
                nameMatch = $payload.nameMatch
                automationId = $payload.automationId
                className = $payload.className
                controlType = $payload.controlType
            }
            $hasCriterion = $false
            foreach ($value in @($criteria.name, $criteria.automationId, $criteria.className, $criteria.controlType)) {
                if ($null -ne $value -and -not [string]::IsNullOrEmpty([string]$value)) { $hasCriterion = $true }
            }
            if (-not $hasCriterion) { throw 'Give at least one of name, automationId, className, or controlType.' }
            $windowInfo = Resolve-Window $payload.window
            $script:uiaCalibration = Get-UiaCalibration $windowInfo
            $started = Get-Date
            $deadline = $started.AddMilliseconds($timeoutMs)
            $lastError = ''
            $lastMatchCount = 0
            $lastOffscreen = 0
            while ($true) {
                $matches = @()
                try {
                    $root = Get-UiaRoot $windowInfo
                    $matches = @(Find-UiaElements -Root $root -Criteria $criteria)
                    $lastMatchCount = $matches.Count
                    if (-not $includeOffscreen) {
                        $matches = @($matches | Where-Object { $_.offscreen -ne $true })
                        $lastOffscreen = $lastMatchCount - $matches.Count
                    }
                    $lastError = ''
                } catch {
                    $lastError = $_.Exception.Message
                    # The app may have restarted under the same title; find it again.
                    try { $windowInfo = Resolve-Window $payload.window } catch { }
                }
                $found = $matches.Count -gt 0
                if ($found -eq ($state -eq 'appear')) {
                    $public = @($matches | Select-Object -First 20 | ForEach-Object {
                        [ordered]@{
                            index = $_.index
                            controlType = $_.controlType
                            name = $_.name
                            automationId = $_.automationId
                            className = $_.className
                            bounds = $_.bounds
                            enabled = $_.enabled
                            offscreen = $_.offscreen
                        }
                    })
                    Respond ([ordered]@{
                        ok = $true
                        state = $state
                        found = $found
                        waitedMs = [int]((Get-Date) - $started).TotalMilliseconds
                        count = $matches.Count
                        returned = $public.Count
                        matches = $public
                        window = $windowInfo
                        pollMs = $pollMs
                    })
                }
                if ((Get-Date) -ge $deadline) { break }
                Start-Sleep -Milliseconds $pollMs
            }
            $hint = ''
            if (-not [string]::IsNullOrWhiteSpace($lastError)) { $hint = " Last UI Automation error: $lastError" }
            throw "The element did not reach state $state within ${timeoutMs}ms while watching '$($windowInfo.title)' (hwnd $($windowInfo.hwnd)); last scan found $lastMatchCount matching elements, $lastOffscreen of them off screen.$hint"
        }

        'ui_text' {
            $windowInfo = Resolve-Window $payload.window
            $script:uiaCalibration = Get-UiaCalibration $windowInfo
            $root = Get-UiaRoot $windowInfo
            $maxChars = 4000
            if ($null -ne $payload.maxChars) { $maxChars = [Math]::Min(50000, [Math]::Max(100, [int]$payload.maxChars)) }
            $maxNodes = 4000
            if ($null -ne $payload.maxNodes) { $maxNodes = [Math]::Min(20000, [Math]::Max(100, [int]$payload.maxNodes)) }
            $includeOffscreen = $false
            if ($null -ne $payload.includeOffscreen) { $includeOffscreen = [bool]$payload.includeOffscreen }
            # Buttons and menus repeat their label; the reading tools want prose,
            # values and list rows only.
            $wanted = @('Text', 'Document', 'Edit', 'ListItem', 'TreeItem', 'Hyperlink', 'HeaderItem', 'DataItem', 'TabItem', 'TitleBar')
            $all = $null
            try { $all = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition) }
            catch { throw "UI Automation could not read this window: $($_.Exception.Message)" }
            $seen = New-Object 'System.Collections.Generic.HashSet[string]'
            $parts = New-Object 'System.Collections.Generic.List[string]'
            $nodes = 0
            $chars = 0
            $truncated = $false
            foreach ($element in $all) {
                if ($nodes -ge $maxNodes) { $truncated = $true; break }
                $nodes += 1
                $info = New-UiaInfo -Element $element -Index ($nodes - 1)
                if (-not $includeOffscreen -and $info.offscreen -eq $true) { continue }
                # Notepad and other native editors report their text as a Pane
                # whose class name is the edit control, so the class counts too.
                $isTextControl = ($wanted -contains $info.controlType) -or ($info.className -match '^(Edit|RichEdit|RichEditD2DPT|Scintilla|MEMO|TEXTAREA)')
                if (-not $isTextControl) { continue }
                $text = [string]$info.name
                if ([string]::IsNullOrWhiteSpace($text)) {
                    try {
                        $pattern = $element.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
                        $text = [string]$pattern.Current.Value
                    } catch { $text = '' }
                }
                $text = ($text -replace '\s+', ' ').Trim()
                if ([string]::IsNullOrWhiteSpace($text)) { continue }
                if (-not $seen.Add($text)) { continue }
                if (($chars + $text.Length) -gt $maxChars) {
                    $text = $text.Substring(0, [Math]::Max(0, $maxChars - $chars))
                    $truncated = $true
                }
                $chars += $text.Length
                $parts.Add($text)
                if ($truncated) { break }
            }
            $body = ($parts -join "`n")
            Respond ([ordered]@{
                ok = $true
                window = $windowInfo
                count = $parts.Count
                chars = $body.Length
                truncated = $truncated
                text = $body
            })
        }

        'wait_for_window' {
            $timeoutMs = 30000
            if ($null -ne $payload.timeoutMs) { $timeoutMs = [Math]::Min(300000, [Math]::Max(100, [int]$payload.timeoutMs)) }
            $title = ''
            if ($null -ne $payload.title) { $title = [string]$payload.title }
            $titleMatch = 'contains'
            if ($null -ne $payload.titleMatch -and -not [string]::IsNullOrWhiteSpace([string]$payload.titleMatch)) { $titleMatch = [string]$payload.titleMatch }
            $processName = ''
            if ($null -ne $payload.process) { $processName = ([string]$payload.process).Trim() -replace '\.exe$', '' }
            if ([string]::IsNullOrWhiteSpace($title) -and [string]::IsNullOrWhiteSpace($processName)) { throw 'title or process is required.' }
            if ($titleMatch -eq 'regex' -and -not [string]::IsNullOrWhiteSpace($title)) {
                try { [void][regex]::new($title) } catch { throw "Invalid title regex: $($_.Exception.Message)" }
            }
            $started = Get-Date
            $deadline = $started.AddMilliseconds($timeoutMs)
            while ((Get-Date) -lt $deadline) {
                $windows = @(Get-TopWindows)
                if (-not [string]::IsNullOrWhiteSpace($processName)) { $windows = @($windows | Where-Object { $_.process -ieq $processName }) }
                if (-not [string]::IsNullOrWhiteSpace($title)) {
                    $windows = @($windows | Where-Object {
                        if ($titleMatch -eq 'exact') { $_.title -ieq $title }
                        elseif ($titleMatch -eq 'regex') { [regex]::IsMatch($_.title, $title, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase) }
                        else { $_.title.IndexOf($title, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 }
                    })
                }
                if ($windows.Count -gt 0) {
                    Respond ([ordered]@{ ok = $true; waitedMs = [int]((Get-Date) - $started).TotalMilliseconds; window = (Select-BestWindow $windows) })
                }
                Start-Sleep -Milliseconds 200
            }
            throw "No window matched within ${timeoutMs}ms."
        }

        'launch' {
            if ($null -eq $payload.path -or [string]::IsNullOrWhiteSpace([string]$payload.path)) { throw 'path is required.' }
            $argList = @()
            if ($null -ne $payload.args) { $argList = @($payload.args | ForEach-Object { [string]$_ }) }
            $argString = ConvertTo-ArgString $argList
            $startParams = @{ FilePath = [string]$payload.path; PassThru = $true }
            if (-not [string]::IsNullOrEmpty($argString)) { $startParams['ArgumentList'] = $argString }
            if ($null -ne $payload.cwd -and -not [string]::IsNullOrWhiteSpace([string]$payload.cwd)) { $startParams['WorkingDirectory'] = [string]$payload.cwd }
            $process = Start-Process @startParams
            $timeoutMs = 20000
            if ($null -ne $payload.timeoutMs) { $timeoutMs = [Math]::Min(300000, [Math]::Max(100, [int]$payload.timeoutMs)) }
            $wait = $true
            if ($null -ne $payload.waitForWindow -and -not [bool]$payload.waitForWindow) { $wait = $false }
            $windowInfo = $null
            if ($wait) {
                $deadline = (Get-Date).AddMilliseconds($timeoutMs)
                while ((Get-Date) -lt $deadline) {
                    Start-Sleep -Milliseconds 250
                    try { $process.Refresh() } catch { }
                    if ($process.HasExited) { break }
                    if ($process.MainWindowHandle -ne [IntPtr]::Zero) { $windowInfo = New-WindowInfo $process.MainWindowHandle; break }
                }
                if ($null -ne $windowInfo) {
                    # Single-instance apps (Notepad on Windows 11, Telegram, ...)
                    # start a short-lived process that hands its window to an
                    # existing instance and then exits. Never return that dead
                    # window: verify it is still alive and owned by this pid.
                    $ownerPid = [uint32]0
                    [void][NativeMethods]::GetWindowThreadProcessId([IntPtr]$windowInfo.hwnd, [ref]$ownerPid)
                    if (-not [NativeMethods]::IsWindow([IntPtr]$windowInfo.hwnd) -or [int]$ownerPid -ne [int]$process.Id) {
                        $windowInfo = $null
                    }
                }
            }
            $exited = $false
            try { $exited = $process.HasExited } catch { }
            Respond ([ordered]@{ ok = $true; pid = $process.Id; exited = $exited; window = $windowInfo })
        }

        'close_window' {
            $windowInfo = Resolve-Window $payload.window
            $handle = [IntPtr]$windowInfo.hwnd
            [void][NativeMethods]::PostMessage($handle, [NativeMethods]::WM_CLOSE, [IntPtr]::Zero, [IntPtr]::Zero)
            Start-Sleep -Milliseconds 400
            Respond ([ordered]@{ ok = $true; closed = (-not [NativeMethods]::IsWindow($handle)); window = $windowInfo })
        }

        'run_action_batch' {
            if ($null -eq $payload.steps) { throw 'steps must be a non-empty list of actions.' }
            $steps = @($payload.steps)
            if ($steps.Count -eq 0) { throw 'steps must be a non-empty list of actions.' }
            $maxSteps = 200
            if ($null -ne $payload.maxSteps) { $maxSteps = [Math]::Min(500, [Math]::Max(1, [int]$payload.maxSteps)) }
            if ($steps.Count -gt $maxSteps) { throw "The batch has $($steps.Count) steps; the limit is $maxSteps." }
            $stepGapMs = 30
            if ($null -ne $payload.stepGapMs) { $stepGapMs = [Math]::Min(2000, [Math]::Max(0, [int]$payload.stepGapMs)) }
            $yieldMs = 150
            if ($null -ne $payload.yieldMs) { $yieldMs = [Math]::Min(10000, [Math]::Max(0, [int]$payload.yieldMs)) }
            $maxWidth = 1920
            if ($null -ne $payload.maxWidth) { $maxWidth = [int]$payload.maxWidth }
            $withScreenshot = $true
            if ($null -ne $payload.screenshot) { $withScreenshot = [bool]$payload.screenshot }
            $guard = $true
            if ($null -ne $payload.guard) { $guard = [bool]$payload.guard }

            $batch = Invoke-BatchRunner -Steps $steps -StepGapMs $stepGapMs -YieldMs $yieldMs -MaxWidth $maxWidth -WithScreenshot:$withScreenshot -Guard $guard
            $batch['ok'] = $true
            Respond $batch
        }

        'activity' {
            $snapshot = Get-ActivitySnapshot
            $snapshot['ok'] = $true
            Respond $snapshot
        }

        'wait_for_idle' {
            $threshold = 5000
            if ($null -ne $payload.idleMs) { $threshold = [Math]::Min(86400000, [Math]::Max(0, [int]$payload.idleMs)) }
            $timeoutMs = 60000
            if ($null -ne $payload.timeoutMs) { $timeoutMs = [Math]::Min(86400000, [Math]::Max(100, [int]$payload.timeoutMs)) }
            $pollMs = 100
            if ($null -ne $payload.pollMs) { $pollMs = [Math]::Min(1000, [Math]::Max(25, [int]$payload.pollMs)) }
            $started = Get-Date
            $deadline = $started.AddMilliseconds($timeoutMs)
            $last = $null
            while ($true) {
                $last = Get-ActivitySnapshot
                if ($last.idleMs -ge $threshold) {
                    Respond ([ordered]@{
                        ok = $true
                        matched = $true
                        waitedMs = [int]((Get-Date) - $started).TotalMilliseconds
                        idleMs = $last.idleMs
                        thresholdMs = $threshold
                        foreground = $last.foreground
                        timestamp = $last.timestamp
                    })
                }
                $remaining = [int](($deadline - (Get-Date)).TotalMilliseconds)
                if ($remaining -le 0) { break }
                Start-Sleep -Milliseconds ([Math]::Max(1, [Math]::Min($pollMs, $remaining)))
            }
            $idleNow = 0
            if ($null -ne $last) { $idleNow = $last.idleMs }
            Respond ([ordered]@{
                ok = $false
                stage = 'timeout'
                matched = $false
                waitedMs = [int]((Get-Date) - $started).TotalMilliseconds
                idleMs = $idleNow
                thresholdMs = $threshold
                error = "The user stayed active: idle never reached $threshold ms within $timeoutMs ms."
                foreground = $(if ($null -ne $last) { $last.foreground } else { $null })
            })
        }

        'launch_and_inspect' {
            if ($null -eq $payload.path -or [string]::IsNullOrWhiteSpace([string]$payload.path)) { throw 'path is required.' }
            $targetPath = [string]$payload.path
            $argumentList = @()
            if ($null -ne $payload.args) { $argumentList = @($payload.args | ForEach-Object { [string]$_ }) }
            $argumentString = ConvertTo-ArgString $argumentList
            $workdir = $null
            if ($null -ne $payload.cwd -and -not [string]::IsNullOrWhiteSpace([string]$payload.cwd)) { $workdir = [string]$payload.cwd }
            $timeoutMs = 30000
            if ($null -ne $payload.timeoutMs) { $timeoutMs = [Math]::Min(300000, [Math]::Max(500, [int]$payload.timeoutMs)) }
            $settleMs = 700
            if ($null -ne $payload.settleMs) { $settleMs = [Math]::Min(15000, [Math]::Max(0, [int]$payload.settleMs)) }
            $maxWidth = 1920
            if ($null -ne $payload.maxWidth) { $maxWidth = [int]$payload.maxWidth }
            $maxElements = 150
            if ($null -ne $payload.maxElements) { $maxElements = [Math]::Min(2000, [Math]::Max(0, [int]$payload.maxElements)) }
            $closeAfter = $false
            if ($null -ne $payload.closeAfter) { $closeAfter = [bool]$payload.closeAfter }
            $withScreenshot = $true
            if ($null -ne $payload.screenshot) { $withScreenshot = [bool]$payload.screenshot }

            $looksLikePath = ($targetPath -match '[\\/]') -or ($targetPath -match '^[A-Za-z]:')
            if ($looksLikePath -and -not (Test-Path -LiteralPath $targetPath)) {
                Respond ([ordered]@{
                    ok = $false
                    stage = 'validation'
                    launched = $false
                    path = $targetPath
                    error = "The path does not exist: $targetPath"
                })
            }

            $beforeHandles = @{}
            try { foreach ($existingWindow in @(Get-TopWindows)) { $beforeHandles[[int64]$existingWindow.hwnd] = $true } } catch { }

            $startParams = @{ FilePath = $targetPath; PassThru = $true }
            if (-not [string]::IsNullOrEmpty($argumentString)) { $startParams['ArgumentList'] = $argumentString }
            if ($null -ne $workdir) { $startParams['WorkingDirectory'] = $workdir }

            $process = $null
            try {
                $process = Start-Process @startParams
            } catch {
                $message = $_.Exception.Message
                $stage = 'launch'
                if ($message -match 'elevation|Admin|0x800704C7|canceled|cancelled|verb') { $stage = 'elevation' }
                Respond ([ordered]@{
                    ok = $false
                    stage = $stage
                    launched = $false
                    path = $targetPath
                    args = $argumentString
                    error = $message
                })
            }

            # Splash screens and slow starts: poll for a visible window of this
            # process, and keep the largest one once it uncloaks and grows up.
            $expectedName = [System.IO.Path]::GetFileNameWithoutExtension($targetPath)
            $target = $null
            $exitCode = $null
            $deadline = (Get-Date).AddMilliseconds($timeoutMs)
            while ((Get-Date) -lt $deadline) {
                Start-Sleep -Milliseconds 200
                try { $process.Refresh() } catch { }
                try { $candidates = @(Get-TopWindows | Where-Object { $_.pid -eq $process.Id }) } catch { $candidates = @() }
                $usable = @($candidates | Where-Object {
                    -not $_.cloaked -and -not $_.minimized -and $_.width -ge 80 -and $_.height -ge 80
                })
                if ($usable.Count -gt 0) {
                    $target = Select-BestWindow $usable
                    break
                }
                if ($process.HasExited) {
                    try { $exitCode = $process.ExitCode } catch { $exitCode = $null }
                    # A launcher can exit while the real window belongs to another
                    # process: single-instance apps hand it to a running copy, and
                    # packaged apps (Calculator, Photos, Settings) hand it to
                    # ApplicationFrameHost. Keep looking briefly, by process name
                    # first and then at any window that did not exist before.
                    $graceDeadline = (Get-Date).AddMilliseconds(4000)
                    while ((Get-Date) -lt $graceDeadline) {
                        $existing = @(Get-TopWindows | Where-Object {
                            $_.process -ieq $expectedName -and -not $_.cloaked -and -not $_.minimized -and $_.width -ge 80 -and $_.height -ge 80
                        })
                        if ($existing.Count -eq 0) {
                            $existing = @(Get-TopWindows | Where-Object {
                                -not $beforeHandles.ContainsKey([int64]$_.hwnd) -and -not $_.cloaked -and -not $_.minimized -and $_.width -ge 80 -and $_.height -ge 80
                            })
                        }
                        if ($existing.Count -gt 0) { $target = Select-BestWindow $existing; break }
                        Start-Sleep -Milliseconds 250
                    }
                    break
                }
            }

            if ($null -eq $target) {
                $stage = 'window'
                $detail = "No usable window appeared within $timeoutMs ms."
                if ($null -ne $exitCode) {
                    $stage = 'exited'
                    $detail = "The process exited with code $exitCode before it showed a window."
                }
                Respond ([ordered]@{
                    ok = $false
                    stage = $stage
                    launched = $true
                    pid = $process.Id
                    exited = ($null -ne $exitCode)
                    exitCode = $exitCode
                    timeoutMs = $timeoutMs
                    path = $targetPath
                    error = $detail
                })
            }

            $focused = Ensure-Foreground ([IntPtr]$target.hwnd) 4000
            Start-Sleep -Milliseconds $settleMs
            if (-not [NativeMethods]::IsWindow([IntPtr]$target.hwnd)) {
                Respond ([ordered]@{
                    ok = $false
                    stage = 'window'
                    launched = $true
                    pid = $process.Id
                    error = 'The window closed before it could be inspected.'
                })
            }
            $target = New-WindowInfo ([IntPtr]$target.hwnd)

            $uiaElements = @()
            $uiaTruncated = $false
            $calibration = $null
            try {
                $script:uiaCalibration = Get-UiaCalibration $target
                $calibration = $script:uiaCalibration
                $root = Get-UiaRoot $target
                $all = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
                $elementIndex = 0
                foreach ($element in $all) {
                    if ($elementIndex -ge $maxElements) { $uiaTruncated = $true; break }
                    $info = New-UiaInfo -Element $element -Index $elementIndex
                    $elementIndex++
                    if ($info.offscreen -eq $true) { continue }
                    $uiaElements += [ordered]@{
                        index = $info.index
                        controlType = $info.controlType
                        name = $info.name
                        automationId = $info.automationId
                        className = $info.className
                        bounds = $info.bounds
                        enabled = $info.enabled
                    }
                }
            } catch { }

            $shot = $null
            if ($withScreenshot) {
                try {
                    $capture = [pscustomobject]@{
                        window = 'hwnd:' + ([IntPtr]$target.hwnd).ToInt64()
                        path = (Get-DefaultScreenshotPath)
                        maxWidth = $maxWidth
                        delayMs = 0
                    }
                    $shot = Invoke-Screenshot -Capture $capture
                } catch {
                    $shot = [ordered]@{ error = $_.Exception.Message }
                }
            }

            $batch = $null
            if ($null -ne $payload.steps -and @($payload.steps).Count -gt 0) {
                $steps = @($payload.steps)
                $stepGapMs = 30
                if ($null -ne $payload.stepGapMs) { $stepGapMs = [Math]::Min(2000, [Math]::Max(0, [int]$payload.stepGapMs)) }
                $yieldMs = 250
                if ($null -ne $payload.yieldMs) { $yieldMs = [Math]::Min(10000, [Math]::Max(0, [int]$payload.yieldMs)) }
                $guard = $true
                if ($null -ne $payload.guard) { $guard = [bool]$payload.guard }
                $batch = Invoke-BatchRunner -Steps $steps -StepGapMs $stepGapMs -YieldMs $yieldMs -MaxWidth $maxWidth -WithScreenshot:$withScreenshot -Guard $guard -DefaultWindow $target
                if ($null -ne $batch.screenshot) { $shot = $batch.screenshot }
            }

            $closed = $false
            if ($closeAfter) {
                [void][NativeMethods]::PostMessage([IntPtr]$target.hwnd, [NativeMethods]::WM_CLOSE, [IntPtr]::Zero, [IntPtr]::Zero)
                Start-Sleep -Milliseconds 500
                $closed = -not [NativeMethods]::IsWindow([IntPtr]$target.hwnd)
            }

            Respond ([ordered]@{
                ok = $true
                stage = 'ready'
                launched = $true
                pid = $process.Id
                path = $targetPath
                args = $argumentString
                focused = $focused
                settleMs = $settleMs
                window = $target
                calibration = $calibration
                elementCount = $uiaElements.Count
                elementsTruncated = $uiaTruncated
                elements = $uiaElements
                screenshot = $shot
                batch = $batch
                closed = $closed
            })
        }

        default { throw "Unknown action '$Action'." }
        }
    } catch [WorkerDone] {
        throw
    } catch {
        Fail $_.Exception.Message
    }
}

if ($script:workerMode) {
    # Warm worker: one process for many calls, one JSON line per request.
    [Console]::Out.Write("`n@@WD@@{`"ok`":true,`"ready`":true}`n")
    [Console]::Out.Flush()
    while ($true) {
        $line = [Console]::In.ReadLine()
        if ($null -eq $line) { break }
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try {
            $request = $line | ConvertFrom-Json
            if ($null -eq $request.action -or [string]::IsNullOrWhiteSpace([string]$request.action)) {
                [Console]::Out.Write("`n@@WD@@{`"ok`":false,`"error`":`"action is required.`"}`n")
                [Console]::Out.Flush()
                continue
            }
            Invoke-Request -Action ([string]$request.action) -payload $request.payload
        } catch [WorkerDone] {
            continue
        } catch {
            $errorJson = [ordered]@{ ok = $false; error = $_.Exception.Message } | ConvertTo-Json -Compress
            [Console]::Out.Write("`n@@WD@@$errorJson`n")
            [Console]::Out.Flush()
        }
    }
    exit 0
}

$rawPayload = [Console]::In.ReadToEnd()
if ([string]::IsNullOrWhiteSpace($rawPayload)) { $payload = [pscustomobject]@{} }
else { $payload = $rawPayload | ConvertFrom-Json }
try { Invoke-Request -Action $Action -payload $payload } catch [WorkerDone] { }
