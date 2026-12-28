# Unified Music za Lyrion: instalacija

Plugin dodaje u Material Skin zajedničku pretragu lokalne biblioteke, Qobuz-a i TIDAL-a, dnevne miksove koje predlaže AI i plejliste napravljene iz teksta sa spiskom albuma ili pesama (npr. Gemini opis YouTube videa).

## Šta ti treba
- Lyrion Music Server 9.0 ili noviji (čist Perl, bez sistemskih paketa; provereno na Debianu/Ubuntu-u).
- Material Skin, instaliran iz Lyrion podešavanja (Settings → Plugins).
- Za Qobuz i TIDAL: njihovi Lyrion pluginovi, prijavljeni. Nisu obavezni, plugin radi i samo sa lokalnom bibliotekom.
- Za dnevne miksove i uvoz lista: API ključ za Anthropic (`claude-haiku-5-5`) ili OpenAI (`gpt-6-luna`). Pretraga radi i bez njega. Trošak je mali: jedna lista miksa (jedna kategorija, jedan dan) košta oko 1 cent; kategorija koja se pravi svake noći je oko 30 centi mesečno.

## Instalacija i ažuriranje
U Lyrionu, **Podešavanja → Plugins**: na dnu strane dodaj repozitorijum, uključi **Unified Music** i restartuj Lyrion. Posle toga osveži Material u browser-u.

```
https://nas963.github.io/lyrion-unified-music/repo.xml
```

Lyrion posle toga sam ažurira plugin, kao bilo koji drugi.

Druga mogućnost, na Debian/Ubuntu serveru sa paketom `lyrionmusicserver`: jedna komanda uradi isto (upiše repozitorijum, instalira plugin, restartuje Lyrion i ukloni stare ručne instalacije do 1.2.6):

```bash
curl -fsSL https://github.com/nas963/lyrion-unified-music/releases/latest/download/get.sh | sudo bash
```

Material Skin se ne menja: Material 6.5.1 i noviji sam učitava dodatke iz plugina; za stariji plugin dodaje jedan blok u njegov `custom.js`. Ako nova verzija Material Skin-a promeni ono na šta se dodaci oslanjaju, Material nastavlja da radi, samo bez dodataka, dok ne izađe novo izdanje ovog paketa.

## Podešavanje
U Lyrion-u otvori Settings → Plugins → **Unified Music**. Unesi:
- kategorije miksova i žanrove za njih,
- API ključ,
- vreme noćnog pravljenja miksova.

Zatim sačuvaj. API ključ se na serveru čuva kao običan tekst.

## Korišćenje
- **Pretraga:** običnom pretragom u Material-u dobijaš rezultate iz svih izvora odjednom.
- **Miksovi:** na početnoj strani je **Your Daily Mixes**; u miksu su po pravilu najviše dve pesme istog izvođača i jedna sa istog albuma, lokalni snimci duži od 30 minuta se preskaču, a od verzija sa istim naslovom bira se ona najbliža uobičajenom trajanju. Žanr koji je izdavačka kuća (npr. ECM) znači snimke izdate za tu kuću. Stariji dani su u meniju sa tri tačke, pod **Previous days**.
- **Uvoz liste:** na početnoj strani je **Imported lists** → **Import list from text**. Nalepi tekst sa spiskom (npr. ono što Gemini napiše za YouTube video). AI prepoznaje albume i pesme; za izvođača bez navedenog albuma bira reprezentativni album. Pre pretrage vidiš prepoznate stavke, možeš da izmeniš predloženi naziv ili izabereš postojeću plejlistu koju treba dopuniti. Sve se traži po redosledu izvora iz podešavanja. U istoj listi se vidi šta je nađeno i gde, a šta nije; dopuna plejliste se dodaje u njen postojeći zapis. Meni sa tri tačke menja naziv liste zajedno sa plejlistom, a lupa u gornjoj traci filtrira uvezene liste po nazivu, izvođačima i naslovima.

## Dnevni miksovi: šta može da se podesi
Svaka kategorija je kratak opis od kog AI napravi spisak snimaka, koji se zatim traže u tvojim izvorima. Kategorije su fleksibilne:
- **Žanrovi** iz biblioteke (štikliraš ih na listi) ili upisani, npr. `Cool jazz`.
- **Izdavačke kuće** rade kao žanr, npr. `ECM`: snimci izdati za tu kuću.
- **„Like …”** traži muziku sličnu snimku, izvođaču ili stilu: `Like Frank Zappa`, `Like Casta diva, Norma, Bellini`. Predlozi zadržavaju žanr i oblik reference (arija donosi arije, ne pop pesme).
- **Klasika** se predlaže po kompozitoru i delu, a bira se izvođenje najbliže uobičajenom trajanju.
- Svaki dan se unutar kategorije menjaju **naglasak** i **decenija**, pa se ista kategorija ne ponavlja.

**AI prompt** je šablon koji menjaš u podešavanjima (**Edit prompt**; **Default** vraća ugrađeni). Ima oznake koje se popunjavaju za svaku kategoriju: `{count}`, `{category}`, `{genres}`, `{like}`, `{artists}`, `{emphasis}`, `{balance}`, `{decade}`. Tako možeš da tražiš manje poznate snimke, samo živa izvođenja, drugačiji odnos poznatih i manje poznatih izvođača ili bilo šta drugo što model razume. Izmenjen prompt ostaje kako si ga sačuvao; podrazumevani prati nova izdanja plugina.

## Uklanjanje

```bash
curl -fsSL https://github.com/nas963/lyrion-unified-music/releases/latest/download/get.sh | sudo bash -s uninstall
```

Uklanja plugin i njegov blok iz `custom.js`. Miksovi i podešavanja ostaju na disku.

## Poznato ograničenje
Neke Qobuz hi-res pesme ne puštaju se preko Qobuz plugina na svim plejerima. Ako se to desi, u podešavanjima Qobuz plugina izaberi `FLAC 16 bits / 44.1 kHz`.

Material Skin je delo Craiga Drummonda. Qobuz i TIDAL se koriste isključivo kroz njihove postojeće Lyrion pluginove.
