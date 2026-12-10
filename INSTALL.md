# Step-by-step setup guide

This guide sets up the whole system, one step at a time:

1. **Install Maker File Sweeper** on your main PC
2. **Sync `C:\Maker` across all your PCs** with Syncthing (free)
3. **Add your phone** (optional)
4. **Keep an off-site backup** (recommended)
5. **Point your programs at `C:\Maker`**
6. **Do your first sweep**

Only have one PC? Do steps 1, 5 and 6 and skip the rest.

---

## 1. Install Maker File Sweeper

1. On the [main repository page](README.md), click the green **Code** button, then **Download ZIP**.
2. Right-click the downloaded ZIP, choose **Properties**, tick **Unblock** (if you see it), and click **OK**.
3. Unzip it, open the folder and double-click **`Install-MakerSweeper.cmd`**.
   - If you see **"Windows protected your PC"**, click **More info** → **Run anyway**.
4. The installer:
   - copies the program into `%LOCALAPPDATA%\Programs\MakerSweeper`
   - creates `C:\Maker` with `00_Inbox`, `01_Projects`, `02_Library`, `03_Machine-Settings` and `99_Archive` (existing folders are left alone)
   - adds **Maker File Sweeper** shortcuts to your Desktop and Start menu
   - asks whether to install the **Project Folders helper**. Answer **Y** on *one* PC only; see the note in step 2.

Install the app on every PC whose stray files you want to sweep.

---

## 2. Sync `C:\Maker` across your PCs with Syncthing

[Syncthing](https://syncthing.net/) keeps a folder identical on several computers, straight over your home network. There's no cloud account and no storage limit beyond your own drives. Because the folder has the **same path (`C:\Maker`) on every PC**, a program's *Recent Files* list works on every machine.

### 2a. Install Syncthing on your first PC

1. Download the installer from **[Syncthing Windows Setup](https://github.com/Bill-Stewart/SyncthingWindowsSetup/releases/latest/)**. Under the newest release, pick the `.exe`.
2. Run it and accept the defaults (**current user** install). Make sure these are ticked:
   - ✅ **Start Syncthing at logon**
   - ✅ **Add a Windows Firewall rule**
3. Open a browser and go to **http://127.0.0.1:8384**. This page is where you control Syncthing.
   - If it warns about a missing GUI password: **Actions → Settings → GUI**, set a user name and password, and save.
4. Click the **Default Folder**, then **Edit → Remove**. This only removes it from Syncthing, not from your disk.
5. Click **+ Add Folder**:
   - **General:** Folder Label `Maker`, Folder ID `maker`, Folder Path `C:\Maker`
   - **File Versioning:** choose **Trash Can File Versioning** and keep files for **30** days. This is your safety net: deleted or overwritten files are kept in a hidden `.stversions` folder.
   - **Save.** The folder shows **Unshared** until a second device joins. That's normal.

### 2b. Add each additional PC

On the second PC:

1. Install Syncthing the same way, then open **http://127.0.0.1:8384**, set the GUI password, and remove the Default Folder.
2. **Do not** create `C:\Maker` folders by hand, and **don't** click *Add Folder* here. The folder will come from the first PC.
3. Click **+ Add Remote Device**. The first PC often appears in a "nearby devices" list. If not, paste its **Device ID** (on the first PC: **Actions → Show ID**). Give it a name and save.
4. On the **first** PC, a "New device" message appears. Click **Add Device**. On the **Sharing** tab, ✅ tick **Maker** and save.
5. Back on the second PC, a message says the first PC wants to share **Maker**. Click **Add**, set the **Folder Path** to `C:\Maker`, set **File Versioning** to *Trash Can, 30 days*, and save.

After a minute or two, both PCs show **Up to Date**. Test it: drop a file into `C:\Maker\00_Inbox` on one PC and watch it appear on the other.

Repeat for each PC.

> **Note on the Project Folders helper:** it only needs to run on **one** PC. A project folder created on any machine syncs to that PC, gets its subfolders, and they sync back to the other machines.

> **Note on Wi-Fi extenders:** some extenders create a separate network. If two PCs can't find each other, add the other PC's Device ID by hand as in step 3.

---

## 3. Add your phone (optional)

1. Install **[Syncthing-Fork](https://github.com/researchxxl/syncthing-android)** on Android (also on F-Droid).
2. In the app, add each of your PCs as a device using their Device IDs.
3. On **each PC's** Syncthing page, accept the "New device" message, then tick **Maker** on the **Sharing** tab.
4. On the phone, accept the share. Pick a folder on the phone for it, and allow **All files access** if Android asks.
5. In Syncthing-Fork's **Settings → Run Conditions**, turn on **Run only on Wi-Fi** (and *only when charging* if you like) to save battery and data.

The phone keeps a full copy of `C:\Maker`. That's fine for design files, but keep big video files out of the Maker folder.

---

## 4. Keep an off-site backup (recommended)

Syncing isn't a backup: a deleted file is deleted everywhere, and a fire or theft could take every copy at once. Keep one copy outside the house. For example, with **Google Drive for desktop** on **one** PC:

1. Google Drive tray icon → **gear → Preferences → My Computer → Add folder**
2. Pick `C:\Maker`, choose **Sync with Google Drive**, **Done**, **Save**

The copy appears in Google Drive under **Computers**. Any other cloud backup service works too.

---

## 5. Point your programs at `C:\Maker`

So new files stop scattering, set each program's default *Save* / *Export* folder to **`C:\Maker\01_Projects`**. The Save dialog then opens on your project list, one double-click from the right folder.

- **LightBurn, xTool Studio, ArtCraft, Silhouette Studio, your slicer:** set the default save or export folder in each program's settings.
- **Fusion:** your designs already live in Autodesk's cloud. Just send STL and G-code exports into the project's `Print` or `CNC` folder.
- **Canva:** export finished files into the project's `Design` folder.

**Save your own work straight into its project folder.** Moving a file afterward breaks the program's *Recent Files* link. (The Sweeper repairs LightBurn's list, but not every program's.) Only downloads and incoming files go through `00_Inbox`.

---

## 6. Do your first sweep

1. Open **Maker File Sweeper** → **Scan/Move** tab → **SCAN**.
2. Click a row to see its preview on the right. Sort by any column.
3. Highlight files (Ctrl-click or Shift-click), pick a project (or **New project...**, or **[ 02_Library ]** for download packs), and click **Assign**.
4. **Preview plan** shows exactly what will happen.
5. **Close LightBurn**, then click **MOVE NOW**.
6. Changed your mind? **Undo last batch**.

Then use the **Explore** tab to tidy things up inside `C:\Maker`: rename, regroup, drag files between projects.

**Tip:** run a first sweep on a couple of spare files, then **Undo**, so you can see exactly how it behaves.

---

## Troubleshooting

| Problem | Fix |
|---|---|
| Double-clicking the installer does nothing, or Windows blocks it | Unblock the ZIP (step 1.2) *before* unzipping, then extract again. |
| The preview pane says "Previews could not start" | The rest of the app still works. Please open an Issue with the message shown. |
| Two PCs won't find each other in Syncthing | Add the other PC's Device ID by hand. Check that both show the Firewall rule was added during install. |
| A file shows "the file is open in another program" | Close the program using it and try again. |
| LightBurn's recent list didn't update | LightBurn must be closed while the move happens. Re-open the file once from its new location. |
| I deleted something by mistake | Look in the **Recycle Bin**, or the hidden `.stversions` folder inside `C:\Maker` if Syncthing removed it. |

## Removing it

Double-click **`Uninstall-MakerSweeper.cmd`** in the downloaded folder. It removes the program, the shortcuts and the helper. **`C:\Maker` and your files are never touched.**
