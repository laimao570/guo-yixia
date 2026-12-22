#!/usr/bin/env python3
"""生成取源核心热更新清单 core/manifest.json + core/hgcore-<version>.js。

用法:
  HGCORE_PRIVATE_KEY=/path/to/hgcore-signing-key.pem \
    python3 scripts/publish_core.py --version 5 --min-build 4 [--max-build 6] \
        [--js HongGuo/Resources/hgcore.js] [--notes "修复说明"]

私钥是 Ed25519 PEM，只存发布机本地，绝不进仓库。
签名内容与 App 内 HGCoreUpdater.signatureOK 一致:
  "<version>|<minBuild>|<maxBuild 或空>|<sha256 hex 小写>"
公钥（原始 32 字节 base64）写死在 HongGuo/Core/HGCoreUpdater.swift，
换密钥必须同步改公钥并随新版 App 发布，旧版 App 验不过新清单（自动忽略，继续用自带核心）。
"""
import argparse
import base64
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile

REPO_RAW = "https://raw.githubusercontent.com/laimao570/guo-yixia/main"


def sign(private_key: str, payload: str) -> str:
    with tempfile.NamedTemporaryFile(delete=False) as f:
        f.write(payload.encode())
        payload_path = f.name
    sig_path = payload_path + ".sig"
    try:
        subprocess.run(
            ["openssl", "pkeyutl", "-sign", "-inkey", private_key,
             "-rawin", "-in", payload_path, "-out", sig_path],
            check=True, capture_output=True,
        )
        return base64.b64encode(open(sig_path, "rb").read()).decode()
    finally:
        for p in (payload_path, sig_path):
            if os.path.exists(p):
                os.remove(p)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--version", type=int, required=True, help="热更版本，必须 > App 的 HGCoreHotBase")
    ap.add_argument("--min-build", type=int, required=True)
    ap.add_argument("--max-build", type=int, default=None)
    ap.add_argument("--js", default="HongGuo/Resources/hgcore.js")
    ap.add_argument("--notes", default=None)
    ap.add_argument("--out-dir", default="core")
    args = ap.parse_args()

    private_key = os.environ.get("HGCORE_PRIVATE_KEY")
    if not private_key or not os.path.exists(private_key):
        print("缺私钥: 设置 HGCORE_PRIVATE_KEY 指向本地 Ed25519 私钥 PEM", file=sys.stderr)
        return 1

    data = open(args.js, "rb").read()
    sha256 = hashlib.sha256(data).hexdigest()
    payload = f"{args.version}|{args.min_build}|{args.max_build or ''}|{sha256}"
    manifest = {
        "version": args.version,
        "minBuild": args.min_build,
        "maxBuild": args.max_build,
        "sha256": sha256,
        "url": f"{REPO_RAW}/core/hgcore-{args.version}.js",
        "sig": sign(private_key, payload),
    }
    if args.notes:
        manifest["notes"] = args.notes

    os.makedirs(args.out_dir, exist_ok=True)
    js_out = os.path.join(args.out_dir, f"hgcore-{args.version}.js")
    shutil.copyfile(args.js, js_out)
    manifest_out = os.path.join(args.out_dir, "manifest.json")
    with open(manifest_out, "w") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"{manifest_out} + {js_out} ({len(data)} bytes, sha256 {sha256})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
