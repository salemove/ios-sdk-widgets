"""Find a view in an apksim `dump-views` JSON file and print the center of its bounds.

apksim has no selector input, so an agent taps by coordinates. This turns a label into "x y".

Usage:
  python3 -I views.py DUMP.json          # list labelled views: text, id, bounds
  python3 -I views.py DUMP.json LABEL    # print "x y" of the view whose text, description, id or resourceId equals LABEL
"""
import json
import sys


def walk(node):
    if isinstance(node, dict):
        if "bounds" in node and node.get("shown", True):
            yield node
        for value in node.values():
            yield from walk(value)
    elif isinstance(node, list):
        for item in node:
            yield from walk(item)


def windows_of(dump):
    # apksim lists windows bottom to top. A dialog's window comes after the screen behind it.
    if isinstance(dump, dict) and isinstance(dump.get("windows"), list):
        return [window.get("root") for window in dump["windows"]]
    return [dump]


def label_of(view):
    return view.get("text") or view.get("desc") or ""


def matches(view, wanted):
    return wanted in (label_of(view), view.get("id"), view.get("resourceId"))


def main():
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    with open(sys.argv[1]) as dump:
        windows = windows_of(json.load(dump))
    if len(sys.argv) == 2:
        for view in (view for window in windows for view in walk(window)):
            if label_of(view):
                print(repr(label_of(view)), view.get("id"), view["bounds"])
        return
    wanted = sys.argv[2]
    # The topmost window wins, because the views behind a dialog are in the dump but a tap reaches the dialog.
    for window in reversed(windows):
        view = next((view for view in walk(window) if matches(view, wanted)), None)
        if view:
            left, top, right, bottom = view["bounds"]
            print((left + right) // 2, (top + bottom) // 2)
            return
    sys.exit(f"no view with text, description, id or resourceId {wanted!r}")


if __name__ == "__main__":
    main()
