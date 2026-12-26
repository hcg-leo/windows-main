function Import-Displays {
    if ('Native.Display' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

namespace Native {
    public class Screen { public string Device, Id; public bool Primary; public int X, Y, Width, Height, Hz, Rotation, Scale; }

    public static class Display {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct Device {
            public int Size;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Name;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Text;
            public int State;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Id;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Key;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct Mode {
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Name;
            public ushort Spec, Driver, Size, Extra;
            public int Fields, X, Y, Rotation, Output;
            public short Color, Duplex, Resolution, TrueType, Collate;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Form;
            public ushort Pixels;
            public int Bits, Width, Height, Flags, Hz, A, B, C, D, E, F, G, H;
        }

        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplayDevicesW(string name, int index, ref Device device, int flags);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplaySettingsW(string name, int index, ref Mode mode);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int ChangeDisplaySettingsExW(string name, ref Mode mode, IntPtr window, int flags, IntPtr extra);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int ChangeDisplaySettingsExW(string name, IntPtr mode, IntPtr window, int flags, IntPtr extra);
        [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(int flags, out int paths, out int modes);
        [DllImport("user32.dll")] static extern int QueryDisplayConfig(int flags, ref int paths, byte[] path, ref int modes, byte[] mode, IntPtr topology);
        [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(byte[] packet);
        [DllImport("user32.dll")] static extern int DisplayConfigSetDeviceInfo(byte[] packet);

        static readonly int[] steps = { 100, 125, 150, 175, 200, 225, 250, 300, 350, 400, 450, 500 };

        static Mode Current(string device) {
            Mode mode = new Mode();
            mode.Size = (ushort)Marshal.SizeOf(typeof(Mode));
            if (!EnumDisplaySettingsW(device, -1, ref mode)) throw new Exception("cannot read " + device);
            return mode;
        }

        public static Screen[] List() {
            List<Screen> found = new List<Screen>();
            Device card = new Device(), monitor = new Device();
            card.Size = monitor.Size = Marshal.SizeOf(typeof(Device));
            for (int i = 0; EnumDisplayDevicesW(null, i, ref card, 0); i++) {
                if ((card.State & 1) == 0 || !EnumDisplayDevicesW(card.Name, 0, ref monitor, 1)) continue;
                string[] parts = monitor.Id.Split('#');
                Mode mode = Current(card.Name);
                found.Add(new Screen {
                    Device = card.Name, Id = parts.Length > 1 ? parts[1] : monitor.Id, Primary = (card.State & 4) != 0, X = mode.X, Y = mode.Y,
                    Width = mode.Width, Height = mode.Height, Hz = mode.Hz, Rotation = mode.Rotation * 90, Scale = Scale(card.Name, 0)
                });
            }
            return found.ToArray();
        }

        public static int Place(string device, int x, int y, int width, int height, int hz, int rotation, bool primary, bool test) {
            Mode mode = Current(device);
            mode.X = x; mode.Y = y; mode.Width = width; mode.Height = height; mode.Hz = hz; mode.Rotation = rotation / 90;
            mode.Fields = 0x20 | 0x80 | 0x80000 | 0x100000 | 0x400000;
            return ChangeDisplaySettingsExW(device, ref mode, IntPtr.Zero, test ? 2 : 1 | 0x10000000 | (primary ? 0x10 : 0), IntPtr.Zero);
        }

        public static int Apply() { return ChangeDisplaySettingsExW(null, IntPtr.Zero, IntPtr.Zero, 0, IntPtr.Zero); }

        static byte[] Packet(int type, int size, byte[] path, int at) {
            byte[] packet = new byte[size];
            BitConverter.GetBytes(type).CopyTo(packet, 0);
            BitConverter.GetBytes(size).CopyTo(packet, 4);
            Array.Copy(path, at, packet, 8, 12);
            return packet;
        }

        public static int Scale(string device, int want) {
            int paths, modes;
            GetDisplayConfigBufferSizes(2, out paths, out modes);
            byte[] path = new byte[72 * paths], mode = new byte[64 * modes];
            if (QueryDisplayConfig(2, ref paths, path, ref modes, mode, IntPtr.Zero) != 0) throw new Exception("cannot read the scale of " + device);
            for (int i = 0; i < paths; i++) {
                byte[] name = Packet(1, 84, path, 72 * i), dpi = Packet(-3, 32, path, 72 * i);
                if (DisplayConfigGetDeviceInfo(name) != 0 || Encoding.Unicode.GetString(name, 20, 64).Split('\0')[0] != device) continue;
                if (DisplayConfigGetDeviceInfo(dpi) != 0) break;
                int low = BitConverter.ToInt32(dpi, 20), now = steps[BitConverter.ToInt32(dpi, 24) - low], index = Array.IndexOf(steps, want);
                if (want == 0 || want == now) return now;
                if (index < 0 || index + low > BitConverter.ToInt32(dpi, 28)) throw new Exception(device + " cannot do " + want + "%");
                byte[] set = Packet(-4, 24, path, 72 * i);
                BitConverter.GetBytes(index + low).CopyTo(set, 20);
                if (DisplayConfigSetDeviceInfo(set) != 0) throw new Exception("windows refused " + want + "% on " + device);
                return want;
            }
            throw new Exception("cannot read the scale of " + device);
        }
    }
}
'@
}

function Select-Layout($layouts, $live) {
    $ids = "$($live.Id | Sort-Object)"
    $layouts | Where-Object { "$($_.screens.id | Sort-Object)" -eq $ids } | Select-Object -First 1
}

function Set-Displays($file = (Join-Path $config 'displays.json')) {
    Import-Displays
    $live = [Native.Display]::List()
    $layout = Select-Layout (Read-Json $file) $live
    if (-not $layout) { return 'no layout saved for these screens' }
    $moves = @(); $scales = @()
    foreach ($want in $layout.screens) {
        $now = $live | Where-Object { $_.Id -eq $want.id } | Select-Object -First 1
        if ('X', 'Y', 'Width', 'Height', 'Hz', 'Rotation', 'Primary' | Where-Object { $now.$_ -ne $want.$_ }) { $moves += @{ now = $now; want = $want } }
        if ($now.Scale -ne $want.scale) { $scales += @{ now = $now; want = $want } }
    }
    foreach ($test in $true, $false) {
        foreach ($move in $moves) {
            $want = $move.want
            $code = [Native.Display]::Place($move.now.Device, $want.x, $want.y, $want.width, $want.height, $want.hz, $want.rotation, $want.primary, $test)
            if ($code) { throw "$($want.name) cannot do $($want.width)x$($want.height) at $($want.hz)hz, windows said $code" }
        }
    }
    if ($moves -and ($code = [Native.Display]::Apply())) { throw "windows refused the layout with $code" }
    foreach ($scale in $scales) { [void][Native.Display]::Scale($scale.now.Device, $scale.want.scale) }
    if ($moves -or $scales) { $layout.name } else { 'up to date' }
}

function Save-Displays($file = (Join-Path $config 'displays.json')) {
    Import-Displays
    $names = @{}
    foreach ($monitor in Get-CimInstance WmiMonitorID -Namespace root\wmi -ErrorAction SilentlyContinue) {
        $names[$monitor.InstanceName.Split('\')[1]] = -join ($monitor.UserFriendlyName | Where-Object { $_ } | ForEach-Object { [char]$_ })
    }
    $live = [Native.Display]::List()
    $screens = @(foreach ($now in $live | Sort-Object { -not $_.Primary }, X, Y) {
        $name = if ($names[$now.Id]) { $names[$now.Id] } else { 'laptop' }
        $now | Select-Object @{ n = 'name'; e = { $name } }, Id, Primary, X, Y, Width, Height, Hz, Rotation, Scale
    })
    $layouts = @(if (Test-Path $file) { Read-Json $file })
    $layout = Select-Layout $layouts $live
    if ($layout) { $layout.screens = $screens }
    else { $layouts += $layout = [pscustomobject]@{ name = $screens.name -join ' and '; screens = $screens } }
    $blocks = foreach ($item in $layouts) {
        $lines = foreach ($now in $item.screens) {
            '    { "name": "' + $now.name + '", "id": "' + $now.id + '", "primary": ' + "$($now.primary)".ToLower() +
            ", `"x`": $($now.x), `"y`": $($now.y), `"width`": $($now.width), `"height`": $($now.height), `"hz`": $($now.hz), `"rotation`": $($now.rotation), `"scale`": $($now.scale) }"
        }
        "  { `"name`": `"$($item.name)`", `"screens`": [`n" + ($lines -join ",`n") + "`n  ] }"
    }
    $text = "[`n" + ($blocks -join ",`n") + "`n]`n"
    if ((Test-Path $file) -and [IO.File]::ReadAllText($file).Replace("`r", '') -eq $text) { return 'no changes' }
    [IO.File]::WriteAllText($file, $text)
    $layout.name
}
