# Skies of Clans — Privacy Policy

_Effective date: 23 December 2026. Applies to Skies of Clans 1.0 on Android, iOS and Linux. Previous
versions: 22 December 2026 (before multiplayer), 19 December 2026 (before the publisher and
email contact were added)._

Skies of Clans is published on Google Play and the App Store by **Glaeron LLC**, 1209 Mountain Road
Pl NE, Ste N, Albuquerque, NM 87110, United States (<https://glaeron.com>). This notice covers
Skies of Clans only; the policy at <https://glaeron.com/privacy-policy> covers the Glaeron website and
other Glaeron products.

## English

**Short version: Skies of Clans has no accounts, ads, analytics or tracking, and we keep no data about you.
Only multiplayer uses the network. Over Wi-Fi it talks only to the other player's device. Over the
Internet a connection service handles your IP address for the moment it takes to connect the two of
you.**

**What the game stores, and where.** Everything stays on your device, in the game's own
private storage:

- campaign saves (three slots: missions, stars, credits, upgrades),
- settings (controls, graphics, audio, language, accessibility),
- in the Lite version on a computer, a log of the last flight (`flight_log.csv.gz` in the folder of the game): time, aircraft,
  stick, movement in the game, frame times, system and graphics card. It never leaves your device by itself,
- a technical log (`user://logs/godot.log`, the last five sessions) with errors and warnings,
  used only for the diagnostic report described below.

None of this contains your name, account, contacts, location or device identifiers. The game
has no accounts.

**Network and multiplayer.** The campaign and the single-player modes use no network. The game
connects only when you host or join a duel in *Multiplayer*. You choose the connection there: Wi-Fi or,
where this version offers it, Internet.

In both cases the two devices exchange flight controls, aircraft positions, hits and the score. Call
signs come from a fixed list in the game: you cannot type a name, there is no chat, and the game does
not send your name, device name or device identifiers. Nothing is stored after the match.

*Over Wi-Fi* the game looks for the other player's device on your local network (Wi-Fi or a phone
hotspot) and connects to it directly. No server is involved.

- When you search for a game, a short query goes to the addresses of your own local network. A device
  that hosts a game answers with its game version, a call sign and whether it is free.
- Each device sees the other's local network address, as with any direct connection. The address code
  shown to the host contains that local address.
- The duel data is not encrypted on the local network.

*Over the Internet* the two devices find each other with a room code.

- Our connection service, which runs at Cloudflare, Inc., passes the technical connection data of the
  two devices to each other. That data includes their IP addresses. The service keeps it only in
  memory while the room is open (10 minutes at most), writes no logs of it, and counts attempts per
  IP address for up to a minute to prevent abuse.
- To learn its own public address, each device also asks a Cloudflare server (STUN).
- The other player's device receives your IP address, which can show your approximate region and your
  Internet provider. Share the room code only with someone you trust with that.
- The duel then runs directly between the two devices and is encrypted. If your networks do not allow
  a direct connection, a Cloudflare relay may pass on the encrypted data; it cannot read it.
- Cloudflare processes this data for us under its own
  [privacy policy](https://www.cloudflare.com/privacypolicy/), possibly outside your country. We use it
  only to provide the connection you asked for (in the EU and UK: Article 6(1)(b) GDPR, and our
  legitimate interest in preventing abuse).

For this the game holds the network permission on Android (granted without a question), asks for
Local Network access on iOS the first time you use Multiplayer, and has network access in the Linux
Flatpak. If you refuse the iOS permission, everything except Multiplayer keeps working.

**Diagnostic report.** Settings → *Copy diagnostic info* copies a short text to your clipboard:
game version, operating system, device model, processor and graphics chip, graphics quality
setting, language, and the last 40 lines of the technical log, with IP addresses and folder names
that could contain your user name removed. The game never sends it anywhere. You decide whether to paste it
into a bug report.

**Store crash statistics.** Google Play and the App Store may show us aggregated crash and
performance statistics if you allowed your device to share them with app developers. That data
is collected by Google or Apple under their own privacy policies, not by the game.

**Children.** The game keeps no data about anyone, including children. Internet play shows the other
player your IP address, so children should use it only with people their parents know.

**Deleting your data.** Uninstalling the game deletes its saves, settings and logs (on Linux,
`uninstall.sh --purge` for the tar.gz build, or `flatpak uninstall --delete-data
io.github.ssobol77.SkyClans`).

**Changes.** If a future version changes any of this (for example an ad-supported edition), this
policy will be updated before that version is released, and the change will be listed here.

**If you write to us.** If you email us, Glaeron LLC receives your email address, your message
and anything you attach, and uses them only to answer you and to fix the problem you report. We
keep the correspondence while it is needed for that, then delete it unless the law requires us to
keep it. You can ask us to access, correct or delete it (in the EU and UK under the GDPR, in
California under the CCPA/CPRA) at the address below, and you may complain to your data
protection authority. Bug reports on GitHub are public and governed by GitHub's terms.

**Contact.** Glaeron LLC, contact@glaeron.com. Bug reports can also be filed at
<https://github.com/SSobol77/mission-impossible/issues>. Developer: SSobol77.

## Polski

Skies of Clans w Google Play i App Store wydaje **Glaeron LLC**, 1209 Mountain Road Pl NE, Ste N,
Albuquerque, NM 87110, USA (<https://glaeron.com>). Ta informacja dotyczy tylko Skies of Clans;
polityka na <https://glaeron.com/privacy-policy> dotyczy strony Glaeron i innych produktów firmy.

**W skrócie: Skies of Clans nie ma kont, reklam, analityki ani śledzenia, a my nie przechowujemy danych o
Tobie. Sieci używa tylko gra wieloosobowa. Przez Wi-Fi łączy się wyłącznie z urządzeniem drugiego
gracza. Przez Internet usługa łącząca graczy przetwarza Twój adres IP tylko przez chwilę potrzebną do
połączenia.**

**Co gra zapisuje i gdzie.** Wszystko zostaje na Twoim urządzeniu, w prywatnym katalogu gry:

- zapisy kampanii (trzy sloty: misje, gwiazdki, kredyty, ulepszenia),
- ustawienia (sterowanie, grafika, dźwięk, język, dostępność),
- w wersji Lite na komputerze dziennik ostatniego lotu (`flight_log.csv.gz` w katalogu gry): czas, samolot, ruchy steru,
  ruch w grze, czasy klatek, system i karta graficzna. Sam nigdy nie opuszcza Twojego urządzenia,
- dziennik techniczny (`user://logs/godot.log`, ostatnie pięć sesji) z błędami i ostrzeżeniami,
  używany tylko w raporcie diagnostycznym opisanym niżej.

Nic z tego nie zawiera imienia, konta, kontaktów, lokalizacji ani identyfikatorów urządzenia.
Gra nie ma kont.

**Sieć i gra wieloosobowa.** Kampania i tryby dla jednego gracza nie używają sieci. Gra łączy się
dopiero wtedy, gdy w *Grze wieloosobowej* utworzysz pojedynek albo do niego dołączysz. Tam wybierasz
połączenie: Wi-Fi albo, jeśli dana wersja to oferuje, Internet.

W obu przypadkach urządzenia wymieniają ruchy sterów, położenie samolotów, trafienia i wynik. Znaki
wywoławcze pochodzą ze stałej listy w grze: nie można wpisać nazwy, nie ma czatu, a gra nie wysyła
Twojego imienia, nazwy urządzenia ani jego identyfikatorów. Po meczu nic nie jest przechowywane.

*Przez Wi-Fi* gra szuka urządzenia drugiego gracza w Twojej sieci lokalnej (Wi-Fi albo hotspot telefonu)
i łączy się z nim bezpośrednio. Żaden serwer nie bierze w tym udziału.

- Gdy szukasz gry, krótkie zapytanie trafia na adresy Twojej własnej sieci lokalnej. Urządzenie, które
  prowadzi grę, odpowiada wersją gry, znakiem wywoławczym i informacją, czy jest wolne.
- Każde urządzenie widzi adres drugiego w sieci lokalnej, jak przy każdym bezpośrednim połączeniu. Kod
  adresu pokazywany prowadzącemu grę zawiera ten lokalny adres.
- Dane pojedynku w sieci lokalnej nie są szyfrowane.

*Przez Internet* urządzenia odnajdują się za pomocą kodu pokoju.

- Nasza usługa łącząca graczy, działająca w Cloudflare, Inc., przekazuje urządzeniom nawzajem ich
  techniczne dane połączenia. Są w nich adresy IP. Usługa trzyma je tylko w pamięci, dopóki pokój jest
  otwarty (najwyżej 10 minut), nie zapisuje ich w dziennikach i liczy próby z jednego adresu IP przez
  najwyżej minutę, aby zapobiegać nadużyciom.
- Aby poznać swój adres publiczny, każde urządzenie pyta też serwer Cloudflare (STUN).
- Urządzenie drugiego gracza otrzymuje Twój adres IP, który może wskazywać przybliżony region i dostawcę
  Internetu. Podawaj kod pokoju tylko osobie, której możesz to powierzyć.
- Pojedynek toczy się potem bezpośrednio między urządzeniami i jest szyfrowany. Jeśli Wasze sieci nie
  pozwalają na bezpośrednie połączenie, zaszyfrowane dane może przekazywać serwer pośredni Cloudflare;
  nie może ich odczytać.
- Cloudflare przetwarza te dane w naszym imieniu zgodnie ze swoją
  [polityką prywatności](https://www.cloudflare.com/privacypolicy/), także poza Twoim krajem. Używamy ich
  tylko do zestawienia połączenia, o które prosisz (w UE i Wielkiej Brytanii: art. 6 ust. 1 lit. b RODO
  oraz nasz uzasadniony interes w zapobieganiu nadużyciom).

Do tego gra ma na Androidzie uprawnienie sieciowe (nadawane bez pytania), na iOS prosi o dostęp do
sieci lokalnej przy pierwszym użyciu gry wieloosobowej, a Flatpak dla Linuksa ma dostęp do sieci.
Jeśli odmówisz na iOS, działa wszystko poza grą wieloosobową.

**Raport diagnostyczny.** Ustawienia → *Kopiuj dane diagnostyczne* kopiuje do schowka krótki
tekst: wersję gry, system, model urządzenia, procesor i układ graficzny, poziom jakości grafiki,
język oraz ostatnie 40 linii dziennika technicznego, bez adresów IP i nazw katalogów, które mogłyby
zawierać nazwę użytkownika. Gra nigdzie go nie wysyła. To Ty decydujesz, czy wkleić go do zgłoszenia błędu.

**Statystyki awarii ze sklepów.** Google Play i App Store mogą pokazywać nam zbiorcze statystyki
awarii i wydajności, jeśli zgodzisz się na udostępnianie ich twórcom aplikacji. Te dane zbiera
Google lub Apple zgodnie z własną polityką prywatności, nie gra.

**Dzieci.** Gra nie przechowuje danych o nikim, także o dzieciach. Gra przez Internet pokazuje drugiemu
graczowi Twój adres IP, dlatego dzieci powinny z niej korzystać tylko z osobami znanymi rodzicom.

**Usuwanie danych.** Odinstalowanie gry usuwa zapisy, ustawienia i dzienniki (na Linuksie:
`uninstall.sh --purge` dla wersji tar.gz albo `flatpak uninstall --delete-data
io.github.ssobol77.SkyClans`).

**Zmiany.** Jeśli przyszła wersja coś z tego zmieni (np. wydanie z reklamami), ta polityka zostanie
zaktualizowana przed wydaniem tej wersji, a zmiana zostanie tu opisana.

**Jeśli do nas napiszesz.** Gdy wyślesz nam e-mail, Glaeron LLC otrzymuje Twój adres, treść
wiadomości i załączniki i używa ich wyłącznie, by odpowiedzieć i usunąć zgłoszony problem.
Korespondencję przechowujemy tak długo, jak to do tego potrzebne, a potem ją usuwamy, chyba że
prawo wymaga jej zachowania. Możesz zażądać dostępu do niej, jej sprostowania lub usunięcia
(w UE i Wielkiej Brytanii na podstawie RODO) pod adresem poniżej oraz złożyć skargę do organu
ochrony danych (w Polsce: Prezes UODO). Zgłoszenia na GitHubie są publiczne i podlegają zasadom
GitHuba.

**Kontakt.** Glaeron LLC, contact@glaeron.com. Błędy można też zgłaszać na
<https://github.com/SSobol77/mission-impossible/issues>. Twórca: SSobol77.
