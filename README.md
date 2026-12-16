# Maker File Sweeper

**A free Windows app for makers whose files are scattered everywhere.**

If you run lasers, 3D printers, a CNC router or vinyl cutters, your project files probably end up all over the place. LightBurn files sit on the desktop, STLs pile up in Downloads, G-code is wherever Fusion last saved it, and you have a different mess on every computer. Maker File Sweeper finds those files, shows you what each one is, and moves them into one tidy folder system: **`C:\Maker`**, organized by project.

Pair it with [Syncthing](https://syncthing.net/) (free) and that folder stays identical on every PC in your house and shop, and on your phone. A file you save on the shop laptop is then already on the house desktop.

It was built by a hobbyist, for hobbyists, to make a multi-machine maker setup fit like a glove. It's shared here in case it helps you do the same.

---

## What it does

### Scan/Move tab
- **Scans** your Desktop, Downloads, Documents and Pictures (plus any folders you add) for maker files.
- **Suggests where each file belongs** in a project: LightBurn files → `Laser`, STL/3MF → `Print`, G-code → `CNC`, SVG/DXF/xTool → `Design`, photos → `Photos`.
- **Flags duplicates** (by file content, not just name), files already in `C:\Maker`, and files in LightBurn's *Recent Files* list.
- **MOVE NOW** moves the files into the project you pick. It never overwrites, checks each file arrived intact, logs every move, and **Undo last batch** puts everything back.
- **Copy instead of move**, for old USB sticks and backups.
- **Remove from list** tidies the list without touching files, and **Never show again** permanently skips files (or whole folders, like purchased SVG packs) on future scans. Manage that list any time.
- **OneDrive-friendly:** online-only cloud files are listed but never downloaded during a scan or preview.
- **Keeps LightBurn's Recent Files working.** After a move, LightBurn's recent list points to the new location. A backup of LightBurn's settings is kept.

### Explore tab
- A file-explorer view **locked to `C:\Maker`**, so you can't wander off into the rest of the PC.
- Move, copy, rename, delete and create folders, using buttons or **drag-and-drop** (hold **Ctrl** to copy).
- Deleted items go to the **Recycle Bin**. The main Maker folders are protected.

### Settings tab
- **Folders to scan:** add, remove, or reset to the defaults (Desktop, Downloads, Documents, Pictures).
- **File types to look for**, in four panels: **Images**, **Audio**, **Documents** and **Project / app files** (LightBurn, xTool, Silhouette, Fusion, slicer and CNC formats and more). Each panel has **Default**, **All** and **Clear All**, and the Project panel has **Add type...** for anything not listed. Each type shows which project subfolder it goes into.
- Settings are saved automatically.

### Preview pane (Scan/Move and Explore tabs)
Click a file and see it, without opening another program:

| File type | Preview |
|---|---|
| LightBurn `.lbrn` `.lbrn2`, xTool `.xcs` `.xs` | The thumbnail saved inside the project |
| `.stl` `.obj` `.3mf` | Shaded 3D view (or the slicer's plate picture) |
| CNC G-code `.nc` `.tap` `.ngc` | Toolpath seen from above, with rapid moves dashed |
| Printer `.gcode` | Slicer thumbnail, or the toolpath |
| `.dxf` | The drawing, including arcs and curves |
| `.svg` | The vector drawing |
| `.jpg` `.png` `.gif` `.bmp` `.tif` | The picture |
| Others (`.f3d`, `.step`, `.studio3`, `.blend`, `.pdf`...) | Whatever thumbnail Windows can make, or the file's icon |

### Project Folders helper (optional)
A tiny background helper. Make a new folder in `C:\Maker\01_Projects` and it automatically gets `Design`, `Laser`, `Print`, `CNC` and `Photos` subfolders.

---

## The folder system

```
C:\Maker\
  00_Inbox\            downloads and incoming files that haven't been sorted yet
  01_Projects\
    Model-T-Bank\      one folder per project...
      Design\  Laser\  Print\  CNC\  Photos\
  02_Library\          reusable stuff: purchased SVG packs, fonts, clip art
  03_Machine-Settings\ LightBurn libraries, slicer profiles, machine backups
  99_Archive\          finished or retired projects
```

**The habit that makes it work:** save your own work straight into its project folder, so it never needs moving. Only downloads and incoming files go through `00_Inbox`.

---

## Install

**Requirements:** Windows 10 or 11. Nothing else; it uses PowerShell, which is built into Windows. No administrator rights are needed.

1. On this page, click the green **Code** button, then **Download ZIP**.
2. **Before unzipping:** right-click the ZIP, choose **Properties**, tick **Unblock** if it's there, and click **OK**.
3. Unzip it anywhere, open the folder, and double-click **`Install-MakerSweeper.cmd`**.
   *If Windows shows "Windows protected your PC", click **More info** → **Run anyway**. It appears for any downloaded script.*
4. Open **Maker File Sweeper** from your Desktop or Start menu.

The installer creates `C:\Maker` and its folders (it won't touch anything already there), adds shortcuts, and offers to install the Project Folders helper.

**👉 For the full walkthrough, including syncing every PC and your phone with Syncthing, see [INSTALL.md](INSTALL.md).**

To remove it, double-click **`Uninstall-MakerSweeper.cmd`**. Your `C:\Maker` files are never touched.

---

## Good to know

- **Try it on a few spare files first.** Make a test project, move a couple of copies into it, then use **Undo last batch**.
- **Close LightBurn** before moving LightBurn files. The app asks you to, because LightBurn's Recent Files list can only be updated while LightBurn is closed.
- Every move, copy, rename and delete is recorded in `move-log.csv` (in `%LOCALAPPDATA%\Programs\MakerSweeper`), which opens in any spreadsheet program.
- The Maker folder is fixed at `C:\Maker`. To use another location, change `$MakerRoot` near the top of `app\MakerSweeper.ps1`.
- This is a personal hobby project, shared as-is. It has been used on one maker's setup, not tested on every kind of PC. Keep a backup of anything precious, and use [Issues](../../issues) to report problems.

## Credits & related projects

- [Syncthing](https://syncthing.net/) ([source](https://github.com/syncthing/syncthing)): free, private, peer-to-peer file sync between your own devices.
- [Syncthing Windows Setup](https://github.com/Bill-Stewart/SyncthingWindowsSetup): the easy Windows installer for Syncthing, by Bill Stewart.
- [Syncthing-Fork](https://github.com/researchxxl/syncthing-android): Syncthing for Android phones.

## License

[Apache License 2.0](LICENSE): free to use, change and share.
