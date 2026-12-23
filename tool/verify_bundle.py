"""Compare Vite output with the files shipped by the platform build."""
import sys
from pathlib import Path
from zipfile import ZipFile


def directory_files(folder):
    return {
        path.relative_to(folder).as_posix(): path.read_bytes()
        for path in folder.rglob("*") if path.is_file()
    }


def read_assets(artifact):
    folder = "flutter_assets/assets/player_web/"
    if artifact.suffix == ".apk":
        prefix = "assets/" + folder
        with ZipFile(artifact) as archive:
            return {
                name[len(prefix):]: archive.read(name)
                for name in archive.namelist()
                if name.startswith(prefix) and not name.endswith("/")
            }
    return directory_files(artifact / "Frameworks/App.framework" / folder)


def verify(dist, actual):
    expected = directory_files(dist)
    if not expected.get("index.html"):
        raise ValueError("Missing player entry")
    changed = sorted(key for key in actual.keys() | expected.keys()
                     if actual.get(key) != expected.get(key))
    if changed:
        raise ValueError(f"Player files differ from dist: {changed}")


if __name__ == "__main__":
    build = Path(sys.argv[1])
    assets = read_assets(build)
    verify(Path(__file__).resolve().parents[1] / "apps/player_web/dist", assets)
    print(f"{build.name}: {len(assets)} embedded files match dist byte for byte")
