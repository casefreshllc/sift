# Sift

<img src="icon.png" width="128" align="right" alt="Sift icon">

Sift is a small macOS app that finds files fast, inspired by [voidtools Everything](https://www.voidtools.com/) on Windows. You point it at one folder, optionally limit it to certain file types, and type to search. Results show up as you type, with no waiting.

It's deliberately simple: one folder, one list, one search box.

## Download

1. Go to the [latest release](../../releases/latest) and download **Sift.zip**.
2. Unzip it and drag **Sift.app** into your **Applications** folder.
3. The first time only, right-click **Sift.app** and choose **Open**, then **Open** again. Sift isn't notarized by Apple, so macOS asks once before it runs. After that it opens normally.

Works on macOS 13 Ventura or newer, on both Apple Silicon and Intel Macs.

## Features

- **Instant search.** Sift keeps a list of every file name in memory, so each keystroke filters right away, even with tens of thousands of files.
- **Everything-style matching.** Matches anywhere in the file name, ignores upper and lower case, and treats spaces as "and": `dragon v2` finds files whose names contain both `dragon` and `v2`.
- **Includes subfolders.** Every file under the chosen folder is listed, with the subfolder it's in.
- **Optional file-type filter.** Turn on **Only these file types** and type the extensions you want, such as `stl, 3mf`. The list updates as you type.
- **Remembers your setup.** The folder, the checkbox and the file types are saved and come back every time you open Sift. They only change when you change them.
- **Stays up to date.** Sift watches the folder, so files that are added, renamed or deleted show up in the list automatically.
- **Light and dark mode.** Follows your Mac's appearance setting, including Auto.
- **Keyboard friendly.** Type, use the arrow keys to pick a result, and press Return to open it, all without leaving the search box or the file types box.
- **Works with your files.** Double-click (or click and press Return) to open a file, right-click for **Show in Finder** or **Copy Path**, or drag files out of the list into Finder, a browser upload box or another app.

## How to use it

1. Open Sift and click **Choose Folder…**. Pick the folder you want to search.
2. To see only certain kinds of files, check **Only these file types** and type their extensions, separated by commas or spaces (for example `stl, 3mf` or `pdf`). Leave it unchecked to see every file. While the box is checked and nothing is typed, no files are shown.
3. Type in the search box. The list filters as you type.
4. Open a result without touching the mouse: press **↓** and **↑** while in the search box (or the file types box) to highlight a file, then press **Return** to open it in its default app. You can keep typing at any time.
5. Or use the mouse: double-click a result, or click it once and press **Return**. Right-click for more options. Hold Command or Shift to select several files.

The bar at the bottom shows how many files match, out of how many in the folder, and which file types are active.

### Tips

- Hidden files, and the insides of app bundles and other packages, are skipped.
- Unchecking the file-type box keeps what you typed, so checking it again brings your types back.

## Building it yourself

You don't need to build Sift to use it; the download above is ready to go. To build from source on a Mac with Xcode (or the Xcode command line tools) installed:

```sh
./build.sh
```

That creates `build/Sift.app`, a universal app for Apple Silicon and Intel. Every push to `main` also builds Sift with GitHub Actions and publishes a new release automatically.
