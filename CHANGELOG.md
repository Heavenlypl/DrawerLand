# DrawerLand 1.1.0

[Polski](#polski) · [English](#english)

## Polski

**Zaktualizowany instalator (build 110.1).** Anulowanie kopiowania dużego katalogu nie zamyka już aplikacji. Odświeżanie nie chowa pierwszego wiersza pod nagłówkiem; w środku listy zachowuje pozycję i zaznaczenie. Numer wersji pozostaje 1.1.0.

- **Okna i układy.** `⌘3` otwiera trzy nowe, sklejone listery: Źródło i dwa Cele. Z belki sklonujesz folder lub jego poziom wyżej. Zapisane układy można nazwać i przywoływać bez zamykania niezależnych listerów.
- **Nawigacja i wygląd.** Każdy lister ma opcjonalne drzewo folderów. Widok **Sieć** wyszukuje przez Bonjour serwery SMB, a logowaniem zajmuje się Finder. Przycisk widoku ma kontekstowy suwak wielkości pisma lub ikon. Na wąskim pasku napędów pozostałe ikony są dostępne pod strzałką.
- **Zaznaczanie i skróty.** Przeciągaj pliki za nazwę, a zacznij obok niej, żeby narysować prostokąt zaznaczenia. Dolne pole przyjmuje zwykły tekst i wzorce `*` i `#`. **Tab** przechodzi między trafieniami, **Enter** zaznacza wszystkie. Własne skróty widać na wtopionej w pulpit ściągawce z wyrównanymi opisami.
- **Porównanie listerów.** Źródło i Cel można sprawdzić pod kątem brakujących nazw oraz różnic w typie, dacie i rozmiarze. Raport i podświetlenia niczego nie zmieniają w plikach.
- **Kolejka i konflikty.** Ponów albo pomiń pojedynczy problematyczny plik. W bieżącym zadaniu ustaw osobno **Pomiń wszystkie zajęte** i **Pomiń identyczne**. Druga opcja wymaga potwierdzenia zgodności zawartości plików; różnice wracają do okna porównania. Kopia uzupełnia istniejące foldery o brakujące pozycje. **Ostatni raport kopiowania** można ponownie otworzyć i skopiować przed zamknięciem aplikacji. Dostępny podgląd pomaga rozstrzygnąć konflikt; **Zachowaj oba** nadaje kopii wolną nazwę.
- **Odzyskiwanie.** Kontynuacja po awarii dotyczy tylko kopiowania, nie przenoszenia. Odzyskiwania nie sprawdzano na działającym udziale SMB. Sprawdź wynik przed usunięciem oryginałów.
- **Przeglądarka.** Upuszczaj w listerze zdjęcia, które przeglądarka udostępnia jako obraz. Eksperymentalny zapis publicznych stron do `.webarchive` nie odtwarza sesji zalogowanej.

[Instrukcja po polsku](docs/Instrukcja.PL.md) · [Poprzednie wydanie 1.0.5](https://github.com/Heavenlypl/DrawerLand/releases/tag/v1.0.5)

## English

**Updated installer (build 110.1).** Cancelling a large folder copy no longer closes the app. Refresh no longer hides the first row behind the column header; it preserves scroll position and selection when you are further down the list. The version remains 1.1.0.

- **Windows and layouts.** `⌘3` opens three new joined listers: one Source and two Targets. Clone the current folder or its parent from the title bar. Name and recall saved layouts without closing independent listers.
- **Navigation and appearance.** Each lister has an optional folder tree. **Network** discovers SMB servers via Bonjour and leaves sign-in to Finder. The view button offers a contextual list-text or icon-size slider. On narrow toolbars, remaining drive shortcuts sit behind the arrow.
- **Selection and shortcuts.** Drag a file by its name, or start beside the name to draw a selection rectangle. The bottom field accepts plain text and `*` and `#` patterns. **Tab** moves through matches; **Return** selects them all. Your shortcuts are shown in the desktop cheat sheet in aligned columns.
- **Lister comparison.** See filenames missing on either side and differences in file type, date, and size. The report and highlights don't change any files.
- **Copy queue and conflicts.** Retry or skip a single affected file. **Skip All Busy Files** and **Skip Identical Files** are separate choices for the current job. Identical files are skipped only when their contents can be verified; differences still open the comparison. Missing items are copied into existing folders. **Last Copy Report** can be reopened and copied until you quit the app. Preview supported files to resolve a conflict, or use **Keep Both** to give the copy an unused name.
- **Recovery.** Recovery after an unexpected exit resumes copies only, not moves. Recovery hasn’t been tested on a live SMB share. Verify the destination before removing originals.
- **Browser.** Drop photos into a lister when the browser provides the image data. Experimental capture of public pages into `.webarchive` doesn't reuse your signed-in session.

[English user guide](docs/Manual.EN.md) · [Previous release 1.0.5](https://github.com/Heavenlypl/DrawerLand/releases/tag/v1.0.5)
