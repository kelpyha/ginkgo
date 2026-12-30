<p align="center">
  <img src="docs/logotype.png" alt="Ginkgo" width="420">
</p>

A temporary bin for screenshots and other short-lived files on macOS. Drop them on a ginkgo leaf in the corner of your screen, and pick them up again when you need them.

<table align="center">
  <tr>
    <td><img src="docs/grab.png" alt="The empty ginkgo leaf in the top-left corner, reading Drop files here" width="270"></td>
    <td><img src="docs/open.png" alt="The leaf holding four files, with Clear and Drag all buttons" width="270"></td>
    <td><img src="docs/tucked.png" alt="The leaf tucked into the corner, showing only its edge and a count of 4" width="270"></td>
  </tr>
  <tr>
    <td align="center">Press ⌘G mid-drag and drop</td>
    <td align="center">Hover to take files back</td>
    <td align="center">Tucked away, still holding</td>
  </tr>
</table>

## Install

1. Download `Ginkgo-1.0.dmg` from the [latest release](../../releases/latest).
2. Open it and drag **Ginkgo** to **Applications**.
3. Open Ginkgo. It runs in the background with no Dock or menu bar icon.

Ginkgo isn't notarized by Apple, so macOS blocks it the first time. After trying to open it, go to **System Settings → Privacy & Security** and choose **Open Anyway**.

Requires macOS 13 or later, on Apple silicon or Intel.

## Use

| To | Do this |
|---|---|
| Put files on the leaf | While dragging them, press **⌘G**, then drop them on the leaf |
| Take a file back | Hover over the tucked leaf and drag the file off |
| Take everything back | Drag **Drag all** |
| Remove everything | Click **Clear**, then confirm |
| Open, reveal or trash one file | Double-click or right-click it |
| Open Settings | Open Ginkgo again while it's running |

⌘G is only captured while a file is being dragged, so it keeps its usual meaning the rest of the time.

The leaf tucks into the corner while it holds files, and leaves the screen after 5 minutes. The files are still held: ⌘G or **Show Ginkgo** in Settings brings them back.

## Settings

- How long the leaf stays on screen
- When held files are cleared (1 day by default, or never)
- Whether cleared files go to the Trash (on by default) or are deleted
- Open at login
- Show the held files in Finder, show the leaf, or quit

## Where files go

Held files are stored in `~/Library/Application Support/Ginkgo/Held/`.

Files are moved there when the source allows it, and copied if they're on another disk or the source app only permits copying. A file dragged out to another app stays on disk until the clearing time, so that app can still read it.

## Build from source

You need the Xcode Command Line Tools (`xcode-select --install`).

```sh
./build.sh      # builds Ginkgo.app
./make-dmg.sh   # builds Ginkgo.app and the disk image
```

## License

[GPL v3](LICENSE)
