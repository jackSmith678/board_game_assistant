#!/usr/bin/env python3
"""Sign a personal game using the project's Dart SDK packager."""

import argparse
import base64
import os
from pathlib import Path
import secrets
import subprocess
import tempfile
from zipfile import BadZipFile, ZipFile

ROOT = Path(__file__).resolve().parents[1]
SOURCES = {"manifest.json": 16384, "server/main.js": 262144, "web/index.html": 1048576}


def unpack(source, folder):
    """Copy only SDK game sources. Never extract paths supplied by the archive."""
    if source.stat().st_size > 2 * 1024 * 1024:
        raise ValueError("ZIP 超过 2 MiB")
    with ZipFile(source) as archive:
        names = archive.namelist()
        allowed = set(SOURCES) | {"signature.ed25519", "developer.json"}
        if len(names) != len(set(names)) or not set(SOURCES) <= set(names) <= allowed:
            raise ValueError("请检查 ZIP 根目录、重复项和额外文件")
        for name, limit in SOURCES.items():
            info = archive.getinfo(name)
            if not 0 < info.file_size <= limit or info.flag_bits & 1:
                raise ValueError(f"{name} 为空、过大或已加密")
            dest = folder / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(archive.read(info))
        if "signature.ed25519" in names or "developer.json" in names:
            print("将用个人密钥重新签名，不沿用原签名和证书。")


def signing_key(existing):
    if existing:
        key = existing.expanduser().resolve(strict=True)
        if not key.is_file():
            raise ValueError("请指定已有的密钥文件")
        return key
    key = Path.home() / ".tongzhuo" / "personal.seed"
    key.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    if not key.exists():
        with key.open("xb") as stream:
            stream.write(base64.b64encode(secrets.token_bytes(32)) + b"\n")
        print(f"已创建个人密钥，请单独备份，不要分享或提交到仓库。\n{key}")
    if key.is_symlink() or not key.is_file():
        raise ValueError("个人密钥必须是普通文件")
    return key


def main():
    parser = argparse.ArgumentParser(description="签名自己的游戏目录或游戏 ZIP，保留原文件。")
    parser.add_argument("game", type=Path, help="游戏源码目录或 ZIP 路径")
    parser.add_argument("-o", "--output", type=Path, help="输出 ZIP 路径（不能已存在）")
    parser.add_argument("--key", type=Path, help="已有的 Base64 Ed25519 种子文件")
    parser.add_argument("--test", action="store_true", help="在游戏名称后显示（测试版）")
    args = parser.parse_args()
    os.umask(0o077)
    source = args.game.expanduser().resolve(strict=True)
    suffix = "-test.zip" if args.test else "-signed.zip"
    output = (args.output or ROOT / "build" / "signed_games" /
              ((source.name if source.is_dir() else source.stem) + suffix)).expanduser().absolute()
    if output.suffix.lower() != ".zip" or output.exists() or output.is_symlink():
        parser.error("请用 -o 指定一个尚不存在的 .zip 文件")
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as tmp:
        stage = Path(tmp)
        if source.is_file():
            unpack(source, stage)
            source = stage
        for name in SOURCES:
            if not (source / name).is_file():
                raise ValueError(f"缺少游戏文件 {name}")
        key = signing_key(args.key)
        package = stage / "signed.zip"
        cmd = ["dart", "run", "tool/package_game.dart", str(source), str(key), str(package)]
        if args.test:
            cmd.append("--test")
        result = subprocess.run(cmd, cwd=ROOT, check=True, stdout=subprocess.PIPE, text=True)
        # Publish the completed file without replacing any existing package.
        os.link(package, output)
        print(result.stdout.strip())
        print(f"签名完成：{output}")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        raise SystemExit(error.returncode) from None
    except (ValueError, OSError, BadZipFile, RuntimeError) as error:
        raise SystemExit(f"签名失败：{error}") from None
