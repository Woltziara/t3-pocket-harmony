"""Check an expanded, idle text composer. No clicks, app launches, or device changes."""
import re
import sys
from pathlib import Path

KEYS = ("composer-model", "composer-mic", "composer-send")


def inspect_row(rows):
    boxes = []
    for key in KEYS:
        items = [r for r in rows if r.get("key") == key]
        if len(items) != 1:
            raise ValueError(f"Expected one {key} in expanded composer")
        x, y, right, bottom = map(int, re.findall(r"-?\d+", items[0]["bounds"]))
        if x >= right or y >= bottom:
            raise ValueError(f"Invalid bounds for {key}")
        boxes.append((x, y, right, bottom))
    if max(b[1] for b in boxes) >= min(b[3] for b in boxes):
        raise ValueError("Expected one horizontal row")
    return [b[0] - a[2] for a, b in zip(boxes, boxes[1:])]


def verdict(gaps):
    # Hit boxes can intentionally touch. Do not infer a visual gap from them.
    return "overlap" if min(gaps) < 0 else "touching" if min(gaps) == 0 else "separated"


def self_test():
    # Reuse the previous fold test with synthetic input only, never call hdc.
    from unittest.mock import patch
    import simulator_fold as fold

    def row(key, x, right, text=""):
        return dict(key=key, text=text, bounds=f"[{x},1900][{right},2000]")

    for step, expected in [(120, "separated"), (100, "touching"), (60, "overlap")]:
        rows = [row("nav-聊天", 0, 160), row("thread-search-open", 250, 410),
                row("project-files", 2900, 3000), row("composer-preview", 1300, 2670, fold.draft),
                dict(text=fold.title)]
        rows += [row(k, 2700+i*step, 2800+i*step) for i, k in enumerate(KEYS)]
        with patch.object(fold, "fold"), patch.object(fold.time, "sleep"), patch.object(fold, "dump", return_value=rows):
            try:
                fold.transition("triple", 3184, True, True, 1200)
                previous = "accepted"
            except AssertionError:
                previous = "rejected"
        state = verdict(inspect_row(rows))
        if state != expected:
            raise AssertionError((expected, state))
        print(f"fixture {expected}, fold check {previous}, geometry {state}")
    try:
        inspect_row(rows[:-1])
    except ValueError:
        print("Missing required control detected")
    else:
        raise AssertionError("Missing control not detected")


if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    if sys.argv[1:] == ["--self-test"]:
        self_test()
    elif sys.argv[1:] == ["--simulator"]:
        from simulator_smoke import dump
        gaps = inspect_row(dump())
        print("Control gaps (px)", gaps, verdict(gaps))
        sys.exit({"overlap": 1, "touching": 3, "separated": 0}[verdict(gaps)])
    else:
        sys.exit("Specify --self-test or --simulator")
