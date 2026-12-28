"""Compare the player bundle with the platform build."""
import sys
from pathlib import Path
from zipfile import ZipFile


def directory_files(folder):
    return {
        path.relative_to(folder).as_posix(): path.read_bytes()
        for path in folder.rglob("*") if path.is_file()
    }


def read_assets(artifact, group="player_web"):
    folder = f"flutter_assets/assets/{group}/"
    if artifact.suffix == ".apk":
        prefix = "assets/" + folder
        with ZipFile(artifact) as archive:
            return {
                name[len(prefix):]: archive.read(name)
                for name in archive.namelist()
                if name.startswith(prefix) and not name.endswith("/")
            }
    return directory_files(artifact / "Frameworks/App.framework" / folder)


def verify(dist, actual, entry="index.html"):
    expected = directory_files(dist)
    if not expected.get(entry):
        raise ValueError(f"Missing {entry} in {dist}")
    changed = sorted(key for key in actual.keys() | expected.keys()
                     if actual.get(key) != expected.get(key))
    if changed:
        raise ValueError(f"Embedded files differ from {dist}: {changed}")


def verify_no_examples(artifact):
    if read_assets(artifact, "examples"):
        raise ValueError("Games must not be embedded in platform builds")


if __name__ == "__main__":
    build = Path(sys.argv[1])
    assets = read_assets(build)
    apps = Path(__file__).resolve().parents[1] / "apps"
    verify(apps / "player_web/dist", assets)
    verify_no_examples(build)
    print(f"{build.name}: {len(assets)} embedded files match dist byte for byte")
