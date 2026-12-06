# Hullámhossz v0.3.1. – saját rádió- és videólejátszó iPhone-ra

Saját használatra készült app. Nem kerül az App Store-ba, csak a te iPhone-odon fut.

## Mit tud (v0.2)
- **Rádióim főoldal:** csak a te kiválasztott csatornáid, kártyákon, rajtuk hogy épp mi szól
- **DI.FM-hálózat a kulcsoddal:** DI.FM, RadioTunes, ZenRadio, ClassicalRadio, JazzRadio, RockRadio – mind a 200+ csatorna böngészhető, ＋ gombbal kerül a Rádióim közé
- **Kedvenceim betöltése a fiókból:** amit a DI.FM-en csillaggal jelöltél
- **Lejátszó:** borító oldalra húzásával csatornaváltás, az előadó és a cím ujjal kijelölhető
- **Apple Music gomb:** ha megtalálja a számot, rögtön azt nyitja meg; ha nem, a keresőt beírt címmel
- Másolás, YouTube-keresés, kedvenc számok (szív), „Mi szól máshol?”, „Korábban szólt”
- **Három téma:** Aurora (sötét), Jégüveg (világos), Bakelit (a háttér a borítóból)
- **Videó fül:** m3u / m3u8 (IPTV) listák, mp4, kép a képben, AirPlay
- **M3 fül:** élő adás és műsorújság a hivatalos oldalon, az appon belül; friss feltöltések kereséssel (a te m3-archiv tárolódból)
- Zárolt képernyő és Vezérlőközpont: borító, cím, csatornaváltás

A DI.FM-kulcs csak a telefonod kulcskarikájában tárolódik.

---

## 1. Feltöltés GitHubra
Ha a v0.1-et már feltöltötted a `hullamhossz` tárolóba: töröld a régi fájlokat, vagy egyszerűen
húzd be az újakat (a GitHub felülírja őket). A **Hullamhossz/Views** mappából a régi
`ContentView.swift`, `Components.swift` és `NowPlayingView.swift` helyett újak jöttek –
a `ContentView.swift` és a `Components.swift` fájlt **töröld** a tárolóból, különben a fordítás hibát ad.

Új tárolónál:
1. github.com → **New repository** → név: `hullamhossz` → Create.
2. **uploading an existing file** → húzd be a kicsomagolt mappa **tartalmát**
   (a `.github` mappát is!) → **Commit changes**.
3. **Actions** fül → „IPA készítése” → kb. 5–8 perc.
4. Zöld pipa → kattints rá → lent **Artifacts** → `Hullamhossz-ipa` letöltése → kicsomagolva megvan a `Hullamhossz.ipa`.

Ha piros X lett: kattints rá, a „Fordítás” lépésnél másold ki a hibaüzenetet (az `error:` sorokat), és küldd el Claude-nak.

## 2. Telepítés Windowsról (egyszer kell előkészíteni)
1. **iTunes** és **iCloud** az Apple honlapjáról (NEM a Microsoft Store-ból).
2. **Sideloadly** telepítése: sideloadly.io
3. iPhone: **Beállítások → Adatvédelem és biztonság → Fejlesztői mód** → be → újraindul.

## 3. App feltétele
1. iPhone kábellel a géphez, feloldva, „Megbízol a számítógépben?” → Igen.
2. Sideloadly: húzd be a `Hullamhossz.ipa`-t, Apple ID e-mail → **Start** (jelszó + kétlépcsős kód).
3. iPhone: **Beállítások → Általános → VPN és eszközkezelés** → az Apple ID-d → **Megbízom**.

7 naponta: ugyanígy újra fel kell tenni (az appot NE töröld előtte, így megmaradnak a csatornáid).

## 4. Első indítás
1. **Beállítások** fül → **DI.FM-hálózat** → írd be a **Listen Key**-t (di.fm → Settings) → **Mentés**.
2. Kapcsold be a szolgáltatókat, amik érdekelnek → **Csatornák betöltése**.
3. **Kedvenceim** gomb: a fiókodban csillaggal jelölt csatornák a Rádióim közé kerülnek.
4. Vagy: **Rádióim → Mind** → keresés (pl. „piano”) → **＋**.

Egyszerre csak egy eszközön szólhat a fiókod: ha a gépen is szól a DI.FM, az egyik leáll.
