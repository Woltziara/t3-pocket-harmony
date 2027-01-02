#!/usr/bin/env python3
"""Build the current sources in a private temporary directory. No device writes."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]


def load_json(path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        raise SystemExit(f"Cannot read {path.name} as strict JSON. Check the local file.") from None


def prepare(directory, name, bundle, signing):
    for folder in ("AppScope", "entry", "hvigor", "scripts"):
        shutil.copytree(ROOT / folder, directory / folder,
                        ignore=shutil.ignore_patterns("build", "oh_modules", ".hvigor", "__pycache__"))
    for file in ("oh-package.json5", "hvigorfile.ts"):
        shutil.copyfile(ROOT / file, directory / file)
    profile = load_json(ROOT / "build-profile.json5")
    # Never inherit the tracked checkout's local DevEco signing selection.
    app = profile["app"]
    app["signingConfigs"] = []
    for product in app["products"]:
        product.pop("signingConfig", None)
    if signing:
        private = Path(signing).expanduser().resolve()
        if ROOT == private or ROOT in private.parents:
            raise SystemExit("Store the signing file outside this checkout.")
        config = load_json(private)
        if not isinstance(config, dict) or not config.get("name") or not isinstance(config.get("material"), dict):
            raise SystemExit("Expected a single DevEco signingConfigs object, not the entire profile.")
        for key in ("storeFile", "profile", "certpath"):
            path = Path(config["material"].get(key, "")).expanduser()
            if not path.is_absolute() or not path.is_file():
                raise SystemExit(f"Provide an absolute local path for {key}.")
            config["material"][key] = str(path)
        app["signingConfigs"] = [config]
        next(p for p in app["products"] if p["name"] == "default")["signingConfig"] = config["name"]
    target = directory / "build-profile.json5"
    target.write_text(json.dumps(profile, ensure_ascii=False), encoding="utf-8")
    manifest = directory / "AppScope/app.json5"
    data = load_json(manifest)
    if bundle:
        if not re.fullmatch(r"[a-zA-Z]\w*(?:\.[a-zA-Z]\w*)+", bundle, re.ASCII):
            raise SystemExit("Expected a reverse-domain bundle name.")
        data["app"]["bundleName"] = bundle
        manifest.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    if name:
        if not name.strip() or any(ord(c)<32 for c in name):
            raise SystemExit("Choose a nonempty single-line display name.")
        label = directory / "AppScope/resources/base/element/string.json"
        catalog = load_json(label)
        next(i for i in catalog["string"] if i["name"] == "app_name")["value"] = name
        label.write_text(json.dumps(catalog, ensure_ascii=False), encoding="utf-8")
    return data["app"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--name", help="local launcher label")
    parser.add_argument("--bundle", help="use your own HarmonyOS application ID")
    parser.add_argument("--signed", action="store_true", help="use T3_POCKET_SIGNING (local JSON path only)")
    opts = parser.parse_args()
    signing = os.environ.get("T3_POCKET_SIGNING") if opts.signed else None
    if opts.signed and not signing:
        parser.error("set T3_POCKET_SIGNING to a private file outside the checkout")
    kind = "signed" if signing else "unsigned"
    artifacts = ROOT / ".local" / "artifacts"
    artifacts.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=artifacts) as folder:
        work = Path(folder)
        identity = prepare(work, opts.name, opts.bundle, signing)
        # The toolchain never needs the path of the extra signing JSON.
        env = os.environ.copy()
        env.pop("T3_POCKET_SIGNING", None)
        result = subprocess.run(["bash", "scripts/build.sh"], env=env, cwd=work,
                                stdout=subprocess.DEVNULL if signing else None,
                                stderr=subprocess.DEVNULL if signing else None)
        if result.returncode:
            raise SystemExit("Build failed. Check the SDK, signing material and bundle in DevEco locally.")
        filename = "entry-default-" + kind + ".hap"
        hap = work / "entry/build/default/outputs/default" / filename
        with zipfile.ZipFile(hap) as archive:
            module = json.loads(archive.read("module.json"))["app"]
            if any(identity[k] != module[k] for k in ("bundleName","versionCode","versionName")):
                raise SystemExit("Output bundle or version mismatch")
        os.replace(hap, artifacts / filename)
        print(f"Built {identity['versionName']} ({identity['versionCode']}) .local/artifacts/{filename}")


if __name__ == "__main__":
    os.umask(0o077)
    main()
