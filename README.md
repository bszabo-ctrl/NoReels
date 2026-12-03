<p align="center"><img src="docs/icon.png" width="120" alt="NoReels icon"></p>

<h1 align="center">NoReels</h1>
<p align="center">Instagram, Reels nélkül · Instagram, without Reels</p>

> **Nem hivatalos alkalmazás.** Nem áll kapcsolatban az Instagrammal vagy a Metával.
> Használata a saját felelősségedre történik.
>
> **Unofficial app.** Not affiliated with Instagram or Meta. Use at your own risk.

---

## Magyar

A NoReels egy iPhone-app, amiben a hírfolyamod, az üzeneteid, a profilod és az értesítéseid
ugyanúgy megvannak, mint az Instagram appban, csak a Reels sehol nem jelenik meg.

- Bejelentkezés az Instagram saját weboldalán – a NoReels **soha nem tárolja a jelszavadat**.
- Több fiók, választható appikon, sötét mód, a telefon betűméretét követi.
- Az app nem gyűjt és nem küld el semmilyen adatot; csak az instagram.com-mal kommunikál.

### Telepítés

Az app nincs az App Store-ban. Telepíteni az alábbi ingyenes eszközök egyikével lehet,
a saját Apple ID-ddal. Szükséges: iOS 17 vagy újabb.

#### A) AltStore vagy SideStore (ajánlott)

1. Telepítsd az [AltStore](https://altstore.io)-t vagy a [SideStore](https://sidestore.io)-t a leírásuk szerint.
2. Nyisd meg, és a **Források (Sources)** fülön add hozzá ezt a forrást:
   ```
   https://raw.githubusercontent.com/bszabo-ctrl/NoReels/main/altstore-source.json
   ```
3. Keresd meg a NoReels-t, és koppints a **Free / Install** gombra.
4. Első indítás előtt: **Beállítások › Általános › VPN és eszközkezelés** → a saját Apple ID-d → **Megbízom**.

Így a frissítések is az AltStore/SideStore-ban jelennek meg.

#### B) Sideloadly (számítógépről)

1. Töltsd le a `NoReels.ipa` fájlt a [Releases](https://github.com/bszabo-ctrl/NoReels/releases/latest) oldalról.
2. Telepítsd a [Sideloadly](https://sideloadly.io)-t Macre vagy Windowsra, csatlakoztasd az iPhone-t kábellel.
3. Húzd be az `.ipa` fájlt, add meg az Apple ID-dat, és kattints a **Start** gombra.
4. A telefonon: **Beállítások › Általános › VPN és eszközkezelés** → **Megbízom**.

#### Fontos: 7 napos megújítás

Ingyenes Apple ID-val telepített app **7 nap után nem indul el**, amíg meg nem újítod.
Az AltStore és a SideStore ezt a háttérben magától elintézi (a leírásuk szerint beállítva);
Sideloadly esetén elég újra telepíteni. Fizetős fejlesztői fiókkal 1 évig érvényes.

### Saját fordítás

Xcode-dal: nyisd meg a `NoReels.xcodeproj`-ot, a **Signing & Capabilities** alatt válaszd ki a
saját csapatodat (és ha kell, módosítsd a Bundle Identifiert), majd futtasd a telefonodon.

---

## English

NoReels is an iPhone app with your Instagram feed, messages, profile and notifications – with Reels
removed everywhere.

- You sign in on Instagram's own website – NoReels **never stores your password**.
- Multiple accounts, alternate app icons, dark mode, follows your text size setting.
- The app collects and sends no data; it only talks to instagram.com.

### Install

NoReels is not on the App Store. Install it with your own Apple ID using one of these free tools
(requires iOS 17 or later):

**AltStore / SideStore (recommended):** install [AltStore](https://altstore.io) or
[SideStore](https://sidestore.io), then add this source under **Sources**:

```
https://raw.githubusercontent.com/bszabo-ctrl/NoReels/main/altstore-source.json
```

**Sideloadly:** download `NoReels.ipa` from
[Releases](https://github.com/bszabo-ctrl/NoReels/releases/latest) and install it with
[Sideloadly](https://sideloadly.io).

Before the first launch, trust your Apple ID under **Settings › General › VPN & Device Management**.
Apps installed with a free Apple ID stop launching after **7 days** until refreshed – AltStore and
SideStore can do this automatically.

### Build from source

Open `NoReels.xcodeproj` in Xcode, pick your own team under **Signing & Capabilities** (change the
bundle identifier if needed) and run it on your iPhone.
