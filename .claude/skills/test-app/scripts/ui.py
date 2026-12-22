"""Find an element in an AXe `describe-ui` JSON tree and print where to tap it.

`axe tap --id` fails when two elements share an id, as the JWT alert's buttons do, or when nothing accessible
is at the element's tap point, as with `bubble_view`. This turns an id, label or value into "x y".
It reads the plain `axe describe-ui` JSON. The `--agent` output has another shape, and this finds nothing in it.

Usage:
  axe describe-ui --udid $UDID | python3 -I ui.py -             # list elements: type, id, label, value, centre
  axe describe-ui --udid $UDID | python3 -I ui.py - TEXT        # "x y" of the last element whose id, label or value is TEXT
  axe describe-ui --udid $UDID | python3 -I ui.py - --has TEXT  # yes or no
A file path works in place of -, but - keeps the tree out of files.
The list is refused while a token alert or the Settings screen is open, because they show a token or the site and
queue IDs. The other two forms print only a point, or yes or no, so they are safe there.
"""
import json
import sys

# While one of these alerts is open, the tree holds the token in a text field value.
TOKEN_ALERTS = ("Add JWT authentication token", "Refresh access token")
# Settings and its queue picker (GliaTestApp/Views/Settings) show the site ID and queue IDs.
SETTINGS_IDS = ("screen_settings_barButtonItem_done", "settings_siteId_textfield")
SETTINGS_LABELS = ("Select Queue",)


def walk(node):
    if isinstance(node, list):
        for item in node:
            yield from walk(item)
    elif isinstance(node, dict):
        yield node
        yield from walk(node.get("children") or [])


def matches(element, wanted):
    return wanted in (element.get("AXUniqueId"), element.get("AXLabel"), element.get("AXValue"))


def centre(element):
    frame = element["frame"]
    return round(frame["x"] + frame["width"] / 2), round(frame["y"] + frame["height"] / 2)


def refusal(elements):
    if any(element.get("AXLabel") in TOKEN_ALERTS for element in elements):
        return "A token alert is open. Its text field holds the token, so nothing is listed."
    if any(element.get("AXUniqueId") in SETTINGS_IDS or element.get("AXLabel") in SETTINGS_LABELS
           for element in elements):
        return "The Settings screen is open. It shows the site and queue IDs, so nothing is listed."
    return None


def main():
    args = sys.argv[1:]
    if not args or args[0] in ("-h", "--help"):
        print(__doc__)
        return
    if len(args) > 3 or (len(args) == 3 and args[1] != "--has"):
        sys.exit(__doc__)
    source = sys.stdin if args[0] == "-" else open(args[0])
    elements = list(walk(json.load(source)))
    if len(args) == 3:
        print("yes" if any(matches(element, args[2]) for element in elements) else "no")
        return
    if len(args) == 1:
        reason = refusal(elements)
        if reason:
            sys.exit(reason)
        for element in elements:
            if "frame" in element and (element.get("AXUniqueId") or element.get("AXLabel") or element.get("AXValue")):
                print(element.get("type"), repr(element.get("AXUniqueId")), repr(element.get("AXLabel")),
                      repr(element.get("AXValue")), *centre(element))
        return
    # An alert comes after the screen behind it in the tree, so the last match is the one a tap reaches.
    found = [element for element in elements if matches(element, args[1]) and "frame" in element]
    if not found:
        sys.exit(f"no element with id, label or value {args[1]!r}")
    print(*centre(found[-1]))


if __name__ == "__main__":
    main()
