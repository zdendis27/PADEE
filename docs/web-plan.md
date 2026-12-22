# PADEE web – plán

Cíl: jednoduchý web **padee.app**, který slouží hlavně jako proklik ze sociálních sítí (odkaz v bio na Instagramu, TikToku…) do App Store. Žádná navigace, žádné přihlašování, nic interaktivního kromě odkazů. Celý v náladě aplikace: kreslená džungle, palmy a listí, hlavní zelená `#0E3B2C`, logo Martini. Styl (22. 12.): víc „niche“, **anglicky, všechno malými písmeny, bez psacího písma** (Inter Tight, Inter, IBM Plex Mono). Úvod = jen `padee`, tlačítko App Store a dole odkazy, žádné popisky.

Návrh vzhledu: design blok [PADEE web](https://claude.ai/artifact/HVzd2izLg5Fx36ofRgUDBt) (Claude Design): úvod na telefonu a počítači, FAQ, Podmínky, Credits a náhled odkazu pro sítě (og:image).

## 1. Co na webu bude

| Stránka | Adresa | Obsah |
|---|---|---|
| Úvod | `/` | Celá obrazovka džungle, nápis `padee`, tlačítko **Download on the App Store**, dole odkazy faq · terms · privacy · credits. Žádný další text. |
| FAQ | `/faq` | 6–8 otázek: Co PADEE umí? Potřebuju Apple Watch? Kolik to stojí? Jak se počítá Golden Point? Kde jsou moje data? Jak smažu účet? |
| Podmínky | `/terms` | Podmínky používání (kdo aplikaci provozuje, co aplikace dělá, odpovědnost, změny podmínek). |
| Soukromí | `/privacy` | Zásady ochrany osobních údajů (GDPR): jaká data sbíráme (účet, zápasy, údaje ze zdraví/HealthKit), kde jsou uložena (Supabase, EU), jak dlouho, jak smazat účet, kontakt. |
| Credits | `/credits` | Autor, škola/projekt, použité nástroje a knihovny, písma (Caveat – OFL), ilustrace. |
| Podpora | `/faq#support` | Kontaktní e-mail. App Store vyžaduje Support URL. |

Mezi stránkami se chodí jen odkazy v patičce a odkazem „← zpět“ na podstránkách. Žádné menu.

## 2. Co Apple vyžaduje

- **Privacy Policy URL** je v App Store Connect povinná → `/privacy` musí být hotová před odesláním do review.
- **Support URL** je povinná → `/faq#support` s e-mailem.
- Marketing URL je volitelná → `https://padee.app`.
- Tlačítko „Download on the App Store“ / „Stáhnout v App Store“ jen v oficiální podobě z Apple Marketing Tools (nesmí se překreslovat ani měnit barvy).
- Odkaz na aplikaci má tvar `https://apps.apple.com/app/id<ID>`. ID vznikne založením záznamu aplikace v App Store Connect, jde to udělat už teď, dlouho před vydáním.
- Dokud aplikace není venku: tlačítko nahradit štítkem **„soon on the app store“** (případně odkaz na TestFlight betu).
- Volitelně Smart App Banner: `<meta name="apple-itunes-app" content="app-id=<ID>">` (v Safari na iPhonu ukáže lištu s aplikací).

## 3. Aby web fungoval na sociálních sítích

- Navrženo **mobile-first**: 90 % návštěv přijde z telefonu přes in-app prohlížeč Instagramu/TikToku.
- Open Graph a Twitter Card značky (`og:title`, `og:description`, `og:image` 1200×630, `twitter:card=summary_large_image`) → hezký náhled při sdílení odkazu.
- Ikony: `favicon.svg`, `apple-touch-icon.png` (180×180) z `identita/logo`.
- Rychlé načtení: jedna stránka do ~300 kB, obrázky ve WebP/AVIF, listí jako inline SVG, žádný JavaScript.
- Volitelně UTM parametry v odkazech z bio (`?utm_source=instagram`) a App Store `ct=` kampaně pro měření, odkud lidé přišli.

## 4. Technika

- Čisté **HTML + CSS** ve složce `web/` v tomto repozitáři. Žádný framework, žádný build krok.
- Hosting **GitHub Pages** přes GitHub Actions (workflow nasadí jen složku `web/`). Repo je soukromé → Pages potřebují GitHub Pro, který je ve Student Packu (už ověřeno).
- Doména **padee.app** (Name.com). Doména `.app` vyžaduje HTTPS – GitHub Pages ho zařídí sám (Let's Encrypt), stačí zaškrtnout „Enforce HTTPS“.
- DNS na Name.com:
  - `A` záznamy pro `@`: `185.199.108.153`, `185.199.109.153`, `185.199.110.153`, `185.199.111.153`
  - `AAAA` pro `@`: `2606:50c0:8000::153`, `2606:50c0:8001::153`, `2606:50c0:8002::153`, `2606:50c0:8003::153`
  - `CNAME` `www` → `zdendis27.github.io`
  - doménu ověřit v GitHubu (Settings → Pages → Verified domains, TXT záznam), ať ji nikdo nepřevezme.
- E-mail `hi@padee.app` jako přeposílání na osobní schránku (Name.com forwarding, Cloudflare Email Routing nebo ImprovMX). Ten samý e-mail se pak hodí jako odesílatel Supabase e-mailů.
- Analytika: žádná, nebo bez cookies (Simple Analytics ze Student Packu) → nepotřebujeme cookie lištu.
- Jazyk: angličtina (rozhodnuto 22. 12.). Oficiální odznak App Store si nechává vlastní velká písmena, ten se upravovat nesmí.

## 5. Postup (úkoly)

1. [ ] Schválit vzhled v design bloku (úvod mobil + desktop, podstránka).
2. [ ] Založit aplikaci v App Store Connect → získat App ID (pro odkaz a Smart Banner).
3. [ ] Připravit assety: výřez džungle pro hero (WebP, 2 velikosti), listí SVG, logo SVG, OG obrázek 1200×630, favicon, apple-touch-icon.
4. [ ] Napsat texty: úvodní věta + 3 body, FAQ, podmínky, soukromí, credits (Claude připraví návrh, Zdeněk upraví).
5. [ ] Postavit `web/` (index + 4 podstránky, společné CSS).
6. [ ] GitHub Actions workflow pro nasazení na Pages.
7. [ ] DNS na Name.com + vlastní doména + Enforce HTTPS (Zdeněk, 10 minut).
8. [ ] E-mailové přeposílání `hi@padee.app`.
9. [ ] Kontrola: náhled odkazu v Instagramu/iMessage, Lighthouse (výkon, přístupnost), test na iPhonu.
10. [ ] Vyplnit Privacy Policy URL, Support URL a Marketing URL v App Store Connect.
11. [ ] Po vydání: přepnout „Brzy v App Store“ na oficiální tlačítko s odkazem.

Odhad: kroky 3–6 asi 4–6 h práce, zbytek drobnosti. Hodí se do rezervy T8–T9 nebo vedle T15 (TestFlight), každopádně před odesláním do App Store review.

## 6. Otevřené otázky

- Kdo je „provozovatel“ v podmínkách a zásadách: jméno + kontakt stačí (fyzická osoba, nekomerční školní projekt). Pokud bude placené PADEE Pro, je potřeba IČO.
- Bude ve FAQ i cena / PADEE Pro, nebo až po rozhodnutí o paywallu (T16)?
- TestFlight veřejný odkaz na webu před vydáním ano/ne?
