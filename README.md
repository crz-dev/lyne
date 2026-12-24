# lyne

A tiny whiteboard for Windows that opens almost instantly. Written in [Blood](https://github.com/anomalyco/blood).

![A diagram drawn in lyne, with the toolbar at the top and zoom controls at the bottom left](docs/lyne.png)

> Early experiment: there is one board, and no export yet.

- **Opens in about 30 ms** to a visible window (median of 15 launches, Ryzen 5 5500, Windows 11).
- **About 500 KB**, about 23 MB of memory, and no CPU use while idle.
- **No graphics driver startup.** lyne draws on the CPU, across all cores when a lot changes, and redraws only what changed.
- **Saves by itself.** Close it and it reopens where you left off: drawing, view, tool and window.

## Controls

| Action | Input |
|---|---|
| Hand, pen, rectangle | `1` `2` `3`, or `H` `P` `R` |
| Move around | `Space` + drag, middle-button drag, or scroll |
| Zoom | `Ctrl` + scroll, `Ctrl` `+` / `-`; `Ctrl` `0` resets |
| Undo, redo | `Ctrl` `Z`, `Ctrl` `Y` or `Ctrl` `Shift` `Z` |
| Cancel a stroke | `Esc` |

## Build

You need Windows 10 or 11 on x64, Blood 0.0.22, Clang 16 or newer with `lld-link`, and the Visual Studio C++ Build Tools. Put Clang on `PATH` or set `BLOOD_CC` to `clang.exe`.

```powershell
pwsh tools/build.ps1     # builds build\lyne.exe
blood test               # runs the tests
pwsh tools/measure.ps1   # measures launch time, memory and idle CPU
pwsh tools/autosave-test.ps1   # checks saving in real windows, in a temporary folder
pwsh tools/demo.ps1      # draws in a real window and saves pictures of it
```

## Layout

| Folder | Contents |
|---|---|
| `app/` | The window: direct Win32 calls, input and text |
| `board/` | Shapes, tools, camera, undo, toolbar and the save format, with no OS calls |
| `ink/` | The software renderer |
| `bench/` | Full-redraw benchmark at 3440x1440 |

## Where the board is saved

`%LOCALAPPDATA%\lyne\board.lyne`, a moment after each change. A new save replaces the old one only once it is complete. If the file is ever damaged, lyne keeps it as `board-unreadable-1.lyne` and starts a new board. Set `LYNE_DATA` to use another folder.

## Known limits

- Full redraws with 10,000 shapes on screen take about 10 ms at 3440x1440.
- While a window edge is being dragged, new space stays blank until you let go.
- Running `lyne.exe` needs the Microsoft Visual C++ runtime.

## License

[MIT](LICENSE)
