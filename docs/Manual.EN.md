# DrawerLand: User Guide 1.2.1

**New in 1.2.1:** German, Spanish and French in the app.

**New in 1.2:** see the [new controls and features](https://drawerland.app/en/manual/#new-in-12).

**This is an early release. DrawerLand will keep evolving, and feedback is welcome.** If something feels slow, gets in your way, or works differently from what you expected, tell us what you were trying to do and where you got stuck. For a bug report, include the app version, your macOS version, and whether you were working on a local disk or a network share.

**A tip before you start: give this guide to your favourite AI assistant.** Include your app version and say what you want to do. The guide will help it walk you through the right steps instead of guessing from the way Finder works.

## Fill Display versus Full Screen

- **View → Fill Display** is the default. DrawerLand fills the available display area without leaving the current macOS desktop. You can still bring other apps forward and click an empty part of the DrawerLand desktop to get back to your files.
- **View → Full Screen** (`⌃⌘F`) is the macOS mode. DrawerLand moves to a separate Space. Clicking its desktop doesn't cover windows in your previous Space. Press `⌃⌘F` again to exit.
- **Regular window:** turn off **Fill Display**, then resize or move the main window. DrawerLand remembers the mode, size, and position when you quit. **View → Show Close and Minimize Buttons** controls those buttons independently, on the main window only.

Set up DrawerLand the way you like. Use a large screen for several listers, or put two listers side by side in a smaller window.


## Quick links

- [Installation](#requirements-and-first-launch) and [startup troubleshooting](#the-dock-icon-bounces-but-no-window-opens)
- [Windows, folder tree, and network](#windows-and-navigation)
- [Copy queue, conflicts, and recovery](#queues-conflicts-and-copy-recovery)
- [Listers and file operations](#3-listers-working-with-files)

I’ve taken care to make DrawerLand work reliably, but this is an early release. It is provided as is, without any guarantee of error-free operation, fitness for a particular purpose, or protection against data loss. You use it at your own risk to the extent permitted by law. This does not limit any rights that cannot be waived.

Back up important data before using the app. Try copying, moving, and permanently deleting test files first, especially on network shares.

## Requirements and first launch

- **Hardware:** Apple Silicon Mac (M1 or later). The current package does not run on Intel Macs.
- **System:** macOS 13 Ventura or later. No Xcode, Rosetta, or extra libraries required. Finder stays in place.

Download the DMG from [the latest release on GitHub](https://github.com/Heavenlypl/DrawerLand/releases/latest). Open the image, drag **DrawerLand.app** to **Applications**, eject the image, and open the app from Applications.

**On first launch, you may need to allow an exception for DrawerLand.** The app is not notarized by Apple. If macOS blocks it and you verified that the package came from a trusted source, attempt to open it once, then go to **System Settings → Privacy & Security → Open Anyway** and confirm. This makes an exception for this app. Do not turn off system security. Do not bypass a warning that the app is damaged or will harm your Mac. [Apple’s instructions](https://support.apple.com/en-us/102445)

## The Dock icon bounces, but no window opens

1. Open ** → About This Mac** and check the chip or processor and the macOS version. This package won't run on an Intel Mac or on macOS older than 13.
2. If macOS warns that it can't verify the app, see the exception instructions above. Make sure you are opening the copy in **Applications**, not the one on the disk image.
3. If no window opens, launch **Terminal** and run:

   ```sh
   /Applications/DrawerLand.app/Contents/MacOS/DrawerLand
   ```

   This command assumes the app is in the main **Applications** folder. If you see `No such file or directory`, check where the app was saved.
4. Note any Terminal output. If there is none, note whether DrawerLand disappears from the Dock or keeps running without a window. If it quits, look for a DrawerLand crash report from the same time in the macOS **Console** app.
5. When reporting the problem on [GitHub Issues](https://github.com/Heavenlypl/DrawerLand/issues), include your Mac model, macOS and DrawerLand versions, and the exact message or relevant part of the report. Remove personal data such as usernames and private paths before posting.

## Key features

### Windows and navigation
- **⌘3** opens three new joined listers side by side: Source on the left, Targets in the middle and on the right. You can resize them as a group, but X closes only the clicked lister. Existing windows stay where they are.
- **Clone** in the title bar: left-click to open the same folder, right-click to open its parent. The original remains Source and the new lister becomes Target. Copying into the same folder is blocked.
- Toggle the **folder tree** independently in each lister using the button next to X. Drag the divider to adjust its width. **Computer** contains drives, mounted shares and **Network**. Only the path to the open folder expands initially. Other branches load when you expand them.
- **Computer → Network** starts discovery of SMB servers advertised over Bonjour on demand. Selecting one hands share selection and login to Finder. If a server is not listed, enter its SMB address in DrawerLand’s dialog (`⌘K`).

### Queues, conflicts, and copy recovery

- **In queue** in the lister's copy strip puts the job on hold at a safe stopping point. After the preceding job finishes, the next starts automatically. **Pause** is disabled while queued, but **Cancel** remains available. Unchecking the box lets the job run in parallel.
- **A problem with one file.** The dialog explains why the copy stopped and names the app using the file if macOS can verify it. **Retry** retries only that file, not the whole transfer. **Skip File** moves on without it. Other queued jobs can proceed while you decide.
- **A name conflict.** Compare dates, sizes, and available previews for the source and destination. **Replace**, **Skip**, and **Keep Both** resolve the conflict for the current item. The last option adds an unused number before the extension of the copy.
- **Skip Identical Files** applies only to the current copy job. DrawerLand skips a regular file with the same name only after checking that its SHA-256 checksum matches and that neither file changed while being read. Matching names, sizes, or dates are not enough. If the contents differ or cannot be verified, the normal comparison opens. Nothing is overwritten automatically. When ordinary folders share a name, DrawerLand checks inside them and copies missing items.
- **Skip All Busy Files** is a separate choice for the current job. It doesn't resolve name conflicts or hide other errors such as insufficient space or permissions.
After a copy with skips or problems, the report shows three counts: files copied, files skipped by choice, and copy problems. Only the problems are listed by name, destination, and reason. **Copy Report** copies everything to the clipboard; **Close** hides the window. **Last Copy Report** in the application menu reopens the most recent report until the app quits.
- **After an unexpected exit,** DrawerLand can resume unfinished copies from the last safely recorded point. It does not resume moves. If a file appeared in the destination just before the crash but the app could not record completion, it shows the date, size, and a checksum comparison when readable. You decide what to do with that file. Recovery hasn't been tested on a live SMB share. For important data, verify the copies before deleting the source.

### Selecting, searching and dragging
In Details and Simple view, start dragging **on the filename** to grab an item. Drag from beside the filename to draw a selection rectangle. Hover over the **name** of a subfolder to open it. Dropping beside the name, even on the same row, targets the current folder. In Icons view, use the tile as before.

The field at the right of the bottom bar searches the current folder. Plain text such as `Tomek` matches a fragment; `.pdf` matches a file extension. In a pattern, `*` matches zero or more characters and `#` matches exactly one character. Patterns match the full name including its extension. `Tom*` matches a prefix, `*dupa` a suffix, `*dupa*` a fragment, `* dupa *` requires spaces on both sides, and `du##` matches a name such as `duet`. The first **Tab** moves from the filter to the first match in the lister. Subsequent presses cycle through matches; **Shift+Tab** goes backwards. Return in the filter selects all matches without hiding other items. **Clear** removes the query. The field makes way for progress during a copy.

### Photos and pages from the browser

- **Photo:** drag the image itself into an open lister, such as Downloads. DrawerLand saves a file when the browser provides image data. If dragging a thumbnail does not provide a file, open the photo and drag from its viewer, or use **Save Image As**.
- **Page:** drag the icon next to the address into a lister. DrawerLand attempts to save publicly accessible content as a `.webarchive` file you can open later in Safari. This is experimental: it opens the page afresh without signing in, rather than copying the current tab. Script-loaded elements, video and signed-in content may be unavailable. A failed capture does not produce a shortcut in place of the archive.

### Keyboard shortcuts
- **File operations:** F2 renames (also available in the context menu), ⌘D duplicates, ⌘I shows properties, and ⌘⌥V moves files copied to the clipboard into the current lister.
- **Navigation:** Return enters the selected folder, Backspace goes to its parent, ⌘⇧G goes to a typed path, and ⌘⌥L opens Downloads.
- **View:** F5 refreshes the active lister. ⌘⇧. toggles hidden files and folders.
- **Windows and menus:** use shortcut settings to assign available lister actions and change the defaults. Clicking the path field still selects its text. The View menu can show a cheat sheet with your current shortcuts on either side of the desktop, built into it like the system panel, with matching type and spaced uppercase group headings.

### Comparing listers
Mark one lister **Source** and the other **Target**. Click **Compare listers** in the Source toolbar. If there are several targets, choose one. The report lists items present on one side only and differences in type, date or size. Highlights appear in the Target without changing selection. Comparison checks metadata in the current folders, not the contents of files or subfolders. It neither copies nor changes anything.

### Task layouts
Layout buttons live below the network shares on the left, arranged upwards from the bottom. Right-click for **Save Layout** or **Rename**. Left-click to reopen saved listers with their folders, positions and roles. Switching closes the previous recalled layout but keeps independent listers open. Switching is cancelled if the old layout is busy or the new one is unavailable. Settings control the number of visible buttons from 1 to 10 (default 3). Hiding a button does not delete its layout.

## What DrawerLand does

DrawerLand is first and foremost a file manager. Unlike a two-pane tool such as Midnight Commander, it lets you open as many independent file windows as you need. We call these windows **listers**. You could put an incoming folder on the left, a working folder in the middle, and two destination folders on the right, then copy files to both destinations with one command. Or you could open a single lister and leave it at that.

The other part is the desktop. **The DrawerLand desktop covers Finder.** Click an empty part of the DrawerLand desktop and open apps go behind it. The apps keep running; they aren't closed or minimised. You see your listers right where you left them. When you need an app, bring it forward from the right sidebar, the left sidebar, or the macOS Dock. You can bring several apps forward and arrange their windows alongside your listers. One click on an empty part of the desktop reveals your files again.

This works best on a high-resolution display if you use normal windows and leave a bit of desktop space clear. If every app lives in its own full-screen Space, this way of working probably isn't for you. DrawerLand doesn't move windows between macOS Spaces, and there's no need to uninstall or disable Finder.

**Speed and ease of use come first.** We've left out fancy transitions, animated window rearrangements, and anything ornamental that makes you wait. The idea is to give you large click targets and fewer clicks. In a big folder, it's better to show the filenames straight away and fill in the sizes later than to make you wait on a loading animation.

### Which version does this guide cover?

This guide covers **DrawerLand 1.2.1**. When you select Polish, the window title reads **Szuflandia**.

## 1. Left sidebar: a fixed place for apps and folders

The left sidebar is your shelf of shortcuts. Opening or closing apps doesn't rearrange the buttons. The **Apps** section at the top launches apps or brings them forward. Below it are **Drawers**, which are shortcuts to folders. The separate list of mounted shares updates as you connect or disconnect network drives. You can also assign a drawer to a particular folder or subfolder on an external drive or a network share. The shortcut stays in place. To open it, connect the drive or share first.

### Pin an app

1. Open the app as usual, for example from the Dock or the Applications folder.
2. Right-click its icon in the right sidebar. On a trackpad, use a two-finger click if that's how you've set up secondary click.
3. Choose **Pin to Left Sidebar** (*Przypnij po lewej*).
4. The shortcut appears in **Apps** and stays there when you reopen DrawerLand. Left-click it to launch the app or bring its window forward.

You pin the app itself, not a document or a browser tab. If you've already saved a website as a separate Safari web app, you can pin it like any other app. To remove a shortcut, right-click it and choose **Unpin Shortcut**. This doesn't uninstall the app.

To reorder your pinned shortcuts, grab one in the left sidebar and drag it up or down among the other pinned apps. Drop it in the new position. DrawerLand remembers the order. The alphabetical list of running apps on the right stays as it was.

**Safari web apps:** on macOS Sonoma 14 or later, open the site in Safari, choose **File → Add to Dock**, name it, and click **Add**. Launch the new app and pin it from DrawerLand’s right-hand bar to the left sidebar. See [Apple’s guide](https://support.apple.com/en-us/104996).

### Assign or change a drawer

1. Click an empty drawer, or right-click one that's already assigned.
2. Select a folder and click **Assign Folder**. If the drawer already pointed to a folder, the picker starts from its previous location.
3. Left-click the drawer to open the folder in a new lister. Click it again to open another lister for the same folder.

In **Settings** (`⌘,`), you can set the number of visible drawers from 0 to 64. Reducing the number hides the extra drawers without clearing their folder assignments. **Close All Listers** closes listers, not apps. It leaves any lister that's carrying out a file operation open.

## 2. Right sidebar: what's running right now

The right sidebar shows **running apps**, not every app installed on your Mac. It's sorted alphabetically and refreshes when an app starts or quits. Click an icon to bring its app forward. Click an empty part of the desktop to return to your listers. You don't have to close any windows.

Right-click a running app for three handy commands:

- **Pin to Left Sidebar**: keep a shortcut even after the app quits.
- **Quit App**: ask the app to quit normally. It may still ask you to save your work.
- **Force Quit…**: use this if the app stops responding. You'll be asked to confirm because unsaved changes can be lost.

**Auto-hide** is at the top of the right bar. With it on, listers can use the space along the right edge. Moving the pointer to that edge reveals the bar over the lister without moving or resizing it. **Bar Above Windows** controls the floating bar; turn it off to keep the bar inside the main window.

Next to the right sidebar you'll find system information such as CPU load, available memory, and free disk space. Below the drives, **NETWORK** shows separate Wi-Fi and Ethernet blocks with status, IP and link speed. CPU or SoC temperature appears if your Mac provides a reading. Otherwise DrawerLand shows the thermal state.

## 3. Listers: working with files

### Opening, arranging, and navigating listers

- **Double-click an empty part of the desktop** to open the default lister near the pointer. You can also press `⌘N` or click a drawer.
- **Drag the title bar** to move a lister. When placing two listers side by side, alignment favours the nearer horizontal edge: top or bottom. Drag an edge or corner to resize the lister. Double-click the title bar to fill the available space; double-click again to restore the previous size.
- Click **Name**, **Date Modified**, or **Size** to sort. Click again to reverse the sort order. Columns fit the lister's width. Date and size stay visible when a name is long. Hover over the name to read it in full.
- **Back** returns to the previous folder and restores the remembered scroll position and selection if those items are still available. If the listing is cached, it appears immediately; a background refresh shouldn't jump to the top. Each lister remembers its own place. **Forward** reopens the folder you left with **Back**. Press `⌘]` or use your mouse’s Forward button. **Up** opens the parent folder (`⌘↑`). A mouse Back button also works.
- **While dragging a file or folder**, hover over **Back** or **Up** without releasing the mouse button. The lister navigates immediately, one step at a time, before you drop anything. To take another step with that same button, move the pointer off it and back on. Hovering alone doesn't copy or move files.
- **Click the path field** to select the entire path. Press `⌘C` to copy the path text right away, or paste a replacement and press Return. `⌘⇧G` is the **Go to Folder** shortcut. `⌘L` still focuses the path field. `⌥⌘C` copies the path of the selected item or the current folder. `⌘C` copies the files themselves to the clipboard.
- **Create a folder** with the new-folder icon in a lister or with `⌘⇧N`. Type into the small field in the lister; Return creates it, Esc cancels. The folder goes inside that lister’s current folder, regardless of which lister is marked **TARGET**.
- To remember a default lister's size and folder, arrange the lister, make it active, and choose **View → Save as Default Lister**. You can also set the folder and size manually in **Settings**, and turn on **Reopen Listers on Launch** to restore your previous layout.

**Open folders while dragging:** hold a file over a network-share icon or a folder in any lister. The hovered destination opens after a short delay. Keep hovering to step into subfolders, including in **Icons** view. Hovering alone does not start a transfer. Drop the files once you reach the intended folder. **Back** and **Up** still act immediately.

After entering a new folder name, click **OK** or press **Return**. **Cancel** and **Esc** close the field without creating anything.

When the lister toolbar is too narrow for every drive, use **More drives and shares** to open the ones that did not fit. Visible icons are not clipped.

### Three lister views

The button next to **Move** cycles this lister through **Details** (name, modification date and size), **Simple** (name and size), and **Icons**. Apps show their own icons, with two lines for each filename. Hover to reveal the full name. Thumbnails load in the background for visible images only. DrawerLand can ask iCloud to download that visible image if needed, not the entire folder. Unavailable, oversized, and unreadable files keep their standard icons. Holding a dragged file over a folder opens it in this view too. You can keep working while thumbnails load.

Left-click to change the view and open its slider below the button. Right-click opens the slider without changing the view. In **Details** and **Simple**, the slider adjusts the text size with its point value beside the slider. In **Icons**, it adjusts icon size live without a number. The two values are saved separately and apply to all folders. **Settings → List Font** only sets the font family.

### Snapping and joined listers

**View → Two Listers: Source and Target** opens two new joined listers without using windows already on the desktop. Source has a navy title bar, Target a muted teal one. Click the role label to change it; in this joined pair, the two roles swap.

You can also join windows by hand. Drag a lister by its title bar to the edge of another and release it once the edges snap. Add more the same way, for example four in a 2 × 2 group. Drag an outside edge to resize the group, or an inside edge to move the divider. **X closes just the lister you clicked**, even in a manually joined group. The exception is a pair opened from the menu that has not been resized and still fills the DrawerLand desktop: X closes both. After resizing the pair or moving its divider, it closes only the clicked lister.

**Align without joining:** bring two listers close together, leaving a gap. For stacked listers, drag the title bar to align their left or right edges, then resize the opposite edge to match the width. For listers side by side, align the top or bottom and then match their heights. To join them, separately bring them into contact and release the title bar.

To separate a lister, drag its title bar away until the edges no longer touch, then release. It can be resized and closed independently again as long as it is not joined on another edge. When two windows are next to each other but not joined, resizing vertically can align the edge you’re dragging without resizing the neighbouring window.

### Finding, previewing, and inspecting files

See [search and patterns](#selecting-searching-and-dragging) for finding files in the current folder.

Select a file and press **Space** for Quick Look. With the preview open, the Up and Down arrow keys switch files. If the selected file is only in iCloud, the app requests a download of that file alone, not the entire folder. If you select a different file while it downloads, the earlier preview will not replace your newer selection. Right-click in the list for **Open**, **Open With…**, **Rename**, **Copy**, **Cut**, **Paste**, **Delete**, and **Get Info**. Press `⌘I` to get info about the selected item. The status bar at the bottom shows the number of folders and files. When you select items, it shows how many of each type you've selected and the total size once it's been calculated.

**Get Info** (`⌘I`) shows each selected item’s name, type and size (e.g. “Disk image (DMG)” or “JPEG image”), followed by their total size. If some sizes are unavailable, it shows the known total instead. The lister underneath remains visible.

### Copying and moving

**The usual shortcuts:** `⌘C` copies selected files to the clipboard, `⌘X` marks them for moving, and `⌘V` pastes them into the selected lister. You can also drag files between listers, or onto an app that accepts them.

**From one lister to several:** open the source folder and your destination folders. Click **SOURCE** (*ŹRÓDŁO*) in the listers you want to turn into a **TARGET** (*CEL*). Then select the files in the source lister and click the **Copy icon** in its toolbar. One command copies the files to every marked target. To use the **Move** icon, mark exactly one target. Both controls use icons rather than text labels. If you haven't marked a target, a message appears near the pointer. It tells you to click **SOURCE** in the destination lister to change it to **TARGET**. DrawerLand doesn't open a folder picker or start the operation. If moving to a different volume isn't available, copy instead and check the result before deleting the original.

Use the progress strip to pause, resume, queue or cancel a copy. You can keep working in other listers while a transfer runs. See [conflict choices, the report, and recovery](#queues-conflicts-and-copy-recovery).

**Transfer progress:** the segmented bar shows data transferred and the total size when known (for example, 2.4 GB of 8.1 GB). A separate count shows completed files (for example, 37 of 120 files). When the total byte size is unknown, the bar does not guess the percentage. The file counter does not guess the total file count. The app may still be finalising the write after the data has transferred. Wait for it to finish before disconnecting a drive or share.

**What stays after cancellation?** Each selected item is copied separately, first to a hidden temporary directory on the destination volume. A file or a whole folder appears under its final name only when that item is complete. If you select five folders and click **Cancel** while the fourth is being copied, the first three remain at the destination, the incomplete fourth copy is removed, and copying the fifth never starts. The originals are unchanged. When adding missing files to an existing folder, files already saved to the destination stay there. If you only want a break and plan to continue in the same session, choose **Pause**, then **Resume**.

Left-click the Delete button to move the selection to Trash. With the file list active, **Delete** and `⌘Backspace` do the same thing. These keys do not move files to Trash when you are editing the path. Right-click it to get a separate confirmation for permanent deletion. On a share that doesn't support Trash, DrawerLand shouldn't fall back to permanent deletion without asking.

**Drag to Trash:** drop a file on the **Delete** icon to move it to Trash. Hovering alone does nothing. If the share has no Trash, you get a single prompt to delete permanently, with **Cancel** selected by default.

The copy counter includes each file completed inside a folder. During a copy it distinguishes temporary files from those saved under their final names; after cancellation it counts only what stayed at the destination.

### Large folders, drives, and network shares

DrawerLand caches the last complete size of a folder on a network share, including across app restarts while the same share stays mounted and the folder's modification date is unchanged. ≈ marks an older result that is being refreshed in the background.

In **Settings → Sort order**, choose **Folders first** or **Files and folders together**. Folders can stay on top even when sorting in descending order. Visible network folders are measured in the background without selecting them. ≥ marks a partial result; a dash means a size could not be determined.

When you open a large folder, DrawerLand can show the filenames before it has gathered all the details. Returning to a known folder uses the last available listing while DrawerLand checks for changes in the background. Folder sizes can take a little longer to appear. A cached listing doesn't mean a disconnected share is still available. To check for changes right away, choose **Refresh** or press `⌘R`.

**Actions → Connect to Server…** (`⌘K`) opens DrawerLand’s own dialog. Edit the SMB address directly. **+** adds it to favourites; **−** removes only the saved entry. The address stays in the field after a failed connection. macOS handles authentication and mounting; DrawerLand opens the mounted share in a lister.

**Disks and shares:** the system disk is separate from other physical disks. Below the physical disks is a separate **Shares** section. All disk bars are the same length.

**Unmount a share:** click the small eject icon next to a share in the right-hand status panel, or right-click it under **Network Shares** on the left and choose **Unmount Share**. Finish or cancel active file operations before disconnecting.

The **Network** panel with Speedtest sits just below the last disk or share row. It shows the Wi‑Fi and Ethernet status, IP address and active link rate when macOS reports it. **Speedtest** separately measures latency, download and upload to a LibreSpeed server you choose. Pick a server from the list, or choose **Custom Server** to enter a backend URL and select LAN or Internet. Press **Start** after choosing; the operator of a public server can see your IP address. You can cancel the test. Viewing network status never runs a test.

## Appearance and layouts

**View → Theme** applies and remembers Classic (system), Light, Graphite, Amiga, or Custom instantly. Under **Settings → Appearance**, edit custom colours, select wallpaper, and adjust **Wallpaper opacity**. You see the effect as you drag: 0% shows the theme colour alone; 100% shows the image at full opacity. **Save** keeps the value; **Cancel** restores the previous one. Your macOS wallpaper is unaffected. Use **View → System** to show or hide drive and CPU information and place it on the left or right, independently of the shortcut reference.

The starter layout opens Applications in icon view with Documents joined below it, Desktop with its folder tree open, and iCloud Drive if available. Saving your first layout turns off **Show the Starter Layout**; you can turn it back on in Settings. A saved session takes priority if session restore is on. Saved layouts and sessions remember joined listers, view modes, and folder tree settings.

Click a path segment to open its folder. Click the blank space on the right to select the full path: `⌘C` copies it, `⌘V` replaces it, Return opens it, and Escape brings back the path buttons.

## Settings: hover labels, language, and translations

Resize the **Settings** window if you need more space. Type the number of visible drawers and layouts into two stacked number fields. **Appearance** is lower down, beside the **Appearance and color settings** description.

In **Settings**, you can change the drag-hover delay for opening folders (0.5 s by default).

Tooltips appear immediately below the pointer, with larger text and a high-contrast background. A tooltip stays inside the lister if it fits below the pointer. The **Delete** tooltip has two lines: **LMB – move to Trash** and **RMB – delete permanently**. LMB means left mouse button; RMB means right. In **Settings**, you can toggle lister button and drive tooltips separately. Both are on by default. These settings do not affect the right-hand bar of running apps.

In **Settings**, choose one of the five available languages, save, and reopen the app. To add a translation:

1. Click **Export English Template…** and save the JSON file.
2. Translate the values under `strings`. If you ask an AI assistant to do it, try: “Translate only the text values. Keep the keys, JSON structure, schema version, and placeholders such as `%@`, `%lu`, and `%%` unchanged.”
3. Choose **Import Translation…**, select the file, and enter a name for the language.
4. Click **Save** and reopen the app. Missing strings stay in English. If the file contains an error, the importer explains the problem and leaves your current language in place. macOS dialogs may still use the system language.

## Checking for updates

Choose **DrawerLand → Check for Updates…** to check the public **DrawerLand** release on GitHub manually. The app does not download or install anything automatically.

[Changelog (Polish and English).](../CHANGELOG.md)
