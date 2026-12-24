<img src="docs/icon.png" width="96" alt="">

# lyne

A tiny whiteboard for Windows that opens almost instantly. Written in [Blood](https://github.com/anomalyco/blood).

![A diagram drawn in lyne: labelled shapes joined by arrows, a cloud, a cylinder, a star, some of them turned, marker and pen](docs/lyne.png)

> Early experiment: one window, showing one board at a time.

- **Ink that keeps up.** The line always ends exactly under the pen, and takes about 0.13 ms to redraw per movement with 1,000 shapes on the board. Pen pressure sets the width; with a mouse, speed does.
- **Shapes with character.** Rectangles, ellipses, diamonds, triangles, hexagons, stars, clouds, cylinders and speech bubbles, each drawn as one confident pen line. Or choose clean or dashed.
- **Arrows that stick** to shapes and follow them around, and bend by their middle.
- **Turn anything** by the round handle above it. Right angles catch gently, labels turn along and arrows stay attached.
- **Handwritten text and labels**, sharp at every zoom.
- **Opens in about 34 ms** to a visible window (median of 10 launches, Ryzen 5 5500, Windows 11), from a program of about 920 KB that uses about 24 MB of memory and no CPU while idle.
- **Saves by itself.** Close it and it reopens where you left off: drawing, view, tool and window.
- **As many boards as you like.** Name one to keep it in a file of your own, where it goes on saving itself. Double-click the file to open it again. Copied shapes can be pasted into another board.
- **Saves pictures.** `Ctrl` `E` writes what is selected, or the whole board, as a sharp PNG.
- **Light and dark.**

| Light | Ink at 230% |
|---|---|
| ![The same diagram in the light theme](docs/light.png) | ![Loops, a zigzag, quick dashes, dots and a heart, zoomed in](docs/ink.png) |

## Controls

| Tool | Key | | Action | Input |
|---|---|---|---|---|
| Select | `V` or `1` | | Move around | `Space` + drag, middle-button drag, or scroll |
| Rectangle | `R` or `2` | | Zoom | `Ctrl` + scroll, `Ctrl` `+` / `-` |
| Diamond | `D` or `3` | | 100%, fit everything | `Ctrl` `0`, `Shift` `1` |
| Ellipse | `O` or `4` | | Undo, redo | `Ctrl` `Z`, `Ctrl` `Y` |
| Arrow | `A` or `5` | | Copy, cut, paste, duplicate | `Ctrl` `C`, `X`, `V`, `D` |
| Line | `L` or `6` | | Copy as a picture | `Ctrl` `Shift` `C` |
| Pen | `P` or `7` | | Delete, select all | `Del`, `Ctrl` `A` |
| Text | `T` or `8` | | Group, ungroup | `Ctrl` `G`, `Ctrl` `Shift` `G` |
| Marker | `M` or `9` | | To front, to back | `]`, `[` |
| Eraser | `E` or `0` | | Edit text or a label | Double-click, or `Enter` |
| More shapes | `S` | | Nudge | Arrow keys, with `Shift` for more |
| Hand | `H` | | Dots on or off | `G` |
| | | | New board, open a board | `Ctrl` `N`, `Ctrl` `O` |
| | | | Name and save, save as | `Ctrl` `S`, `Ctrl` `Shift` `S` |
| | | | Save as a PNG picture | `Ctrl` `E` |
| | | | Turn | Drag the round handle |

While drawing or resizing, `Shift` keeps proportions and snaps lines and turning to steps of 15 degrees. `Alt` draws from the middle, or leaves a copy behind when moving.

## Build

You need Windows 10 or 11 on x64, Blood 0.0.22, Clang 16 or newer with `lld-link`, and the Visual Studio C++ Build Tools. Put Clang on `PATH` or set `BLOOD_CC` to `clang.exe`.

```powershell
pwsh tools/build.ps1     # builds build\lyne.exe
blood test               # runs the tests
pwsh tools/measure.ps1   # measures launch time, memory and idle CPU
pwsh tools/autosave-test.ps1   # checks saving in real windows, in a temporary folder
pwsh tools/boards-test.ps1     # names, opens and switches boards through the real Windows dialogs
pwsh tools/export-test.ps1     # saves pictures through the real Windows dialog, in a temporary folder
pwsh tools/demo.ps1      # draws in a real window and saves pictures of it
pwsh tools/icon.ps1      # draws app\lyne.ico
pwsh tools/ink.ps1       # draws handwriting at different speeds, to judge the ink by eye
```

## Install

```powershell
pwsh tools/install.ps1              # copies the built lyne.exe to %LOCALAPPDATA%\Programs\lyne and has .lyne files open with it
pwsh tools/install.ps1 -StartMenu   # also adds it to the Start menu
pwsh tools/install.ps1 -Remove      # undoes all of that, and leaves your boards alone
```

This is for your user only and needs no administrator rights. Run it again after building a newer version.

## Layout

| Folder | Contents |
|---|---|
| `app/` | The window: direct Win32 calls, input, text and files |
| `board/` | Shapes, hand-drawn outlines, ink smoothing, editing, toolbar and the save format, with no OS calls |
| `ink/` | The software renderer |
| `bench/` | Times drawing and full redraws at 3440x1440 |

## Where boards are saved

A board with a name is saved in the file you chose. Others go in `%LOCALAPPDATA%\lyne` as `board.lyne`, `board-2.lyne` and so on, which is where `Ctrl` `O` starts from when the current board has no name. Changes are written a moment after you make them. A new save replaces the old one only once it is complete. If an unnamed board is ever damaged, lyne keeps it as `board-unreadable-1.lyne` and starts a new one. If a board's file can't be reached when lyne closes, a copy goes in lyne's folder. Set `LYNE_DATA` to use another folder.

## Known limits

- Undo starts afresh when you switch boards.
- If another program changes a board's file while it is open in lyne, lyne's version replaces it.
- Full redraws at 3440x1440 take about 3 ms with 1,000 shapes on screen, and about 19 ms with 10,000.
- Text uses the Segoe Print font that comes with Windows. Emoji are not supported.
- While a window edge is being dragged, new space stays blank until you let go.
- Running `lyne.exe` needs the Microsoft Visual C++ runtime.

## License

[MIT](LICENSE)
