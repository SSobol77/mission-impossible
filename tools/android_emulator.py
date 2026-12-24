# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Isolated Godot debug export and deployment to an Android Studio AVD."""
import hashlib
import json
import os
import platform
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time
import urllib.request
import zipfile

PACKAGE = "com.glaeron.skyclans"
ABIS = {"arm64-v8a", "x86_64"}
TPZ = "Godot_v4.8-stable_export_templates.tpz"
URL = "https://github.com/godotengine/godot-builds/releases/download/4.8-stable/" + TPZ
# Same archive as the Android CI workflow.
SHA512 = "1a9f118018565249d83751c9278940b08c1c00bf5c02951a55741a122cefed497fe7178832ec3818b3887f7adab03b0e4f07b0526080325292d2a08679f7e307"
TEMPLATES = ("android_debug.apk", "android_release.apk", "version.txt")


def checksum(path, algorithm="sha256"):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, algorithm).hexdigest()


def templates(cache, offline):
    data = Path(os.getenv("XDG_DATA_HOME") or Path.home() / ".local/share")
    target = cache / "android-4.8.stable"
    for directory in (data / "godot/export_templates/4.8.stable", target):
        if all((directory / f).is_file() for f in TEMPLATES[:2]):
            return directory
    archive = Path.home() / "Downloads" / TPZ
    with tempfile.TemporaryDirectory(dir=cache) as tmp:
        if not archive.is_file():
            if offline:
                raise RuntimeError(f"Brak szablonów Android. Umieść {TPZ} w ~/Downloads.")
            print("Pobieram szablony Godot 4.8 (ok. 1,3 GiB)…", flush=True)
            archive = Path(tmp) / TPZ
            with urllib.request.urlopen(URL, timeout=120) as src, archive.open("wb") as dst:
                shutil.copyfileobj(src, dst, 1024 * 1024)
        if checksum(archive, "sha512") != SHA512:
            raise RuntimeError(f"Niezgodna suma SHA-512 archiwum {TPZ}.")
        with zipfile.ZipFile(archive) as bundle:
            for name in TEMPLATES:
                with bundle.open("templates/" + name) as src, (Path(tmp) / name).open("wb") as dst:
                    shutil.copyfileobj(src, dst)
        target.mkdir(exist_ok=True)
        for name in TEMPLATES:
            (Path(tmp) / name).replace(target / name)
    return target


def toolchain():
    home = Path.home()
    adb = shutil.which("adb")
    roots = [os.getenv("ANDROID_HOME"), os.getenv("ANDROID_SDK_ROOT"), home / "Android/Sdk",
             Path(adb).resolve().parents[1] if adb else None]
    for root in filter(None, roots):
        sdk = Path(root).expanduser().resolve()
        if all(os.access(sdk / f, os.X_OK) for f in ("platform-tools/adb", "emulator/emulator")):
            break
    else:
        raise RuntimeError("SDK Manager → SDK Tools: zainstaluj Android Emulator i Platform-Tools. Sprawdź ANDROID_HOME.")
    for item in ("platforms/android-36/android.jar", "cmdline-tools/latest/bin/sdkmanager"):
        if not (sdk / item).is_file():
            raise RuntimeError(f"Brak {sdk / item}. W SDK Manager dodaj Android SDK Platform 36 i Command-line Tools (latest).")
    signers = [p for p in sdk.glob("build-tools/*/apksigner")
               if re.fullmatch(r"[0-9]+(?:\.[0-9]+)*", p.parent.name) and os.access(p, os.X_OK)]
    if not signers:
        raise RuntimeError("SDK Manager → SDK Tools: zainstaluj Android SDK Build-Tools 36.1.0.")
    signer = max(signers, key=lambda p: tuple(map(int, p.parent.name.split("."))))
    java = shutil.which("java")
    choices = [os.getenv("JAVA_HOME"), "/opt/android-studio/jbr", home / "android-studio/jbr",
               "/snap/android-studio/current/jbr", *home.glob(".local/share/JetBrains/Toolbox/apps/android-studio*/jbr"),
               Path(java).resolve().parents[1] if java else None, "/usr/lib/jvm/default-java"]
    for entry in filter(None, choices):
        jdk = Path(entry).expanduser().resolve()
        if all(os.access(jdk / "bin" / f, os.X_OK) for f in ("java", "keytool")):
            version = subprocess.run([jdk / "bin/java", "-version"], capture_output=True, timeout=15)
            match = re.search(rb'version "(\d+)', version.stderr + version.stdout)
            if not version.returncode and match and int(match[1]) >= 17:
                break
    else:
        raise RuntimeError("Ustaw JAVA_HOME na JDK 17+ lub katalog jbr Android Studio.")
    env = dict(os.environ, ANDROID_HOME=str(sdk), ANDROID_SDK_ROOT=str(sdk), JAVA_HOME=str(jdk),
               PATH=str(jdk / "bin") + os.pathsep + os.getenv("PATH", os.defpath))
    return env, signer


def debug_key(env):
    if env.get("GODOT_ANDROID_KEYSTORE_DEBUG_PATH"):
        return
    key = Path.home() / ".android/debug.keystore"
    key.parent.mkdir(parents=True, exist_ok=True)
    if not key.exists():
        # Publish only a complete debug key and never overwrite an existing one.
        with tempfile.TemporaryDirectory(dir=key.parent) as tmp:
            new = Path(tmp) / key.name
            subprocess.run(["keytool", "-genkeypair", "-keystore", new, "-storepass", "android",
                            "-alias", "androiddebugkey", "-keypass", "android", "-keyalg", "RSA",
                            "-keysize", "2048", "-validity", "10000", "-dname", "CN=Android Debug,O=Android,C=US"],
                           check=True, env=env, timeout=60)
            new.chmod(0o600)
            os.link(new, key)
    env.update(GODOT_ANDROID_KEYSTORE_DEBUG_PATH=str(key),
               GODOT_ANDROID_KEYSTORE_DEBUG_USER="androiddebugkey", GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD="android")


def emulator_settings(source, opengl):
    """Apply renderer overrides only to the private Android export."""
    if opengl:
        source = re.sub(r'(?m)^(renderer/rendering_method(?:\.mobile)?)="mobile"$',
                        r'\1="gl_compatibility"', source)
    return source


def emulator_presets(source):
    """Enables x86_64 in the debug preset named "Android" only; None if that preset is not as expected.

    Other presets (the Gradle/AAB "Android Release" preset of M6-01) are left unchanged.
    """
    sections = re.split(r"(?m)^(?=\[preset\.)", source)
    names = {}
    for section in sections:
        header = re.match(r"\[preset\.(\d+)\]", section)
        name = re.search(r'(?m)^name="([^"]*)"', section)
        if header and name:
            names[name.group(1)] = header.group(1)
    number = names.get("Android")
    if number is None:
        return None
    for index, section in enumerate(sections):
        if section.startswith(f"[preset.{number}.options]"):
            if section.count("architectures/x86_64=false") != 1 or f'package/unique_name="{PACKAGE}"' not in section:
                return None
            sections[index] = section.replace("architectures/x86_64=false", "architectures/x86_64=true")
            return "".join(sections)
    return None


def build(repo, project, engine, cache, env, signer, offline, opengl=False):
    source = templates(cache, offline)
    output = repo / "build/android-emulator"
    output.mkdir(parents=True, exist_ok=True)
    final = output / "sky-clans-emulator-debug.apk"
    log = cache / "logs/android-export.log"
    print("Buduję APK dla x86_64 i ARM64. Log", log, flush=True)
    with tempfile.TemporaryDirectory(dir=output) as tmp:
        root = Path(tmp)
        stage = root / "game"
        shutil.copytree(project, stage)
        settings = stage / "project.godot"
        settings.write_text(emulator_settings(settings.read_text(), opengl))
        preset = emulator_presets((repo / "export_presets.cfg").read_text())
        if preset is None:
            raise RuntimeError("Sprawdź konfigurację presetu Android w export_presets.cfg.")
        (stage / "export_presets.cfg").write_text(preset)
        config = root / "config/godot"
        config.mkdir(parents=True)
        (config / "editor_settings-4.8.tres").write_text(
            '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
            'export/android/shutdown_adb_on_exit = false\n'
            f'export/android/android_sdk_path = {json.dumps(env["ANDROID_HOME"], ensure_ascii=False)}\n'
            f'export/android/java_sdk_path = {json.dumps(env["JAVA_HOME"], ensure_ascii=False)}\n')
        directory = root / "data/godot/export_templates/4.8.stable"
        directory.parent.mkdir(parents=True)
        directory.symlink_to(source.resolve(), target_is_directory=True)
        private = dict(env, XDG_CONFIG_HOME=str(config.parent), XDG_DATA_HOME=str(root / "data"))
        debug_key(private)
        apk = root / final.name
        with log.open("w") as stream:
            result = subprocess.run([engine, "--headless", "--path", stage, "--export-debug", "Android", apk],
                                    cwd=stage, env=private, stdout=stream, stderr=subprocess.STDOUT, timeout=600)
        if result.returncode or not apk.is_file() or "ERROR:" in log.read_text(errors="replace"):
            raise RuntimeError(f"Eksport Android nie powiódł się. Sprawdź {log}")
        with zipfile.ZipFile(apk) as bundle:
            libs = {p.split("/")[1] for p in bundle.namelist() if p.endswith("/libgodot_android.so")}
            if libs != ABIS or "assets/project.binary" not in bundle.namelist():
                raise RuntimeError("Niekompletne APK. Sprawdź szablony i preset Android.")
        subprocess.run([signer, "verify", apk], env=private, check=True, timeout=90)
        digest = checksum(apk)
        apk.replace(final)
        Path(str(final) + ".sha256").write_text(f"{digest}  {final.name}\n")
    print("Zweryfikowano APK", final, flush=True)
    return final


def command(env, *args, timeout=15, probe=False, include_stderr=False):
    """Only boot probes may fail transiently while adbd reconnects."""
    try:
        result = subprocess.run(args, env=env, capture_output=True, text=True, errors="replace", timeout=timeout)
    except subprocess.TimeoutExpired:
        if probe:
            return ""
        raise
    if result.returncode:
        if probe:
            return ""
        raise RuntimeError((result.stderr + result.stdout).strip() or f"Błąd polecenia {args[0]}")
    return (result.stdout + "\n" + result.stderr).strip() if include_stderr else result.stdout.strip()


def running(env):
    adb = Path(env["ANDROID_HOME"]) / "platform-tools/adb"
    devices = command(env, adb, "devices")
    found = {}
    for serial in re.findall(r"^(emulator-\d+)\s+device\s*$", devices, re.M):
        lines = command(env, adb, "-s", serial, "emu", "avd", "name", probe=True, timeout=5).splitlines()
        if lines and lines[0] != "OK":
            found[lines[0]] = serial
    return found


def create_avd(env):
    """Use a locally installed phone image only. Never replace a profile or accept SDK licenses."""
    sdk = Path(env["ANDROID_HOME"])
    abi = {"x86_64": "x86_64", "aarch64": "arm64-v8a"}.get(platform.machine())
    images = []
    for image in sdk.glob(f"system-images/android-*/**/{abi}/system.img"):
        parts = image.relative_to(sdk).parts
        if len(parts) != 5 or parts[2] not in ("google_apis", "default", "google_apis_playstore"):
            continue
        version = re.fullmatch(r"android-(\d+)", parts[1])
        if version and int(version[1]) >= 24:
            images.append((int(version[1]), parts[2] == "google_apis", ";".join(parts[:-1])))
    manager = sdk / "cmdline-tools/latest/bin/avdmanager"
    if not images or not os.access(manager, os.X_OK):
        raise RuntimeError("Android Studio → Device Manager → Create Virtual Device. Utwórz AVD x86_64 (API 24+).")
    api, _, package = max(images)
    name = f"SkyClans_API_{api}"
    print("Tworzę emulator", name, package, flush=True)
    result = subprocess.run([manager, "create", "avd", "--name", name, "--package", package],
                            env=env, input="no\n", text=True, capture_output=True, timeout=120)
    if result.returncode:
        raise RuntimeError(f"Utwórz AVD w Device Manager. {result.stderr.strip()}")
    return name


def select(env, requested):
    emulator = Path(env["ANDROID_HOME"]) / "emulator/emulator"
    names = sorted(line.strip() for line in command(env, emulator, "-list-avds").splitlines()
                   if re.fullmatch(r"[\w.-]+", line.strip()))
    if not names and not requested:
        return create_avd(env)
    if requested and requested not in names:
        raise RuntimeError(f"Brak AVD {requested}. Dostępne: {', '.join(names)}")
    if requested:
        return requested
    active = running(env)
    return next((name for name in names if name in active), names[0])


def boot(env, name, log, timeout=600):
    sdk = Path(env["ANDROID_HOME"])
    adb = sdk / "platform-tools/adb"
    process = None
    if name not in running(env):
        print("Uruchamiam emulator", name, flush=True)
        with log.open("w") as stream:
            process = subprocess.Popen([sdk / "emulator/emulator", "-avd", name], env=env,
                                       stdin=subprocess.DEVNULL, stdout=stream, stderr=subprocess.STDOUT,
                                       start_new_session=True)
    print("Czekam na gotowość Androida", name, flush=True)
    deadline = time.monotonic() + timeout
    report = time.monotonic() + 30
    while time.monotonic() < deadline:
        serial = running(env).get(name)
        if serial:
            shell = (adb, "-s", serial, "shell")
            if (command(env, *shell, "getprop", "sys.boot_completed", probe=True) == "1"
                    and command(env, *shell, "pm", "path", "android", probe=True).startswith("package:")):
                api = command(env, *shell, "getprop", "ro.build.version.sdk")
                if not api.isdigit() or int(api) < 24:
                    raise RuntimeError(f"AVD {name} wymaga Android API 24 lub nowszego.")
                abis = command(env, *shell, "getprop", "ro.product.cpu.abilist").split(",")
                if not ABIS.intersection(abis):
                    raise RuntimeError(f"AVD {name} wymaga obrazu x86_64 lub arm64-v8a.")
                return serial
        elif process and process.poll() not in (0, None):
            raise RuntimeError(f"Emulator {name} zakończył pracę. Sprawdź KVM i {log}")
        if time.monotonic() >= report:
            print("Czekam na system i menedżera pakietów" if serial else "Czekam na połączenie ADB",
                  name, flush=True)
            report = time.monotonic() + 30
        time.sleep(2)
    raise RuntimeError(f"Android {name} nie jest gotowy po {timeout} s. Sprawdź Device Manager i {log}")


def deploy(env, name, serial, apk):
    if not re.fullmatch(r"emulator-\d+", serial) or running(env).get(name) != serial:
        raise RuntimeError("Wybrany emulator rozłączył się. Ponów polecenie.")
    adb = (Path(env["ANDROID_HOME"]) / "platform-tools/adb", "-s", serial)
    print("Instaluję grę na", name, serial, flush=True)
    # Stage the whole APK before Package Manager starts on slow emulators.
    installed = command(env, *adb, "install", "--no-streaming", "-r", apk, timeout=300)
    if "Success" not in installed.splitlines():
        raise RuntimeError(f"Instalacja APK nie powiodła się. {installed}")
    activity = PACKAGE + "/com.godot.game.GodotAppLauncher"
    result = command(env, *adb, "shell", "am", "start", "-W", "-S", "-a", "android.intent.action.MAIN",
                     "-c", "android.intent.category.LAUNCHER", "-n", activity,
                     timeout=120, include_stderr=True)
    if "Status: ok" not in result.splitlines():
        raise RuntimeError(f"Android nie potwierdził uruchomienia gry. {result}")
    time.sleep(4)
    if not command(env, *adb, "shell", "pidof", PACKAGE, probe=True):
        raise RuntimeError(f"Gra zakończyła pracę przy starcie. Sprawdź adb -s {serial} logcat -d -b crash")
    print("Skies of Clans działa na", name, serial)
