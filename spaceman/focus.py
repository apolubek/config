#!/usr/bin/python3 -I
"""Focus tiled AND floating windows on the focused workspace.

Spaceman's own `focus` skips floating windows and `switch-target` refuses them,
so this reads live state from `spaceman ctl debug` and raises the target through
the Accessibility API (needs the caller, skhd, trusted).

Usage: focus.py next|prev|left|down|up|right

Directions with no floats on the workspace, or no window that way, fall back to
Spaceman's `focus DIR` so moving across displays keeps working.
"""
import ctypes
import json
import subprocess
import sys

SPACEMAN = "/Applications/Spaceman.app/Contents/MacOS/spaceman"
DIRECTIONS = {"left": (-1, 0), "right": (1, 0), "up": (0, -1), "down": (0, 1)}

AX = ctypes.cdll.LoadLibrary(
    "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"
)
CF = ctypes.cdll.LoadLibrary(
    "/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation"
)
AX.AXUIElementCreateApplication.restype = ctypes.c_void_p
AX.AXUIElementCopyAttributeValue.argtypes = [
    ctypes.c_void_p, ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p)
]
AX.AXUIElementSetAttributeValue.argtypes = [ctypes.c_void_p] * 3
AX.AXUIElementPerformAction.argtypes = [ctypes.c_void_p] * 2
AX.AXValueGetValue.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
AX._AXUIElementGetWindow.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint32)]
CF.CFStringCreateWithCString.restype = ctypes.c_void_p
CF.CFStringCreateWithCString.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_uint32]
CF.CFArrayGetCount.argtypes = [ctypes.c_void_p]
CF.CFArrayGetValueAtIndex.restype = ctypes.c_void_p
CF.CFArrayGetValueAtIndex.argtypes = [ctypes.c_void_p, ctypes.c_long]
CF_TRUE = ctypes.c_void_p.in_dll(CF, "kCFBooleanTrue")
AX_POINT, AX_SIZE = 1, 2  # kAXValueCGPointType, kAXValueCGSizeType


def cfstr(s):
    return CF.CFStringCreateWithCString(None, s.encode(), 0x08000100)  # UTF-8


def ax_attr(elem, name):
    out = ctypes.c_void_p()
    if AX.AXUIElementCopyAttributeValue(elem, cfstr(name), ctypes.byref(out)):
        return None
    return out


def ax_window(pid, window_id):
    """Return (app, window) AX elements for CGWindowID `window_id`, or None."""
    app = AX.AXUIElementCreateApplication(pid)
    windows = ax_attr(app, "AXWindows")
    if windows is None:
        return None
    for i in range(CF.CFArrayGetCount(windows)):
        win = CF.CFArrayGetValueAtIndex(windows, i)
        wid = ctypes.c_uint32()
        if AX._AXUIElementGetWindow(win, ctypes.byref(wid)) == 0 and wid.value == window_id:
            return app, win
    return None


def ax_frame(window):
    """Frame of a Spaceman window ref, read live through AX, or None."""
    found = ax_window(window["app"]["pid"], window["window_id"])
    if found is None:
        return None
    pos, size = ax_attr(found[1], "AXPosition"), ax_attr(found[1], "AXSize")
    if pos is None or size is None:
        return None
    xy, wh = (ctypes.c_double * 2)(), (ctypes.c_double * 2)()
    AX.AXValueGetValue(pos, AX_POINT, xy)
    AX.AXValueGetValue(size, AX_SIZE, wh)
    return {"x": xy[0], "y": xy[1], "width": wh[0], "height": wh[1]}


def ax_focus(window):
    """Bring the window's app to front and raise the window."""
    found = ax_window(window["app"]["pid"], window["window_id"])
    if found is None:
        return False
    app, win = found
    AX.AXUIElementSetAttributeValue(app, cfstr("AXFrontmost"), CF_TRUE)
    AX.AXUIElementSetAttributeValue(win, cfstr("AXMain"), CF_TRUE)
    AX.AXUIElementPerformAction(win, cfstr("AXRaise"))
    return True


def center(frame):
    return frame["x"] + frame["width"] / 2, frame["y"] + frame["height"] / 2


def nearest(current, candidates, direction):
    """Closest candidate whose center lies `direction` of current's center."""
    dx, dy = DIRECTIONS[direction]
    cx, cy = center(current)
    best, best_score = None, None
    for window, frame in candidates:
        px, py = center(frame)
        along = (px - cx) * dx + (py - cy) * dy
        across = abs((px - cx) * dy) + abs((py - cy) * dx)
        if along <= 1:
            continue
        score = along + 2 * across  # prefer windows in line over diagonal ones
        if best_score is None or score < best_score:
            best, best_score = window, score
    return best


def main():
    command = (sys.argv[1:] or ["next"])[0]
    state = json.loads(subprocess.check_output([SPACEMAN, "ctl", "debug"]))

    focused = (state.get("focused") or {}).get("window_id")
    tiles = state.get("tiles", [])
    floats = state.get("floating", [])

    workspace = next(
        (w["workspace"] for w in tiles + floats if w["window"]["window_id"] == focused),
        (state.get("active_workspaces") or [None])[0],
    )
    ws_tiles = [t for t in tiles if t["workspace"] == workspace]
    ws_floats = [f for f in floats if f["workspace"] == workspace]

    if command in DIRECTIONS:
        target = None
        if ws_floats:
            framed = [(t["window"], t["frame"]) for t in ws_tiles]
            framed += [(f["window"], ax_frame(f["window"])) for f in ws_floats]
            framed = [(w, fr) for w, fr in framed if fr is not None]
            current = next((fr for w, fr in framed if w["window_id"] == focused), None)
            if current is not None:
                target = nearest(current, [(w, fr) for w, fr in framed
                                           if w["window_id"] != focused], command)
        if target is None or not ax_focus(target):
            subprocess.run([SPACEMAN, "ctl", "focus", command], stdout=subprocess.DEVNULL)
        return

    # next|prev: tiles in reading order (top-to-bottom, left-to-right), then floats.
    step = -1 if command == "prev" else 1
    ordered = sorted(ws_tiles, key=lambda t: (t["frame"]["y"], t["frame"]["x"])) + ws_floats
    ids = [w["window"]["window_id"] for w in ordered]
    if not ids:
        return
    i = ids.index(focused) if focused in ids else -step
    ax_focus(ordered[(i + step) % len(ids)]["window"])


if __name__ == "__main__":
    main()
