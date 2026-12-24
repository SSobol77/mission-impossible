#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Skies of Clans • Linux / Android. Run python3 SkyClans.py from the project directory."""
import argparse
import http.client
import hashlib
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.request
import zipfile

if sys.version_info < (3, 11):
    sys.exit("Skies of Clans wymaga Pythona 3.11 lub nowszego.")

HOME = Path.home().resolve()
NAME = "Godot_v4.8-stable_linux.x86_64"
URL = f"https://github.com/godotengine/godot-builds/releases/download/4.8-stable/{NAME}.zip"
# The archive digest is pinned by .github/workflows/ci.yml at f4ea395.
ZIP_SHA = "3b56f9fe8f0ea24c9af9ed820d6f7897664aef4aa0fba5fa8cfc2ed6022782bba1a7a1ca69b940e680b0e942b3e154c651db1609c9eb9c96f31f2fad8352193b"
BIN_SHA = "282e94c68452b889e85f8ce42bc08ddc3bab8fce0633c567ddd4856c02e1942a"
LOCAL = HOME / ".local/opt/sky-clans/godot-4.8" / NAME
ROOT = Path(__file__).resolve().parent
PROJECT_FILES = ("project.godot", "default_bus_layout.tres", "icon.svg", "icon.svg.import")
# Of the addons only the WebRTC extension runs in the game; without it Internet play is off.
PROJECT_DIRS = ("src", "assets", "content", "i18n", "addons/webrtc_native")
POINTER = b"version https://git-lfs.github.com/spec/v1"
CACHE_FORMAT = b"sky-clans-runtime-v1"


def digest(path, kind="sha256"):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, kind).hexdigest()


def candidates():
    """Prefer a user override, followed by a managed installation and system paths."""
    candidates = [os.getenv("GODOT_BIN"), LOCAL, shutil.which("godot"), shutil.which("godot4")]
    for directory in (HOME / ".local/bin", HOME / "Applications", Path("/opt/godot/4.8"),
                      Path("/opt/godot"), Path("/opt"), Path("/usr/games")):
        candidates.extend(directory / name for name in (NAME, "godot", "godot4"))
    return candidates


def locate():
    """Ignore stale overrides and incompatible engines, including Godot 3 and 4.7."""
    seen = set()
    for candidate in candidates():
        if not candidate:
            continue
        if candidate == LOCAL and LOCAL.is_symlink():
            raise RuntimeError(f"Nieoczekiwany odsyłacz w {LOCAL}")
        path = Path(candidate).expanduser().resolve()
        if path in seen:
            continue
        seen.add(path)
        if not path.is_file() or not os.access(path, os.X_OK):
            if str(candidate) == os.getenv("GODOT_BIN"):
                print("Pomijam niedostępny GODOT_BIN:", path)
            continue
        if path == LOCAL and digest(path) != BIN_SHA:
            raise RuntimeError(f"Niezgodny plik silnika w {path}. Nie uruchamiam go.")
        try:
            result = subprocess.run([path, "--version"], capture_output=True, text=True, timeout=15)
        except (OSError, subprocess.TimeoutExpired) as exc:
            print("Pomijam", path, exc)
            continue
        version = result.stdout.strip()
        if result.returncode == 0 and re.match(r"^4\.8(?:\.\d+)?\.stable\b", version):
            print("Godot", version, path)
            return path
        print("Pomijam niezgodną wersję", path, version[:90])
    return None


def install(offline=False):
    """Install the pinned editor in user space without modifying system files."""
    if platform.system() != "Linux" or platform.machine() != "x86_64":
        raise RuntimeError("Instalator obsługuje Linux x86_64.")
    LOCAL.parent.mkdir(parents=True, exist_ok=True)
    if LOCAL.exists() or LOCAL.is_symlink():
        raise RuntimeError(f"Nie nadpiszę istniejącej ścieżki {LOCAL}.")
    with tempfile.TemporaryDirectory(dir=LOCAL.parent) as tmp:
        binary = Path(tmp) / NAME
        archive = HOME / "Downloads" / (NAME + ".zip")
        for raw in (HOME / "Downloads" / NAME, HOME / "Downloads" / NAME / NAME):
            if raw.is_file() and digest(raw) == BIN_SHA:
                shutil.copyfile(raw, binary)
                break
        else:
            if not archive.is_file():
                if offline:
                    raise RuntimeError("Brak poprawnej lokalnej paczki Godota 4.8. Uruchom bez --offline.")
                archive = Path(tmp) / "download.zip"
                print("Pobieram oficjalny Godot 4.8 z", URL, flush=True)
                request = urllib.request.Request(URL, headers={"User-Agent": "SkyClans-Launcher/1"})
                with urllib.request.urlopen(request, timeout=90) as response, archive.open("xb") as out:
                    if not response.geturl().startswith("https://"):
                        raise RuntimeError("Wymagany jest adres HTTPS.")
                    for chunk in iter(lambda: response.read(1024 * 1024), b""):
                        out.write(chunk)
                        if out.tell() % (16 * 1024 * 1024) == 0:
                            print(f"Pobrano {out.tell() // (1024 * 1024)} MiB", flush=True)
                        if out.tell() > 128 * 1024 * 1024:
                            raise RuntimeError("Przekroczono limit rozmiaru paczki Godota.")
            if digest(archive, "sha512") != ZIP_SHA:
                raise RuntimeError(f"Błędna suma SHA-512 archiwum {archive}. Nie instaluję.")
            print("SHA-512 archiwum zgodna z projektem.")
            with zipfile.ZipFile(archive) as z, z.open(NAME) as src, binary.open("xb") as out:
                shutil.copyfileobj(src, out)
        if digest(binary) != BIN_SHA:
            raise RuntimeError("Błędna suma programu. Nie instaluję.")
        binary.chmod(0o755)
        try:
            os.link(binary, LOCAL)
        except FileExistsError:
            # Another launch may have completed the same verified installation.
            if LOCAL.is_symlink() or digest(LOCAL) != BIN_SHA:
                raise
    print("Zainstalowano", LOCAL)


def android(repo, env, deploy):
    def adb(*args):
        return subprocess.check_output(["adb", *args], env=env, text=True).strip()
    print("SDK", env["ANDROID_HOME"])
    devices = [line.split() for line in adb("devices").splitlines()[1:] if line.strip()]
    if len(devices) != 1 or devices[0][1:] != ["device"]:
        raise RuntimeError("Wymagane jedno gotowe urządzenie. Stany: " + str([d[1:] for d in devices]))
    serial = devices[0][0]
    abi = adb("-s", serial, "shell", "getprop", "ro.product.cpu.abilist")
    print("ABI", abi)
    if adb("-s", serial, "shell", "getprop", "sys.boot_completed") != "1":
        raise RuntimeError("Poczekaj na start Androida.")
    if "arm64-v8a" not in abi.split(","):
        raise RuntimeError("Obecne APK wymaga arm64-v8a.")
    if deploy:
        version = re.search(r'^config/version="([0-9.]+)"', (repo / "project.godot").read_text(), re.M)
        if not version:
            raise RuntimeError("Nie znaleziono wersji projektu.")
        apk = repo / "build/android" / f"sky-clans-{version[1]}-arm64-debug.apk"
        checksum = Path(str(apk) + ".sha256").read_text().split()
        if not checksum or digest(apk) != checksum[0]:
            raise RuntimeError("Błędna suma APK.")
        result = adb("-s", serial, "install", "-r", str(apk))
        print(result)
        if "Success" not in result.splitlines():
            raise RuntimeError("Instalacja nie została potwierdzona.")
        print(adb("-s", serial, "shell", "monkey", "-p", "com.glaeron.skyclans", "1"))


def project_files(repo):
    """Select runtime data only. Never copy editor state, credentials or other builds."""
    for name in PROJECT_FILES:
        yield repo / name
    for name in PROJECT_DIRS:
        folder = repo / name
        if not folder.is_dir():
            raise RuntimeError(f"Brak katalogu projektu {folder}")
        for path in sorted(folder.rglob("*")):
            if path.is_file() and path.suffix not in {".translation", ".tmp", ".bak", ".pyc"}:
                yield path


def has_pointers(files):
    for path in files:
        if path.stat().st_size <= 1024:
            with path.open("rb") as stream:
                if stream.readline().strip() == POINTER:
                    return True
    return False


def assets(repo, offline):
    """A complete source tree works offline, even without a Git executable."""
    files = list(project_files(repo))
    if not has_pointers(files):
        return files
    if offline or not (repo / ".git").exists() or not shutil.which("git"):
        raise RuntimeError("Brakuje danych Git LFS. Użyj pełnego klonu z Git LFS i wykonaj git lfs pull.")
    print("Pobieram brakujące zasoby przez Git LFS.", flush=True)
    subprocess.run(["git", "lfs", "pull"], cwd=repo, check=True)
    files = list(project_files(repo))
    if has_pointers(files):
        raise RuntimeError("Git LFS pozostawił niepobrane zasoby. Sprawdź git lfs status.")
    return files


def run_engine(engine, project, options, log, *, quiet=False):
    """Stream diagnostics to a log, retaining real engine exit codes."""
    print("Log", log, flush=True)
    with log.open("w", encoding="utf-8") as out, subprocess.Popen(
        [engine, "--path", project, *options], cwd=project, stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT, text=True, errors="replace"
    ) as proc:
        errors = False
        for line in proc.stdout:
            out.write(line)
            errors |= "ERROR:" in line
            if not quiet:
                print(line, end="", flush=True)
        status = proc.wait()
    if status:
        raise RuntimeError(f"Godot zakończył pracę z kodem {status}. Zobacz {log}")
    return errors


def runtime(repo, files, engine, cache, logs):
    """Import a private snapshot so Godot cannot rewrite tracked .import files."""
    key = hashlib.sha256(CACHE_FORMAT)
    key.update(str(engine).encode())
    key.update(str(engine.stat().st_mtime_ns).encode())
    for path in files:
        key.update(os.fsencode(path.relative_to(repo)) + b"\0")
        key.update(bytes.fromhex(digest(path)))
    target = cache / key.hexdigest()
    marker = Path(".godot/global_script_class_cache.cfg")
    if (target / marker).is_file() and (target / "project.godot").is_file():
        return target
    print("Przygotowuję zasoby gry. Pierwszy import może chwilę potrwać.", flush=True)
    with tempfile.TemporaryDirectory(dir=cache, prefix="import-") as tmp:
        staging = Path(tmp) / "game"
        for path in files:
            dest = staging / path.relative_to(repo)
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, dest)
        # Some custom theme resources are resolved before the first font import.
        for attempt in (1, 2):
            log = logs / f"import-{attempt}.log"
            errors = run_engine(engine, staging, ["--headless", "--import"], log, quiet=True)
            if not errors and (staging / marker).is_file():
                break
        else:
            raise RuntimeError(f"Import zasobów nie powiódł się. Sprawdź {log}")
        try:
            staging.rename(target)
        except OSError:
            if not (target / marker).is_file():
                raise
    return target


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=ROOT, help="Katalog projektu")
    parser.add_argument("--offline", action="store_true", help="Bez pobierania Godota i zasobów")
    parser.add_argument("--setup", action="store_true", help="Wykonaj test startu przed grą")
    parser.add_argument("--opengl", action="store_true", help="Użyj OpenGL zamiast Vulkan")
    parser.add_argument("--avd", help="Nazwa emulatora Android Studio dla --android")
    modes = parser.add_mutually_exclusive_group()
    for mode, help_text in {
        "check": "Sprawdź start przez 60 klatek bez okna",
        "editor": "Otwórz oryginalny projekt w edytorze",
        "touch": "Włącz podgląd sterowania dotykowego",
        "export-linux": "Uruchom eksport Linux z repozytorium",
        "export-android": "Uruchom eksport Android z repozytorium",
        "android": "Zbuduj APK, uruchom emulator Android Studio, zainstaluj i otwórz grę",
        "android-check": "Sprawdź gotowość i ABI urządzenia",
        "install-android": "Zainstaluj istniejące APK i uruchom je",
    }.items():
        modes.add_argument("--" + mode, action="store_true", help=help_text)
    args = parser.parse_args()
    if args.avd and not args.android:
        parser.error("--avd wymaga --android")
    if args.android:
        import tools.android_emulator as emulator
        android_env, signer = emulator.toolchain()
        avd = emulator.select(android_env, args.avd or os.getenv("SKYCLANS_AVD"))
        print("Wybrany emulator Android Studio", avd, flush=True)
    repo = args.repo.expanduser().resolve()
    if not (repo / "project.godot").is_file():
        raise RuntimeError(f"Brak project.godot w {repo}. Pobierz cały projekt.")
    env = os.environ.copy()
    if args.android_check or args.install_android or args.export_android:
        sdk = env.get("ANDROID_HOME") or env.get("ANDROID_SDK_ROOT") or str(HOME / "Android/Sdk")
        env["ANDROID_HOME"] = sdk
        env["PATH"] = f"{sdk}/platform-tools:{sdk}/emulator:" + env.get("PATH", os.defpath)
        if env.get("JAVA_HOME"):
            env["PATH"] = env["JAVA_HOME"] + "/bin:" + env["PATH"]
    if args.android_check or args.install_android:
        android(repo, env, args.install_android)
        return 0
    files = assets(repo, args.offline)
    engine = locate()
    if not engine:
        install(offline=args.offline)
        engine = locate()
        if not engine:
            raise RuntimeError(f"Nie udało się uruchomić {LOCAL}. Sprawdź uprawnienia i biblioteki.")
    env["GODOT_BIN"] = str(engine)
    if args.export_linux or args.export_android:
        target = "linux" if args.export_linux else "android"
        return subprocess.call(["bash", f"tools/export_{target}.sh"], cwd=repo, env=env)
    cache = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache").expanduser().resolve() / "sky-clans"
    logs = cache / "logs"
    logs.mkdir(parents=True, exist_ok=True)
    project = repo if args.editor else runtime(repo, files, engine, cache, logs)
    if args.android:
        apk = emulator.build(repo, project, engine, cache, android_env, signer, args.offline, args.opengl)
        serial = emulator.boot(android_env, avd, logs / "android-emulator.log")
        emulator.deploy(android_env, avd, serial, apk)
        return 0
    if args.setup or args.check:
        log = logs / "boot.log"
        if run_engine(engine, project, ["--headless", "--quit-after", "60"], log):
            raise RuntimeError(f"Błąd startu. Sprawdź {log}")
        print("Start bez okna zakończony po 60 klatkach.")
    if args.check:
        return 0
    if not (env.get("DISPLAY") or env.get("WAYLAND_DISPLAY")):
        raise RuntimeError("Brak sesji graficznej. Otwórz terminal na pulpicie lub użyj --check.")
    options = []
    if args.editor:
        options.append("--editor")
    if args.opengl:
        options.extend(["--rendering-method", "gl_compatibility", "--rendering-driver", "opengl3"])
    if args.touch:
        options.extend(["--", "--touch"])
    run_engine(engine, project, options, logs / "linux.log")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, RuntimeError, subprocess.SubprocessError, zipfile.BadZipFile,
            http.client.HTTPException, EOFError) as exc:
        print("Błąd:", exc, file=sys.stderr)
        sys.exit(1)
    except KeyboardInterrupt:
        sys.exit(130)
