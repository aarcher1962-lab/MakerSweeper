#Requires -Version 5.1
<#
  Maker File Sweeper  -  version 2
  ---------------------------------
  Finds maker files scattered around this PC, suggests where each one belongs
  in C:\Maker, flags duplicates and LightBurn "Recent Files", and moves them
  when you click MOVE NOW.
  Safety: never overwrites, checks each file arrived intact, logs every move,
  "Undo last batch" puts everything back, and LightBurn's Recent Files list is
  updated to the new locations (a backup of LightBurn's settings is kept).
#>

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName Microsoft.VisualBasic
[System.Windows.Forms.Application]::EnableVisualStyles()

# ------------------------------------------------------------------ settings
$MakerRoot    = 'C:\Maker'
$ProjectsDir  = Join-Path $MakerRoot '01_Projects'
$LibraryDir   = Join-Path $MakerRoot '02_Library'
$AppDir       = $PSScriptRoot
$SettingsFile = Join-Path $AppDir 'sweeper-settings.json'
$LibraryLabel = '[ 02_Library ]'
$LogFile      = Join-Path $AppDir 'move-log.csv'
$BatchFile    = Join-Path $AppDir 'last-batch.json'
$StdSubs      = @('Design','Laser','Print','CNC','Photos')
$LBPrefs      = Join-Path $env:LOCALAPPDATA 'LightBurn\prefs.ini'
$IgnoreFile   = Join-Path $AppDir 'never-show.json'

# ------------------------------------------------------------------ "Never show again" list (kept between runs)
function Load-Ignore {
    $o = @{
        Files   = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        Folders = New-Object System.Collections.ArrayList
    }
    if (Test-Path -LiteralPath $IgnoreFile) {
        try {
            $j = Get-Content -LiteralPath $IgnoreFile -Raw | ConvertFrom-Json
            foreach ($f in @($j.Files))   { if ($f) { [void]$o.Files.Add([string]$f) } }
            foreach ($d in @($j.Folders)) { if ($d) { [void]$o.Folders.Add(([string]$d).TrimEnd('\')) } }
        } catch { }
    }
    return $o
}
function Save-Ignore {
    try {
        @{ Files = @($script:Ignore.Files); Folders = @($script:Ignore.Folders) } |
            ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $IgnoreFile -Encoding UTF8
    } catch { }
}
function Test-Ignored([string]$path) {
    if ($script:Ignore.Files.Contains($path)) { return $true }
    foreach ($d in $script:Ignore.Folders) {
        if ($path.StartsWith($d + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}
$script:Ignore = Load-Ignore

# ------------------------------------------------------------------ file-type catalog (Settings tab)
# Each line: extension | description | panel | project subfolder | 1 = on by default
$CatalogText = @'
.jpg|JPEG photo|Image|Photos|1
.jpeg|JPEG photo|Image|Photos|1
.jfif|JPEG (web download)|Image|Photos|1
.png|PNG image|Image|Photos|1
.gif|GIF image|Image|Photos|1
.bmp|Bitmap image|Image|Photos|1
.tif|TIFF image|Image|Photos|1
.tiff|TIFF image|Image|Photos|1
.webp|WebP image|Image|Photos|1
.heic|HEIC phone photo|Image|Photos|1
.heif|HEIF phone photo|Image|Photos|1
.avif|AVIF image|Image|Photos|0
.jxl|JPEG XL image|Image|Photos|0
.ico|Icon|Image|Photos|0
.tga|Targa image|Image|Photos|0
.psd|Photoshop image|Image|Photos|0
.dng|Camera RAW (DNG)|Image|Photos|0
.cr2|Canon RAW|Image|Photos|0
.cr3|Canon RAW|Image|Photos|0
.nef|Nikon RAW|Image|Photos|0
.arw|Sony RAW|Image|Photos|0
.orf|Olympus RAW|Image|Photos|0
.rw2|Panasonic RAW|Image|Photos|0
.raf|Fujifilm RAW|Image|Photos|0
.wav|WAV audio|Audio|Audio|0
.mp3|MP3 audio|Audio|Audio|0
.m4a|M4A / AAC audio|Audio|Audio|0
.aac|AAC audio|Audio|Audio|0
.flac|FLAC audio|Audio|Audio|0
.ogg|Ogg Vorbis audio|Audio|Audio|0
.opus|Opus audio|Audio|Audio|0
.wma|Windows Media audio|Audio|Audio|0
.aif|AIFF audio|Audio|Audio|0
.aiff|AIFF audio|Audio|Audio|0
.mid|MIDI music|Audio|Audio|0
.midi|MIDI music|Audio|Audio|0
.amr|Phone voice recording|Audio|Audio|0
.aup3|Audacity project|Audio|Audio|0
.pdf|PDF document|Document|Docs|0
.doc|Word document (old)|Document|Docs|0
.docx|Word document|Document|Docs|0
.odt|OpenDocument text|Document|Docs|0
.rtf|Rich text|Document|Docs|0
.txt|Plain text|Document|Docs|0
.md|Markdown text|Document|Docs|0
.xls|Excel sheet (old)|Document|Docs|0
.xlsx|Excel sheet|Document|Docs|0
.ods|OpenDocument sheet|Document|Docs|0
.csv|CSV data|Document|Docs|0
.ppt|PowerPoint (old)|Document|Docs|0
.pptx|PowerPoint|Document|Docs|0
.odp|OpenDocument slides|Document|Docs|0
.odg|OpenDocument drawing|Document|Docs|0
.epub|E-book|Document|Docs|0
.xps|XPS document|Document|Docs|0
.lbrn2|LightBurn project|Project|Laser|1
.lbrn|LightBurn project (old)|Project|Laser|1
.clb|LightBurn material library|Project|Laser|1
.rld|RDWorks project|Project|Laser|0
.rd|Ruida laser job|Project|Laser|0
.ezd|EZCAD fiber-laser project|Project|Laser|0
.xcs|xTool Creative Space project|Project|Design|1
.xs|xTool Studio project|Project|Design|1
.svg|SVG vector drawing|Project|Design|1
.dxf|DXF drawing|Project|Design|1
.ai|Adobe Illustrator|Project|Design|1
.eps|EPS vector|Project|Design|1
.cdr|CorelDRAW|Project|Design|1
.studio|Silhouette Studio (old)|Project|Design|1
.studio3|Silhouette Studio|Project|Design|1
.f3d|Fusion design|Project|Design|1
.f3z|Fusion design archive|Project|Design|1
.step|STEP 3D model|Project|Design|1
.stp|STEP 3D model|Project|Design|1
.sc|SolidCraft project|Project|Design|1
.blend|Blender project|Project|Design|1
.afdesign|Affinity Designer|Project|Design|0
.dwg|AutoCAD drawing|Project|Design|0
.iges|IGES 3D model|Project|Design|0
.igs|IGES 3D model|Project|Design|0
.3dm|Rhino model|Project|Design|0
.skp|SketchUp model|Project|Design|0
.scad|OpenSCAD model|Project|Design|0
.fcstd|FreeCAD model|Project|Design|0
.sldprt|SolidWorks part|Project|Design|0
.sldasm|SolidWorks assembly|Project|Design|0
.stl|STL 3D model|Project|Print|1
.3mf|3MF print project|Project|Print|1
.obj|OBJ 3D model|Project|Print|1
.gcode|Printer G-code|Project|Print|1
.bgcode|Prusa binary G-code|Project|Print|0
.gx|FlashForge print file|Project|Print|0
.ply|PLY 3D model|Project|Print|0
.amf|AMF 3D model|Project|Print|0
.nc|CNC G-code|Project|CNC|1
.tap|CNC G-code (TAP)|Project|CNC|1
.ngc|CNC G-code (NGC)|Project|CNC|1
.cnc|CNC G-code|Project|CNC|1
.crv|VCarve project|Project|CNC|0
.crv3d|Aspire / VCarve 3D project|Project|CNC|0
.c2d|Carbide Create project|Project|CNC|0
'@

$script:Catalog = New-Object System.Collections.ArrayList
foreach ($line in ($CatalogText -split "`r?`n")) {
    $f = $line.Split('|')
    if ($f.Count -lt 5) { continue }
    [void]$script:Catalog.Add([pscustomobject]@{ Ext = $f[0]; Desc = $f[1]; Group = $f[2]; Sub = $f[3]; Default = ($f[4] -eq '1') })
}

function Read-SettingsFile {
    if (Test-Path -LiteralPath $SettingsFile) {
        try { return (Get-Content -LiteralPath $SettingsFile -Raw | ConvertFrom-Json) } catch { }
    }
    return $null
}

# Types you added yourself ("Add type..." on the Project panel), stored as ".ext|Subfolder"
$script:CustomTypes = New-Object System.Collections.ArrayList
$script:EnabledTypes = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
$st = Read-SettingsFile
if ($st -and $st.PSObject.Properties['Custom']) {
    foreach ($c in @($st.Custom)) {
        $p = ([string]$c).Split('|')
        if ($p.Count -ge 2 -and $p[0] -and -not ($script:Catalog | Where-Object { $_.Ext -ieq $p[0] })) {
            [void]$script:CustomTypes.Add([string]$c)
            [void]$script:Catalog.Add([pscustomobject]@{ Ext = $p[0].ToLower(); Desc = 'Added by you'; Group = 'Project'; Sub = $p[1]; Default = $false })
        }
    }
}
if ($st -and $st.PSObject.Properties['Types']) {
    foreach ($t in @($st.Types)) { if ($t) { [void]$script:EnabledTypes.Add([string]$t) } }
} else {
    foreach ($c in $script:Catalog) { if ($c.Default) { [void]$script:EnabledTypes.Add($c.Ext) } }
}

# The map the scan uses: extension -> project subfolder (only the types ticked on the Settings tab)
function Update-TypeMap {
    $m = @{}
    foreach ($c in $script:Catalog) { if ($script:EnabledTypes.Contains($c.Ext)) { $m[$c.Ext] = $c.Sub } }
    $script:TypeMap = $m
}
Update-TypeMap

# Any path containing one of these is skipped
$ExcludeParts = @(
    '\AppData\', '\$Recycle.Bin\', '\node_modules\', '\.git\', '\.stversions\',
    '\meshmixer\', '\LightCraft Library\', '\My Games\', '\Little Navmap Files\',
    '\Other computers\', '\MakerSweeper\', '\MakerTools\'
)

function Get-DefaultSources {
    @(
        [Environment]::GetFolderPath('Desktop'),
        (Join-Path $env:USERPROFILE 'Downloads'),
        [Environment]::GetFolderPath('MyDocuments'),
        [Environment]::GetFolderPath('MyPictures')
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
}

function Load-Sources {
    if (Test-Path -LiteralPath $SettingsFile) {
        try {
            $s = Get-Content -LiteralPath $SettingsFile -Raw | ConvertFrom-Json
            if ($s.Sources) { return @($s.Sources) }
        } catch { }
    }
    return @(Get-DefaultSources)
}

function Save-Sources($list) {
    try { @{ Sources = @($list) } | ConvertTo-Json | Set-Content -LiteralPath $SettingsFile -Encoding UTF8 } catch { }
}

function Test-Excluded([string]$path) {
    $p = $path + '\'
    if ($p.StartsWith($MakerRoot + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    foreach ($part in $ExcludeParts) {
        if ($p.IndexOf($part, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
    }
    return $false
}

# True for "online-only" cloud placeholders (OneDrive, Google Drive, etc.). Reading their contents
# makes Windows download them, so the Sweeper never opens them during a scan or preview.
function Test-CloudOnly($item) {
    $a = [int]$item.Attributes
    return (($a -band 0x00400000) -ne 0) -or (($a -band 0x00040000) -ne 0) -or (($a -band 0x1000) -ne 0)
}

function Get-LightBurnRecents {
    $set = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $prefs = Join-Path $env:LOCALAPPDATA 'LightBurn\prefs.ini'
    if (Test-Path -LiteralPath $prefs) {
        try {
            $j = Get-Content -LiteralPath $prefs -Raw | ConvertFrom-Json
            foreach ($r in @($j.RecentFiles)) { if ($r) { [void]$set.Add(($r -replace '/', '\')) } }
        } catch { }
    }
    return ,$set
}

function Get-Projects {
    $list = New-Object System.Collections.ArrayList
    if (Test-Path -LiteralPath $ProjectsDir) {
        Get-ChildItem -LiteralPath $ProjectsDir -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notlike '.*' } | Sort-Object Name |
            ForEach-Object { [void]$list.Add($_.Name) }
    }
    return ,$list
}

# ------------------------------------------------------------------ preview engine (C#, compiled at start-up)
$PreviewSource = @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Xml;

public static class MakerPreview
{
    const int MaxTris = 2500000;
    static readonly CultureInfo Inv = CultureInfo.InvariantCulture;

    // =====================================================================  entry point
    public static Bitmap Get(string path, int size, out string info)
    {
        info = "";
        string ext = Path.GetExtension(path).ToLowerInvariant();
        Bitmap b = null;
        string note = "";
        try
        {
            switch (ext)
            {
                case ".jpg": case ".jpeg": case ".jfif": case ".png": case ".gif": case ".bmp": case ".tif": case ".tiff":
                    b = LoadImage(path);
                    if (b != null) { info = "Image, " + b.Width + " x " + b.Height + " px"; return b; }
                    break;
                case ".lbrn": case ".lbrn2": case ".xcs": case ".xs":
                    b = EmbeddedImage(path, 24 * 1024 * 1024);
                    if (b != null) { info = "Thumbnail saved inside the project file"; return b; }
                    break;
                case ".gcode": case ".gc":
                    b = EmbeddedImage(path, 4 * 1024 * 1024);
                    if (b != null) { info = "Slicer thumbnail"; return b; }
                    b = RenderGcode(path, size, out info);
                    if (b != null) return b;
                    break;
                case ".nc": case ".tap": case ".ngc": case ".cnc":
                    b = RenderGcode(path, size, out info);
                    if (b != null) return b;
                    break;
                case ".stl":
                    b = RenderStl(path, size, out info);
                    if (b != null) return b;
                    break;
                case ".obj":
                    b = RenderObj(path, size, out info);
                    if (b != null) return b;
                    break;
                case ".3mf":
                    b = ZipImage(path);
                    if (b != null) { info = "Plate thumbnail saved by the slicer"; return b; }
                    b = Render3mf(path, size, out info);
                    if (b != null) return b;
                    break;
                case ".dxf":
                    b = RenderDxf(path, size, out info);
                    if (b != null) return b;
                    break;
            }
        }
        catch (Exception ex) { note = "Preview problem: " + ex.Message; }

        // ---- generic fallbacks for everything else
        try { b = ZipImage(path); if (b != null) { info = "Thumbnail stored inside the file"; return b; } } catch { }
        try { b = EmbeddedImage(path, 8 * 1024 * 1024); if (b != null) { info = "Thumbnail stored inside the file"; return b; } } catch { }
        b = ShellThumb(path, size, false);
        if (b != null) { info = "Windows thumbnail"; return b; }
        b = ShellThumb(path, 256, true);
        if (b != null) { info = (note != "" ? note : "No preview for this file type (showing its icon)"); return b; }
        info = (note != "" ? note : "No preview available");
        return null;
    }

    // =====================================================================  images
    public static Bitmap LoadImage(string path)
    {
        return FromBytes(File.ReadAllBytes(path));
    }

    static Bitmap FromBytes(byte[] data)
    {
        try
        {
            using (MemoryStream ms = new MemoryStream(data))
            using (Image img = Image.FromStream(ms))
            {
                return new Bitmap(img);
            }
        }
        catch { return null; }
    }

    static string ReadTextHead(string path, int max)
    {
        using (FileStream fs = File.OpenRead(path))
        {
            int len = (int)Math.Min(fs.Length, (long)max);
            byte[] buf = new byte[len];
            int read = 0;
            while (read < len)
            {
                int r = fs.Read(buf, read, len - read);
                if (r <= 0) break;
                read += r;
            }
            return Encoding.GetEncoding(28591).GetString(buf, 0, read);
        }
    }

    static void TryAddB64(string b64, ref Bitmap best, ref int bestArea)
    {
        if (b64 == null || b64.Length < 100) return;
        try
        {
            b64 = Regex.Replace(b64, @"[^A-Za-z0-9+/=]", "");
            Bitmap bmp = FromBytes(Convert.FromBase64String(b64));
            if (bmp == null) return;
            int area = bmp.Width * bmp.Height;
            if (area > bestArea) { if (best != null) best.Dispose(); best = bmp; bestArea = area; }
            else bmp.Dispose();
        }
        catch { }
    }

    // LightBurn <Thumbnail Source="...">, data:image URIs (xTool), slicer "; thumbnail begin" blocks
    public static Bitmap EmbeddedImage(string path, int maxBytes)
    {
        string text = ReadTextHead(path, maxBytes);
        Bitmap best = null; int bestArea = 0;
        foreach (Match m in Regex.Matches(text, "Thumbnail\\s+Source=\"([A-Za-z0-9+/=\\s]+)\""))
            TryAddB64(m.Groups[1].Value, ref best, ref bestArea);
        foreach (Match m in Regex.Matches(text, "data:image/(?:png|jpeg|jpg|gif|bmp);base64,([A-Za-z0-9+/=]+)"))
            TryAddB64(m.Groups[1].Value, ref best, ref bestArea);
        Regex blk = new Regex(@"^;\s*thumbnail(?:_JPG|_PNG)?\s+begin[^\n]*\n(.*?)^;\s*thumbnail(?:_JPG|_PNG)?\s+end",
                              RegexOptions.Singleline | RegexOptions.Multiline | RegexOptions.IgnoreCase);
        foreach (Match m in blk.Matches(text))
            TryAddB64(Regex.Replace(m.Groups[1].Value, @"[;\s]", ""), ref best, ref bestArea);
        return best;
    }

    // Picture stored inside a zip-based file (3MF, many CAD/slicer formats)
    public static Bitmap ZipImage(string path)
    {
        try
        {
            using (FileStream fs = File.OpenRead(path))
            {
                byte[] sig = new byte[2];
                if (fs.Read(sig, 0, 2) < 2 || sig[0] != 0x50 || sig[1] != 0x4B) return null;
                fs.Position = 0;
                using (ZipArchive z = new ZipArchive(fs, ZipArchiveMode.Read))
                {
                    ZipArchiveEntry pick = null; long score = -1;
                    foreach (ZipArchiveEntry e in z.Entries)
                    {
                        string n = e.FullName.ToLowerInvariant();
                        if (!(n.EndsWith(".png") || n.EndsWith(".jpg") || n.EndsWith(".jpeg"))) continue;
                        if (n.Contains("pick_") || n.Contains("_small")) continue;
                        long s = 0;
                        if (n.Contains("thumbnail")) s += 3;
                        if (n.Contains("plate_1")) s += 2;
                        if (n.Contains("preview")) s += 2;
                        s = s * 1000000000L + Math.Min(e.Length, 900000000L);
                        if (s > score) { score = s; pick = e; }
                    }
                    if (pick == null) return null;
                    using (Stream st = pick.Open())
                    using (MemoryStream ms = new MemoryStream())
                    {
                        st.CopyTo(ms);
                        return FromBytes(ms.ToArray());
                    }
                }
            }
        }
        catch { return null; }
    }

    // =====================================================================  Windows thumbnails / icons
    [ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IShellItemImageFactory
    {
        [PreserveSig] int GetImage(SIZE size, int flags, out IntPtr phbm);
    }

    [StructLayout(LayoutKind.Sequential)]
    struct SIZE { public int cx; public int cy; }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
    static extern void SHCreateItemFromParsingName(string path, IntPtr pbc,
        [MarshalAs(UnmanagedType.LPStruct)] Guid riid,
        [MarshalAs(UnmanagedType.Interface)] out IShellItemImageFactory ppv);

    [DllImport("gdi32.dll")]
    static extern bool DeleteObject(IntPtr h);

    public static Bitmap ShellThumb(string path, int size, bool iconOk)
    {
        IShellItemImageFactory f = null;
        try
        {
            SHCreateItemFromParsingName(path, IntPtr.Zero, typeof(IShellItemImageFactory).GUID, out f);
            SIZE s; s.cx = size; s.cy = size;
            IntPtr h;
            int flags = iconOk ? 0x0 : 0x8;   // 0x8 = thumbnail only
            int hr = f.GetImage(s, flags, out h);
            if (hr != 0 || h == IntPtr.Zero) return null;
            try { return HBitmapToBitmap(h); }
            finally { DeleteObject(h); }
        }
        catch { return null; }
        finally { if (f != null) Marshal.ReleaseComObject(f); }
    }

    static Bitmap HBitmapToBitmap(IntPtr hbm)
    {
        Bitmap bmp = Image.FromHbitmap(hbm);
        if (Image.GetPixelFormatSize(bmp.PixelFormat) < 32) return bmp;
        Rectangle r = new Rectangle(0, 0, bmp.Width, bmp.Height);
        BitmapData d = bmp.LockBits(r, ImageLockMode.ReadOnly, bmp.PixelFormat);
        int[] px = new int[bmp.Width * bmp.Height];
        for (int y = 0; y < bmp.Height; y++)
            Marshal.Copy(IntPtr.Add(d.Scan0, y * d.Stride), px, y * bmp.Width, bmp.Width);
        bmp.UnlockBits(d);
        bool anyAlpha = false;
        for (int i = 0; i < px.Length; i++) { if ((px[i] & unchecked((int)0xFF000000)) != 0) { anyAlpha = true; break; } }
        if (!anyAlpha) return bmp;                      // no alpha info: keep as-is
        Bitmap a = FromPixels(px, bmp.Width, bmp.Height);
        bmp.Dispose();
        // put it on white so transparent areas don't show black
        Bitmap w = new Bitmap(a.Width, a.Height, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(w)) { g.Clear(Color.White); g.DrawImage(a, 0, 0, a.Width, a.Height); }
        a.Dispose();
        return w;
    }

    static Bitmap FromPixels(int[] pix, int w, int h)
    {
        Bitmap bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        BitmapData d = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
        for (int y = 0; y < h; y++) Marshal.Copy(pix, y * w, IntPtr.Add(d.Scan0, y * d.Stride), w);
        bmp.UnlockBits(d);
        return bmp;
    }

    // =====================================================================  3D meshes
    static float P(string s) { return float.Parse(s, NumberStyles.Float, Inv); }

    public static Bitmap RenderStl(string path, int size, out string info)
    {
        info = "";
        List<float> t = new List<float>();
        long flen = new FileInfo(path).Length;
        bool binary = false;
        using (FileStream fs = File.OpenRead(path))
        {
            if (flen >= 84)
            {
                byte[] hdr = new byte[84];
                fs.Read(hdr, 0, 84);
                uint n = BitConverter.ToUInt32(hdr, 80);
                if (84L + 50L * n == flen)
                {
                    binary = true;
                    byte[] buf = new byte[50 * 4096];
                    long done = 0;
                    while (done < n && done < MaxTris)
                    {
                        int want = (int)Math.Min(4096, n - done);
                        int got = 0, need = want * 50;
                        while (got < need) { int r = fs.Read(buf, got, need - got); if (r <= 0) break; got += r; }
                        int cnt = got / 50;
                        for (int k = 0; k < cnt; k++)
                        {
                            int o = k * 50 + 12;
                            for (int j = 0; j < 9; j++) t.Add(BitConverter.ToSingle(buf, o + j * 4));
                        }
                        if (cnt < want) break;
                        done += cnt;
                    }
                }
            }
        }
        if (!binary)
        {
            using (StreamReader sr = new StreamReader(path))
            {
                string line;
                char[] ws = new char[] { ' ', '\t' };
                while ((line = sr.ReadLine()) != null && t.Count < MaxTris * 9)
                {
                    line = line.Trim();
                    if (!line.StartsWith("vertex", StringComparison.OrdinalIgnoreCase)) continue;
                    string[] p = line.Split(ws, StringSplitOptions.RemoveEmptyEntries);
                    if (p.Length < 4) continue;
                    t.Add(P(p[1])); t.Add(P(p[2])); t.Add(P(p[3]));
                }
            }
            t.RemoveRange(t.Count - t.Count % 9, t.Count % 9);
        }
        int tris;
        Bitmap b = RenderTris(t, size, out tris);
        if (b != null) info = "3D model (" + tris.ToString("N0") + " triangles)";
        return b;
    }

    public static Bitmap RenderObj(string path, int size, out string info)
    {
        info = "";
        List<float> v = new List<float>();
        List<int> faces = new List<int>();
        char[] ws = new char[] { ' ', '\t' };
        using (StreamReader sr = new StreamReader(path))
        {
            string line;
            while ((line = sr.ReadLine()) != null && faces.Count < MaxTris * 3)
            {
                if (line.StartsWith("v "))
                {
                    string[] p = line.Split(ws, StringSplitOptions.RemoveEmptyEntries);
                    if (p.Length >= 4) { v.Add(P(p[1])); v.Add(P(p[2])); v.Add(P(p[3])); }
                }
                else if (line.StartsWith("f "))
                {
                    string[] p = line.Split(ws, StringSplitOptions.RemoveEmptyEntries);
                    int nv = v.Count / 3;
                    List<int> idx = new List<int>();
                    for (int i = 1; i < p.Length; i++)
                    {
                        string s = p[i]; int sl = s.IndexOf('/'); if (sl >= 0) s = s.Substring(0, sl);
                        int k; if (!int.TryParse(s, out k)) continue;
                        idx.Add(k < 0 ? nv + k : k - 1);
                    }
                    for (int i = 1; i + 1 < idx.Count; i++) { faces.Add(idx[0]); faces.Add(idx[i]); faces.Add(idx[i + 1]); }
                }
            }
        }
        List<float> t = new List<float>(faces.Count * 3);
        int vc = v.Count / 3;
        for (int i = 0; i + 2 < faces.Count; i += 3)
        {
            int a = faces[i], b = faces[i + 1], c = faces[i + 2];
            if (a < 0 || b < 0 || c < 0 || a >= vc || b >= vc || c >= vc) continue;
            t.Add(v[a * 3]); t.Add(v[a * 3 + 1]); t.Add(v[a * 3 + 2]);
            t.Add(v[b * 3]); t.Add(v[b * 3 + 1]); t.Add(v[b * 3 + 2]);
            t.Add(v[c * 3]); t.Add(v[c * 3 + 1]); t.Add(v[c * 3 + 2]);
        }
        int tris;
        Bitmap bmp = RenderTris(t, size, out tris);
        if (bmp != null) info = "3D model (" + tris.ToString("N0") + " triangles)";
        return bmp;
    }

    public static Bitmap Render3mf(string path, int size, out string info)
    {
        info = "";
        List<float> v = new List<float>();
        List<float> t = new List<float>();
        using (FileStream fs = File.OpenRead(path))
        using (ZipArchive z = new ZipArchive(fs, ZipArchiveMode.Read))
        {
            foreach (ZipArchiveEntry e in z.Entries)
            {
                if (!e.FullName.EndsWith(".model", StringComparison.OrdinalIgnoreCase)) continue;
                using (Stream st = e.Open())
                using (XmlReader xr = XmlReader.Create(st))
                {
                    int vbase = 0;
                    while (xr.Read() && t.Count < MaxTris * 9)
                    {
                        if (xr.NodeType != XmlNodeType.Element) continue;
                        string n = xr.LocalName;
                        if (n == "mesh") { v.Clear(); vbase = 0; }
                        else if (n == "vertex")
                        {
                            v.Add(P(xr.GetAttribute("x"))); v.Add(P(xr.GetAttribute("y"))); v.Add(P(xr.GetAttribute("z")));
                        }
                        else if (n == "triangle")
                        {
                            int a = int.Parse(xr.GetAttribute("v1")) + vbase, b = int.Parse(xr.GetAttribute("v2")) + vbase, c = int.Parse(xr.GetAttribute("v3")) + vbase;
                            int vc = v.Count / 3;
                            if (a >= vc || b >= vc || c >= vc) continue;
                            t.Add(v[a * 3]); t.Add(v[a * 3 + 1]); t.Add(v[a * 3 + 2]);
                            t.Add(v[b * 3]); t.Add(v[b * 3 + 1]); t.Add(v[b * 3 + 2]);
                            t.Add(v[c * 3]); t.Add(v[c * 3 + 1]); t.Add(v[c * 3 + 2]);
                        }
                    }
                }
            }
        }
        int tris;
        Bitmap bmp = RenderTris(t, size, out tris);
        if (bmp != null) info = "3D model (" + tris.ToString("N0") + " triangles)";
        return bmp;
    }

    // Shaded isometric-style render with a depth buffer
    static Bitmap RenderTris(List<float> t, int size, out int triCount)
    {
        int nv = t.Count / 3;
        triCount = nv / 3;
        if (triCount == 0) return null;
        double yaw = -Math.PI / 4, el = Math.PI / 6;
        double cyw = Math.Cos(yaw), syw = Math.Sin(yaw), ce = Math.Cos(el), se = Math.Sin(el);
        double[] PX = new double[nv], PY = new double[nv], PZ = new double[nv];
        double minx = double.MaxValue, maxx = double.MinValue, miny = double.MaxValue, maxy = double.MinValue;
        for (int i = 0; i < nv; i++)
        {
            double x = t[i * 3], y = t[i * 3 + 1], z = t[i * 3 + 2];
            double xr = x * cyw - y * syw, yr = x * syw + y * cyw;
            PX[i] = xr; PY[i] = yr * se + z * ce; PZ[i] = yr * ce - z * se;
            if (double.IsNaN(PX[i]) || double.IsNaN(PY[i])) continue;
            if (PX[i] < minx) minx = PX[i]; if (PX[i] > maxx) maxx = PX[i];
            if (PY[i] < miny) miny = PY[i]; if (PY[i] > maxy) maxy = PY[i];
        }
        double range = Math.Max(maxx - minx, maxy - miny);
        if (range <= 0 || double.IsInfinity(range)) return null;
        double s = size * 0.9 / range;
        double ox = size / 2.0 - (minx + maxx) / 2.0 * s;
        double oy = size / 2.0 + (miny + maxy) / 2.0 * s;

        int[] pix = new int[size * size];
        float[] zb = new float[size * size];
        for (int i = 0; i < pix.Length; i++) { pix[i] = unchecked((int)0xFFFFFFFF); zb[i] = float.MaxValue; }
        double lx = 0.3, ly = 0.6, lz = -1.0, ll = Math.Sqrt(lx * lx + ly * ly + lz * lz);
        lx /= ll; ly /= ll; lz /= ll;

        for (int k = 0; k < triCount; k++)
        {
            int a = k * 3, b = a + 1, c = a + 2;
            double e1x = PX[b] - PX[a], e1y = PY[b] - PY[a], e1z = PZ[b] - PZ[a];
            double e2x = PX[c] - PX[a], e2y = PY[c] - PY[a], e2z = PZ[c] - PZ[a];
            double nx = e1y * e2z - e1z * e2y, ny = e1z * e2x - e1x * e2z, nz = e1x * e2y - e1y * e2x;
            double nl = Math.Sqrt(nx * nx + ny * ny + nz * nz);
            if (nl == 0 || double.IsNaN(nl)) continue;
            double inten = Math.Abs((nx * lx + ny * ly + nz * lz) / nl);
            double shade = 0.28 + 0.72 * inten;
            int cr = (int)Math.Min(255, 95 * shade + 20), cg = (int)Math.Min(255, 145 * shade + 20), cb = (int)Math.Min(255, 205 * shade + 25);
            int col = unchecked((int)0xFF000000) | (cr << 16) | (cg << 8) | cb;

            double x0 = PX[a] * s + ox, y0 = oy - PY[a] * s, z0 = PZ[a];
            double x1 = PX[b] * s + ox, y1 = oy - PY[b] * s, z1 = PZ[b];
            double x2 = PX[c] * s + ox, y2 = oy - PY[c] * s, z2 = PZ[c];
            double area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0);
            if (Math.Abs(area) < 1e-12) continue;
            int minX = Math.Max(0, (int)Math.Floor(Math.Min(x0, Math.Min(x1, x2))));
            int maxX = Math.Min(size - 1, (int)Math.Ceiling(Math.Max(x0, Math.Max(x1, x2))));
            int minY = Math.Max(0, (int)Math.Floor(Math.Min(y0, Math.Min(y1, y2))));
            int maxY = Math.Min(size - 1, (int)Math.Ceiling(Math.Max(y0, Math.Max(y1, y2))));
            for (int py = minY; py <= maxY; py++)
            {
                double cy = py + 0.5;
                for (int px = minX; px <= maxX; px++)
                {
                    double cx = px + 0.5;
                    double w0 = ((x1 - cx) * (y2 - cy) - (x2 - cx) * (y1 - cy)) / area;
                    double w1 = ((x2 - cx) * (y0 - cy) - (x0 - cx) * (y2 - cy)) / area;
                    double w2 = 1 - w0 - w1;
                    if (w0 < 0 || w1 < 0 || w2 < 0) continue;
                    float z = (float)(w0 * z0 + w1 * z1 + w2 * z2);
                    int idx = py * size + px;
                    if (z < zb[idx]) { zb[idx] = z; pix[idx] = col; }
                }
            }
        }
        return FromPixels(pix, size, size);
    }

    // =====================================================================  2D drawing helper
    static Bitmap Draw2D(List<PointF[]> main, List<PointF[]> faint, int size)
    {
        List<PointF[]> boundsSet = main.Count > 0 ? main : faint;
        double minx = double.MaxValue, maxx = double.MinValue, miny = double.MaxValue, maxy = double.MinValue;
        foreach (PointF[] pl in boundsSet)
            foreach (PointF p in pl)
            {
                if (float.IsNaN(p.X) || float.IsNaN(p.Y) || float.IsInfinity(p.X) || float.IsInfinity(p.Y)) continue;
                if (p.X < minx) minx = p.X; if (p.X > maxx) maxx = p.X;
                if (p.Y < miny) miny = p.Y; if (p.Y > maxy) maxy = p.Y;
            }
        double range = Math.Max(maxx - minx, maxy - miny);
        if (range <= 0 || double.IsInfinity(range)) return null;
        double s = size * 0.9 / range;
        double ox = size / 2.0 - (minx + maxx) / 2.0 * s;
        double oy = size / 2.0 + (miny + maxy) / 2.0 * s;

        Bitmap bmp = new Bitmap(size, size, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(bmp))
        {
            g.Clear(Color.White);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (Pen pf = new Pen(Color.FromArgb(205, 205, 205), 1f))
            using (Pen pm = new Pen(Color.FromArgb(20, 90, 170), 1.3f))
            {
                pf.DashStyle = DashStyle.Dash;
                DrawSet(g, faint, pf, s, ox, oy);
                DrawSet(g, main, pm, s, ox, oy);
            }
        }
        return bmp;
    }

    static void DrawSet(Graphics g, List<PointF[]> set, Pen pen, double s, double ox, double oy)
    {
        foreach (PointF[] pl in set)
        {
            if (pl.Length < 2) continue;
            PointF[] q = new PointF[pl.Length];
            for (int i = 0; i < pl.Length; i++) q[i] = new PointF((float)(pl[i].X * s + ox), (float)(oy - pl[i].Y * s));
            try { g.DrawLines(pen, q); } catch { }
        }
    }

    // =====================================================================  G-code
    public static Bitmap RenderGcode(string path, int size, out string info)
    {
        info = "";
        List<PointF[]> cuts = new List<PointF[]>(), rapids = new List<PointF[]>();
        List<PointF> cur = null; bool curCut = false;
        double x = 0, y = 0; bool abs = true; int mode = 0; bool printer = false;
        long lines = 0, moves = 0; int pts = 0;
        Regex word = new Regex(@"([A-Z])\s*([-+]?(?:\d+\.?\d*|\.\d+))");
        Regex paren = new Regex(@"\([^)]*\)");
        using (StreamReader sr = new StreamReader(path))
        {
            string line;
            while ((line = sr.ReadLine()) != null && lines < 4000000 && pts < 2500000)
            {
                lines++;
                int sc = line.IndexOf(';'); if (sc >= 0) line = line.Substring(0, sc);
                if (line.IndexOf('(') >= 0) line = paren.Replace(line, "");
                if (line.Length == 0) continue;
                line = line.ToUpperInvariant();
                double nx = x, ny = y, I = 0, J = 0; bool hasXY = false, hasE = false, hasIJ = false;
                foreach (Match m in word.Matches(line))
                {
                    double v;
                    if (!double.TryParse(m.Groups[2].Value, NumberStyles.Float, Inv, out v)) continue;
                    switch (m.Groups[1].Value[0])
                    {
                        case 'G':
                            int g = (int)Math.Round(v * 10);
                            if (g == 0) mode = 0; else if (g == 10) mode = 1; else if (g == 20) mode = 2; else if (g == 30) mode = 3;
                            else if (g == 900) abs = true; else if (g == 910) abs = false;
                            break;
                        case 'X': nx = abs ? v : x + v; hasXY = true; break;
                        case 'Y': ny = abs ? v : y + v; hasXY = true; break;
                        case 'I': I = v; hasIJ = true; break;
                        case 'J': J = v; hasIJ = true; break;
                        case 'E': hasE = true; printer = true; break;
                    }
                }
                if (!hasXY) continue;
                moves++;
                bool isCut = mode != 0 && (!printer || hasE || mode >= 2);
                if (cur == null || curCut != isCut)
                {
                    if (cur != null && cur.Count >= 2) (curCut ? cuts : rapids).Add(cur.ToArray());
                    cur = new List<PointF>(); cur.Add(new PointF((float)x, (float)y)); curCut = isCut;
                }
                if ((mode == 2 || mode == 3) && hasIJ)
                {
                    double cx = x + I, cy = y + J, r = Math.Sqrt(I * I + J * J);
                    double a0 = Math.Atan2(y - cy, x - cx), a1 = Math.Atan2(ny - cy, nx - cx);
                    if (mode == 2) { if (a1 >= a0) a1 -= 2 * Math.PI; }
                    else { if (a1 <= a0) a1 += 2 * Math.PI; }
                    int segs = Math.Max(4, Math.Min(64, (int)(Math.Abs(a1 - a0) / (2 * Math.PI) * 64)));
                    for (int k = 1; k <= segs; k++)
                    {
                        double a = a0 + (a1 - a0) * k / segs;
                        cur.Add(new PointF((float)(cx + r * Math.Cos(a)), (float)(cy + r * Math.Sin(a))));
                    }
                    pts += segs;
                }
                else { cur.Add(new PointF((float)nx, (float)ny)); pts++; }
                x = nx; y = ny;
                if (cur.Count > 20000) { (curCut ? cuts : rapids).Add(cur.ToArray()); cur = new List<PointF>(); cur.Add(new PointF((float)x, (float)y)); }
            }
        }
        if (cur != null && cur.Count >= 2) (curCut ? cuts : rapids).Add(cur.ToArray());
        if (cuts.Count == 0 && rapids.Count == 0) return null;
        Bitmap b = Draw2D(cuts, rapids, size);
        if (b != null) info = "Toolpath, top view (" + moves.ToString("N0") + " moves" + (printer ? ", 3D print" : "") + "; dashed = rapids)";
        return b;
    }

    // =====================================================================  DXF
    public static Bitmap RenderDxf(string path, int size, out string info)
    {
        info = "";
        string[] L = File.ReadAllLines(path);
        List<PointF[]> polys = ParseDxf(L, false);
        if (polys.Count == 0) polys = ParseDxf(L, true);   // geometry may live in BLOCKS
        if (polys.Count == 0) return null;
        Bitmap b = Draw2D(polys, new List<PointF[]>(), size);
        if (b != null) info = "DXF drawing (" + polys.Count.ToString("N0") + " shapes)";
        return b;
    }

    static List<PointF[]> ParseDxf(string[] L, bool everywhere)
    {
        List<PointF[]> polys = new List<PointF[]>();
        List<KeyValuePair<int, string>> props = new List<KeyValuePair<int, string>>();
        string etype = null; bool inEnt = everywhere;
        List<PointF> pl = null; bool plClosed = false;
        for (int i = 0; i + 1 < L.Length; i += 2)
        {
            int code;
            if (!int.TryParse(L[i].Trim(), out code)) { i--; continue; }
            string val = L[i + 1].Trim();
            if (code == 0)
            {
                if (etype != null && inEnt) ProcessEntity(etype, props, polys, ref pl, ref plClosed);
                props.Clear(); etype = val;
                if (val == "ENDSEC" && !everywhere) inEnt = false;
                if (val == "EOF") break;
                continue;
            }
            if (etype == "SECTION" && code == 2 && !everywhere) inEnt = (val == "ENTITIES");
            props.Add(new KeyValuePair<int, string>(code, val));
        }
        return polys;
    }

    static double G(List<KeyValuePair<int, string>> p, int code, double def)
    {
        foreach (KeyValuePair<int, string> kv in p)
            if (kv.Key == code) { double v; if (double.TryParse(kv.Value, NumberStyles.Float, Inv, out v)) return v; }
        return def;
    }

    static PointF[] ArcPts(double cx, double cy, double r, double a0, double sweep)
    {
        int segs = Math.Max(8, Math.Min(96, (int)(Math.Abs(sweep) / (2 * Math.PI) * 96)));
        PointF[] q = new PointF[segs + 1];
        for (int k = 0; k <= segs; k++)
        {
            double a = a0 + sweep * k / segs;
            q[k] = new PointF((float)(cx + r * Math.Cos(a)), (float)(cy + r * Math.Sin(a)));
        }
        return q;
    }

    static void ProcessEntity(string type, List<KeyValuePair<int, string>> p, List<PointF[]> polys, ref List<PointF> pl, ref bool plClosed)
    {
        switch (type)
        {
            case "LINE":
                polys.Add(new PointF[] { new PointF((float)G(p, 10, 0), (float)G(p, 20, 0)), new PointF((float)G(p, 11, 0), (float)G(p, 21, 0)) });
                break;
            case "CIRCLE":
                polys.Add(ArcPts(G(p, 10, 0), G(p, 20, 0), G(p, 40, 0), 0, 2 * Math.PI));
                break;
            case "ARC":
            {
                double a0 = G(p, 50, 0) * Math.PI / 180, a1 = G(p, 51, 360) * Math.PI / 180;
                if (a1 <= a0) a1 += 2 * Math.PI;
                polys.Add(ArcPts(G(p, 10, 0), G(p, 20, 0), G(p, 40, 0), a0, a1 - a0));
                break;
            }
            case "ELLIPSE":
            {
                double cx = G(p, 10, 0), cy = G(p, 20, 0), mx = G(p, 11, 0), my = G(p, 21, 0), ratio = G(p, 40, 1);
                double t0 = G(p, 41, 0), t1 = G(p, 42, 2 * Math.PI);
                if (t1 <= t0) t1 += 2 * Math.PI;
                int segs = 96; PointF[] q = new PointF[segs + 1];
                for (int k = 0; k <= segs; k++)
                {
                    double t = t0 + (t1 - t0) * k / segs;
                    q[k] = new PointF((float)(cx + mx * Math.Cos(t) - my * ratio * Math.Sin(t)), (float)(cy + my * Math.Cos(t) + mx * ratio * Math.Sin(t)));
                }
                polys.Add(q);
                break;
            }
            case "LWPOLYLINE":
            {
                int flags = (int)G(p, 70, 0);
                List<double> xs = new List<double>(), ys = new List<double>(), bs = new List<double>();
                foreach (KeyValuePair<int, string> kv in p)
                {
                    double v; if (!double.TryParse(kv.Value, NumberStyles.Float, Inv, out v)) continue;
                    if (kv.Key == 10) { xs.Add(v); ys.Add(0); bs.Add(0); }
                    else if (kv.Key == 20 && ys.Count > 0) ys[ys.Count - 1] = v;
                    else if (kv.Key == 42 && bs.Count > 0) bs[bs.Count - 1] = v;
                }
                int n = xs.Count; if (n == 0) break;
                bool closed = (flags & 1) != 0;
                List<PointF> q = new List<PointF>();
                int last = closed ? n : n - 1;
                q.Add(new PointF((float)xs[0], (float)ys[0]));
                for (int i = 0; i < last; i++)
                {
                    int j = (i + 1) % n;
                    double b = bs[i];
                    if (b != 0)
                    {
                        double dx = xs[j] - xs[i], dy = ys[j] - ys[i], c = Math.Sqrt(dx * dx + dy * dy);
                        if (c > 0)
                        {
                            double theta = 4 * Math.Atan(b);
                            double r = c / (2 * Math.Sin(theta / 2));
                            double phi = Math.Atan2(dy, dx) + (Math.PI / 2 - theta / 2);
                            double cx = xs[i] + r * Math.Cos(phi), cy = ys[i] + r * Math.Sin(phi);
                            double a0 = Math.Atan2(ys[i] - cy, xs[i] - cx);
                            PointF[] arc = ArcPts(cx, cy, Math.Abs(r), a0, theta);
                            for (int k = 1; k < arc.Length; k++) q.Add(arc[k]);
                            continue;
                        }
                    }
                    q.Add(new PointF((float)xs[j], (float)ys[j]));
                }
                polys.Add(q.ToArray());
                break;
            }
            case "POLYLINE":
                pl = new List<PointF>(); plClosed = ((int)G(p, 70, 0) & 1) != 0;
                break;
            case "VERTEX":
                if (pl != null) pl.Add(new PointF((float)G(p, 10, 0), (float)G(p, 20, 0)));
                break;
            case "SEQEND":
                if (pl != null)
                {
                    if (plClosed && pl.Count > 1) pl.Add(pl[0]);
                    if (pl.Count > 1) polys.Add(pl.ToArray());
                    pl = null;
                }
                break;
            case "SPLINE":
            {
                List<PointF> fit = new List<PointF>(), ctl = new List<PointF>();
                double px = 0, fx = 0;
                foreach (KeyValuePair<int, string> kv in p)
                {
                    double v; if (!double.TryParse(kv.Value, NumberStyles.Float, Inv, out v)) continue;
                    if (kv.Key == 10) px = v; else if (kv.Key == 20) ctl.Add(new PointF((float)px, (float)v));
                    else if (kv.Key == 11) fx = v; else if (kv.Key == 21) fit.Add(new PointF((float)fx, (float)v));
                }
                List<PointF> use = fit.Count > 1 ? fit : ctl;
                if (use.Count > 1) polys.Add(use.ToArray());
                break;
            }
        }
    }
}

// Sorts the Explore list: folders first, then by the clicked column (size/date use the numbers kept in each cell's Tag)
public class MakerListSorter : System.Collections.IComparer
{
    public int Column = 0;
    public bool Desc = false;
    public int Compare(object a, object b)
    {
        System.Windows.Forms.ListViewItem x = (System.Windows.Forms.ListViewItem)a;
        System.Windows.Forms.ListViewItem y = (System.Windows.Forms.ListViewItem)b;
        bool dx = x.ImageKey == "folder", dy = y.ImageKey == "folder";
        if (dx != dy) return dx ? -1 : 1;
        int r;
        if ((Column == 2 || Column == 3) && Column < x.SubItems.Count && Column < y.SubItems.Count)
        {
            long lx = x.SubItems[Column].Tag is long ? (long)x.SubItems[Column].Tag : 0L;
            long ly = y.SubItems[Column].Tag is long ? (long)y.SubItems[Column].Tag : 0L;
            r = lx.CompareTo(ly);
        }
        else
        {
            string sx = Column < x.SubItems.Count ? x.SubItems[Column].Text : "";
            string sy = Column < y.SubItems.Count ? y.SubItems[Column].Text : "";
            r = string.Compare(sx, sy, StringComparison.CurrentCultureIgnoreCase);
        }
        if (r == 0 && Column != 0) r = string.Compare(x.Text, y.Text, StringComparison.CurrentCultureIgnoreCase);
        return Desc ? -r : r;
    }
}

// Builds a preview on a background thread so the window never freezes, even if a file is slow
// to read (for example a cloud file that Windows has to download first).
public class PreviewJob
{
    public volatile bool Done;
    public Bitmap Result;
    public string Info = "";
    public bool Small;
    public string Path;

    public PreviewJob(string path, int size)
    {
        Path = path;
        Thread t = new Thread(delegate ()
        {
            try
            {
                string info;
                Bitmap b = MakerPreview.Get(path, size, out info);
                Info = info;
                if (b == null)
                {
                    try { b = Icon.ExtractAssociatedIcon(path).ToBitmap(); Small = true; } catch { }
                }
                Result = b;
            }
            catch (Exception ex) { Info = "Preview problem: " + ex.Message; }
            Done = true;
        });
        t.IsBackground = true;
        t.SetApartmentState(ApartmentState.STA);
        t.Start();
    }
}
'@
$script:PreviewOK = $false
$script:PreviewErr = ''
try { Add-Type -AssemblyName System.IO.Compression } catch { }
foreach ($refSet in @(
    @('System', 'System.Drawing', 'System.Xml', 'System.Windows.Forms', [System.IO.Compression.ZipArchive].Assembly.Location),
    @('System.Drawing', 'System.Xml', 'System.Windows.Forms', [System.IO.Compression.ZipArchive].Assembly.Location))) {
    if ($script:PreviewOK) { break }
    try {
        Add-Type -TypeDefinition $PreviewSource -ReferencedAssemblies $refSet -ErrorAction Stop
        $script:PreviewOK = $true
    } catch { $script:PreviewErr = ($_.Exception.Message -split "`n")[0] }
}

# ------------------------------------------------------------------ data table
$table = New-Object System.Data.DataTable
foreach ($c in @(
    @('Include',[bool]), @('File',[string]), @('Type',[string]), @('Goes in',[string]),
    @('Size KB',[double]), @('Modified',[datetime]), @('Found in',[string]),
    @('Notes',[string]), @('Destination',[string]), @('FullPath',[string]), @('Root',[string])
)) { [void]$table.Columns.Add($c[0], $c[1]) }

# ------------------------------------------------------------------ UI
$form = New-Object System.Windows.Forms.Form
$form.Text = 'Maker File Sweeper  -  v4.2'
$wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$form.Size = New-Object System.Drawing.Size([Math]::Min(1600, $wa.Width - 40), [Math]::Min(860, $wa.Height - 40))
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object System.Drawing.Font('Segoe UI', 9.5)

# --- top: sources
$top = New-Object System.Windows.Forms.Panel
$top.Width = $form.ClientSize.Width   # set real width BEFORE adding right-anchored buttons
$top.Dock = 'Top'; $top.Height = 120; $top.Padding = '8,8,8,4'

$lblSrc = New-Object System.Windows.Forms.Label
$lblSrc.Text = 'Folders to scan:'; $lblSrc.AutoSize = $true; $lblSrc.Location = '8,8'

$lstSrc = New-Object System.Windows.Forms.ListBox
$lstSrc.Location = '8,30'; $lstSrc.Size = '700,80'; $lstSrc.Anchor = 'Top,Left,Right'
foreach ($s in (Load-Sources)) { [void]$lstSrc.Items.Add($s) }

$btnAdd = New-Object System.Windows.Forms.Button
$btnAdd.Text = 'Add folder...'; $btnAdd.Size = '120,30'; $btnAdd.Location = '720,30'; $btnAdd.Anchor = 'Top,Right'
$btnRem = New-Object System.Windows.Forms.Button
$btnRem.Text = 'Remove'; $btnRem.Size = '120,30'; $btnRem.Location = '720,72'; $btnRem.Anchor = 'Top,Right'

$btnScan = New-Object System.Windows.Forms.Button
$btnScan.Text = 'SCAN'; $btnScan.Size = '150,72'; $btnScan.Location = '860,30'; $btnScan.Anchor = 'Top,Right'
$btnScan.Font = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)

$chkHideDup = New-Object System.Windows.Forms.CheckBox
$chkHideDup.Text = 'Hide files already in C:\Maker'; $chkHideDup.AutoSize = $true
$chkHideDup.Location = '200,6'; $chkHideDup.Anchor = 'Top,Left'; $chkHideDup.Checked = $true   # sits on the label row, clear of the buttons

$chkImages = New-Object System.Windows.Forms.CheckBox
$chkImages.Text = 'Show images'; $chkImages.AutoSize = $true
$chkImages.Location = '480,6'; $chkImages.Anchor = 'Top,Left'; $chkImages.Checked = $true

# Layout uses flowing rows instead of fixed positions, so nothing gets pushed off-screen or covered
# (whatever the window size or Windows display scaling).
function Reset-ForFlow($ctls) { foreach ($c in $ctls) { $c.Anchor = 'Top,Left'; $c.Margin = '4,4,4,4' } }
Reset-ForFlow @($lblSrc, $chkHideDup, $chkImages, $btnAdd, $btnRem, $btnScan)
$lblSrc.Margin = '4,6,16,4'; $chkHideDup.Margin = '4,4,16,4'

$topHeader = New-Object System.Windows.Forms.FlowLayoutPanel
$topHeader.Dock = 'Top'; $topHeader.AutoSize = $true; $topHeader.WrapContents = $true
$topHeader.Controls.AddRange(@($chkHideDup, $chkImages))

$lblScanInfo = New-Object System.Windows.Forms.Label
$lblScanInfo.Dock = 'Top'; $lblScanInfo.Height = 28; $lblScanInfo.TextAlign = 'MiddleLeft'; $lblScanInfo.Padding = '6,0,0,0'
function Update-ScanInfo {
    $lblScanInfo.Text = "Scanning $($lstSrc.Items.Count) folder(s) for $($script:TypeMap.Count) file type(s).   Change these on the Settings tab."
}

$topButtons = New-Object System.Windows.Forms.FlowLayoutPanel
$topButtons.Dock = 'Right'; $topButtons.AutoSize = $true; $topButtons.WrapContents = $false; $topButtons.Padding = '8,0,0,0'
$btnScan.AutoSize = $true; $btnScan.MinimumSize = '150,56'; $btnScan.Margin = '4,0,6,4'
$topButtons.Controls.Add($btnScan)

$top.Height = 86; $top.Padding = '8,4,8,6'
# Docking order matters: the control added LAST is placed FIRST. The SCAN column is added last so it
# takes the full height on the right; the checkbox row and info line then fill the space to its left.
$top.Controls.Add($lblScanInfo)
$top.Controls.Add($topHeader)
$top.Controls.Add($topButtons)

# --- bottom: assign + plan
$bottom = New-Object System.Windows.Forms.Panel
$bottom.Width = $form.ClientSize.Width
$bottom.Dock = 'Bottom'; $bottom.Height = 132; $bottom.Padding = '8,4,8,8'

$lblProj = New-Object System.Windows.Forms.Label
$lblProj.Text = 'Send highlighted rows to:'; $lblProj.AutoSize = $true; $lblProj.Location = '8,12'

$cmbProj = New-Object System.Windows.Forms.ComboBox
$cmbProj.DropDownStyle = 'DropDownList'; $cmbProj.Location = '180,8'; $cmbProj.Size = '260,28'

$btnNewProj = New-Object System.Windows.Forms.Button
$btnNewProj.Text = 'New project...'; $btnNewProj.Location = '450,6'; $btnNewProj.Size = '120,30'

$btnAssign = New-Object System.Windows.Forms.Button
$btnAssign.Text = 'Assign'; $btnAssign.Location = '580,6'; $btnAssign.Size = '100,30'

$btnClear = New-Object System.Windows.Forms.Button
$btnClear.Text = 'Clear assignment'; $btnClear.Location = '690,6'; $btnClear.Size = '140,30'

$btnPlan = New-Object System.Windows.Forms.Button
$btnPlan.Text = 'Preview plan'; $btnPlan.Location = '880,6'; $btnPlan.Size = '130,30'; $btnPlan.Anchor = 'Top,Right'
$btnCsv = New-Object System.Windows.Forms.Button
$btnCsv.Text = 'Export list (CSV)'; $btnCsv.Location = '1020,6'; $btnCsv.Size = '140,30'; $btnCsv.Anchor = 'Top,Right'

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.AutoSize = $false; $lblStatus.Location = '8,92'; $lblStatus.Size = '1240,30'; $lblStatus.Anchor = 'Left,Right,Bottom'
$lblStatus.Text = 'Click SCAN to look for maker files. Nothing moves until you click MOVE NOW.'

$btnMove = New-Object System.Windows.Forms.Button
$btnMove.Text = 'MOVE NOW'; $btnMove.Location = '8,46'; $btnMove.Size = '160,38'
$btnMove.Font = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
$btnMove.BackColor = [System.Drawing.Color]::FromArgb(220, 240, 220)

$chkCopy = New-Object System.Windows.Forms.CheckBox
$chkCopy.Text = 'Copy instead of move (leave originals where they are)'; $chkCopy.AutoSize = $true
$chkCopy.Location = '180,54'

$btnUndo = New-Object System.Windows.Forms.Button
$btnUndo.Text = 'Undo last batch'; $btnUndo.Location = '590,46'; $btnUndo.Size = '150,38'

$btnDelete = New-Object System.Windows.Forms.Button
$btnDelete.Text = 'Delete...'; $btnDelete.Location = '760,46'; $btnDelete.Size = '120,38'
$btnDelete.BackColor = [System.Drawing.Color]::FromArgb(245, 215, 215)

$btnHideRows = New-Object System.Windows.Forms.Button
$btnHideRows.Text = 'Remove from list'; $btnHideRows.Size = '140,30'
$btnNever = New-Object System.Windows.Forms.Button
$btnNever.Text = 'Never show again...'; $btnNever.Size = '150,30'
Reset-ForFlow @($lblProj, $cmbProj, $btnNewProj, $btnAssign, $btnClear, $btnHideRows, $btnNever, $btnPlan, $btnCsv, $btnMove, $chkCopy, $btnUndo, $btnDelete)
$lblProj.Margin = '4,10,4,4'; $chkCopy.Margin = '8,14,16,4'; $btnPlan.Margin = '24,4,4,4'
foreach ($b in @($btnNewProj, $btnAssign, $btnClear, $btnHideRows, $btnNever, $btnPlan, $btnCsv)) { $b.AutoSize = $true; $b.MinimumSize = New-Object System.Drawing.Size($b.Width, 30) }
foreach ($b in @($btnMove, $btnUndo, $btnDelete)) { $b.AutoSize = $true; $b.MinimumSize = New-Object System.Drawing.Size($b.Width, 38) }

$row1 = New-Object System.Windows.Forms.FlowLayoutPanel
$row1.Dock = 'Top'; $row1.AutoSize = $true; $row1.WrapContents = $true
$row1.Controls.AddRange(@($lblProj, $cmbProj, $btnNewProj, $btnAssign, $btnClear, $btnHideRows, $btnNever, $btnPlan, $btnCsv))
$row2 = New-Object System.Windows.Forms.FlowLayoutPanel
$row2.Dock = 'Top'; $row2.AutoSize = $true; $row2.WrapContents = $true
$row2.Controls.AddRange(@($btnMove, $chkCopy, $btnUndo, $btnDelete))
$lblStatus.Dock = 'Fill'; $lblStatus.Anchor = 'Top,Left'; $lblStatus.Padding = '4,6,4,0'
$bottom.Height = 150
$bottom.Controls.Add($lblStatus)
$bottom.Controls.Add($row2)
$bottom.Controls.Add($row1)

# --- grid
$grid = New-Object System.Windows.Forms.DataGridView
$grid.Dock = 'Fill'
$grid.AllowUserToAddRows = $false
$grid.AllowUserToDeleteRows = $false
$grid.SelectionMode = 'FullRowSelect'
$grid.MultiSelect = $true
$grid.AutoSizeColumnsMode = 'None'
$grid.RowHeadersVisible = $false
$grid.DataSource = $table

$grid.Add_DataBindingComplete({
    foreach ($h in @('FullPath','Root')) { if ($grid.Columns[$h]) { $grid.Columns[$h].Visible = $false } }
    foreach ($col in $grid.Columns) { $col.ReadOnly = ($col.Name -ne 'Include') }
    $widths = @{ 'Include'=60; 'File'=260; 'Type'=60; 'Goes in'=70; 'Size KB'=80; 'Modified'=130; 'Found in'=300; 'Notes'=200; 'Destination'=360 }
    foreach ($k in $widths.Keys) { if ($grid.Columns[$k]) { $grid.Columns[$k].Width = $widths[$k] } }
    if ($grid.Columns['Size KB']) { $grid.Columns['Size KB'].DefaultCellStyle.Format = 'N0' }
    if ($grid.Columns['Modified']) { $grid.Columns['Modified'].DefaultCellStyle.Format = 'yyyy-MM-dd HH:mm' }
})

# --- preview pane (one is built for each tab)
function New-FolderBitmap([int]$size) {
    $b = New-Object System.Drawing.Bitmap($size, $size)
    $g = [System.Drawing.Graphics]::FromImage($b)
    $g.SmoothingMode = 'AntiAlias'
    $tab  = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(230, 180, 60))
    $body = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(250, 205, 90))
    $u = $size / 16.0
    $g.FillRectangle($tab, [float](1 * $u), [float](2 * $u), [float](6 * $u), [float](3 * $u))
    $g.FillRectangle($body, [float](1 * $u), [float](4 * $u), [float](14 * $u), [float](10 * $u))
    $tab.Dispose(); $body.Dispose(); $g.Dispose()
    return $b
}

function New-CloudBitmap([int]$size) {
    $b = New-Object System.Drawing.Bitmap($size, $size)
    $g = [System.Drawing.Graphics]::FromImage($b)
    $g.SmoothingMode = 'AntiAlias'
    $br = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(110, 160, 220))
    $u = $size / 16.0
    $g.FillEllipse($br, [float](2 * $u), [float](7 * $u), [float](6 * $u), [float](6 * $u))
    $g.FillEllipse($br, [float](5 * $u), [float](4 * $u), [float](7 * $u), [float](7 * $u))
    $g.FillEllipse($br, [float](9 * $u), [float](7 * $u), [float](5 * $u), [float](6 * $u))
    $g.FillRectangle($br, [float](4 * $u), [float](9.5 * $u), [float](8 * $u), [float](3.5 * $u))
    $br.Dispose(); $g.Dispose()
    return $b
}

function New-PreviewPane {
    $pane = @{
        Path = $null; Pending = $null; Busy = $false
        Html = (Join-Path $env:TEMP ('makersweeper-preview-' + [guid]::NewGuid().ToString('N') + '.html'))
    }
    $panel = New-Object System.Windows.Forms.Panel
    $panel.Dock = 'Fill'

    $pic = New-Object System.Windows.Forms.PictureBox
    $pic.Dock = 'Fill'; $pic.SizeMode = 'Zoom'; $pic.BackColor = [System.Drawing.Color]::White

    $web = New-Object System.Windows.Forms.WebBrowser
    $web.Dock = 'Fill'; $web.Visible = $false; $web.ScriptErrorsSuppressed = $true
    $web.IsWebBrowserContextMenuEnabled = $false; $web.AllowWebBrowserDrop = $false

    $title = New-Object System.Windows.Forms.Label
    $title.Dock = 'Top'; $title.Height = 28; $title.Text = '  Preview'; $title.TextAlign = 'MiddleLeft'
    $title.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)

    $info = New-Object System.Windows.Forms.Label
    $info.Dock = 'Bottom'; $info.Height = 96; $info.Padding = '6,6,6,0'
    $info.Text = 'Click a file in the list to preview it.'

    $btns = New-Object System.Windows.Forms.FlowLayoutPanel
    $btns.Dock = 'Bottom'; $btns.Height = 42; $btns.Padding = '4,4,4,4'
    $btnOpen = New-Object System.Windows.Forms.Button
    $btnOpen.Text = 'Open file'; $btnOpen.AutoSize = $true; $btnOpen.Tag = $pane
    $btnShow = New-Object System.Windows.Forms.Button
    $btnShow.Text = 'Show in folder'; $btnShow.AutoSize = $true; $btnShow.Tag = $pane
    $btns.Controls.AddRange(@($btnOpen, $btnShow))

    $btnOpen.Add_Click({
        $p = $this.Tag
        if ($p.Path -and (Test-Path -LiteralPath $p.Path)) {
            try { Start-Process -FilePath $p.Path }
            catch { [System.Windows.Forms.MessageBox]::Show('Windows has no program set up to open this file type.', 'Maker File Sweeper') | Out-Null }
        }
    })
    $btnShow.Add_Click({
        $p = $this.Tag
        if ($p.Path -and (Test-Path -LiteralPath $p.Path)) {
            Start-Process -FilePath 'explorer.exe' -ArgumentList ('/select,"' + $p.Path + '"')
        }
    })

    $panel.Controls.AddRange(@($pic, $web, $info, $btns, $title))

    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 250; $timer.Tag = $pane
    $timer.Add_Tick({ $this.Stop(); $p = $this.Tag; Show-PreviewIn $p $p.Pending })

    $poll = New-Object System.Windows.Forms.Timer
    $poll.Interval = 120; $poll.Tag = $pane
    $poll.Add_Tick({ Complete-PreviewJob $this.Tag })

    $pane.Panel = $panel; $pane.Pic = $pic; $pane.Web = $web; $pane.Info = $info; $pane.Timer = $timer; $pane.Poll = $poll
    $pane.Job = $null; $pane.JobStart = $null; $pane.JobHead = ''
    return $pane
}

function Request-Preview($pane, [string]$path) {
    $pane.Pending = $path
    $pane.Timer.Stop(); $pane.Timer.Start()
}

# --- Scan/Move tab
$paneScan = New-PreviewPane
$split = New-Object System.Windows.Forms.SplitContainer
$split.Dock = 'Fill'; $split.Orientation = 'Vertical'; $split.FixedPanel = 'Panel2'
$split.Panel1.Controls.Add($grid)
$split.Panel2.Controls.Add($paneScan.Panel)

$tabs = New-Object System.Windows.Forms.TabControl
$tabs.Dock = 'Fill'
$tabs.Font = New-Object System.Drawing.Font('Segoe UI', 10)

$tabScan = New-Object System.Windows.Forms.TabPage
$tabScan.Text = 'Scan/Move'
$tabScan.Controls.Add($split)
$tabScan.Controls.Add($bottom)
$tabScan.Controls.Add($top)

# --- Explore tab
$tabExplore = New-Object System.Windows.Forms.TabPage
$tabExplore.Text = 'Explore'

$imgs = New-Object System.Windows.Forms.ImageList
$imgs.ColorDepth = 'Depth32Bit'
$imgs.ImageSize = New-Object System.Drawing.Size(16, 16)
$imgs.Images.Add('folder', (New-FolderBitmap 16))

$expTool = New-Object System.Windows.Forms.FlowLayoutPanel
$expTool.Dock = 'Top'; $expTool.Height = 42; $expTool.Padding = '4,4,4,0'; $expTool.WrapContents = $false
$btnUp         = New-Object System.Windows.Forms.Button; $btnUp.Text = 'Up one level'
$btnExpRefresh = New-Object System.Windows.Forms.Button; $btnExpRefresh.Text = 'Refresh'
$btnNewFolder  = New-Object System.Windows.Forms.Button; $btnNewFolder.Text = 'New folder...'
$btnRename     = New-Object System.Windows.Forms.Button; $btnRename.Text = 'Rename...'
$btnMoveTo     = New-Object System.Windows.Forms.Button; $btnMoveTo.Text = 'Move to...'
$btnCopyTo     = New-Object System.Windows.Forms.Button; $btnCopyTo.Text = 'Copy to...'
$btnExpUndo    = New-Object System.Windows.Forms.Button; $btnExpUndo.Text = 'Undo last'
$btnExpDelete  = New-Object System.Windows.Forms.Button; $btnExpDelete.Text = 'Delete...'
foreach ($b in @($btnUp, $btnExpRefresh, $btnNewFolder, $btnRename, $btnMoveTo, $btnCopyTo, $btnExpUndo, $btnExpDelete)) {
    $b.AutoSize = $true; $b.Margin = '3,3,3,3'
}
$btnMoveTo.BackColor = [System.Drawing.Color]::FromArgb(220, 240, 220)
$btnExpDelete.BackColor = [System.Drawing.Color]::FromArgb(245, 215, 215); $btnExpDelete.Margin = '24,3,3,3'
$expTool.Controls.AddRange(@($btnUp, $btnExpRefresh, $btnNewFolder, $btnRename, $btnMoveTo, $btnCopyTo, $btnExpUndo, $btnExpDelete))

$lblCrumb = New-Object System.Windows.Forms.Label
$lblCrumb.Dock = 'Top'; $lblCrumb.Height = 28; $lblCrumb.TextAlign = 'MiddleLeft'; $lblCrumb.Text = '  Maker'
$lblCrumb.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)

$lblExpStatus = New-Object System.Windows.Forms.Label
$lblExpStatus.Dock = 'Bottom'; $lblExpStatus.Height = 26; $lblExpStatus.TextAlign = 'MiddleLeft'
$lblExpStatus.Text = '  Tip: drag files onto a folder on the left to move them (hold Ctrl to copy).'

$tree = New-Object System.Windows.Forms.TreeView
$tree.Dock = 'Fill'; $tree.HideSelection = $false; $tree.AllowDrop = $true
$tree.ImageList = $imgs; $tree.ImageKey = 'folder'; $tree.SelectedImageKey = 'folder'

$lv = New-Object System.Windows.Forms.ListView
$lv.Dock = 'Fill'; $lv.View = 'Details'; $lv.FullRowSelect = $true; $lv.MultiSelect = $true; $lv.HideSelection = $false
$lv.SmallImageList = $imgs
[void]$lv.Columns.Add('Name', 320)
[void]$lv.Columns.Add('Type', 120)
[void]$lv.Columns.Add('Size', 90, 'Right')
[void]$lv.Columns.Add('Modified', 140)
$script:Sorter = $null
if ($script:PreviewOK) { try { $script:Sorter = New-Object MakerListSorter; $lv.ListViewItemSorter = $script:Sorter } catch { } }

$paneExp = New-PreviewPane
$expInner = New-Object System.Windows.Forms.SplitContainer
$expInner.Dock = 'Fill'; $expInner.Orientation = 'Vertical'; $expInner.FixedPanel = 'Panel2'
$expInner.Panel1.Controls.Add($lv)
$expInner.Panel2.Controls.Add($paneExp.Panel)

$expOuter = New-Object System.Windows.Forms.SplitContainer
$expOuter.Dock = 'Fill'; $expOuter.Orientation = 'Vertical'; $expOuter.FixedPanel = 'Panel1'
$expOuter.Panel1.Controls.Add($tree)
$expOuter.Panel2.Controls.Add($expInner)

$tabExplore.Controls.Add($expOuter)
$tabExplore.Controls.Add($lblExpStatus)
$tabExplore.Controls.Add($lblCrumb)
$tabExplore.Controls.Add($expTool)

# --- Settings tab
function Save-AllSettings {
    try {
        @{ Sources = @($lstSrc.Items); Types = @($script:EnabledTypes); Custom = @($script:CustomTypes) } |
            ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $SettingsFile -Encoding UTF8
    } catch { }
}

$tabSettings = New-Object System.Windows.Forms.TabPage
$tabSettings.Text = 'Settings'

# folders to scan (moved here from the Scan/Move tab)
$grpSrc = New-Object System.Windows.Forms.GroupBox
$grpSrc.Text = 'Folders to scan'; $grpSrc.Dock = 'Top'; $grpSrc.Height = 190; $grpSrc.Padding = '10,8,10,10'
$grpSrc.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
$btnSrcDefault = New-Object System.Windows.Forms.Button
$btnSrcDefault.Text = 'Reset to defaults'
foreach ($b in @($btnAdd, $btnRem, $btnSrcDefault)) {
    $b.AutoSize = $true; $b.MinimumSize = New-Object System.Drawing.Size(150, 32); $b.Margin = '8,2,0,4'
    $b.Font = $form.Font; $b.Anchor = 'Top,Left'
}
$srcBtns = New-Object System.Windows.Forms.FlowLayoutPanel
$srcBtns.Dock = 'Right'; $srcBtns.FlowDirection = 'TopDown'; $srcBtns.AutoSize = $true; $srcBtns.WrapContents = $false
$srcBtns.Controls.AddRange(@($btnAdd, $btnRem, $btnSrcDefault))
$lstSrc.Dock = 'Fill'; $lstSrc.Font = $form.Font; $lstSrc.IntegralHeight = $false
$grpSrc.Controls.Add($lstSrc)
$grpSrc.Controls.Add($srcBtns)

# the four file-type panels
function Set-PanelChecks($p, [string]$mode, [bool]$noSync = $false) {
    $p.Loading = $true
    try {
        for ($i = 0; $i -lt $p.Entries.Count; $i++) {
            if ($mode -eq 'default') { $on = [bool]$p.Entries[$i].Default }
            elseif ($mode -eq 'all') { $on = $true }
            elseif ($mode -eq 'none') { $on = $false }
            else { $on = $script:EnabledTypes.Contains($p.Entries[$i].Ext) }
            $p.List.SetItemChecked($i, $on)
        }
    } finally { $p.Loading = $false }
    if ($mode -eq 'default') { $p.RbDefault.Checked = $true }
    elseif ($mode -eq 'all') { $p.RbAll.Checked = $true }
    elseif ($mode -eq 'none') { $p.RbDefault.Checked = $false; $p.RbAll.Checked = $false }
    else { Update-PanelRadios $p }
    if (-not $noSync) { Sync-TypesFromPanels }
}

# Default / All light up when the ticks match them exactly; otherwise neither is selected (your own mix).
function Update-PanelRadios($p) {
    $isDef = $true; $isAll = $true
    for ($i = 0; $i -lt $p.Entries.Count; $i++) {
        $on = $p.List.GetItemChecked($i)
        if ($on -ne [bool]$p.Entries[$i].Default) { $isDef = $false }
        if (-not $on) { $isAll = $false }
    }
    $p.RbDefault.Checked = $isDef
    $p.RbAll.Checked = ($isAll -and -not $isDef)
}

function Sync-TypesFromPanels {
    $script:EnabledTypes.Clear()
    foreach ($p in $script:TypePanels) {
        $n = 0
        for ($i = 0; $i -lt $p.Entries.Count; $i++) {
            if ($p.List.GetItemChecked($i)) { [void]$script:EnabledTypes.Add($p.Entries[$i].Ext); $n++ }
        }
        $p.Count.Text = "$n of $($p.Entries.Count) selected"
    }
    Update-TypeMap
    Save-AllSettings
    Update-ScanInfo
}

function New-TypePanel([string]$title, [string]$group) {
    $p = @{ Group = $group; Loading = $false; Entries = (New-Object System.Collections.ArrayList) }
    $gb = New-Object System.Windows.Forms.GroupBox
    $gb.Text = $title; $gb.Dock = 'Fill'; $gb.Padding = '8,6,8,8'; $gb.Margin = '6,6,6,6'
    $gb.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)

    $bar = New-Object System.Windows.Forms.FlowLayoutPanel
    $bar.Dock = 'Top'; $bar.AutoSize = $true; $bar.WrapContents = $true
    $rbD = New-Object System.Windows.Forms.RadioButton; $rbD.Text = 'Default'; $rbD.AutoSize = $true; $rbD.Margin = '2,6,8,2'
    $rbA = New-Object System.Windows.Forms.RadioButton; $rbA.Text = 'All'; $rbA.AutoSize = $true; $rbA.Margin = '2,6,8,2'
    $bClr = New-Object System.Windows.Forms.Button; $bClr.Text = 'Clear All'; $bClr.AutoSize = $true; $bClr.Margin = '2,2,2,2'
    foreach ($c in @($rbD, $rbA, $bClr)) { $c.Font = $form.Font; $c.Tag = $p }
    $bar.Controls.AddRange(@($rbD, $rbA, $bClr))
    if ($group -eq 'Project') {
        $bAdd = New-Object System.Windows.Forms.Button; $bAdd.Text = 'Add type...'; $bAdd.AutoSize = $true; $bAdd.Margin = '2,2,2,2'
        $bAdd.Font = $form.Font; $bAdd.Tag = $p
        $bar.Controls.Add($bAdd)
        $bAdd.Add_Click({ try { Add-CustomType $this.Tag } catch { [System.Windows.Forms.MessageBox]::Show("Problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null } })
    }

    $clb = New-Object System.Windows.Forms.CheckedListBox
    $clb.Dock = 'Fill'; $clb.CheckOnClick = $true; $clb.IntegralHeight = $false
    $clb.Font = New-Object System.Drawing.Font('Consolas', 9.5); $clb.Tag = $p
    foreach ($c in $script:Catalog) {
        if ($c.Group -ne $group) { continue }
        [void]$p.Entries.Add($c)
        [void]$clb.Items.Add(('{0,-10}{1}   [{2}]' -f $c.Ext, $c.Desc, $c.Sub))
    }

    $cnt = New-Object System.Windows.Forms.Label
    $cnt.Dock = 'Bottom'; $cnt.Height = 22; $cnt.Font = $form.Font; $cnt.TextAlign = 'MiddleLeft'

    $gb.Controls.Add($clb)
    $gb.Controls.Add($cnt)
    $gb.Controls.Add($bar)

    $rbD.Add_Click({ Set-PanelChecks $this.Tag 'default' })
    $rbA.Add_Click({ Set-PanelChecks $this.Tag 'all' })
    $bClr.Add_Click({ Set-PanelChecks $this.Tag 'none' })
    # a hand-picked tick: update after the box has actually changed
    $clb.Add_ItemCheck({
        $q = $this.Tag
        if (-not $q.Loading) {
            [void]$form.BeginInvoke([Action]{ foreach ($pp in $script:TypePanels) { Update-PanelRadios $pp }; Sync-TypesFromPanels })
        }
    })

    $p.Box = $gb; $p.List = $clb; $p.RbDefault = $rbD; $p.RbAll = $rbA; $p.Count = $cnt
    return $p
}

function Add-CustomType($p) {
    $ext = ([Microsoft.VisualBasic.Interaction]::InputBox("File type to add (the ending after the dot), for example:  ezd   or   .lcproj", 'Add a project file type', '')).Trim().ToLower()
    if (-not $ext) { return }
    if (-not $ext.StartsWith('.')) { $ext = '.' + $ext }
    if ($ext -notmatch '^\.[a-z0-9_\-]{1,12}$') {
        [System.Windows.Forms.MessageBox]::Show('That does not look like a file type ending (letters and numbers only).', 'Maker File Sweeper') | Out-Null
        return
    }
    $existing = @($script:Catalog | Where-Object { $_.Ext -ieq $ext })
    if ($existing.Count) {
        [System.Windows.Forms.MessageBox]::Show("'$ext' is already listed on the $($existing[0].Group) panel - just tick it there.", 'Maker File Sweeper') | Out-Null
        return
    }
    $sub = ([Microsoft.VisualBasic.Interaction]::InputBox("Which project subfolder should '$ext' files go in?`n`nDesign, Laser, Print or CNC", 'Add a project file type', 'Design')).Trim()
    $match = @('Design', 'Laser', 'Print', 'CNC') | Where-Object { $_ -ieq $sub }
    if (-not $match) {
        if ($sub) { [System.Windows.Forms.MessageBox]::Show('Please answer Design, Laser, Print or CNC.', 'Maker File Sweeper') | Out-Null }
        return
    }
    $sub = @($match)[0]
    $entry = [pscustomobject]@{ Ext = $ext; Desc = 'Added by you'; Group = 'Project'; Sub = $sub; Default = $false }
    [void]$script:Catalog.Add($entry)
    [void]$script:CustomTypes.Add("$ext|$sub")
    [void]$p.Entries.Add($entry)
    $p.Loading = $true
    try { [void]$p.List.Items.Add(('{0,-10}{1}   [{2}]' -f $ext, 'Added by you', $sub), $true) } finally { $p.Loading = $false }
    Update-PanelRadios $p
    Sync-TypesFromPanels
    $p.List.TopIndex = $p.List.Items.Count - 1
}

$script:TypePanels = @(
    (New-TypePanel 'Image files' 'Image'),
    (New-TypePanel 'Audio files' 'Audio'),
    (New-TypePanel 'Document files' 'Document'),
    (New-TypePanel 'Project / app files' 'Project')
)

$typesTable = New-Object System.Windows.Forms.TableLayoutPanel
$typesTable.Dock = 'Fill'; $typesTable.ColumnCount = 4; $typesTable.RowCount = 1; $typesTable.Padding = '2,4,2,2'
for ($i = 0; $i -lt 4; $i++) { [void]$typesTable.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 25))) }
[void]$typesTable.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100)))
for ($i = 0; $i -lt 4; $i++) { $typesTable.Controls.Add($script:TypePanels[$i].Box, $i, 0) }

$lblSetNote = New-Object System.Windows.Forms.Label
$lblSetNote.Dock = 'Bottom'; $lblSetNote.Height = 28; $lblSetNote.TextAlign = 'MiddleLeft'
$lblSetNote.Text = '  Changes are saved automatically and are used on the next SCAN.  [Laser] / [Print] / [Photos] etc. = the project subfolder that type goes into.'

$lblSetTypes = New-Object System.Windows.Forms.Label
$lblSetTypes.Dock = 'Top'; $lblSetTypes.Height = 30; $lblSetTypes.TextAlign = 'MiddleLeft'
$lblSetTypes.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
$lblSetTypes.Text = '  File types to look for'

$tabSettings.Controls.Add($typesTable)
$tabSettings.Controls.Add($lblSetNote)
$tabSettings.Controls.Add($lblSetTypes)
$tabSettings.Controls.Add($grpSrc)

foreach ($p in $script:TypePanels) { Set-PanelChecks $p 'saved' $true }
Sync-TypesFromPanels

$btnSrcDefault.Add_Click({
    $lstSrc.Items.Clear()
    foreach ($s in (Get-DefaultSources)) { [void]$lstSrc.Items.Add($s) }
    Save-AllSettings; Update-ScanInfo
})

# --- make the tabs look like tabs: each its own colour, selected tab solid, hand cursor over them
$script:TabColors = @(
    [System.Drawing.Color]::FromArgb(45, 115, 200),    # Scan/Move  - blue
    [System.Drawing.Color]::FromArgb(40, 145, 85),     # Explore    - green
    [System.Drawing.Color]::FromArgb(205, 125, 25)     # Settings   - amber
)
$script:TabTints = @(
    [System.Drawing.Color]::FromArgb(238, 245, 253),
    [System.Drawing.Color]::FromArgb(237, 248, 241),
    [System.Drawing.Color]::FromArgb(253, 247, 236)
)
$tabFont = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
$tabs.DrawMode = 'OwnerDrawFixed'
$tabs.SizeMode = 'Fixed'
$tabs.ItemSize = New-Object System.Drawing.Size(190, 40)
$tabs.ShowToolTips = $true
$tabScan.ToolTipText = 'Find scattered maker files and move them into C:\Maker'
$tabExplore.ToolTipText = 'Browse, move, copy, rename and delete inside C:\Maker'
$tabSettings.ToolTipText = 'Folders to scan and file types to look for'
$pages = @($tabScan, $tabExplore, $tabSettings)
for ($i = 0; $i -lt $pages.Count; $i++) {
    $pages[$i].UseVisualStyleBackColor = $false
    $pages[$i].BackColor = $script:TabTints[$i]
    $pages[$i].Cursor = [System.Windows.Forms.Cursors]::Default
}
$tabs.Add_DrawItem({
    param($s, $e)
    $i = $e.Index
    $c = $script:TabColors[$i % 3]
    $sel = ($i -eq $tabs.SelectedIndex)
    $r = $e.Bounds
    if ($sel) {
        $bg = $c; $fg = [System.Drawing.Color]::White
    } else {
        $bg = [System.Drawing.Color]::FromArgb([int]($c.R * 0.18 + 255 * 0.82), [int]($c.G * 0.18 + 255 * 0.82), [int]($c.B * 0.18 + 255 * 0.82))
        $fg = $c
    }
    $b = New-Object System.Drawing.SolidBrush($bg)
    $e.Graphics.FillRectangle($b, $r)
    $b.Dispose()
    $pen = New-Object System.Drawing.Pen($c, 2)
    $e.Graphics.DrawRectangle($pen, $r.X + 1, $r.Y + 1, $r.Width - 3, $r.Height - 3)
    $pen.Dispose()
    $text = $tabs.TabPages[$i].Text
    if ($sel) { $text = '>  ' + $text + '  <' }
    [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $text, $tabFont, $r, $fg,
        [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, SingleLine')
})
$tabs.Add_MouseMove({
    param($s, $e)
    $over = $false
    for ($i = 0; $i -lt $tabs.TabCount; $i++) { if ($tabs.GetTabRect($i).Contains($e.Location)) { $over = $true } }
    if ($over) { $tabs.Cursor = [System.Windows.Forms.Cursors]::Hand } else { $tabs.Cursor = [System.Windows.Forms.Cursors]::Default }
})
$tabs.Add_MouseLeave({ $tabs.Cursor = [System.Windows.Forms.Cursors]::Default })

$tabs.TabPages.AddRange(@($tabScan, $tabExplore, $tabSettings))
$form.Controls.Add($tabs)

function Set-Status($text) { $lblStatus.Text = $text; [System.Windows.Forms.Application]::DoEvents() }

function Refresh-Projects {
    $keep = $cmbProj.SelectedItem
    $cmbProj.Items.Clear()
    [void]$cmbProj.Items.Add($LibraryLabel)
    foreach ($p in (Get-Projects)) { [void]$cmbProj.Items.Add($p) }
    if ($keep -and $cmbProj.Items.Contains($keep)) { $cmbProj.SelectedItem = $keep }
    elseif ($cmbProj.Items.Count -gt 1) { $cmbProj.SelectedIndex = 1 }
    else { $cmbProj.SelectedIndex = 0 }
}

function Get-Destination($row, [string]$project) {
    $name = $row['File']; $sub = $row['Goes in']
    if ($project -eq $LibraryLabel) {
        $parent = Split-Path -Parent $row['FullPath']
        if ($parent.TrimEnd('\') -ieq ([string]$row['Root']).TrimEnd('\')) { $folder = $sub }   # loose file in Downloads etc.
        else { $folder = Split-Path -Leaf $parent }                                              # keep download packs together
        return (Join-Path (Join-Path $LibraryDir $folder) $name)
    }
    return (Join-Path (Join-Path (Join-Path $ProjectsDir $project) $sub) $name)
}

function Update-ClashNotes {
    $targets = @{}
    foreach ($r in $table.Rows) {
        $d = [string]$r['Destination']
        if ($d) { if ($targets.ContainsKey($d)) { $targets[$d]++ } else { $targets[$d] = 1 } }
    }
    foreach ($r in $table.Rows) {
        $notes = ([string]$r['Notes']) -replace '(; )?NAME CLASH[^;]*', ''
        $d = [string]$r['Destination']
        if ($d) {
            if (Test-Path -LiteralPath $d) { $notes = ($notes + '; NAME CLASH: a different file already has this name there').TrimStart('; ') }
            elseif ($targets[$d] -gt 1) { $notes = ($notes + '; NAME CLASH: another file in this plan has the same name').TrimStart('; ') }
        }
        $r['Notes'] = $notes
    }
}

# ------------------------------------------------------------------ scan
$script:Scanning = $false
$script:StopScan = $false

function Invoke-Scan {
    $script:Scanning = $true; $script:StopScan = $false
    $btnScan.Text = 'STOP'
    try {
        $table.Rows.Clear()
        $recents = Get-LightBurnRecents
        $found = New-Object System.Collections.ArrayList
        $n = 0
        $neverN = 0

        foreach ($src in $lstSrc.Items) {
            if ($script:StopScan) { break }
            if (-not (Test-Path -LiteralPath $src)) { continue }
            Set-Status "Scanning $src ..."
            Get-ChildItem -LiteralPath $src -Recurse -File -Force -ErrorAction SilentlyContinue | ForEach-Object {
                if ($script:StopScan) { return }
                $n++
                if ($n % 200 -eq 0) { Set-Status "Scanning $src ...  ($n files looked at)" }
                $ext = $_.Extension.ToLower()
                if ($TypeMap.ContainsKey($ext) -and -not (Test-Excluded $_.FullName)) {
                    if (Test-Ignored $_.FullName) { $neverN++ }
                    else { [void]$found.Add([pscustomobject]@{ Item = $_; Root = $src; Cloud = (Test-CloudOnly $_) }) }
                }
            }
        }

        # Only files whose size matches something can be duplicates, so only those get their contents read.
        # Online-only (cloud) files are never read: that would make OneDrive download every one of them.
        $local = @($found | Where-Object { -not $_.Cloud })
        $sizes = @{}
        foreach ($f in $local) { if ($sizes.ContainsKey($f.Item.Length)) { $sizes[$f.Item.Length]++ } else { $sizes[$f.Item.Length] = 1 } }

        Set-Status 'Checking C:\Maker for files you already have...'
        $makerHashes = @{}
        $makerSizes = @{}
        if (-not $script:StopScan -and (Test-Path -LiteralPath $MakerRoot)) {
            foreach ($mf in @(Get-ChildItem -LiteralPath $MakerRoot -Recurse -File -Force -ErrorAction SilentlyContinue |
                    Where-Object { $_.FullName -notlike '*\.stversions\*' -and $sizes.ContainsKey($_.Length) -and -not (Test-CloudOnly $_) })) {
                if ($script:StopScan) { break }
                [System.Windows.Forms.Application]::DoEvents()
                $makerSizes[$mf.Length] = $true
                try { $makerHashes[(Get-FileHash -LiteralPath $mf.FullName -Algorithm SHA256).Hash] = $mf.FullName } catch { }
            }
        }

        $toHash = @($local | Where-Object { $sizes[$_.Item.Length] -gt 1 -or $makerSizes.ContainsKey($_.Item.Length) })
        $hashOf = @{}
        $i = 0
        foreach ($f in $toHash) {
            if ($script:StopScan) { break }
            $i++
            if ($i % 5 -eq 0) { Set-Status "Checking for duplicates... $i of $($toHash.Count)" }
            [System.Windows.Forms.Application]::DoEvents()
            try { $hashOf[$f.Item.FullName] = (Get-FileHash -LiteralPath $f.Item.FullName -Algorithm SHA256).Hash } catch { }
        }
        $dupCount = @{}
        foreach ($h in $hashOf.Values) { if ($dupCount.ContainsKey($h)) { $dupCount[$h]++ } else { $dupCount[$h] = 1 } }

        $hidden = 0; $cloudN = 0
        $table.BeginLoadData()
        foreach ($f in $found) {
            $it = $f.Item
            $notes = @()
            $h = $hashOf[$it.FullName]
            $inMaker = ($h -and $makerHashes.ContainsKey($h))
            if ($inMaker) {
                if ($chkHideDup.Checked) { $hidden++; continue }
                $notes += 'Already in Maker'
            }
            if ($f.Cloud) { $notes += 'Online-only (cloud) - downloads when moved'; $cloudN++ }
            if ($h -and $dupCount[$h] -gt 1) { $notes += "Duplicate ($($dupCount[$h]) identical copies)" }
            if ($recents.Contains($it.FullName)) { $notes += 'In LightBurn Recent Files' }

            $row = $table.NewRow()
            $row['Include']  = $true
            $row['File']     = $it.Name
            $row['Type']     = $it.Extension.ToLower().TrimStart('.')
            $row['Goes in']  = $TypeMap[$it.Extension.ToLower()]
            $row['Size KB']  = [math]::Round($it.Length / 1KB, 0)
            $row['Modified'] = $it.LastWriteTime
            $row['Found in'] = $it.DirectoryName
            $row['Notes']    = ($notes -join '; ')
            $row['Destination'] = ''
            $row['FullPath'] = $it.FullName
            $row['Root']     = $f.Root
            $table.Rows.Add($row)
        }
        $table.EndLoadData()

        $msg = "Found $($table.Rows.Count) maker files."
        if ($hidden) { $msg += "  ($hidden more are already in C:\Maker and are hidden.)" }
        if ($neverN) { $msg += "  ($neverN on your 'Never show again' list were skipped.)" }
        if ($cloudN) { $msg += "  $cloudN are online-only in the cloud (not downloaded, so not checked for duplicates)." }
        if ($script:StopScan) { $msg = "Scan STOPPED early - the list may be incomplete.  " + $msg }
        else { $msg += '  Highlight rows (Ctrl/Shift-click), pick a project, click Assign.' }
        Set-Status $msg
    } catch {
        [System.Windows.Forms.MessageBox]::Show("Scan problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null
    } finally {
        $script:Scanning = $false
        $btnScan.Text = 'SCAN'
    }
}

# ------------------------------------------------------------------ moving
function Write-Log($batchId, $action, $from, $to, $result) {
    $line = '"{0}","{1}","{2}","{3}","{4}","{5}"' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $batchId, $action,
            ($from -replace '"','""'), ($to -replace '"','""'), ($result -replace '"','""')
    if (-not (Test-Path -LiteralPath $LogFile)) { Set-Content -LiteralPath $LogFile -Value '"Time","Batch","Action","From","To","Result"' -Encoding UTF8 }
    Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
}

function Test-LightBurnRunning { return [bool](Get-Process -Name 'LightBurn' -ErrorAction SilentlyContinue) }

function Wait-LightBurnClosed([string]$why) {
    while (Test-LightBurnRunning) {
        $r = [System.Windows.Forms.MessageBox]::Show(
            "LightBurn is open.`n`n$why`n`nSave your work and close LightBurn, then click Retry.`nClick Cancel to stop without doing anything.",
            'Maker File Sweeper', 'RetryCancel', 'Warning')
        if ($r -ne 'Retry') { return $false }
    }
    return $true
}

# Rewrites old paths to new paths inside LightBurn's settings (only while LightBurn is closed).
function Update-LightBurnRecents($pairs) {
    if (-not $pairs -or -not (Test-Path -LiteralPath $LBPrefs)) { return 0 }
    $bytes  = [System.IO.File]::ReadAllBytes($LBPrefs)
    $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    $text   = [System.IO.File]::ReadAllText($LBPrefs)
    $count  = 0
    foreach ($p in $pairs) {
        if ($p.IsDir) {   # a whole folder moved: update every recent file inside it
            $old = '"' + ($p.From -replace '\\', '/') + '/'
            $new = '"' + ($p.To   -replace '\\', '/') + '/'
        } else {
            $old = '"' + ($p.From -replace '\\', '/') + '"'
            $new = '"' + ($p.To   -replace '\\', '/') + '"'
        }
        $rx  = New-Object System.Text.RegularExpressions.Regex ([regex]::Escape($old)), 'IgnoreCase'
        $n   = $rx.Matches($text).Count
        if ($n -gt 0) { $text = $rx.Replace($text, $new.Replace('$', '$$')); $count += $n }
    }
    if ($count -gt 0) {
        Copy-Item -LiteralPath $LBPrefs -Destination ($LBPrefs + '.sweeper-backup') -Force
        [System.IO.File]::WriteAllText($LBPrefs, $text, (New-Object System.Text.UTF8Encoding($hasBom)))
    }
    return $count
}

# Creates the destination folder; a brand-new project gets the full standard set of subfolders.
function New-DestinationFolder([string]$dir) {
    if ($dir.StartsWith($ProjectsDir + '\', [StringComparison]::OrdinalIgnoreCase)) {
        $rest = $dir.Substring($ProjectsDir.Length + 1)
        $projRoot = Join-Path $ProjectsDir ($rest.Split('\')[0])
        if (-not (Test-Path -LiteralPath $projRoot)) {
            foreach ($s in $StdSubs) { New-Item -ItemType Directory -Path (Join-Path $projRoot $s) -Force | Out-Null }
        }
    }
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
}

function Invoke-Move {
    $rows = @($table.DefaultView | ForEach-Object { $_.Row } | Where-Object { $_['Include'] -and ([string]$_['Destination']) -and ([string]$_['Notes']) -notmatch 'NAME CLASH' })
    if ($rows.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show('Nothing to move yet. Highlight rows, pick a project and click Assign first.', 'Maker File Sweeper') | Out-Null
        return
    }
    $copy = $chkCopy.Checked
    if ($copy) { $verb = 'Copy' } else { $verb = 'Move' }

    $lbCount = @($rows | Where-Object { ([string]$_['Notes']) -match 'LightBurn' }).Count
    if (-not $copy -and $lbCount -gt 0) {
        if (-not (Wait-LightBurnClosed "$lbCount of these files are in LightBurn's Recent Files list. The list can only be updated while LightBurn is closed.")) { return }
    }

    $ok = [System.Windows.Forms.MessageBox]::Show("$verb $($rows.Count) file(s) into C:\Maker?`n`nNothing will be overwritten, and 'Undo last batch' can put them back.",
            'Maker File Sweeper', 'YesNo', 'Question')
    if ($ok -ne 'Yes') { return }

    $btnMove.Enabled = $false
    $batchId  = Get-Date -Format 'yyyyMMdd-HHmmss'
    $done     = New-Object System.Collections.ArrayList
    $doneRows = New-Object System.Collections.ArrayList
    $errors   = New-Object System.Collections.ArrayList
    $i = 0
    foreach ($r in $rows) {
        $i++
        $src = [string]$r['FullPath']; $dst = [string]$r['Destination']
        Set-Status "$verb $i of $($rows.Count): $($r['File'])"
        try {
            if (-not (Test-Path -LiteralPath $src)) { throw 'the file is no longer there' }
            if (Test-Path -LiteralPath $dst)       { throw 'a file with that name is already at the destination' }
            New-DestinationFolder (Split-Path -Parent $dst)
            $len = (Get-Item -LiteralPath $src -Force).Length
            if ($copy) { Copy-Item -LiteralPath $src -Destination $dst -ErrorAction Stop }
            else       { Move-Item -LiteralPath $src -Destination $dst -ErrorAction Stop }
            if (-not (Test-Path -LiteralPath $dst) -or (Get-Item -LiteralPath $dst -Force).Length -ne $len) { throw 'size check failed after transfer' }
            [void]$done.Add([pscustomobject]@{ Action = $verb; From = $src; To = $dst })
            [void]$doneRows.Add($r)
            Write-Log $batchId $verb $src $dst 'OK'
        } catch {
            $msg = $_.Exception.Message
            if ($msg -match 'being used by another process') { $msg = 'the file is open in another program' }
            [void]$errors.Add("$($r['File']): $msg")
            Write-Log $batchId $verb $src $dst "FAILED: $msg"
        }
    }

    $lbFixed = 0
    if (-not $copy -and $done.Count -gt 0) {
        try { $lbFixed = Update-LightBurnRecents $done } catch { [void]$errors.Add("LightBurn Recent Files could not be updated: $($_.Exception.Message)") }
    }
    if ($done.Count -gt 0) {
        @{ Batch = $batchId; Time = (Get-Date -Format 'yyyy-MM-dd HH:mm'); Items = @($done) } |
            ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $BatchFile -Encoding UTF8
    }
    foreach ($r in $doneRows) { $r.Delete() }
    $table.AcceptChanges()
    $btnMove.Enabled = $true
    Refresh-Projects

    $summary = "$($done.Count) file(s) done ($($verb.ToLower()))."
    if ($lbFixed -eq 1) { $summary += "`nLightBurn Recent Files updated: 1 entry." }
    elseif ($lbFixed -gt 1) { $summary += "`nLightBurn Recent Files updated: $lbFixed entries." }
    if ($errors.Count) { $summary += "`n`n$($errors.Count) file(s) were skipped:`n" + (($errors | Select-Object -First 15) -join "`n") }
    if ($errors.Count -gt 15) { $summary += "`n...see move-log.csv for the rest." }
    Set-Status ($summary -replace "`n", '  ')
    [System.Windows.Forms.MessageBox]::Show($summary, 'Maker File Sweeper') | Out-Null
}

function Invoke-Undo {
    if (-not (Test-Path -LiteralPath $BatchFile)) {
        [System.Windows.Forms.MessageBox]::Show('There is nothing to undo.', 'Maker File Sweeper') | Out-Null
        return
    }
    $b = Get-Content -LiteralPath $BatchFile -Raw | ConvertFrom-Json
    $items = @($b.Items)
    $ok = [System.Windows.Forms.MessageBox]::Show("Undo the batch from $($b.Time)?`n`n$($items.Count) item(s) will be put back where they came from.`n(Copies are sent to the Recycle Bin; the originals were never touched.)",
            'Maker File Sweeper', 'YesNo', 'Question')
    if ($ok -ne 'Yes') { return }
    if (@($items | Where-Object { $_.Action -eq 'Move' }).Count -gt 0) {
        if (-not (Wait-LightBurnClosed "Undo also changes LightBurn's Recent Files list back, which needs LightBurn closed.")) { return }
    }

    $back   = New-Object System.Collections.ArrayList
    $errors = New-Object System.Collections.ArrayList
    $undoId = 'undo-' + $b.Batch
    [array]::Reverse($items)
    foreach ($it in $items) {
        try {
            if (-not (Test-Path -LiteralPath $it.To)) { throw 'it is no longer in C:\Maker' }
            if ($it.Action -eq 'Copy') {
                if (Test-Path -LiteralPath $it.To -PathType Container) {
                    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($it.To, 'OnlyErrorDialogs', 'SendToRecycleBin')
                } else {
                    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($it.To, 'OnlyErrorDialogs', 'SendToRecycleBin')
                }
                Write-Log $undoId 'Undo copy (to Recycle Bin)' $it.To '' 'OK'
            } else {
                if (Test-Path -LiteralPath $it.From) { throw 'something else is now at the original location' }
                $parent = Split-Path -Parent $it.From
                if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
                Move-Item -LiteralPath $it.To -Destination $it.From -ErrorAction Stop
                [void]$back.Add([pscustomobject]@{ From = $it.To; To = $it.From; IsDir = (Test-Path -LiteralPath $it.From -PathType Container) })
                Write-Log $undoId 'Undo move' $it.To $it.From 'OK'
            }
        } catch {
            [void]$errors.Add("$(Split-Path -Leaf $it.To): $($_.Exception.Message)")
            Write-Log $undoId 'Undo' $it.To $it.From "FAILED: $($_.Exception.Message)"
        }
    }
    try { [void](Update-LightBurnRecents $back) } catch { }
    Remove-Item -LiteralPath $BatchFile -Force
    $msg = "Undo finished: $($items.Count - $errors.Count) of $($items.Count) item(s) put back."
    if ($errors.Count) { $msg += "`n`nCould not undo:`n" + (($errors | Select-Object -First 15) -join "`n") }
    $msg += "`n`nOn the Scan/Move tab, click SCAN to refresh the list."
    [System.Windows.Forms.MessageBox]::Show($msg, 'Maker File Sweeper') | Out-Null
    Set-Status 'Undo finished. Click SCAN to refresh the list.'
}

function Invoke-DeleteOne {
    $sel = @($grid.SelectedRows)
    if ($sel.Count -ne 1) {
        [System.Windows.Forms.MessageBox]::Show("Select exactly ONE row to delete (you have $($sel.Count) selected).", 'Maker File Sweeper') | Out-Null
        return
    }
    $r = $sel[0].DataBoundItem.Row
    $path = [string]$r['FullPath']
    if (-not (Test-Path -LiteralPath $path)) {
        [System.Windows.Forms.MessageBox]::Show("That file is no longer there:`n$path", 'Maker File Sweeper') | Out-Null
        $r.Delete(); $table.AcceptChanges(); return
    }
    $info = Get-Item -LiteralPath $path -Force
    $extra = ''
    if (([string]$r['Notes']) -match 'Duplicate') { $extra += "`n`nNote: $($r['Notes'])" }
    if (([string]$r['Notes']) -match 'LightBurn') { $extra += "`n`nWARNING: this file is in LightBurn's Recent Files list." }
    $ans = [System.Windows.Forms.MessageBox]::Show(
        "Delete this file?`n`n$($info.Name)`nin $($info.DirectoryName)`n`nSize: $([math]::Round($info.Length / 1KB, 0)) KB   Modified: $($info.LastWriteTime.ToString('yyyy-MM-dd HH:mm'))$extra`n`nIt goes to the Recycle Bin, so you can still restore it from there.",
        'Confirm delete', 'YesNo', 'Warning', 'Button2')
    if ($ans -ne 'Yes') { Set-Status 'Delete cancelled.'; return }
    try {
        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($path, 'OnlyErrorDialogs', 'SendToRecycleBin')
        Write-Log ('delete-' + (Get-Date -Format 'yyyyMMdd-HHmmss')) 'Delete (to Recycle Bin)' $path '' 'OK'
        $r.Delete(); $table.AcceptChanges()
        Set-Status "Sent to Recycle Bin: $($info.Name)"
    } catch {
        Write-Log ('delete-' + (Get-Date -Format 'yyyyMMdd-HHmmss')) 'Delete' $path '' "FAILED: $($_.Exception.Message)"
        [System.Windows.Forms.MessageBox]::Show("Could not delete:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null
    }
}

# Shows or hides image rows. Hidden rows are left out of Preview plan and MOVE NOW.
function Apply-ImageFilter {
    if ($chkImages.Checked) { $table.DefaultView.RowFilter = '' }
    else { $table.DefaultView.RowFilter = "[Goes in] <> 'Photos'" }
    $shown = $table.DefaultView.Count
    $hidden = $table.Rows.Count - $shown
    if ($hidden -gt 0) { Set-Status "Showing $shown files. $hidden image(s) hidden - they won't be moved while hidden." }
}

# ------------------------------------------------------------------ preview
function Set-PaneImage($pane, $bmp, [bool]$small) {
    $old = $pane.Pic.Image
    $pane.Pic.Image = $bmp
    if ($small) { $pane.Pic.SizeMode = 'CenterImage' } else { $pane.Pic.SizeMode = 'Zoom' }
    if ($old) { $old.Dispose() }
}

function Show-PreviewIn($pane, [string]$path) {
    if (-not $path -or $path -eq $pane.Path) { return }
    $pane.Path = $path
    if (-not (Test-Path -LiteralPath $path)) {
        $pane.Web.Visible = $false; $pane.Pic.Visible = $true; Set-PaneImage $pane $null $false
        $pane.Info.Text = "Not found:`n$path"; return
    }
    $fi = Get-Item -LiteralPath $path -Force

    if ($fi.PSIsContainer) {
        $pane.Web.Visible = $false; $pane.Pic.Visible = $true
        $nd = @(Get-ChildItem -LiteralPath $path -Directory -Force -ErrorAction SilentlyContinue | Where-Object { -not $_.Name.StartsWith('.') }).Count
        $nf = @(Get-ChildItem -LiteralPath $path -File -Force -ErrorAction SilentlyContinue | Where-Object { -not $_.Name.StartsWith('.') }).Count
        Set-PaneImage $pane (New-FolderBitmap 128) $true
        $pane.Info.Text = "$($fi.Name)`nFolder: $nd subfolder(s), $nf file(s)`nmodified $($fi.LastWriteTime.ToString('yyyy-MM-dd HH:mm'))"
        return
    }

    $head = "$($fi.Name)`n$('{0:N0}' -f [math]::Ceiling($fi.Length / 1KB)) KB   -   modified $($fi.LastWriteTime.ToString('yyyy-MM-dd HH:mm'))"
    if (Test-CloudOnly $fi) {
        $pane.Job = $null; $pane.Poll.Stop()
        $pane.Web.Visible = $false; $pane.Pic.Visible = $true
        Set-PaneImage $pane (New-CloudBitmap 128) $true
        $pane.Info.Text = "$head`nOnline-only (stored in the cloud, not on this PC). No preview, so it isn't downloaded. 'Open file' will download it."
        return
    }
    $pane.Info.Text = "$head`nLoading preview..."

    if ($fi.Extension -ieq '.svg') {
        Set-PaneImage $pane $null $false
        $uri = ([System.Uri]$fi.FullName).AbsoluteUri
        $page = '<!DOCTYPE html><html><head><meta http-equiv="X-UA-Compatible" content="IE=edge"></head>' +
                '<body style="margin:0;background:#fff;overflow:hidden">' +
                '<img src="' + $uri + '" style="width:100%;height:96vh"></body></html>'
        [System.IO.File]::WriteAllText($pane.Html, $page, [System.Text.Encoding]::UTF8)
        $pane.Pic.Visible = $false; $pane.Web.Visible = $true
        $pane.Web.Navigate($pane.Html)
        $pane.Info.Text = "$head`nSVG drawing"
        return
    }

    $pane.Web.Visible = $false; $pane.Pic.Visible = $true
    if (-not $script:PreviewOK) {
        $pane.Info.Text = "$head`nPreviews unavailable on this PC: $script:PreviewErr"
        return
    }
    # The picture is built on a background thread; Complete-PreviewJob shows it when it's ready.
    $pane.Job = New-Object PreviewJob($fi.FullName, 512)
    $pane.JobStart = Get-Date
    $pane.JobHead = $head
    $pane.Poll.Start()
}

function Complete-PreviewJob($pane) {
    $job = $pane.Job
    if (-not $job) { $pane.Poll.Stop(); return }
    if ($job.Done) {
        $pane.Poll.Stop(); $pane.Job = $null
        if ($job.Path -ne $pane.Path) { if ($job.Result) { $job.Result.Dispose() }; return }   # user already moved on
        Set-PaneImage $pane $job.Result $job.Small
        $pane.Info.Text = "$($pane.JobHead)`n$($job.Info)"
    } elseif (((Get-Date) - $pane.JobStart).TotalSeconds -gt 20) {
        $pane.Poll.Stop(); $pane.Job = $null
        $pane.Info.Text = "$($pane.JobHead)`nPreview is taking too long (the file may be downloading or very large) - skipped."
    }
}

$script:SuppressPreview = $false
$grid.Add_SelectionChanged({
    if ($script:SuppressPreview) { return }
    $r = $grid.CurrentRow
    if ($r -and $r.DataBoundItem) { Request-Preview $paneScan ([string]$r.DataBoundItem.Row['FullPath']) }
})

# ------------------------------------------------------------------ explore tab
$script:ExpDir = $MakerRoot
$script:DropNode = $null
$script:ExpSized = $false

# Everything in the Explore tab is locked to C:\Maker and below.
function Test-InMaker([string]$p) {
    if (-not $p) { return $false }
    try { $full = [System.IO.Path]::GetFullPath($p).TrimEnd('\') } catch { return $false }
    return (($full -ieq $MakerRoot) -or $full.StartsWith($MakerRoot + '\', [StringComparison]::OrdinalIgnoreCase))
}

function Test-ShowItem($item) {
    return (-not $item.Name.StartsWith('.')) -and (-not ($item.Attributes -band [System.IO.FileAttributes]::Hidden))
}

function Fill-Node($node) {
    $node.Nodes.Clear()
    $dirs = @(Get-ChildItem -LiteralPath ([string]$node.Tag) -Directory -Force -ErrorAction SilentlyContinue |
              Where-Object { Test-ShowItem $_ } | Sort-Object Name)
    foreach ($d in $dirs) {
        $n = New-Object System.Windows.Forms.TreeNode($d.Name)
        $n.Tag = $d.FullName; $n.ImageKey = 'folder'; $n.SelectedImageKey = 'folder'
        $sub = @(Get-ChildItem -LiteralPath $d.FullName -Directory -Force -ErrorAction SilentlyContinue |
                 Where-Object { Test-ShowItem $_ } | Select-Object -First 1)
        if ($sub.Count -gt 0) {
            $dummy = New-Object System.Windows.Forms.TreeNode('...')
            $dummy.Tag = '__dummy'
            [void]$n.Nodes.Add($dummy)
        }
        [void]$node.Nodes.Add($n)
    }
}

function Ensure-Filled($node) {
    if ($node.Nodes.Count -eq 1 -and [string]$node.Nodes[0].Tag -eq '__dummy') { Fill-Node $node }
}

function New-MakerTree($tv) {
    $tv.BeginUpdate()
    $tv.Nodes.Clear()
    $root = New-Object System.Windows.Forms.TreeNode('Maker')
    $root.Tag = $MakerRoot; $root.ImageKey = 'folder'; $root.SelectedImageKey = 'folder'
    [void]$tv.Nodes.Add($root)
    Fill-Node $root
    $root.Expand()
    $tv.EndUpdate()
}

function Find-TreeNode($tv, [string]$path) {
    $node = $tv.Nodes[0]
    if (-not (Test-InMaker $path)) { return $node }
    $rel = [System.IO.Path]::GetFullPath($path).TrimEnd('\').Substring($MakerRoot.Length).Trim('\')
    if ($rel) {
        foreach ($part in $rel.Split('\')) {
            Ensure-Filled $node
            $node.Expand()
            $next = $null
            foreach ($c in $node.Nodes) { if ($c.Text -ieq $part) { $next = $c; break } }
            if (-not $next) { break }
            $node = $next
        }
    }
    return $node
}

function Get-IconKey($fi) {
    $key = $fi.Extension.ToLower()
    if (-not $key) { $key = '(none)' }
    if (Test-CloudOnly $fi) {
        if (-not $imgs.Images.ContainsKey('cloud')) { $imgs.Images.Add('cloud', (New-CloudBitmap 16)) }
        return 'cloud'
    }
    if (-not $imgs.Images.ContainsKey($key)) {
        try { $imgs.Images.Add($key, ([System.Drawing.Icon]::ExtractAssociatedIcon($fi.FullName)).ToBitmap()) } catch { return '' }
    }
    return $key
}

function Show-Folder([string]$dir) {
    if (-not (Test-InMaker $dir) -or -not (Test-Path -LiteralPath $dir -PathType Container)) { $dir = $MakerRoot }
    $dir = [System.IO.Path]::GetFullPath($dir).TrimEnd('\')
    $script:ExpDir = $dir
    $lblCrumb.Text = '  Maker' + $dir.Substring($MakerRoot.Length)
    $btnUp.Enabled = ($dir -ine $MakerRoot)
    $lv.BeginUpdate()
    $lv.Items.Clear()
    $nd = 0; $nf = 0
    foreach ($it in @(Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue | Where-Object { Test-ShowItem $_ })) {
        if ($it.PSIsContainer) {
            $li = New-Object System.Windows.Forms.ListViewItem($it.Name, 'folder')
            [void]$li.SubItems.Add('File folder')
            $s = $li.SubItems.Add(''); $s.Tag = [long]-1
            $nd++
        } else {
            $li = New-Object System.Windows.Forms.ListViewItem($it.Name, (Get-IconKey $it))
            [void]$li.SubItems.Add(($it.Extension.TrimStart('.').ToUpper() + ' file'))
            $s = $li.SubItems.Add(('{0:N0} KB' -f [math]::Ceiling($it.Length / 1KB))); $s.Tag = [long]$it.Length
            $nf++
        }
        $m = $li.SubItems.Add($it.LastWriteTime.ToString('yyyy-MM-dd HH:mm')); $m.Tag = [long]$it.LastWriteTime.Ticks
        $li.Tag = $it.FullName
        [void]$lv.Items.Add($li)
    }
    if ($script:Sorter) { $lv.Sort() }
    $lv.EndUpdate()
    $lblExpStatus.Text = "  $nd folder(s), $nf file(s).   Tip: drag items onto a folder on the left to move them (hold Ctrl to copy)."
}

function Go-To([string]$dir) {
    if (-not (Test-InMaker $dir)) { $dir = $MakerRoot }
    $n = Find-TreeNode $tree $dir
    if ($tree.SelectedNode -eq $n) { Show-Folder ([string]$n.Tag) } else { $tree.SelectedNode = $n }
}

function Refresh-Explore {
    if (-not (Test-Path -LiteralPath $MakerRoot)) { $lblCrumb.Text = '  C:\Maker was not found on this PC'; return }
    $cur = $script:ExpDir
    while ($cur -and (Test-InMaker $cur) -and -not (Test-Path -LiteralPath $cur -PathType Container)) { $cur = Split-Path -Parent $cur }
    if (-not (Test-InMaker $cur)) { $cur = $MakerRoot }
    New-MakerTree $tree
    Go-To $cur
}

function Get-FreeName([string]$dest) {
    if (-not (Test-Path -LiteralPath $dest)) { return $dest }
    $dir = Split-Path -Parent $dest; $leaf = Split-Path -Leaf $dest
    if (Test-Path -LiteralPath $dest -PathType Container) { $base = $leaf; $ext = '' }
    else { $base = [System.IO.Path]::GetFileNameWithoutExtension($leaf); $ext = [System.IO.Path]::GetExtension($leaf) }
    $n = 1
    do {
        if ($n -eq 1) { $cand = "$base - Copy$ext" } else { $cand = "$base - Copy ($n)$ext" }
        $p = Join-Path $dir $cand; $n++
    } while (Test-Path -LiteralPath $p)
    return $p
}

function Test-TouchesLightBurn([string[]]$paths) {
    foreach ($p in $paths) {
        if ((Test-Path -LiteralPath $p -PathType Container) -or ($p -match '\.lbrn2?$')) { return $true }
    }
    return $false
}

function Save-Batch($done) {
    @{ Batch = (Get-Date -Format 'yyyyMMdd-HHmmss'); Time = (Get-Date -Format 'yyyy-MM-dd HH:mm'); Items = @($done) } |
        ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $BatchFile -Encoding UTF8
}

function Invoke-ExploreTransfer([string[]]$paths, [string]$target, [bool]$copy) {
    if (-not $paths -or $paths.Count -eq 0) { return }
    if (-not (Test-InMaker $target) -or -not (Test-Path -LiteralPath $target -PathType Container)) {
        [System.Windows.Forms.MessageBox]::Show('The destination must be a folder inside C:\Maker.', 'Maker File Sweeper') | Out-Null
        return
    }
    $target = [System.IO.Path]::GetFullPath($target).TrimEnd('\')
    if ($copy) { $verb = 'Copy' } else { $verb = 'Move' }
    $ok = [System.Windows.Forms.MessageBox]::Show("$verb $($paths.Count) item(s) to:`n`nMaker$($target.Substring($MakerRoot.Length))",
            'Maker File Sweeper', 'YesNo', 'Question')
    if ($ok -ne 'Yes') { return }
    if (-not $copy -and (Test-TouchesLightBurn $paths)) {
        if (-not (Wait-LightBurnClosed "Moving LightBurn files (or folders that may hold them) also updates LightBurn's Recent Files list, which needs LightBurn closed.")) { return }
    }
    $batchId = 'explore-' + (Get-Date -Format 'yyyyMMdd-HHmmss')
    $done = New-Object System.Collections.ArrayList
    $errors = New-Object System.Collections.ArrayList
    foreach ($src in $paths) {
        $name = Split-Path -Leaf $src
        try {
            if (-not (Test-InMaker $src) -or -not (Test-Path -LiteralPath $src)) { throw 'it is not inside C:\Maker any more' }
            $src = [System.IO.Path]::GetFullPath($src).TrimEnd('\')
            $isDir = Test-Path -LiteralPath $src -PathType Container
            if ($isDir -and (($target -ieq $src) -or $target.StartsWith($src + '\', [StringComparison]::OrdinalIgnoreCase))) {
                throw 'a folder cannot be put inside itself'
            }
            $dest = Join-Path $target $name
            if ($copy) {
                $dest = Get-FreeName $dest
                Copy-Item -LiteralPath $src -Destination $dest -Recurse -ErrorAction Stop
            } else {
                if ((Split-Path -Parent $src) -ieq $target) { throw 'it is already in that folder' }
                if (Test-Path -LiteralPath $dest) { throw 'something with that name is already there' }
                Move-Item -LiteralPath $src -Destination $dest -ErrorAction Stop
            }
            [void]$done.Add([pscustomobject]@{ Action = $verb; From = $src; To = $dest; IsDir = $isDir })
            Write-Log $batchId $verb $src $dest 'OK'
        } catch {
            $msg = $_.Exception.Message
            if ($msg -match 'being used by another process') { $msg = 'it is open in another program' }
            [void]$errors.Add("${name}: $msg")
            Write-Log $batchId $verb $src $target "FAILED: $msg"
        }
    }
    $lbFixed = 0
    if (-not $copy -and $done.Count -gt 0) { try { $lbFixed = Update-LightBurnRecents $done } catch { } }
    if ($done.Count -gt 0) { Save-Batch $done }
    Refresh-Explore
    $summary = "$($done.Count) item(s) done ($($verb.ToLower()))."
    if ($lbFixed -gt 0) { $summary += "  LightBurn Recent Files updated." }
    $lblExpStatus.Text = "  $summary  'Undo last' can reverse it."
    if ($errors.Count) {
        [System.Windows.Forms.MessageBox]::Show("$summary`n`n$($errors.Count) item(s) skipped:`n" + (($errors | Select-Object -First 15) -join "`n"), 'Maker File Sweeper') | Out-Null
    }
}

function Select-MakerFolder([string]$title) {
    $f = New-Object System.Windows.Forms.Form
    $f.Text = $title; $f.Size = New-Object System.Drawing.Size(460, 600); $f.StartPosition = 'CenterParent'
    $f.MinimizeBox = $false; $f.MaximizeBox = $false; $f.Font = $form.Font
    $tv = New-Object System.Windows.Forms.TreeView
    $tv.Dock = 'Fill'; $tv.HideSelection = $false; $tv.ImageList = $imgs; $tv.ImageKey = 'folder'; $tv.SelectedImageKey = 'folder'
    $tv.Add_BeforeExpand({ param($s, $e) Ensure-Filled $e.Node })
    $pn = New-Object System.Windows.Forms.FlowLayoutPanel
    $pn.Dock = 'Bottom'; $pn.Height = 46; $pn.FlowDirection = 'RightToLeft'; $pn.Padding = '6,6,6,6'
    $bc = New-Object System.Windows.Forms.Button; $bc.Text = 'Cancel'; $bc.DialogResult = 'Cancel'; $bc.AutoSize = $true
    $bo = New-Object System.Windows.Forms.Button; $bo.Text = 'OK'; $bo.DialogResult = 'OK'; $bo.AutoSize = $true
    $pn.Controls.AddRange(@($bc, $bo))
    $f.AcceptButton = $bo; $f.CancelButton = $bc
    $f.Controls.Add($tv); $f.Controls.Add($pn)
    New-MakerTree $tv
    $tv.SelectedNode = Find-TreeNode $tv $script:ExpDir
    $res = $f.ShowDialog($form)
    $sel = $null
    if ($res -eq 'OK' -and $tv.SelectedNode) { $sel = [string]$tv.SelectedNode.Tag }
    $f.Dispose()
    return $sel
}

function Get-SelectedPaths { return ,@($lv.SelectedItems | ForEach-Object { [string]$_.Tag }) }

function Invoke-ExploreMoveCopy([bool]$copy) {
    $paths = Get-SelectedPaths
    if ($paths.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show('Select one or more files or folders in the list first.', 'Maker File Sweeper') | Out-Null
        return
    }
    if ($copy) { $t = Select-MakerFolder 'Copy to which folder?' } else { $t = Select-MakerFolder 'Move to which folder?' }
    if ($t) { Invoke-ExploreTransfer $paths $t $copy }
}

function Test-BadName([string]$n) {
    return (-not $n) -or ($n.IndexOfAny([System.IO.Path]::GetInvalidFileNameChars()) -ge 0) -or $n.StartsWith('.') -or ($n.Trim('.', ' ') -eq '')
}

function Invoke-ExploreRename {
    $paths = Get-SelectedPaths
    if ($paths.Count -ne 1) {
        [System.Windows.Forms.MessageBox]::Show('Select exactly one file or folder to rename.', 'Maker File Sweeper') | Out-Null
        return
    }
    $src = $paths[0]; $old = Split-Path -Leaf $src
    $new = ([Microsoft.VisualBasic.Interaction]::InputBox('New name:', 'Rename', $old)).Trim()
    if (-not $new -or $new -ceq $old) { return }
    if (Test-BadName $new) {
        [System.Windows.Forms.MessageBox]::Show('That name has characters Windows does not allow.', 'Maker File Sweeper') | Out-Null
        return
    }
    $isDir = Test-Path -LiteralPath $src -PathType Container
    if (-not $isDir -and ([System.IO.Path]::GetExtension($new) -ine [System.IO.Path]::GetExtension($old))) {
        $a = [System.Windows.Forms.MessageBox]::Show("The file type ending is changing from '$([System.IO.Path]::GetExtension($old))' to '$([System.IO.Path]::GetExtension($new))'. Programs may not open it afterwards.`n`nRename anyway?",
                'Maker File Sweeper', 'YesNo', 'Warning')
        if ($a -ne 'Yes') { return }
    }
    $dest = Join-Path (Split-Path -Parent $src) $new
    if ((Test-Path -LiteralPath $dest) -and ($new -ine $old)) {
        [System.Windows.Forms.MessageBox]::Show('Something with that name is already in this folder.', 'Maker File Sweeper') | Out-Null
        return
    }
    if ((Test-TouchesLightBurn @($src)) -and -not (Wait-LightBurnClosed "Renaming updates LightBurn's Recent Files list, which needs LightBurn closed.")) { return }
    $batchId = 'rename-' + (Get-Date -Format 'yyyyMMdd-HHmmss')
    try {
        if ($new -ieq $old) {            # only the capital letters change: go via a temporary name
            $tmp = $src + '.renaming'
            Move-Item -LiteralPath $src -Destination $tmp -ErrorAction Stop
            Move-Item -LiteralPath $tmp -Destination $dest -ErrorAction Stop
        } else {
            Move-Item -LiteralPath $src -Destination $dest -ErrorAction Stop
        }
        Write-Log $batchId 'Rename' $src $dest 'OK'
        $item = [pscustomobject]@{ Action = 'Move'; From = $src; To = $dest; IsDir = $isDir }
        try { [void](Update-LightBurnRecents @($item)) } catch { }
        Save-Batch @($item)
        Refresh-Explore
        $lblExpStatus.Text = "  Renamed to '$new'.  'Undo last' can reverse it."
    } catch {
        $msg = $_.Exception.Message
        if ($msg -match 'being used by another process') { $msg = 'it is open in another program' }
        Write-Log $batchId 'Rename' $src $dest "FAILED: $msg"
        [System.Windows.Forms.MessageBox]::Show("Could not rename: $msg", 'Maker File Sweeper') | Out-Null
    }
}

function Invoke-ExploreNewFolder {
    $name = ([Microsoft.VisualBasic.Interaction]::InputBox("New folder inside:`nMaker$($script:ExpDir.Substring($MakerRoot.Length))`n`nName:", 'New folder', '')).Trim()
    if (-not $name) { return }
    if (Test-BadName $name) {
        [System.Windows.Forms.MessageBox]::Show('That name has characters Windows does not allow.', 'Maker File Sweeper') | Out-Null
        return
    }
    $p = Join-Path $script:ExpDir $name
    if (Test-Path -LiteralPath $p) {
        [System.Windows.Forms.MessageBox]::Show('Something with that name is already here.', 'Maker File Sweeper') | Out-Null
        return
    }
    New-Item -ItemType Directory -Path $p -Force | Out-Null
    Write-Log ('newfolder-' + (Get-Date -Format 'yyyyMMdd-HHmmss')) 'New folder' '' $p 'OK'
    Refresh-Explore
}

function Invoke-ExploreDelete([string]$treePath) {
    # What gets deleted: the folder picked in the tree (when called from the tree), otherwise the item
    # highlighted in the list, otherwise the folder currently open in the tree.
    if ($treePath) { $paths = @($treePath) }
    else {
        $paths = Get-SelectedPaths
        if ($paths.Count -eq 0 -and $tree.SelectedNode) { $paths = @([string]$tree.SelectedNode.Tag) }
    }
    if ($paths.Count -ne 1) {
        [System.Windows.Forms.MessageBox]::Show("Select ONE file or folder to delete (you have $($paths.Count) selected).", 'Maker File Sweeper') | Out-Null
        return
    }
    if ([System.IO.Path]::GetFullPath($paths[0]).TrimEnd('\') -ieq $MakerRoot) {
        [System.Windows.Forms.MessageBox]::Show('The Maker folder itself cannot be deleted. Pick a folder or file inside it.', 'Maker File Sweeper') | Out-Null
        return
    }
    $p = $paths[0]
    if (-not (Test-InMaker $p) -or -not (Test-Path -LiteralPath $p)) { Refresh-Explore; return }
    $full = [System.IO.Path]::GetFullPath($p).TrimEnd('\')
    if ((Split-Path -Parent $full) -ieq $MakerRoot) {
        [System.Windows.Forms.MessageBox]::Show("'$(Split-Path -Leaf $full)' is one of the main Maker folders and can't be deleted here.", 'Maker File Sweeper') | Out-Null
        return
    }
    $fi = Get-Item -LiteralPath $full -Force
    $where = 'Maker' + (Split-Path -Parent $full).Substring($MakerRoot.Length)
    if ($fi.PSIsContainer) {
        $all = @(Get-ChildItem -LiteralPath $full -Recurse -Force -ErrorAction SilentlyContinue)
        $nf = @($all | Where-Object { -not $_.PSIsContainer }).Count
        $nd = $all.Count - $nf
        $lbn = @($all | Where-Object { $_.Name -match '\.lbrn2?$' }).Count
        $what = "the FOLDER`n`n$($fi.Name)`nin $where`n`nand everything inside it: $nf file(s) in $nd subfolder(s)."
        if ($lbn) { $what += "`n`nIt holds $lbn LightBurn file(s)." }
    } else {
        $what = "this file?`n`n$($fi.Name)`nin $where`n`nSize: $('{0:N0}' -f [math]::Ceiling($fi.Length / 1KB)) KB   Modified: $($fi.LastWriteTime.ToString('yyyy-MM-dd HH:mm'))"
    }
    $ans = [System.Windows.Forms.MessageBox]::Show("Delete $what`n`nIt goes to the Recycle Bin, so you can still restore it from there.",
            'Confirm delete', 'YesNo', 'Warning', 'Button2')
    if ($ans -ne 'Yes') { $lblExpStatus.Text = '  Delete cancelled.'; return }
    $id = 'delete-' + (Get-Date -Format 'yyyyMMdd-HHmmss')
    try {
        if ($fi.PSIsContainer) { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($full, 'OnlyErrorDialogs', 'SendToRecycleBin') }
        else { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($full, 'OnlyErrorDialogs', 'SendToRecycleBin') }
        Write-Log $id 'Delete (to Recycle Bin)' $full '' 'OK'
        Refresh-Explore
        $lblExpStatus.Text = "  Sent to Recycle Bin: $($fi.Name)"
    } catch {
        $msg = $_.Exception.Message
        if ($msg -match 'being used by another process') { $msg = 'it (or something inside it) is open in another program' }
        Write-Log $id 'Delete' $full '' "FAILED: $msg"
        [System.Windows.Forms.MessageBox]::Show("Could not delete: $msg", 'Maker File Sweeper') | Out-Null
    }
}

function Clear-DropHighlight {
    if ($script:DropNode) { $script:DropNode.BackColor = [System.Drawing.Color]::Empty; $script:DropNode = $null }
}

# --- explore events
$tree.Add_BeforeExpand({ param($s, $e) Ensure-Filled $e.Node })
$tree.Add_KeyDown({
    param($s, $e)
    if ($e.KeyCode -eq 'Delete' -and $tree.SelectedNode) { Invoke-ExploreDelete ([string]$tree.SelectedNode.Tag); $e.Handled = $true }
})
# right-click a folder in the tree to select it (so Delete / Rename act on it)
$tree.Add_NodeMouseClick({ param($s, $e) if ($e.Button -eq 'Right') { $tree.SelectedNode = $e.Node } })
$tree.Add_AfterSelect({ param($s, $e) if ($e.Node) { Show-Folder ([string]$e.Node.Tag) } })

$lv.Add_SelectedIndexChanged({
    if ($lv.SelectedItems.Count -ge 1) { Request-Preview $paneExp ([string]$lv.SelectedItems[0].Tag) }
})
$lv.Add_DoubleClick({
    if ($lv.SelectedItems.Count -ne 1) { return }
    $p = [string]$lv.SelectedItems[0].Tag
    if (Test-Path -LiteralPath $p -PathType Container) { Go-To $p }
    else { try { Start-Process -FilePath $p } catch { } }
})
$lv.Add_KeyDown({
    param($s, $e)
    if ($e.KeyCode -eq 'F2') { Invoke-ExploreRename; $e.Handled = $true }
    elseif ($e.KeyCode -eq 'Delete') { Invoke-ExploreDelete; $e.Handled = $true }
    elseif ($e.KeyCode -eq 'Back') { $btnUp.PerformClick(); $e.Handled = $true }
    elseif ($e.KeyCode -eq 'F5') { Refresh-Explore; $e.Handled = $true }
    elseif ($e.Control -and $e.KeyCode -eq 'A') { foreach ($i in $lv.Items) { $i.Selected = $true }; $e.Handled = $true }
})
$lv.Add_ColumnClick({
    param($s, $e)
    if (-not $script:Sorter) { return }
    if ($script:Sorter.Column -eq $e.Column) { $script:Sorter.Desc = -not $script:Sorter.Desc }
    else { $script:Sorter.Column = $e.Column; $script:Sorter.Desc = $false }
    $lv.Sort()
})

# drag from the list, drop on a folder in the tree (Ctrl = copy)
$lv.Add_ItemDrag({
    param($s, $e)
    $paths = Get-SelectedPaths
    if ($paths.Count -gt 0) {
        $data = New-Object System.Windows.Forms.DataObject('MakerPaths', [string[]]$paths)
        [void]$lv.DoDragDrop($data, [System.Windows.Forms.DragDropEffects]'Move, Copy')
    }
})
$tree.Add_DragOver({
    param($s, $e)
    if (-not $e.Data.GetDataPresent('MakerPaths')) { $e.Effect = 'None'; return }
    $pt = $tree.PointToClient((New-Object System.Drawing.Point($e.X, $e.Y)))
    $n = $tree.GetNodeAt($pt)
    if (-not $n) { Clear-DropHighlight; $e.Effect = 'None'; return }
    if ($script:DropNode -ne $n) {
        Clear-DropHighlight
        $n.BackColor = [System.Drawing.Color]::LightSkyBlue
        $script:DropNode = $n
    }
    if (($e.KeyState -band 8) -eq 8) { $e.Effect = 'Copy' } else { $e.Effect = 'Move' }
})
$tree.Add_DragLeave({ Clear-DropHighlight })
$tree.Add_DragDrop({
    param($s, $e)
    $n = $script:DropNode
    Clear-DropHighlight
    if (-not $n) { return }
    $paths = [string[]]$e.Data.GetData('MakerPaths')
    $copy = ($e.Effect -eq [System.Windows.Forms.DragDropEffects]::Copy)
    Invoke-ExploreTransfer $paths ([string]$n.Tag) $copy
})

$btnUp.Add_Click({
    $p = Split-Path -Parent $script:ExpDir
    if (Test-InMaker $p) { Go-To $p }
})
$btnExpRefresh.Add_Click({ Refresh-Explore })
$btnNewFolder.Add_Click({ try { Invoke-ExploreNewFolder } catch { [System.Windows.Forms.MessageBox]::Show("Problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null } })
$btnRename.Add_Click({ try { Invoke-ExploreRename } catch { [System.Windows.Forms.MessageBox]::Show("Problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null } })
$btnMoveTo.Add_Click({ try { Invoke-ExploreMoveCopy $false } catch { [System.Windows.Forms.MessageBox]::Show("Problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null } })
$btnCopyTo.Add_Click({ try { Invoke-ExploreMoveCopy $true } catch { [System.Windows.Forms.MessageBox]::Show("Problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null } })
$btnExpDelete.Add_Click({ try { Invoke-ExploreDelete } catch { [System.Windows.Forms.MessageBox]::Show("Delete problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null } })
$btnExpUndo.Add_Click({ try { Invoke-Undo; Refresh-Explore } catch { [System.Windows.Forms.MessageBox]::Show("Undo problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null } })

$tabs.Add_SelectedIndexChanged({
    if ($tabs.SelectedTab -eq $tabExplore) {
        if (-not $script:ExpSized) {
            try {
                $expOuter.SplitterDistance = 260
                $expInner.SplitterDistance = [Math]::Max(300, $expInner.Width - 430)
            } catch { }
            $script:ExpSized = $true
        }
        Refresh-Explore
    }
})

# ------------------------------------------------------------------ events
$btnAdd.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Pick a folder to scan for maker files'
    if ($dlg.ShowDialog() -eq 'OK' -and -not $lstSrc.Items.Contains($dlg.SelectedPath)) {
        if ($dlg.SelectedPath.StartsWith($MakerRoot, [StringComparison]::OrdinalIgnoreCase)) {
            [System.Windows.Forms.MessageBox]::Show('That folder is inside C:\Maker, which is already organized.', 'Maker File Sweeper') | Out-Null
            return
        }
        [void]$lstSrc.Items.Add($dlg.SelectedPath); Save-AllSettings; Update-ScanInfo
    }
})
$btnRem.Add_Click({
    if ($lstSrc.SelectedIndex -ge 0) { $lstSrc.Items.RemoveAt($lstSrc.SelectedIndex); Save-AllSettings; Update-ScanInfo }
})
# Takes highlighted rows off the list only. The files themselves are not moved, changed or deleted.
function Invoke-RemoveFromList {
    $rows = @($grid.SelectedRows | ForEach-Object { $_.DataBoundItem.Row })
    if ($rows.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show('Highlight the rows you want to take off the list first (Ctrl-click or Shift-click for several).', 'Maker File Sweeper') | Out-Null
        return
    }
    $script:SuppressPreview = $true
    try {
        foreach ($r in $rows) { $r.Delete() }
        $table.AcceptChanges()
        $grid.ClearSelection(); $grid.CurrentCell = $null
    } finally { $script:SuppressPreview = $false }
    Set-Status "Took $($rows.Count) file(s) off the list - the files themselves were not touched. $($table.DefaultView.Count) left in the list. (SCAN again to bring everything back.)"
}

function Invoke-NeverShow([bool]$wholeFolders) {
    $rows = @($grid.SelectedRows | ForEach-Object { $_.DataBoundItem.Row })
    if ($rows.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show('Highlight the rows you never want to see again first.', 'Maker File Sweeper') | Out-Null
        return
    }
    if ($wholeFolders) {
        $folders = @($rows | ForEach-Object { Split-Path -Parent ([string]$_['FullPath']) } | Sort-Object -Unique)
        $affected = @($table.Rows | Where-Object {
            $p = [string]$_['FullPath']
            @($folders | Where-Object { $p.StartsWith($_ + '\', [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
        })
        $list = (($folders | Select-Object -First 10) -join "`n")
        if ($folders.Count -gt 10) { $list += "`n...and $($folders.Count - 10) more" }
        $ans = [System.Windows.Forms.MessageBox]::Show("Never show anything from these folders (and their subfolders) again?`n`n$list`n`n$($affected.Count) file(s) in the current list will disappear. The files themselves are not touched, and you can undo this with 'Never show again... > Manage hidden items'.",
                'Maker File Sweeper', 'YesNo', 'Question')
        if ($ans -ne 'Yes') { return }
        foreach ($d in $folders) {
            $d = $d.TrimEnd('\')
            if (-not ($script:Ignore.Folders | Where-Object { $_ -ieq $d })) { [void]$script:Ignore.Folders.Add($d) }
        }
        $script:SuppressPreview = $true
        try { foreach ($r in $affected) { $r.Delete() } } finally { $script:SuppressPreview = $false }
        $gone = $affected.Count
    } else {
        $script:SuppressPreview = $true
        try { foreach ($r in $rows) { [void]$script:Ignore.Files.Add([string]$r['FullPath']); $r.Delete() } } finally { $script:SuppressPreview = $false }
        $gone = $rows.Count
    }
    $script:SuppressPreview = $true
    try { $table.AcceptChanges(); $grid.ClearSelection(); $grid.CurrentCell = $null } finally { $script:SuppressPreview = $false }
    Save-Ignore
    Set-Status "$gone file(s) won't be shown again (the files themselves were not touched). Undo with 'Never show again... > Manage hidden items'."
}

function Show-IgnoreManager {
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'Never-show list'; $f.Size = New-Object System.Drawing.Size(820, 520); $f.StartPosition = 'CenterParent'
    $f.Font = $form.Font; $f.MinimizeBox = $false
    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Dock = 'Top'; $lbl.Height = 44; $lbl.Padding = '6,6,6,0'
    $lbl.Text = 'These files and folders are skipped when you SCAN. Select any you want to see again and click "Show again". (Ctrl/Shift-click for several.)'
    $lb = New-Object System.Windows.Forms.ListBox
    $lb.Dock = 'Fill'; $lb.SelectionMode = 'MultiExtended'; $lb.HorizontalScrollbar = $true
    foreach ($d in ($script:Ignore.Folders | Sort-Object)) { [void]$lb.Items.Add("[Folder]  $d") }
    foreach ($p in ($script:Ignore.Files | Sort-Object))   { [void]$lb.Items.Add("[File]    $p") }
    $pn = New-Object System.Windows.Forms.FlowLayoutPanel
    $pn.Dock = 'Bottom'; $pn.Height = 46; $pn.FlowDirection = 'RightToLeft'; $pn.Padding = '6,6,6,6'
    $bClose = New-Object System.Windows.Forms.Button; $bClose.Text = 'Close'; $bClose.AutoSize = $true; $bClose.DialogResult = 'OK'
    $bShow  = New-Object System.Windows.Forms.Button; $bShow.Text = 'Show again'; $bShow.AutoSize = $true
    $bAll   = New-Object System.Windows.Forms.Button; $bAll.Text = 'Clear the whole list'; $bAll.AutoSize = $true
    $pn.Controls.AddRange(@($bClose, $bShow, $bAll))
    $bShow.Add_Click({
        foreach ($item in @($lb.SelectedItems)) {
            $t = [string]$item
            if ($t.StartsWith('[Folder]')) {
                $d = $t.Substring(8).Trim()
                foreach ($x in @($script:Ignore.Folders | Where-Object { $_ -ieq $d })) { $script:Ignore.Folders.Remove($x) }
            } else {
                [void]$script:Ignore.Files.Remove($t.Substring(6).Trim())
            }
            $lb.Items.Remove($item)
        }
        Save-Ignore
    })
    $bAll.Add_Click({
        if ([System.Windows.Forms.MessageBox]::Show('Show everything again (empty the never-show list)?', 'Maker File Sweeper', 'YesNo', 'Question') -eq 'Yes') {
            $script:Ignore.Files.Clear(); $script:Ignore.Folders.Clear(); $lb.Items.Clear(); Save-Ignore
        }
    })
    $f.AcceptButton = $bClose
    $f.Controls.Add($lb); $f.Controls.Add($pn); $f.Controls.Add($lbl)
    [void]$f.ShowDialog($form)
    $f.Dispose()
    Set-Status 'Never-show list updated. Click SCAN to refresh the list.'
}

$neverMenu = New-Object System.Windows.Forms.ContextMenuStrip
$miNeverFiles   = $neverMenu.Items.Add('Never show these files again')
$miNeverFolders = $neverMenu.Items.Add('Never show anything in these files'' folders again')
[void]$neverMenu.Items.Add('-')
$miNeverManage  = $neverMenu.Items.Add('Manage hidden items...')
$miNeverFiles.Add_Click({ try { Invoke-NeverShow $false } catch { [System.Windows.Forms.MessageBox]::Show("Problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null } })
$miNeverFolders.Add_Click({ try { Invoke-NeverShow $true } catch { [System.Windows.Forms.MessageBox]::Show("Problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null } })
$miNeverManage.Add_Click({ try { Show-IgnoreManager } catch { [System.Windows.Forms.MessageBox]::Show("Problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null } })
$btnNever.Add_Click({ $neverMenu.Show($btnNever, 0, $btnNever.Height) })

$btnHideRows.Add_Click({ try { Invoke-RemoveFromList } catch { [System.Windows.Forms.MessageBox]::Show("Problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null } })
$btnScan.Add_Click({ if ($script:Scanning) { $script:StopScan = $true; Set-Status 'Stopping...' } else { Invoke-Scan; Apply-ImageFilter } })
$chkImages.Add_CheckedChanged({ Apply-ImageFilter })
$btnMove.Add_Click({ try { Invoke-Move } catch { $btnMove.Enabled = $true; [System.Windows.Forms.MessageBox]::Show("Move problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null } })
$btnDelete.Add_Click({ try { Invoke-DeleteOne } catch { [System.Windows.Forms.MessageBox]::Show("Delete problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null } })
$btnUndo.Add_Click({ try { Invoke-Undo } catch { [System.Windows.Forms.MessageBox]::Show("Undo problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null } })

$btnNewProj.Add_Click({
    $name = [Microsoft.VisualBasic.Interaction]::InputBox('Name for the new project folder:', 'New project', '')
    $name = $name.Trim()
    if (-not $name) { return }
    if ($name.IndexOfAny([System.IO.Path]::GetInvalidFileNameChars()) -ge 0) {
        [System.Windows.Forms.MessageBox]::Show('That name has characters Windows does not allow in folder names.', 'Maker File Sweeper') | Out-Null
        return
    }
    # The folder (with Design/Laser/Print/CNC/Photos) is created when files are moved into it.
    if (-not $cmbProj.Items.Contains($name)) { [void]$cmbProj.Items.Add($name) }
    $cmbProj.SelectedItem = $name
    Set-Status "Project '$name' added. Its folder will be created when you move files into it."
})

$btnAssign.Add_Click({
    $proj = [string]$cmbProj.SelectedItem
    if (-not $proj) { return }
    $n = 0
    foreach ($gr in $grid.SelectedRows) {
        $r = $gr.DataBoundItem.Row
        $r['Destination'] = Get-Destination $r $proj
        $n++
    }
    Update-ClashNotes
    Set-Status "Assigned $n file(s) to $proj."
})

$btnClear.Add_Click({
    foreach ($gr in $grid.SelectedRows) { $gr.DataBoundItem.Row['Destination'] = '' }
    Update-ClashNotes
})

$btnPlan.Add_Click({
    $sb = New-Object System.Text.StringBuilder
    $moves = 0; $skips = 0
    foreach ($r in @($table.DefaultView | ForEach-Object { $_.Row })) {
        if (-not $r['Include'] -or -not $r['Destination']) { continue }
        if (([string]$r['Notes']) -match 'NAME CLASH') { $skips++; [void]$sb.AppendLine("SKIP (name clash): $($r['FullPath'])"); continue }
        $moves++
        [void]$sb.AppendLine("$($r['FullPath'])")
        [void]$sb.AppendLine("     -->  $($r['Destination'])")
        if (([string]$r['Notes']) -match 'LightBurn') { [void]$sb.AppendLine('     (LightBurn Recent Files would be updated to the new location)') }
        [void]$sb.AppendLine('')
    }
    $head = "PREVIEW - nothing has been moved yet. Click MOVE NOW to do it.`r`n$moves file(s) would move, $skips skipped.`r`n`r`n"
    $pf = New-Object System.Windows.Forms.Form
    $pf.Text = 'Plan preview'; $pf.Size = '1000,650'; $pf.StartPosition = 'CenterParent'
    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Multiline = $true; $tb.ReadOnly = $true; $tb.ScrollBars = 'Both'; $tb.WordWrap = $false
    $tb.Dock = 'Fill'; $tb.Font = New-Object System.Drawing.Font('Consolas', 9.5)
    $tb.Text = $head + $sb.ToString()
    $pf.Controls.Add($tb)
    [void]$pf.ShowDialog($form)
})

$btnCsv.Add_Click({
    $dlg = New-Object System.Windows.Forms.SaveFileDialog
    $dlg.Filter = 'CSV file (*.csv)|*.csv'
    $dlg.FileName = "Maker files on $env:COMPUTERNAME $(Get-Date -Format 'yyyy-MM-dd').csv"
    if ($dlg.ShowDialog() -eq 'OK') {
        $table.Rows | Select-Object 'File','Type','Goes in','Size KB','Modified','Found in','Notes','Destination' |
            Export-Csv -LiteralPath $dlg.FileName -NoTypeInformation -Encoding UTF8
        Set-Status "Saved list to $($dlg.FileName)"
    }
})

$form.Add_Shown({
    Refresh-Projects
    Update-ScanInfo
    # make the top bar tall enough for the SCAN button at any Windows display scaling
    $need = $topButtons.PreferredSize.Height + $top.Padding.Top + $top.Padding.Bottom + 4
    if ($top.Height -lt $need) { $top.Height = $need }
    try { $split.SplitterDistance = [Math]::Max(400, $split.Width - 430) } catch { }
    if (-not $script:PreviewOK) {
        foreach ($pn in @($paneScan, $paneExp)) { $pn.Info.Text = "Previews could not start on this PC:`n$script:PreviewErr" }
    }
    $form.Activate()
})

try { [void]$form.ShowDialog() }
catch { [System.Windows.Forms.MessageBox]::Show("Maker File Sweeper hit a problem:`n$($_.Exception.Message)", 'Maker File Sweeper') | Out-Null }
