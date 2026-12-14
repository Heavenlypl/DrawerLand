# DrawerLand (Szuflandia): instrukcja obsługi 1.2.1

**Nowości w 1.2.1:** niemiecki, hiszpański i francuski w aplikacji.

**Nowości 1.2:** zobacz [opis zmian i użycia](https://drawerland.app/pl/instrukcja/#nowosci-12).

**To wczesna wersja programu. Będzie rozwijana, a uwagi są mile widziane.** Jeśli coś Cię spowalnia, przeszkadza albo działa inaczej, niż się spodziewasz, opisz, co próbujesz zrobić i na którym kroku robi się niewygodnie. Przy błędzie dopisz wersję aplikacji, wersję macOS i informację, czy pracujesz na lokalnym dysku, czy na udziale sieciowym.

**Na początek: nakarm swojego ulubionego agenta AI tą instrukcją.** Daj mu ten plik, podaj wersję programu i napisz, co chcesz zrobić. Łatwiej będzie mu wyjaśnić konkretną czynność, zamiast zgadywać na podstawie tego, jak działa Finder.

## Wypełnij ekran a Pełny ekran

- **Widok → Wypełnij ekran** to ustawienie domyślne. Szuflandia zajmuje dostępny obszar ekranu, ale zostaje na tym samym biurku macOS. Nadal możesz przywoływać inne aplikacje i kliknąć w wolne miejsce pulpitu Szuflandii, aby wrócić do plików.
- **Widok → Pełny ekran** (`⌃⌘F`) to tryb macOS: Szuflandia przechodzi na osobne biurko (Space). Kliknięcie w jej pulpit nie przykryje okien z poprzedniego biurka. Ponownie użyj `⌃⌘F`, żeby wyjść.
- **Zwykłe okno**: odznacz **Wypełnij ekran**, ustaw rozmiar i miejsce okna. Aplikacja pamięta tryb, rozmiar i położenie po zamknięciu. Osobny przełącznik **Widok → Pokaż przyciski zamykania i minimalizacji** dotyczy głównego okna, nie listerów.

Każdy może ustawić Szuflandię po swojemu. Na dużym ekranie rozłóż kilka listerów. Jeśli wolisz klasycznego dwupanelowca, ustaw dwa listery obok siebie w mniejszym oknie.


## W skrócie

- [Instalacja](#wymagania-i-pierwsze-uruchomienie) i [rozwiązywanie problemów przy starcie](#ikona-skacze-w-docku-ale-nie-ma-okna)
- [Okna, drzewo katalogów i sieć](#okna-i-nawigacja)
- [Kopiowanie, konflikty i odzyskiwanie](#kolejka-konflikty-i-odzyskiwanie-kopii)
- [Listery i operacje na plikach](#3-listery-praca-z-plikami)

Dołożyłem wszelkich starań, żeby DrawerLand działał poprawnie, ale to wczesne wydanie. Program udostępniam w obecnym stanie, bez gwarancji bezbłędnego działania, przydatności do konkretnego celu ani zachowania danych. Korzystasz z niego na własne ryzyko w zakresie dopuszczalnym przez prawo. Nie ogranicza to praw, których nie można wyłączyć.

Przed pracą na ważnych danych zrób kopię zapasową. Kopiowanie, przenoszenie i trwałe usuwanie, zwłaszcza na udziałach sieciowych, najpierw sprawdź na plikach testowych.

## Wymagania i pierwsze uruchomienie

- **Sprzęt:** Mac z Apple Silicon (M1 lub nowszy). Gotowa paczka nie działa na Macach z Intelem.
- **System:** macOS 13 Ventura lub nowszy. Nie potrzebujesz Xcode’a, Rosetty ani dodatkowych bibliotek. Finder zostaje na miejscu.

Pobierz DMG z [najnowszego wydania na GitHubie](https://github.com/Heavenlypl/DrawerLand/releases/latest). Otwórz obraz, przeciągnij **DrawerLand.app** do **Aplikacji**, wysuń obraz i uruchom program z Aplikacji.

**Przy pierwszym uruchomieniu może być potrzebny wyjątek dla DrawerLand.** Paczka nie jest poświadczona przez Apple. Jeśli macOS zatrzyma otwieranie, a masz pewność, że kopia pochodzi z zaufanego źródła, spróbuj uruchomić aplikację raz, a następnie wejdź w **Ustawienia systemowe → Prywatność i ochrona → Otwórz mimo to** i potwierdź. To wyjątek dla tej aplikacji; nie wyłączaj zabezpieczeń systemu. Nie omijaj ostrzeżenia, że aplikacja jest uszkodzona lub może wyrządzić szkodę. [Instrukcja Apple](https://support.apple.com/pl-pl/102445)

## Ikona skacze w Docku, ale nie ma okna

1. Wejdź w ** → Ten Mac** i sprawdź układ (lub procesor) oraz wersję macOS. Jeśli masz Intela albo system starszy niż macOS 13, ta paczka nie ruszy.
2. Jeśli pojawia się ostrzeżenie o niezweryfikowanej aplikacji, sprawdź opis wyjątku powyżej. Upewnij się, że uruchamiasz kopię z **Aplikacji**, a nie z obrazu DMG.
3. Jeżeli nadal nie ma okna, otwórz **Terminal** i uruchom:

   ```sh
   /Applications/DrawerLand.app/Contents/MacOS/DrawerLand
   ```

   Polecenie zakłada, że aplikacja jest w głównym folderze **Aplikacje**. Komunikat `No such file or directory` oznacza, że Terminal nie znalazł jej pod tą ścieżką. Sprawdź, gdzie zapisana jest kopia.
4. Zapisz komunikat Terminala. Jeśli nic nie wypisze, zanotuj, czy DrawerLand znika z Docka, czy zostaje uruchomiony bez okna. Jeśli aplikacja się zamyka, otwórz systemową **Konsolę** i poszukaj raportu awarii DrawerLand z tej samej godziny.
5. Przy zgłoszeniu na [GitHub Issues](https://github.com/Heavenlypl/DrawerLand/issues) podaj model Maca, wersje macOS i DrawerLand oraz dokładny komunikat lub odpowiedni fragment raportu. Przed wklejeniem usuń dane prywatne, np. nazwy użytkowników i prywatne ścieżki.

## Najważniejsze funkcje

### Okna i nawigacja
- **⌘3** otwiera trzy nowe, sklejone listery obok siebie: lewe to Źródło, środkowe i prawe to Cele. Możesz zmieniać ich wspólny rozmiar, ale X zamyka tylko kliknięte okno. Dotychczasowe listery zostają na miejscu.
- **Klon** w belce: lewy klik otwiera ten sam folder, prawy folder nadrzędny. Oryginał pozostaje Źródłem, klon jest Celem. Kopiowanie do tego samego katalogu jest blokowane.
- **Drzewo folderów** włączasz osobno w każdym listerze przyciskiem obok X. Szerokość zmieniasz przeciągając separator. Pod **Komputerem** znajdziesz dyski, zamontowane udziały i **Sieć**. Przy otwarciu drzewa rozwija się tylko ścieżka do bieżącego katalogu. Zawartość innych gałęzi wczytuje się dopiero po ich rozwinięciu.
- **Komputer → Sieć** szuka serwerów SMB, które ogłaszają się przez Bonjour, dopiero po otwarciu widoku. Wybór serwera oddaje wybór udziału i logowanie Finderowi. Jeżeli serwera nie ma na liście, możesz wpisać jego adres SMB w oknie Szuflandii (`⌘K`).

### Kolejka, konflikty i odzyskiwanie kopii

- **W kolejce** na pasku kopiowania odkłada bieżące zadanie w bezpiecznym miejscu. Gdy poprzednie zadanie się skończy, następne rusza samo. Zaznaczenie wyszarza **Pauzę**, ale **Anuluj** pozostaje dostępne. Odznaczenie pozwala zadaniu pracować równolegle.
- **Problem z pojedynczym plikiem.** Okno pokazuje przyczynę, a przy zajętym pliku także nazwę programu, jeśli macOS pozwoli ją potwierdzić. **Spróbuj ponownie** ponawia tylko ten plik, nie cały transfer. **Pomiń plik** omija go i pozwala kontynuować. W oczekiwaniu na decyzję mogą ruszyć inne zadania z kolejki.
- **Konflikt nazw.** Sprawdź daty, rozmiary i dostępny podgląd źródła i celu. **Nadpisz**, **Pomiń** oraz **Zachowaj oba** rozstrzygają bieżący konflikt. Ostatnia opcja dopisuje wolny numer przed rozszerzeniem kopii.
- **Pomiń identyczne** dotyczy bieżącego zadania kopiowania. Program pomija zwykłe pliki o tej samej nazwie dopiero po porównaniu ich zawartości (SHA-256) i sprawdzeniu, że nie zmieniły się podczas odczytu. Sama zgodność nazw, rozmiarów lub dat nie wystarcza. Przy różnych danych albo gdy nie da się potwierdzić zgodności, wraca zwykłe okno porównania. Nic nie jest nadpisywane automatycznie. Jeśli po obu stronach są zwykłe foldery o tej samej nazwie, program sprawdza ich zawartość dalej i kopiuje brakujące pozycje.
- **Pomiń wszystkie zajęte** to oddzielna decyzja dla bieżącego zadania. Nie rozstrzyga konfliktów nazw i nie ukrywa innych błędów, np. braku miejsca albo uprawnień.
- Raport po kopiowaniu z pominięciami lub problemami pokazuje trzy liczniki: skopiowane pliki, pliki pominięte zgodnie z decyzją oraz problemy. Tylko problemy mają listę nazw, miejsc docelowych i powodów. **Kopiuj raport** kopiuje całość do schowka, a **Zamknij** zamyka okno. **Ostatni raport kopiowania** w menu aplikacji przywołuje najnowszy raport do czasu zamknięcia programu. Przed udostępnieniem usuń prywatne nazwy i ścieżki.
- **Po nieoczekiwanym zamknięciu** można wznowić niedokończone kopiowanie od ostatniego pewnie zapisanego miejsca. Przenoszenie nie jest wznawiane. Jeśli plik pojawił się w celu tuż przed awarią i nie zdążono potwierdzić zapisu, program pokazuje datę, rozmiar i, gdy to możliwe, wynik porównania sum kontrolnych. Sam wybierasz, co zrobić z tym plikiem. Odzyskiwanie nie było sprawdzane na działającym udziale SMB. Przy ważnych danych sprawdź kopie przed usunięciem źródła.

### Zaznaczanie, wyszukiwanie i przeciąganie
W widokach Szczegółowym i Uproszczonym przeciągnij **za nazwę**, aby chwycić plik lub folder. Rozpocznij obok tekstu nazwy, aby narysować prostokąt zaznaczenia. Przeciągnięcie **nad nazwę podfolderu** może go otworzyć. Upuszczenie obok nazwy, choćby w tym samym wierszu, celuje w bieżący katalog listera. W siatce ikon nadal trafiasz w kafelek.

Pole po prawej stronie dolnej belki służy do szukania w bieżącym katalogu. Zwykły tekst, np. `Tomek`, pasuje do fragmentu nazwy; `.pdf` pasuje do końcówki pliku. We wzorcu `*` zastępuje dowolną liczbę znaków, a `#` dokładnie jeden znak. Wzorzec obejmuje pełną nazwę z rozszerzeniem. `Tom*` to początek, `*dupa` to końcówka, `*dupa*` to fragment, `* dupa *` wymaga spacji po obu stronach, a `du##` dopasuje np. `duet`. Pierwszy **Tab** przenosi z filtra na pierwsze trafienie w listerze. Kolejne naciśnięcia przechodzą po trafieniach; **Shift+Tab** cofa. Enter w filtrze zaznacza wszystkie dopasowania, nie ukrywając reszty listy. **Wyczyść** usuwa zapytanie. Na czas kopiowania pole ustępuje miejsca paskowi postępu.

### Zdjęcia i strony z przeglądarki

- **Zdjęcie:** chwyć sam obraz i upuść go w otwartym listerze, np. w Pobranych. DrawerLand zapisze plik, jeśli przeglądarka udostępnia obraz. Jeśli przeciągnięcie z miniatury nie daje pliku, otwórz zdjęcie i przeciągnij je z podglądu albo użyj **Zapisz obraz jako**.
- **Strona:** przeciągnij ikonę przy adresie do listera. DrawerLand spróbuje zapisać publicznie dostępną treść w pliku `.webarchive`, który można otworzyć później w Safari. To eksperyment: archiwizuje stronę otwartą od nowa, bez logowania, a nie zawartość bieżącej karty. Elementy ładowane skryptami, wideo i treść za logowaniem mogą nie być dostępne. W przypadku błędu nie powstanie sam skrót zamiast archiwum.

### Skróty klawiaturowe
- **Operacje na plikach:** F2 zmienia nazwę (także pod prawym przyciskiem), ⌘D duplikuje, ⌘I pokazuje właściwości, ⌘⌥V przenosi tu pliki wcześniej skopiowane do schowka.
- **Nawigacja:** Enter wchodzi do zaznaczonego folderu, Backspace wychodzi poziom wyżej, ⌘⇧G przechodzi do wpisanej ścieżki, ⌘⌥L otwiera Pobrane.
- **Widok:** F5 odświeża aktywny lister, ⌘⇧. przełącza widoczność ukrytych plików i folderów.
- **Okna i menu:** w ustawieniach skrótów można przypisać akcje listerów i zmienić domyślne kombinacje. Kliknięcie ścieżki nadal zaznacza całość. W menu Widok możesz włączyć ściągawkę z aktualnymi przypisaniami i przenieść ją na lewą lub prawą stronę pulpitu. Jest wtopiona w pulpit i używa tego samego pisma co panel systemu. Nagłówki wielkimi literami i puste linie oddzielają grupy.

### Porównanie listerów
Oznacz jeden lister jako **Źródło**, drugi jako **Cel**, i kliknij ikonę **Porównaj listery** na pasku Źródła. Gdy jest kilka Celów, wybierz jeden. Raport pokazuje pozycje obecne tylko z jednej strony oraz różnice typu, daty lub rozmiaru. Podświetlenia pojawiają się w Celu i nie zmieniają zaznaczenia. Sprawdzane są metadane bieżących katalogów, bez wchodzenia w podfoldery ani sprawdzania zawartości plików. Porównanie nic nie kopiuje i niczego nie modyfikuje.

### Układy do zadań
Przyciski układów są po lewej, pod udziałami, od dołu ekranu w górę. Prawy klik otwiera menu **Zapisz układ** i **Zmień nazwę**. Lewy klik otwiera zapisane listery z ich katalogami, pozycjami i rolami. Przy przełączeniu poprzedni przywołany układ jest zamykany, a niezależne listery zostają. Jeśli poprzedni układ jest zajęty lub nowy jest niedostępny, przełączenie nie nastąpi. W ustawieniach wybierasz od 1 do 10 widocznych przycisków (domyślnie 3). Zmniejszenie liczby nie usuwa zapisów.

## O co chodzi

DrawerLand jest przede wszystkim eksploratorem plików. Nie jest jednak dwupanelowcem w rodzaju Midnight Commandera. Zamiast dwóch z góry narzuconych paneli otwierasz tyle niezależnych okien, ile potrzebujesz. Te okna nazywamy **listerami**. Możesz mieć po lewej folder wejściowy, pośrodku folder roboczy, a po prawej dwa katalogi docelowe i jednym poleceniem skopiować pliki do obu. Albo otworzyć tylko jeden lister i na tym skończyć.

Druga część pomysłu to sam pulpit. **Pulpit DrawerLand zasłania Finder.** Klikasz wolne miejsce pulpitu DrawerLand i otwarte aplikacje trafiają pod niego. Nadal działają; nie są zamykane ani minimalizowane. Na wierzchu masz swoje listery, dokładnie tam, gdzie je zostawiłeś. Gdy potrzebujesz programu, przywołujesz go z prawego paska, z lewego panelu albo z systemowego Docka. Możesz przywołać kilka programów i rozłożyć ich okna obok listerów. Jedno kliknięcie w wolny kawałek pulpitu znów odsłania pliki.

Najlepiej sprawdza się to na monitorze o wysokiej rozdzielczości, jeśli pracujesz w zwykłych oknach i masz trochę wolnego miejsca na pulpicie. Jeżeli każdą aplikację trzymasz na osobnym pełnym ekranie macOS, ten sposób pracy prawdopodobnie nie będzie dla Ciebie. DrawerLand nie przenosi okien między biurkami macOS i nie trzeba usuwać ani wyłączać Findera.

**Priorytet to szybkość i wygoda.** Nie ma tu celowo efektownych przejść, animowanego sprzątania okien ani ozdobników, na które trzeba czekać. Mają być duże, łatwe do trafienia przyciski i mało kliknięć. W dużym katalogu lepiej od razu dostać listę nazw, a rozmiary uzupełnić później, niż patrzeć na animację wczytywania.

### Której wersji dotyczy instrukcja?

Instrukcja opisuje **DrawerLand 1.2.1**. Po przełączeniu na język polski aplikacja wyświetla nazwę **Szuflandia**.

## 1. Lewy panel: stałe miejsce na programy i foldery

Lewy panel jest Twoją półką ze skrótami. Zamknięcie lub uruchomienie programu samo nie przestawia przycisków. Górna sekcja **Programy** (*Apps*) służy do uruchamiania i przywoływania aplikacji. Niżej są **Szuflady** (*Drawers*), czyli skróty do folderów. Lista zamontowanych udziałów jest osobna i aktualizuje się po podłączeniu lub odłączeniu dysku sieciowego. Niezależnie od niej możesz przypisać szufladę do konkretnego folderu na dysku zewnętrznym albo na udziale sieciowym, także do podfolderu. Skrót zostaje na swoim miejscu. Żeby otworzyć folder, podłącz najpierw dysk lub udział.

### Przypnij program

1. Uruchom program w zwykły sposób, np. z Docka lub folderu Aplikacje.
2. Na prawym pasku kliknij jego ikonę prawym przyciskiem myszy. Na gładziku użyj kliknięcia dwoma palcami.
3. Wybierz **Przypnij po lewej** (*Pin to Left Sidebar*).
4. Skrót pojawi się w sekcji Programy i zostanie po ponownym otwarciu DrawerLand. Lewy klik uruchamia program lub przywołuje jego okno.

Przypinasz całą aplikację, nie konkretny dokument ani kartę w przeglądarce. Jeżeli strona jest już osobną aplikacją Safari, można ją przypiąć tak jak inne programy. Aby usunąć skrót, kliknij go prawym przyciskiem i wybierz **Odepnij skrót**. Nie odinstalowuje to programu.

Domyślne skróty zostają nad blokiem własnych przypięć. Aby zmienić kolejność własnych skrótów, chwyć przypięty skrót na lewym panelu i przeciągnij go w górę lub w dół wśród pozostałych przypiętych programów. Upuść go w nowym miejscu. Kolejność zostanie zapamiętana. Nie zmieniasz w ten sposób alfabetycznej listy uruchomionych aplikacji po prawej.

**Aplikacje Safari:** na macOS Sonoma 14 lub nowszym otwórz stronę w Safari, wybierz **Plik → Dodaj do Docka**, nadaj nazwę i kliknij **Dodaj**. Uruchom nową aplikację, a potem przypnij ją z prawego paska do lewego panelu. Więcej: [instrukcja Apple](https://support.apple.com/pl-pl/104996).

### Przypisz lub zmień szufladę

1. Kliknij pustą szufladę albo kliknij prawym przyciskiem szufladę już przypisaną.
2. Wskaż folder i zatwierdź **Przypisz folder**. Przy przypisywaniu na nowo program podpowie jej dotychczasową lokalizację.
3. Kliknij szufladę lewym przyciskiem, aby otworzyć folder w nowym listerze. Kolejne kliknięcie może otworzyć następny lister tego samego folderu.

W **Ustawieniach** (`⌘,`) możesz określić liczbę widocznych szuflad (od 0 do 64). Zmniejszenie liczby chowa dalsze szuflady, ale nie kasuje ich przypisań. **Zamknij wszystkie** zamyka listery, nie programy. Jeżeli lister wykonuje operację na plikach, nie zostanie przez to zamknięty.

## 2. Prawy panel: to, co jest właśnie uruchomione

Prawy pasek to lista **uruchomionych aplikacji**, nie katalog wszystkich programów z Maca. Sortuje się alfabetycznie i aktualizuje po uruchomieniu lub zamknięciu programu. Kliknij ikonę, żeby wyciągnąć program na wierzch. Kliknij pusty pulpit, żeby wrócić do listerów. Nie musisz zamykać żadnego okna.

Pod prawym kliknięciem są trzy praktyczne czynności:

- **Przypnij po lewej**: dodaj stały skrót, jeśli chcesz wracać do programu także po jego zamknięciu.
- **Zamknij program**: poproś aplikację o normalne zakończenie. Może jeszcze zapytać o zapis.
- **Wymuś zamknięcie**: na wypadek zawieszenia. Potwierdzasz osobno, bo niezapisana praca może przepaść.

**Autoukrywanie** jest u góry prawego paska. W tym trybie lister może zajmować także pas przy prawej krawędzi. Po najechaniu na krawędź pasek pojawia się nad listerem, bez zmiany jego rozmiaru i miejsca. **Pasek nad oknami** na dole steruje pływającym paskiem; odznaczenie zostawia pasek w głównym oknie.

Obok prawego paska wyświetlane są informacje o systemie, m.in. obciążenie CPU, dostępna pamięć i miejsce na dyskach. Pod dyskami w sekcji **SIEĆ** znajdziesz oddzielne bloki Wi‑Fi i Ethernet ze stanem połączenia, IP i prędkością łącza. Temperatura CPU lub SoC pojawia się, jeśli Mac udostępnia taki odczyt; inaczej program podaje stan cieplny.

## 3. Listery: praca z plikami

### Otwieranie, układ i nawigacja

- **Dwuklik w wolne miejsce pulpitu** otwiera domyślny lister w pobliżu kursora. Możesz też użyć `⌘N` albo kliknąć szufladę.
- **Przeciągnij belkę** listera, aby go przesunąć. Przy układaniu dwóch listerów obok siebie pierwszeństwo ma wyrównanie do bliższej krawędzi poziomej: górnej lub dolnej. Rozmiar zmienisz, chwytając krawędź lub róg. Dwuklik w belkę wypełnia dostępny obszar; kolejny przywraca poprzedni rozmiar.
- Kliknij nagłówek **Nazwa**, **Data modyfikacji** albo **Rozmiar**, aby sortować. Kliknij ponownie, aby odwrócić kolejność. Kolumny dopasowują się do szerokości listera. Data i rozmiar nie znikają, gdy nazwa jest długa. Pełną nazwę zobaczysz po najechaniu.
- **Wstecz** wraca do poprzedniego folderu i przywraca zapamiętane przewinięcie oraz zaznaczenie, o ile pozycje są nadal dostępne. Jeśli lista jest w pamięci, zobaczysz ją od razu; odświeżenie w tle nie powinno zrzucać widoku na początek. Każdy lister pamięta własne miejsce. **Dalej** wraca do folderu opuszczonego przez **Wstecz**; użyj skrótu `⌘]` albo bocznego przycisku Dalej na myszy. **Wyżej** otwiera folder nadrzędny (`⌘↑`). Wstecz działa też z odpowiednim przyciskiem myszy.
- **Podczas przeciągania** najedź plikiem lub folderem na **Wstecz** albo **Wyżej**, bez puszczania przycisku myszy. Lister od razu wykona jeden krok, bez oczekiwania na upuszczenie. Aby wykonać kolejny krok tym samym przyciskiem, zjedź z niego kursorem i najedź ponownie. Sam najazd niczego nie kopiuje ani nie przenosi.
- **Kliknij pole ścieżki**, aby zaznaczyć całą ścieżkę. Od razu użyj `⌘C`, żeby skopiować tekst ścieżki, albo wklej nową i naciśnij Return. `⌘⇧G` to skrót **Przejdź do folderu**. `⌘L` nadal przenosi kursor do pola ścieżki. `⌥⌘C` kopiuje ścieżkę zaznaczonej pozycji lub bieżącego folderu, a `⌘C` kopiuje same pliki do schowka.
- **Utwórz folder** ikoną nowego folderu w listerze albo skrótem `⌘⇧N`. Wpisz nazwę w małym polu w listerze; Return tworzy folder, Esc anuluje. Folder powstanie w bieżącym katalogu tego listera, niezależnie od tego, który lister oznaczono jako **CEL**.
- Aby zapamiętać rozmiar i folder domyślnego listera, ustaw wybrane okno, uaktywnij je i wybierz **Widok → Zapisz jako domyślny lister**. W **Ustawieniach** można też ręcznie wskazać folder i rozmiar oraz zaznaczyć **Otwórz listery przy starcie**, żeby przywracać poprzedni układ.

**Otwieranie podczas przeciągania:** przytrzymaj plik nad ikoną udziału lub nad folderem w dowolnym listerze. Cel otworzy się po krótkim najazdzie. Możesz tak zejść poziom po poziomie także w widoku **Ikony**. Sam najazd nie uruchamia transferu; pliki upuszczasz dopiero w wybranym folderze. Na **Wstecz** i **Wyżej** reakcja pozostaje natychmiastowa.

Po wpisaniu nazwy nowego folderu kliknij **OK** albo naciśnij **Enter**. **Anuluj** i **Esc** zamykają pole bez tworzenia katalogu.

Jeśli pasek listera jest za wąski na wszystkie napędy, strzałka **Więcej napędów i udziałów** otwiera listę tych, które się nie zmieściły. Widoczne ikony nie są obcinane.

### Trzy widoki listera

Ikona obok **Przenieś** zmienia widok tego listera: **Szczegółowa** (nazwa, data modyfikacji i rozmiar) → **Uproszczona** (nazwa i rozmiar) → **Ikony**. Programy mają swoje ikony, a pod ikonami są dwuwierszowe nazwy. Najedź na nazwę, żeby odczytać ją w całości. Miniatury obrazów ładują się w tle tylko dla widocznych pozycji. Jeśli trzeba, DrawerLand poprosi iCloud o pobranie widocznego obrazu, nie całego katalogu. Gdy plik jest niedostępny, zbyt duży albo nie daje się odczytać, zostaje zwykła ikona. Foldery otwierają się też w tym widoku po przytrzymaniu nad nimi przeciąganego pliku. Nie trzeba czekać na miniatury, żeby pracować z plikami.

Lewy klik zmienia widok i otwiera suwak pod przyciskiem. Prawy klik pokazuje suwak bez zmiany widoku. W **Szczegółowej** i **Uproszczonej** reguluje rozmiar pisma, obok widać wartość w punktach. W **Ikonach** reguluje wielkość ikon, z podglądem na żywo i bez liczby. Obie wartości zapamiętują się osobno dla wszystkich katalogów. W **Ustawieniach → Czcionka listy** pozostaje wybór kroju pisma.

### Magnesy i sklejone listery

**Widok → Dwa listery: źródło i cel** otwiera dwa nowe, sklejone okna. Nie używa listerów, które masz już na pulpicie. Belka Źródła jest granatowa, a belka Celu morska. Kliknięcie napisu przełącza rolę; w tej sklejonej parze obie role zamieniają się miejscami.

Możesz też skleić okna ręcznie. Przeciągnij lister za belkę do krawędzi sąsiedniego i puść, gdy magnes je dociągnie. Doczepiaj kolejne w ten sam sposób, np. cztery w układzie 2 × 2. Zewnętrzną krawędzią sklejonej grupy zmieniasz wspólny rozmiar, a krawędzią wewnętrzną przesuwasz podział. **X zamyka tylko kliknięty lister**, także jeśli jest sklejony ręcznie z innymi. Wyjątkiem jest nieprzeskalowana para otwarta z menu, która nadal wspólnie wypełnia obszar pulpitu DrawerLand: wtedy X zamyka oba okna. Po zmianie rozmiaru pary albo przesunięciu jej podziału X znów zamyka tylko kliknięte okno.

**Wyrównywanie bez sklejania:** ustaw listery blisko siebie, z przerwą. Gdy są jeden nad drugim, dociągnij lewą albo prawą krawędź, przeciągając lister za belkę, a potem dopasuj szerokość, przeciągając drugą krawędź. Dla listerów obok siebie zrób to samo z górą lub dołem i dopasuj wysokość. Dopiero osobne dosunięcie do styku i puszczenie belki skleja okna.

Żeby rozkleić okna, odciągnij jedno za belkę, aż krawędzie przestaną się stykać, i puść. To okno znów skaluje się i zamyka niezależnie, o ile nie jest sklejone inną krawędzią. Gdy okna stoją obok siebie, ale nie są sklejone, pionowe skalowanie może wyrównać przeciąganą krawędź do sąsiada bez zmieniania jego rozmiaru.

### Znajdowanie, podgląd i informacje

Wyszukiwanie dotyczy bieżącej listy, nie całego dysku ani treści dokumentów. Zobacz [wyszukiwanie i wzorce](#zaznaczanie-wyszukiwanie-i-przeciąganie).

Zaznacz plik i naciśnij **spację**, aby zobaczyć podgląd Quick Look. Przy otwartym podglądzie strzałki góra i dół zmieniają plik. Jeśli wybrany plik jest tylko w iCloud, aplikacja poprosi o pobranie właśnie tego pliku, nie całego folderu. Jeśli w międzyczasie wybierzesz inny plik, spóźniony podgląd poprzedniego nie zastąpi nowszego. Prawy klik na liście otwiera menu z poleceniami **Otwórz**, **Otwórz z…**, **Zmień nazwę**, **Kopiuj**, **Wytnij**, **Wklej**, **Usuń** i **Właściwości**. Właściwości zaznaczonej pozycji otworzysz też skrótem `⌘I`. Pasek u dołu pokazuje liczbę katalogów i plików. Po zaznaczeniu pokazuje, ile czego wybrano i jaki jest rozmiar zaznaczenia, gdy dane są już policzone.

**Właściwości** (`⌘I`) pokazują nazwę, typ i rozmiar każdej zaznaczonej pozycji (np. „Obraz dysku (DMG)” albo „Obraz JPEG”), a na dole ich łączny rozmiar. Jeśli jakiegoś rozmiaru nie udało się odczytać, podana jest suma znanych rozmiarów. Okno w tle pozostaje widoczne.

### Kopiowanie i przenoszenie

**Jak w innych aplikacjach:** `⌘C` kopiuje zaznaczone pliki do schowka, `⌘X` oznacza je do przeniesienia, a `⌘V` wkleja je w wybranym listerze. Możesz też przeciągać pliki między listerami lub na aplikację, która przyjmuje takie pliki.

**Z jednego okna do kilku:** otwórz folder źródłowy i foldery docelowe. Kliknij napis **ŹRÓDŁO** na tych listerach, które mają stać się **CELEM**. Potem zaznacz pliki w listerze źródłowym i kliknij **ikonę Kopiuj** w jego pasku. Po jednym poleceniu pliki trafią do wszystkich oznaczonych celów. Aby użyć **ikony Przenieś**, oznacz dokładnie jeden cel. Oba przyciski mają teraz same ikony zamiast napisów. Jeśli nie oznaczysz celu, pod kursorem pojawi się komunikat **Nie wybrano celu** z podpowiedzią, żeby kliknąć **ŹRÓDŁO** w listerze docelowym i zmienić je na **CEL**. Program nie otwiera okna wyboru folderu i nie zaczyna operacji. Na innym woluminie, jeśli operacja przeniesienia jest niedostępna, użyj kopiowania i sprawdź wynik przed usunięciem źródła.

Pasek postępu pozwala wstrzymać, wznowić, skolejkować lub anulować kopiowanie. Nadal możesz pracować w innych listerach. Zobacz [decyzje o konfliktach, raport i odzyskiwanie](#kolejka-konflikty-i-odzyskiwanie-kopii).

**Postęp transferu:** segmenty paska pokazują przesłane dane i całkowity rozmiar, gdy jest znany (np. 2,4 GB z 8,1 GB). Obok jest osobny licznik ukończonych plików (np. 37 ze 120). Gdy łączna wielkość danych nie jest znana, pasek nie zgaduje procentu. Licznik plików nie zgaduje ich łącznej liczby. Po przesłaniu danych może jeszcze trwać finalizowanie zapisu. Poczekaj na zakończenie, zanim odłączysz dysk lub udział.

**Co zostaje po anulowaniu?** Każda zaznaczona pozycja jest kopiowana osobno, najpierw do ukrytego katalogu tymczasowego na woluminie docelowym. Plik albo cały folder pojawia się pod docelową nazwą dopiero po ukończeniu tej pozycji. Jeśli kopiujesz pięć osobno zaznaczonych folderów i klikniesz **Anuluj** w trakcie czwartego, pierwsze trzy zostaną w celu, niepełna kopia czwartego zostanie usunięta, a piąty nie zacznie się kopiować. Oryginały nie zmieniają się. Przy kopiowaniu do istniejącego folderu już zapisane brakujące pliki pozostają w celu. Jeśli chcesz tylko zrobić przerwę i dokończyć później w tej samej sesji, wybierz **Pauza**, a potem **Wznów**.

Lewy klik na przycisku usuwania przenosi zaznaczenie do Kosza. Kiedy aktywna jest lista plików, tak samo działają **Delete** i `⌘Backspace`. Podczas edytowania ścieżki klawisze te nie przenoszą plików do Kosza. Prawy klik otwiera osobne potwierdzenie trwałego usunięcia. Na udziale, który nie pozwala użyć Kosza, aplikacja nie powinna bez pytania przejść na usuwanie trwałe.

**Usuń przez przeciągnięcie:** upuść plik na ikonę **Usuń**, aby przenieść go do Kosza. Sam najazd nic nie usuwa. Na udziale bez Kosza pojawia się jedno potwierdzenie trwałego usunięcia; domyślną opcją jest **Anuluj**.

Licznik kopiowania pokazuje też każdy skończony plik wewnątrz folderu. W czasie pracy odróżnia kopie tymczasowe od tych zapisanych pod docelową nazwą; po anulowaniu podsumowanie liczy tylko pliki, które zostały w celu.

### Duże foldery, dyski i sieć

DrawerLand zachowuje ostatni pełny rozmiar folderu na udziale sieciowym lokalnie, także po restarcie aplikacji, jeśli udział nadal jest zamontowany i data folderu się nie zmieniła. Znak ≈ oznacza starszy wynik, który sprawdzany jest w tle.

W **Ustawieniach → Kolejność sortowania** wybierz **Najpierw katalogi** albo **Pliki i katalogi razem**. Katalogi mogą zostać na górze także przy sortowaniu malejącym. Na udziałach sieciowych rozmiary widocznych folderów są liczone w tle, również bez ich zaznaczania. Znak ≥ oznacza wynik częściowy, a kreska oznacza, że rozmiaru nie udało się ustalić.

Po wejściu do dużego folderu program może pokazać nazwy przed zebraniem wszystkich szczegółów. Powrót do zapamiętanego folderu korzysta z ostatniej listy, a program sprawdza zmiany w tle. Rozmiary katalogów mogą pojawić się później. Ostatnia znana lista nie jest gwarancją, że odłączony udział nadal jest dostępny. Gdy potrzebujesz sprawdzić zmiany od razu, wybierz **Odśwież** lub `⌘R`.

**Działania → Połącz z serwerem** (`⌘K`) otwiera okno Szuflandii z edytowalnym adresem SMB. **+** dodaje adres do ulubionych, **−** usuwa tylko wpis. Po nieudanej próbie adres zostaje w polu. macOS obsługuje logowanie i montowanie; po zamontowaniu Szuflandia otwiera udział w listerze.

**Dyski i udziały:** dysk systemowy jest oddzielony od pozostałych dysków fizycznych. Pod fizycznymi znajdziesz osobną sekcję **Udziały**. Wszystkie paski mają tę samą długość.

**Odmontowanie udziału:** kliknij małą ikonę wysuwania przy udziale w prawym panelu albo kliknij udział prawym przyciskiem po lewej i wybierz **Odmontuj udział**. Jeśli trwa operacja na plikach, zakończ ją lub anuluj przed odłączeniem.

Pod ostatnim paskiem dysku lub udziału znajdziesz panel **Sieć** z przyciskiem Speedtest. Panel pokazuje stan Wi-Fi i Ethernetu, adres IP oraz prędkość aktywnego łącza, jeśli macOS ją udostępnia. Przycisk **Speedtest** mierzy osobno opóźnienie, pobieranie i wysyłanie do wskazanego przez Ciebie serwera LibreSpeed. Wybierz gotowy serwer z listy albo **Własny serwer**, żeby podać adres backendu i zakres LAN lub Internet. Naciśnij **Start** dopiero po wyborze; przy serwerze publicznym jego operator widzi Twój adres IP. Test można anulować. Sam podgląd sieci nie uruchamia testu.

## Wygląd i układy

**Widok → Motyw** zmienia i zapisuje wybór od razu: Klasyczny (systemowy), Jasny, Grafitowy, Amiga lub Własny. W **Ustawienia → Wygląd** edytujesz własne kolory, wybierasz tapetę i ustawiasz **Krycie tapety**. Podczas przesuwania od razu widać efekt: 0% pokazuje sam kolor motywu, 100% pokazuje pełny obraz. **Zapisz** zachowuje wartość, **Anuluj** przywraca poprzednią. Tapeta macOS się nie zmienia. W **Widok → System** możesz schować lub pokazać blok informacji o napędach i procesorze oraz wybrać lewą lub prawą stronę, niezależnie od podglądu skrótów.

Układ startowy otwiera Aplikacje w ikonach z Dokumentami sklejonymi poniżej, Pulpit z drzewem oraz iCloud Drive, jeśli jest dostępny. Opcja **Pokazuj układ startowy** wyłącza się po zapisaniu pierwszego własnego układu; można włączyć ją ponownie. Gdy włączono przywracanie listerów i istnieje ostatnia sesja, ma ona pierwszeństwo. Ręczne układy i sesja pamiętają sklejenie, widok listerów i ustawienia drzewa.

Kliknij człon ścieżki, aby przejść do folderu. Kliknięcie pustego miejsca po prawej zaznacza całą ścieżkę do kopiowania (`⌘C`) albo zastąpienia (`⌘V`). Enter otwiera wpisany folder, Esc wraca do przycisków.

## Ustawienia: etykiety, język i tłumaczenia

Okno **Ustawień** można rozciągnąć. Liczbę widocznych szuflad i układów wpisujesz w dwóch polach liczbowych ustawionych jedno pod drugim. **Wygląd** znajdziesz niżej, pod opisem **Ustawienia wyglądu i kolorów**.

W **Ustawieniach** zmienisz opóźnienie otwierania folderów przy przeciąganiu (domyślnie 0,5 s).

Dymki przycisków i napędów pojawiają się od razu pod kursorem. Mają większy tekst i kontrastowe tło. Dymek pozostaje w listerze, jeśli mieści się pod kursorem. Podpowiedź **Usuń** ma dwa wiersze: **LMB – przenieś do Kosza** i **RMB – usuń trwale**. LMB oznacza lewy, a RMB prawy przycisk myszy. W **Ustawieniach** niezależnie włączysz lub wyłączysz dymki przycisków i dymki napędów. Obie grupy są domyślnie włączone. Te przełączniki nie dotyczą prawego paska uruchomionych aplikacji.

W **Ustawieniach** wybierz jeden z pięciu dostępnych języków, zapisz i otwórz aplikację ponownie. Aby dodać tłumaczenie:

1. Kliknij **Eksportuj angielski szablon** i zapisz plik JSON.
2. Przetłumacz wartości wewnątrz sekcji `strings`. Możesz dać plik agentowi AI z poleceniem: „Przetłumacz tylko teksty. Zachowaj klucze, układ JSON, wersję schematu i znaczniki takie jak `%@`, `%lu` czy `%%`”.
3. Wybierz **Importuj tłumaczenie**, wskaż plik i wpisz nazwę języka.
4. Kliknij **Zapisz** i otwórz aplikację ponownie. Brakujące teksty pozostaną po angielsku. Przy błędnym pliku importer wskaże problem, a obecny język zostanie bez zmian. Systemowe okna macOS mogą nadal używać języka ustawionego w systemie.

## Sprawdzanie aktualizacji

W menu **DrawerLand → Sprawdź aktualizacje…** możesz ręcznie sprawdzić status publicznego wydania **DrawerLand** na GitHubie. Aplikacja sama niczego nie pobiera ani nie instaluje.

[Lista zmian (PL i EN).](../CHANGELOG.md)
