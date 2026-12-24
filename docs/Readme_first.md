# Skies of Clans na Linuksie

Otwórz terminal w katalogu, w którym są `SkyClans.py` i `project.godot`. Wpisz jedno polecenie w PySH lub innym terminalu.

```text
python3 SkyClans.py
```

Wymagany jest Python 3.11 lub nowszy i sesja graficzna Linuksa. Automatyczna instalacja działa na x86_64.
Nie potrzebujesz pakietów z pip, konta administratora, Android Studio ani szablonów eksportu, żeby zagrać.

## Pierwsze uruchomienie

1. Launcher sprawdza zasoby gry. Jeśli w klonie pozostały wskaźniki Git LFS, pobiera właściwe pliki przez `git lfs pull`. Pełna kopia zasobów działa bez instalowania Gita. Archiwum źródeł z samymi wskaźnikami wymaga ponownego pobrania projektu przez Git z Git LFS.
2. Launcher sprawdza ustawienie `GODOT_BIN`, własną instalację i dostępne programy `godot` oraz `godot4`. Pomija nieistniejące ścieżki i niezgodne wersje. Akceptuje wydania stabilne 4.8.x.
3. Jeżeli brakuje silnika, sprawdza katalog `~/Downloads`. W razie potrzeby pobiera [oficjalne archiwum Godota 4.8 dla Linux x86_64](https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip) o rozmiarze około 64 MiB. Kontroluje SHA-512 archiwum i SHA-256 programu. Zapisuje program w `~/.local/opt/sky-clans/godot-4.8/`. Nie zmienia systemowej instalacji ani ustawień powłoki.
4. Przygotowuje kopię plików potrzebnych do gry, importuje zasoby i otwiera okno. Pozostaw terminal otwarty. Kolejne uruchomienia korzystają z gotowego importu, dopóki pliki gry, wersja importera i instalacja silnika pozostają bez zmian.

Jeżeli nie masz jeszcze projektu, zainstaluj Git i Git LFS. W katalogu nadrzędnym uruchom po kolei poniższe polecenia. Przy istniejącej kopii pomiń ten krok.

```text
git clone --branch develop https://github.com/SSobol77/mission-impossible.git
cd mission-impossible
python3 SkyClans.py
```

## Przydatne opcje

| Polecenie | Działanie |
| --- | --- |
| `python3 SkyClans.py --check` | Uruchamia projekt bez okna na 60 klatek i kończy pracę. |
| `python3 SkyClans.py --setup` | Przed otwarciem okna wykonuje test startu. |
| `python3 SkyClans.py --opengl` | Używa OpenGL w razie problemów z Vulkanem. |
| `python3 SkyClans.py --touch` | Pokazuje sterowanie dotykowe do sprawdzenia myszą. |
| `python3 SkyClans.py --offline` | Nie pobiera silnika ani brakujących zasobów. Działa też z lokalnym archiwum. |
| `python3 SkyClans.py --editor` | Otwiera oryginalny projekt w edytorze Godota. |
| `python3 SkyClans.py --help` | Wyświetla opcje programu. |

Przy instalacji bez sieci skopiuj plik `Godot_v4.8-stable_linux.x86_64.zip` do `~/Downloads`.
Jeśli suma się nie zgadza, odłóż wadliwy plik poza ten katalog i ponów uruchomienie z internetem.

## Pliki i diagnostyka

Domyślnie kopie gry i logi znajdują się w `~/.cache/sky-clans/`. Przy ustawionej zmiennej
`XDG_CACHE_HOME` obowiązuje `$XDG_CACHE_HOME/sky-clans/`. Każda zmiana plików gry może utworzyć
nową kopię. Po zamknięciu gry możesz usunąć stare katalogi nazwane skrótami SHA-256.
W razie uszkodzenia kopii usuń jej katalog, żeby wymusić nowy import. Nie usuwaj katalogu z zapisami gry.

- W razie błędu sprawdź ostatni wskazany log w podkatalogu `logs/`. Po pierwszym imporcie Godot może powtórzyć ten krok, gdy motyw czeka na zaimportowanie fontów.
- Jeśli widzisz komunikat o braku sesji graficznej, użyj terminala na pulpicie. Sam test `--check` działa również bez ekranu.
- Do zgłoszenia błędu dołącz polecenie, wersję Pythona i pierwszy komunikat błędu. Usuń dane prywatne.

## Android Studio na Linuksie

```text
python3 SkyClans.py --android
```

Wystarczy PySH i Python 3.11 lub nowszy. Możesz zamknąć okno Android Studio.
Program buduje i sprawdza podpis APK, uruchamia emulator, czeka na gotowość systemu,
aktualizuje grę i sprawdza, czy jej proces nadal działa po starcie. Pomija telefony USB.

### Przygotowanie przy pierwszym użyciu

1. W Android Studio otwórz **SDK Manager**. W **SDK Platforms** wybierz **Android SDK Platform 36**.
2. W **SDK Tools** zainstaluj **Android Emulator**, **Android SDK Platform-Tools**,
   **Android SDK Build-Tools 36.1.0** i **Android SDK Command-line Tools (latest)**.
3. W **Device Manager** utwórz telefon z obrazem **x86_64** na komputerze Intel lub AMD.
   Wymagany jest Android API 24 lub nowszy. Jeśli masz już zainstalowany obraz telefonu
   i żadnego AVD, launcher spróbuje utworzyć profil `SkyClans_API_XX` z lokalnego obrazu.
4. Sprawdź, czy emulator startuje w Device Manager. Na Linuksie potrzebny jest działający KVM.
   Launcher szuka SDK w `~/Android/Sdk`, a Javy w instalacji Android Studio i systemie.
   Dla innych lokalizacji ustaw `ANDROID_HOME` i `JAVA_HOME` (JDK 17+).

Przy braku szablonów Godota pierwsze uruchomienie pobiera archiwum około 1,3 GiB i sprawdza SHA-512.
Możesz wcześniej umieścić `Godot_v4.8-stable_export_templates.tpz` w `~/Downloads`
i uruchomić `python3 SkyClans.py --android --offline` z kompletnymi zasobami i silnikiem.

- Jeśli masz kilka AVD, program wybiera najpierw działające, potem pierwsze alfabetycznie.
  Aby wskazać konkretne, wpisz np. `python3 SkyClans.py --android --avd Pixel_8`. Użyj nazwy swojego AVD.
- Przy problemach z Vulkanem spróbuj `python3 SkyClans.py --android --opengl`.
- Wynik znajdziesz w `build/android-emulator/sky-clans-emulator-debug.apk`.
  Logi eksportu i startu emulatora są domyślnie w `~/.cache/sky-clans/logs/`.
- Przy błędzie `INSTALL_FAILED_UPDATE_INCOMPATIBLE` użyj wcześniejszego klucza debug lub innego AVD.
  Launcher nie odinstalowuje gry i nie kasuje zapisów.

## Pozostałe polecenia eksportu i instalacji

Eksport wymaga szablonów Godota i odpowiednich narzędzi opisanych w [instrukcji budowania](08-build-release.md).
Poniższe opcje eksportu wywołują istniejące skrypty projektu, które wymagają Basha i odtwarzają katalogi wynikowe.
Edytor oraz eksport pracują bezpośrednio w repozytorium i mogą zmienić pliki importu.

- `python3 SkyClans.py --export-linux` buduje wydanie Linux.
- `python3 SkyClans.py --android-check` sprawdza połączenie z jednym urządzeniem i obsługę ARM64. Uruchom wcześniej emulator w Android Studio lub podłącz telefon.
- `python3 SkyClans.py --export-android` buduje debugowe APK dla ARM64.
- `python3 SkyClans.py --install-android` sprawdza sumę gotowego APK, aktualizuje aplikację przez ADB i ją uruchamia. Przy konflikcie podpisów sprawdź klucz użyty przy poprzednim eksporcie. Odinstalowanie gry może usunąć dane.
