---
name: game-balance
description: Wdrażaj, kalibruj i audytuj balans gry oraz bonusów w kodzie i danych projektu. Używaj przy projektowaniu lub zmianach klas, pojazdów, broni, wyposażenia, perków, trudności misji, nagród, ekonomii, progresji i łączenia premii. Obsługuje ARPG, gry czołgowe, lotnicze, strzelanki, symulatory, PvE i PvP. Stosuj także przy kontroli regresji po zmianach fizyki, sterowania lub map. Game balance, tuning, buff, nerf, loot, stacking, playtest.
---

# Balans gry i bonusów

Pełnij funkcję projektanta balansu, programisty wdrażającego reguły i kontrolera wyników. Pracuj w istniejących mechanikach i narzędziach projektu. Używaj jego jednostek, formatów i języka. Zachowaj tożsamość ról, odczuwalny rozwój, możliwość przeciwdziałania oraz zasady symulacji. Nie dodawaj osobnego frameworka, usługi ani obowiązkowej zależności.

## 1. Ustal zakres i stan wyjściowy

- **Wdrożenie** obejmuje rozpoznanie, pomiar wyjściowy, zmianę danych lub kodu, testy, poprawki, ponowny pomiar i raport. Jeśli użytkownik zleca balansowanie projektu, wykonaj tę sekwencję.
- **Kontrola lub audyt** oznacza pracę tylko do odczytu. Odtwórz pomiar ze źródeł i śladów wykonania. Nie przyjmuj wcześniejszego raportu jako dowodu.
- **Projekt od zera** zacznij od liczbowego kontraktu poniżej. Jeśli masz zbudować grę, włącz pomiar już do pierwszej grywalnej misji. Jeśli dostępne są tylko wymagania, dostarcz wypełnione tabele, wzory, scenariusze i oczekiwane wyniki testów. Wyraźnie oznacz brak wykonania.
- Zapoznaj się z instrukcjami projektu, GDD, konfiguracją, kodem, zapisami i testami. Prześledź każdą modyfikowaną wartość od definicji, przez nadpisania i obliczenia, do efektu w grze oraz opisu w interfejsie. Wykryj nieużywane pola i podwójną aplikację.
- Zapisz identyfikator wersji, wariant platformy, ustawienia sterowania i asyst, scenariusze, ziarna losowe i sposób odtworzenia. Oddziel wymagania użytkownika, zastane reguły, wyniki pomiarów i własne założenia. Liczby poniżej są domyślnymi hipotezami do prototypu. Pierwszeństwo mają ustalone cele projektu. Nie przesuwaj progów po obejrzeniu wyników, aby zaliczyć test.

## 2. Zbuduj liczbowy kontrakt

Wypełnij każdy wiersz dla konkretnej gry. Brakujący system oznacz jako nieobecny z uzasadnieniem. Nie dodawaj poziomów, HP, krytyków ani łupów do gry, której reguły ich nie przewidują.

| Element | Obowiązkowa treść |
|---|---|
| Jednostka porównania | Rola, klasa, pojazd, konfiguracja, etap, tryb, poziom umiejętności, równy koszt lub ta sama kategoria zawodów |
| Wynik | Warunek sukcesu, wartość częściowego celu, limit czasu, koszt porażki, początek i koniec próby |
| Scenariusz | ID, mapa, strona, przeciwnik, odległość startowa, stan zasobów, pogoda, AI, udział w grze, dopuszczalne odchylenia |
| Parametr | Stabilne ID, ścieżka w projekcie, jednostka, wartość bazowa, minimum, maksimum, etap obliczeń, zależności |
| Rola | Co robi najlepiej, z czego rezygnuje, jak przeciwnik może odpowiedzieć, czy samodzielnie realizuje wymagane cele |
| Kontrola | Metryka główna, dolna i górna granica, wielkość próby, metoda oceny niepewności, warunek cofnięcia zmiany |

Dla nowej gry przyjmij trzy porównywalne konfiguracje o różnych przewagach. Przykładowe osie specjalizacji to wytrzymałość, precyzja i mobilność lub kontrola grupy. Dla każdej wskaż przynajmniej jedną sytuację przewagi i jedną realną słabość. Porównuj wsparcie przez wynik zespołu przy zamianie jednej roli.

### Scenariusze startowe i wagi udziału

W każdym wierszu wagi sumują się do 100%. Przed testem zastąp je udziałem czasu w reprezentatywnej kampanii lub zatwierdzonym planem. Zachowaj stałe wagi dla porównania A/B. Każdy obowiązkowy scenariusz musi spełnić osobne minimum.

| Profil | 40% | 30% | 20% | 10% |
|---|---|---|---|---|
| ARPG | Grupy | Elity i wsparcie | Boss | Długa trasa z niedoborem zasobu |
| Czołgi | Walka o punkt z osłonami | Otwarty teren | Ochrona sojusznika | Odwrót z uszkodzeniem |
| Samoloty | Przechwycenie | Eskorta | Wykonanie celu naziemnego | Powrót z ograniczonym paliwem |
| Inna gra | Główna czynność | Alternatywny cel | Najtrudniejsze zadanie | Sytuacja graniczna |

Jeśli scenariusze są odcinkami jednej misji, mierz także pełną misję z przeniesieniem obrażeń, paliwa, czasu i zapasów. Nie doliczaj jej jako kolejnego odcinka. Oddziel wyniki PvP od PvE oraz tryb realistyczny od zręcznościowego.

### Cele wyjściowe przy braku danych

- Dla standardowego PvE i gracza znającego sterowanie przyjmij roboczo 75–90% ukończeń pierwszej próby, dla samouczka 90–100%, dla dobrowolnego wyzwania 45–70%. Określ osobny cel dla początkujących. Wynik bota nie potwierdza wyniku ludzi.
- Dla ARPG o krótkich wyprawach zacznij od median 0,7–1,8 s na zwykły cel, 3–6 s na grupę, 7–13 s na elitę i 40–65 s na bossa. Dla innych profili wyznacz czas z liczby okazji do reakcji i cyklu działania. Jeśli udana akcja następuje po 2 s, a następne co 6 s, trzy udane akcje bez przerw wymagają 14 s. Uwzględnij osobno dojście do pozycji, pudła i wycofanie.
- Dla równorzędnych zestawów przyjmij zakres 0,95–1,05 ważonej skuteczności względem ustalonego wzorca. Alarmuj przy przewadze ponad 15% w pojedynczym scenariuszu lub stracie ponad 15% w obowiązkowym. Zamierzona specjalizacja wymaga opisanej przeciwwagi i testu odpowiedzi.
- W symetrycznym PvP sprawdź 47–53% punktów meczowych po zamianie stron i przy wyrównanych umiejętnościach. Zwycięstwo daje 1, remis 0,5, porażka 0. Dla trybów asymetrycznych wyznacz cele osobno dla stron. Nie wymuszaj 50% w każdej parze kontrujących się ról. Nie zmieniaj potajemnie wyników w trakcie meczu.

## 3. Zmierz skuteczność i wyceń bonusy

Ustal stały wzorzec B i kandydata K. Porównuj tę samą wersję map, kontrolerów, przeciwników i polityki gracza. Do wyceny walki użyj punktów celu niezależnych od bonusów XP i waluty.

1. Dla powtarzalnej misji oblicz E = suma punktów celu / suma minut wszystkich prób. Uwzględnij porażki, powroty, obsługę i przestoje. Przerwaną próbę rozlicz zgodnie z kontraktem. Nie usuwaj przegranych. Dla meczu o stałej stawce użyj średnich punktów meczowych na mecz, aby nie premiować pośpiesznej porażki.
2. Dla każdego scenariusza s policz r_s = E_K,s / E_B,s. Przy zerowym lub niestabilnym mianowniku zatrzymaj wycenę względną, pokaż zmianę bezwzględną i dobierz działający wzorzec. Nie zastępuj zera arbitralną stałą. Przy brakującym scenariuszu raportuj niepełny wynik, bez rozdzielania jego wagi na inne.
3. Dla wag w zapisanych jako ułamki policz R = Σ(w_s × r_s). Zysk procentowy wynosi 100 × (R − 1). Mierz oddzielnie przeżywalność, czas, wydatek zasobów i wyniki skrajne. Nie doliczaj drugi raz tej samej korzyści.
4. Ustal umowną skalę 10 punktów budżetu za 5% wzrostu skuteczności. Koszt netto wynosi C = 200 × (R − 1). Zaokrąglaj wyłącznie prezentację. Ujemny koszt ujawnia wadę. Przyznaj za nią rabat tylko w zestawie, w którym rzeczywiście występuje i nie daje się bezkosztowo wyłączyć. Nie przenoś rabatu pomiędzy trybami.
5. Zmierz bonus osobno, potem w całym zestawie, następnie usuń go z zestawu i sprawdź utratę skuteczności. Przy wspólnym wzorcu interakcja I = C(A+B) − C(A) − C(B). Zbadaj |I| powyżej 2 pkt, każdy skok liczby trafień i wszystkie przekroczenia ograniczeń. Ostatecznie decyduje koszt zmierzonego zestawu.
6. Przy ustalonym budżecie znajdź najmniejszą zmianę parametru osiągającą cel. Zbadaj kilka wartości po obu stronach progu. Użyj bisekcji tylko dla potwierdzonej monotoniczności, a dla progów dyskretnych wylicz sąsiednie legalne warianty. Powtórz ocenę na nieużytych wcześniej mapach lub ziarnach.

**Próba rachunkowa.** Dla r = [1.10, 1.00, 0.95, 1.00] i wag z tabeli R = 1,03, więc C = 6 pkt. Jeżeli A kosztuje 6 pkt, B 4 pkt, a razem dają R = 1,08, koszt zestawu wynosi 16 pkt, a interakcja +6 pkt. Przy limicie 10 pkt zestaw przekracza budżet mimo pozornie poprawnej sumy premii.

### Warunki kwalifikacji audytu i wdrożenia

Audyt lub wdrożenie bez któregokolwiek z poniższych pomiarów ma status **niezakończona kwalifikacja**. Wymień brakujące pomiary z nazwy. Nie wydawaj wtedy pozytywnej oceny balansu ani listy poprawek gotowych do wdrożenia.

1. **Wycena każdego bonusu.** Dla każdego ulepszenia, na każdym poziomie i dla każdej konfiguracji, która może je kupić, podaj wartość bazową, zmianę bezwzględną, zmianę względną i cenę. Ta sama premia stała za tę samą cenę daje różnym konfiguracjom różny zysk: +45 HP to +90% dla 50 HP i niecałe +10% dla 460 HP. Nie ustalaj ceny przed zmierzeniem rzeczywistego efektu. Dopiero zmierzona skuteczność jest podstawą ceny.
2. **Interakcje.** Zmierz każdy bonus osobno, każdą parę i pełny zestaw w układzie czynnikowym na tym samym wzorcu. Podaj I = C(A+B) − C(A) − C(B) z przedziałem.
3. **Skuteczność ważona scenariuszami.** Policz R z udziałów scenariuszy w kampanii. Pojedynek nie zastępuje misji, a misja nie zastępuje pojedynku. Brak scenariusza oznacza niepełny wynik.
4. **Specjalizacja.** Zbuduj macierz konfiguracja × rodzaj misji i licz zwycięstwa na minutę wszystkich prób, także przegranych. Każda rola ma mieć misje, w których wygrywa najszybciej, i misje, w których ustępuje. Gdy w misji swojej roli konfiguracja przegrywa z inną, wadliwa jest struktura misji lub mechanika celów. Zmiana samej rekomendacji maskuje przyczynę i nie jest poprawką.
5. **Próba bez udziału gracza.** Każdą misję wykonaj także bez strzelania. Domyślne cele dla misji głównej: bez aktywnego udziału 0–10%, początkujący 60–75%, przeciętny 75–90%, doświadczony 90–100%.
6. **PvP punktami meczowymi.** Licz 1 / 0,5 / 0 dla wszystkich etapów. Nie podawaj samych rozstrzygniętych walk. Sprawdź też wzorzec przeciw samemu sobie, aby wykryć stronniczość pomiaru. Strefa równoważności to 47–53% i musi się w niej mieścić cały przedział.
7. **Test o znanych błędach.** Kryteria rozstrzygaj narzędziem `tools/balance_qualify.py` (docs/16): PASS, FAIL albo UNDECIDED. Ziarna muszą być odległe, a wariant wybrany z kilku potwierdź na ziarnach, których nie użyto do wyboru.
8. **Miernik osobno od gry.** Gdy zmieniasz pilota testowego i zawartość gry, zmierz układ 2 × 2: stary i nowy pilot na starej i nowej zawartości. Bez tego nie wiadomo, co dało wynik.
9. **Regresja na wersji końcowej.** Pomiar sprzed późniejszej zmiany nie jest dowodem. Po ostatniej zmianie powtórz wszystkie kryteria, których dotyczy.

Zanim zaproponujesz poprawkę, wskaż przyczynę potwierdzoną próbą kontrolną. Uszereguj poprawki tak, aby zmiana wartości nie ukryła wady mechaniki.

### Budżety startowe dla progresji PvE

| Zakres względem odpowiedniego wzorca | Limit | Wzrost przy pełnym wykorzystaniu |
|---|---:|---:|
| Drobny dodatek | 2 pkt | 1% |
| Standardowy moduł | 5 pkt | 2,5% |
| Wyspecjalizowany moduł | 10 pkt | 5% |
| Pełny zestaw na jednym etapie | 20 pkt | 10% |

Moduł oceniaj względem tego samego zestawu bez jego efektu. Cały zestaw porównuj z bazą etapu. Nie dodawaj limitów modułu do limitu zestawu. Dla poziomych zamienników oraz wyrównanego PvP wymagaj równoważności przy tym samym koszcie i osobnych ograniczeń trybu. Wyższa rzadkość może zwiększyć wybór lub zmienić styl. Nie zakładaj automatycznego wzrostu mocy za rzadkość lub cenę.

## 4. Opisz każdy bonus przed implementacją

Dla każdej premii wypełnij rekord w formacie projektu. Poniższe wartości przedstawiają jeden kompletny przykład. Przypisz pozostałym premiom własne ID i granice.

| Pole | Przykład |
|---|---|
| ID, źródło, cel, tryb | crew_reload, wyszkolenie, członek załogi gracza, PvE |
| Parametr i jednostka | Częstotliwość przeładowania w cyklach/s, baza 1/6 |
| Operator, wartość, grupa | Względnie +10%, addytywnie w grupie reload_rate, limit grupy +25% |
| Warunek, moment odczytu | Załoga aktywna przy rozpoczęciu cyklu. Parametry bieżącego cyklu pozostają stałe |
| Czas, odnowienie, stosy | Stały podczas wyposażenia, brak odnowienia, jeden aktywny egzemplarz, duplikat ignorowany |
| Konflikt i usunięcie | Wyklucza drugi rodzaj szkolenia. Po zdjęciu przelicz następny cykl z bazy |
| Ograniczenia i koszt | Minimalny czas 4,8 s, budżet 5 pkt, rzeczywisty koszt do zmierzenia |
| Oczekiwany efekt | 6 / 1,10 = 5,4545… s. Przy premii do skrócenia czasu o 10% wynik byłby 5,4 s |

- Rozróżniaj punkty procentowe i zmianę względną. Z 20% po dodaniu 5 p.p. otrzymasz 25%, a po wzroście o 5% otrzymasz 21%. Zawsze podawaj jednostki wejścia i wyjścia.
- Zachowaj udokumentowaną kolejność projektu. Gdy jej brak, zastosuj deterministycznie warunki i wykluczenia, stałe dodatki, sumy wewnątrz grup z limitami, iloczyn niezależnych grup, przeliczenie jednostek, końcowy limit i jednokrotne zaokrąglenie do zasad symulacji. Dla prawdopodobieństwa wymuś [0,1]. Nie dopuszczaj nielegalnego zera czasu ani dzielenia przez zero.
- Dla niezależnych redukcji licz pozostały udział jako iloczyn (1 − redukcja). Redukcje 20% i 30% dają razem 44%. Dla jednego wspólnego rzutu nie zakładaj niezależności. Uwzględniaj wpływ limitu i kolejności.
- Dla aktywacji warunkowej określ zdarzenie, szansę na kwalifikującą się okazję, dokładny początek i koniec, odnowienie, maksymalną liczbę stosów, odświeżanie lub zastępowanie, źródło czasu, zachowanie po śmierci, pauzie, zmianie wyposażenia i wczytaniu. Ustal czy aktywacja generuje kolejną. Zablokuj nieograniczone łańcuchy. Mierz udział czasu działania i skuteczność w krytycznych oknach.
- Rozdziel premie do walki, wygody sterowania, dochodu i dostępu do zawartości. Sprawdź, czy ułatwienie celowania lub obserwacji zmienia wyniki. Premiowanie XP mierz przez czas do odblokowania. Nie kupuj przewagi bojowej ujemnym kosztem ekonomicznym poza regułami trybu.

## 5. Dopasuj mechanikę do rzeczywistej gry

- **ARPG.** Dla pojedynczego celu oszacuj DPS = obrażenia × akcje/s × udział czasu ataku × szansa trafienia × [1 + szansa krytyka × (mnożnik − 1)] × pozostały udział obrażeń. Używaj warunkowych szans we właściwej kolejności. Rozlicz osobno koszt umiejętności, regenerację, przerwania, cele obszarowe i zmarnowany nadmiar obrażeń. Porównaj pierwszy atak i długą walkę.
- **Czołgi.** Wykorzystaj istniejący model ruchu, widoczności, kolizji, pancerza i uszkodzeń modułów. Mierz czas od wykrycia do legalnej akcji, liczbę okazji, przeżycie, czas ekspozycji i udział w celu drużyny. Sprawdź osłony, rozrzut, przeładowanie, obrót, masę i ograniczenia uszkodzonego pojazdu. Nie wykonuj ponownego rzutu na trafienie, jeśli rozstrzyga je symulacja.
- **Samoloty.** Zachowaj charakterystyki zatwierdzonego modelu lotu. Rejestruj czas do kontaktu, długość i liczbę okien celowania, cel misji, zużycie paliwa, temperaturę, amunicję i możliwość powrotu. Powtórz z różnym obciążeniem, pogodą i sterowaniem. Krótszy czas przeładowania może nie dać dodatkowej okazji podczas przelotu. Sprawdź pełną misję.
- **Symulacja.** Spisz nienaruszalne parametry i dopuszczalne tolerancje testowe. Najpierw reguluj skład scenariusza, koszt wyboru, cele, zaopatrzenie, AI i dobór przeciwników. Zmiany fizyki wymagają zgodności z założeniami realizmu. Odróżniaj modyfikację sprzętu od umiejętności operatora. Zachowaj konsekwencje masy, oporu i zużycia zasobów.
- **Inne gatunki.** Zidentyfikuj okazję do działania, prawdopodobieństwo powodzenia, wartość sukcesu, koszt błędu i czas do następnej okazji. Zdefiniuj odpowiedniki czterech scenariuszy. Zmiana samej nazwy ma pozostawić wyniki bez zmian. Zmiana geometrii, kamery, animacji lub czasu informacji wymaga ponownego pomiaru.

### Dwa testy przy przenoszeniu między grami

- **Próg czasu.** Jeżeli pierwsza akcja następuje w chwili 0, a okno jest otwarte dla t < 5,6 s, cykl 6 s pozwala na jedną akcję. Przy częstotliwości większej o 10% cykl trwa 5,4545… s i mieszczą się dwie akcje. Gdy okno trwa 5 s, obie konfiguracje wykonają po jednej akcji. Przelicz także granicę dokładnie w chwili zamknięcia i sąsiednie kroki symulacji. Dwie okazje nie gwarantują dwóch trafień.
- **Ograniczenie kumulacji.** Przy bazowej redukcji 50% i module redukującym o 20% pozostałe obrażenia, przechodzi 0,50 × 0,80 = 0,40 początkowych obrażeń. Efektywna wytrzymałość na ten typ trafienia wzrasta o 25%. W symulacji uszkodzeń modułów oceń natomiast prawdopodobieństwo zachowania funkcji pojazdu i wykonania zadania. Nie zakładaj odpowiadającego mu wzrostu punktów życia.

## 6. Sprawdź nagrody, rozwój i trudność

1. Dla pojedynczego ważonego wyboru wymagaj skończonych nieujemnych wag i dodatniej sumy. P_i = w_i / Σw. Uwzględnij pusty wynik, podtabele, ograniczenia i duplikaty. Gdy inne wagi mają pozostać bez zmian, nowa waga dla udziału p wynosi p × suma pozostałych / (1 − p) dla p poniżej 1 i dodatniej sumy pozostałych. Aby zachować inne prawdopodobieństwa, przenieś wagę z wybranej kategorii przy stałej sumie.
2. Szansa poprawy = P(sprzęt) × P(pasuje | sprzęt) × P(lepszy | pasuje). Dla niezależnych identycznych prób P(co najmniej jedna) = 1 − (1 − p)^n. Przykład 22% × 24% × 30% = 1,584% na los, 54 losy dają 57,78%. Dla zmiany ekwipunku, gwarancji po serii porażek i losowania bez zwracania odtwórz stan między próbami.
3. Gdy projekt korzysta z losowych ulepszeń, jako hipotezę przyjmij na początku 45–70% szans na przydatny przedmiot na wyprawę i najwyżej 10% bez poprawy po trzech. Dla odblokowań deterministycznych ustal cel w ukończonych misjach. Przykładowo 8 misji × 15 gwarantowanych żetonów daje cenę 120. Sprawdź medianę i 90. percentyl czasu do faktycznego uzyskania ulepszenia.
4. Bilans zasobów = wszystkie wpływy − amunicja − naprawy − koszty powrotu − pozostałe wydatki. Testuj także serię porażek, wyczerpanie zapasów i drogę odzyskania zdolności do gry. Sprawdź dostępność podstawowych misji bez rzadkiego bonusu. Dla każdej trasy podaj XP, walutę i użyteczne nagrody na pełną minutę. Szukaj nieskończonych pętli zysku i powielania nagród.
5. Dla kolejnych etapów wyznacz docelowy czas do awansu, koszt i oczekiwany dochód netto. Próg XP ≈ docelowe minuty × zmierzone XP/min. Sprawdź pierwszy, środkowy i końcowy etap oraz każdy próg odblokowania z zestawem słabym, bazowym i zoptymalizowanym. Po zmianie trudności powtórz pomiar dochodu i czasu do awansu. Przy odblokowaniach poziomych sprawdź nowe możliwości taktyczne.

## 7. Wdróż i skontroluj

1. Utrwal oczekiwane zachowanie w testach projektu. Przy naprawie odtwórz wadę przed zmianą. Zmień właściwe źródło danych oraz wszystkich konsumentów, zapisy, opisy i dokumentację w wymaganym zakresie. Zachowaj kompatybilność istniejących zapisów. Zaimplementuj małą, odwracalną zmianę. Nie usuwaj cudzej pracy.
2. Uruchom testy jednostek, granic, zerowych wag, limitów, wykluczeń, kolejności wyposażania i zdejmowania, nakładania i wygasania, ponownego wczytania i przeliczenia bez narastania efektu. Sprawdź wartości tuż pod progiem, na nim i nad nim. Testuj wszystkie legalne pary zmienionych bonusów, pełne najsilniejsze zestawy i kombinacje wielokrotne wspólnego wyzwalacza. Podaj pokrycie i pominięcia.
3. Wykonaj rzeczywisty test integracyjny. Potwierdź w śladzie gry aktywację, wartość przed i po, skutek dla celu i usunięcie. Porównaj opis w UI z wynikiem symulacji. Sprawdź powtarzalność dla stałego kroku przy 30, 60 i 120 FPS tam, gdzie projekt je obsługuje. W sieci sprawdź autorytet serwera, ponowne połączenie i brak podwójnego naliczenia.
4. Uruchom porównanie A/B na tych samych warunkach i sparowanych ziarnach. Oddziel losowość mapy, AI i nagród, gdy to możliwe. Zacznij od 200 prób na wariant przy stochastycznym prototypie i rozszerz próbę do wymaganej dokładności. Dla deterministycznego wyniku sprawdź różne warunki brzegowe. Nie traktuj powtarzania identycznego przebiegu jako nowych obserwacji.
5. Podaj liczebności, mediany i P90 czasów, zwycięstwa, porażki, remisy, przekroczenia limitu, koszt i rozkład nagród. Czas ukończeń licz osobno od czasu wszystkich prób. Dla udziału sukcesów stosuj 95% przedział Wilsona, dla porównań sparowanych i ważonych wyników przedział z bootstrapu całych par, grupując powtórki tej samej osoby lub meczu. Przy ocenie równoważności cały przedział musi mieścić się w granicach. Przecięcie granicy oznacza niepewność. Nie ukrywaj skrajnych podgrup w średniej.
6. Jeśli test ujawnia problem, znajdź przyczynę, skoryguj jeden czynnik, ponów testy zmienionych zależności i wykonaj pełną regresję. Gdy nowy zestaw jest lepszy w każdej istotnej sytuacji przy tym samym koszcie, sprawdź dominację i przywróć sens wyboru. Nie maskuj błędów sterowania ani fizyki zwiększaniem HP.
7. Zweryfikuj z ludźmi czytelność zagrożenia, szansę reakcji, zrozumienie premii, powód porażki i chęć kolejnej próby. Zmieniaj kolejność zestawów, rozdziel początkujących i doświadczonych. Bez takiego badania pozostaw grywalność do oceny.

## 8. Raport i decyzja

Zwróć identyfikator wersji, zakres, założenia i tabelę z kolumnami „ID | rola i scenariusz | parametr i jednostka | przed | po | cel | próba i przedział | wynik | dowód”. Dołącz koszty premii i zestawów, wykryte interakcje, zmienione pliki, polecenia odtworzenia, błędy, braki i sposób cofnięcia własnej zmiany. W audycie uszereguj problemy według wpływu i wskaż minimalną poprawkę.

Wydaj osobne oceny dla zgodności kodu, działania w grze, balansu liczbowego, ekonomii i testów z ludźmi. Użyj „potwierdzone” tylko dla wykonanych kontroli spełniających kryteria. Gdy brakuje pomiaru z listy warunków kwalifikacji, napisz „niezakończona kwalifikacja” i podaj, czego brakuje. Oznacz naruszenie jako „niezgodne”, zbyt słabe dane jako „nierozstrzygnięte”, brak wykonania jako „niesprawdzone”, a nieobecny system jako „nie dotyczy”. Nie przedstawiaj wyliczeń modelu jako testów gry. Nie wydawaj zbiorczej pozytywnej oceny przy niespełnionym lub niezweryfikowanym wymaganiu.
