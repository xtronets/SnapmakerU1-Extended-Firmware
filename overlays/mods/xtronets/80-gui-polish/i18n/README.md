# Polish stock GUI for the Snapmaker U1 – translation tools

> English summary: `i18n.py` keeps the Polish translation in sync with new
> stock firmware. `extract` pulls the English texts from an upgrade `.bin`,
> `status` shows what changed, `update` carries over unchanged translations
> and writes `todo.json` with only new/changed texts, `apply` merges the
> translated `todo.json`, `check` validates keys and placeholders.
> Build with `PROFILE=extended-xtronets`. The rest of this file is in Polish.

## Polskie GUI U1 – aktualizacja tłumaczenia po nowym firmware

Narzędzie `i18n.py` porównuje angielskie teksty nowego firmware'u z wersją,
z której zrobiono tłumaczenie, sam przenosi wszystko, co się nie zmieniło,
i zostawia do przetłumaczenia tylko nowe lub zmienione teksty.

### Co gdzie leży

| Plik | Opis |
|---|---|
| `../files/pl.json` | polskie teksty GUI (wgrywane jako `tr-TR.json`) |
| `../files/exception_pl.json` | polskie komunikaty błędów (wgrywane jako `exception_tr-TR.json`) |
| `source/en-GB.json`, `source/exception_en-GB.json` | angielskie teksty, z których zrobiono tłumaczenie |
| `exception_templates.json` | szablony błędów EN → PL; `{N}` = numer głowicy/podajnika, `{A}` = oś X/Y/Z |
| `todo.json` | tworzony przez `update`: lista rzeczy do przetłumaczenia |

Komunikaty błędów są tłumaczone przez szablony, więc nowy kod błędu, który
używa znanego zdania (np. kolejna głowica), tłumaczy się sam.

### Automatyczne wydania

Workflow `.github/workflows/polish_firmware.yaml` (gałąź `develop`) co 3 godziny
uruchamia `auto_release.sh`: pobiera nowe wydanie paxx12, dokleja polskie GUI
(`patch_image.sh`) i publikuje je w tym repo jako `pl-rolling` albo `<tag>-pl`.
Sync forka nie jest do tego potrzebny. Teksty nowe lub zmienione zostają po
angielsku i trafiają do `todo.json` przy wydaniu. Po wypchnięciu zmian w
tłumaczeniu na `gui-polish` oba wydania zbudują się ponownie same.

### Strona Firmware Config

Tłumaczenie jest w `../webui/web_pl.json` (angielski → polski, `{N}` = numer
głowicy). `webui.py install` dokłada do strony skrypt `polish.js`, który
podmienia teksty w przeglądarce. Nieznane teksty i logi poleceń zostają po
angielsku. Brakujące teksty pokazuje:
```bash
overlays/mods/xtronets/80-gui-polish/webui/webui.py status <rootfs>/usr/local/share/firmware-config
```

### Krok po kroku (po syncu forka z paxx12)

Wszystkie polecenia uruchamiaj w katalogu repo, w środowisku `./dev.sh bash`
(potrzebne są narzędzia z `make tools` i `unsquashfs`).

1. **Rozpakuj nowy firmware** i wyciągnij angielskie teksty
   (nowy stock z `make firmware` albo build develop od paxx12):
   ```bash
   I18N=overlays/mods/xtronets/80-gui-polish/i18n/i18n.py
   $I18N extract firmware/U1_<wersja>_upgrade.bin tmp/i18n-stock
   ```
   Sprawdza też, czy etykieta „Türkçe” nadal jest w `/usr/bin/gui` dokładnie raz.

2. **Zobacz, co się zmieniło:**
   ```bash
   $I18N status tmp/i18n-stock
   ```

3. **Scal zmiany:**
   ```bash
   $I18N update tmp/i18n-stock
   ```
   Niezmienione tłumaczenia zostają, usunięte klucze znikają, a do
   `todo.json` trafiają:
   - `ui`: nowe/zmienione teksty GUI (`en` = nowy angielski, `old_en`/`old_pl` = poprzednia wersja),
   - `error_templates`: nowe szablony błędów.

4. **Przetłumacz** – uzupełnij pola `"pl"` w `todo.json`. Zachowaj `%d`, `%s`,
   `{N}`, `{A}`, `\n` i w błędach jeden znak `_` (oddziela tytuł od opisu).
   Możesz to dać Claude'owi: „przetłumacz todo.json w forku U1”.

5. **Zastosuj i sprawdź:**
   ```bash
   $I18N apply      # scala tłumaczenia, odświeża source/, uruchamia check
   $I18N check      # sama walidacja (klucze, placeholdery, separator _)
   ```

6. **Zbuduj** jak zwykle:
   ```bash
   ./dev.sh make build PROFILE=extended-xtronets
   ```
   Skrypt budowania wypisuje, ile tekstów nie pasuje do tłumaczenia. Zostaną
   one po angielsku.

### Gdy build się zatrzyma na etykiecie „Türkçe”

Snapmaker zmienił tabelę języków w `/usr/bin/gui`. Trzeba sprawdzić
(`strings -n 3 usr/bin/gui | grep -n -B3 -A3 tr-TR`), czy slot tureckiego
nadal istnieje, i ewentualnie wybrać inny slot w `scripts/01-gui-polish.sh`.
