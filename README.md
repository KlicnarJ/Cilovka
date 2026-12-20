# Cílovka 🎯

Multiplatformní aplikace pro hráče **metané (Eisstockschießen)** určená k pohodlnému zaznamenávání her, sledování výkonů po disciplínách a následné analýze výsledků.

🌐 **Živá webová verze (PWA):** [klicnar.cz/cilovka](https://www.klicnar.cz/cilovka)  
📱 **Android aplikace (APK):** [Stáhnout z GitHub Releases](https://github.com/KlicnarJ/Cilovka/releases)

---

## ✨ Hlavní funkce

- **Záznam her a disciplín** – rychlé zadávání skóre v průběhu hry nebo tréninku pro oba povrchy (led i asfalt).
- **Detailní statistiky** – přehled celkových průměrů, maxim a vývoje výsledků po jednotlivých disciplínách.
- **Porovnávání her** – vizuální porovnání výkonů pomocí přehledných grafů (sloupcové a koláčové grafy).
- **Export a sdílení** – možnost vygenerovat a sdílet výsledky (včetně exportu do PDF a obrázku/PNG).
- **Offline podpora** – veškerá data se ukládají lokálně přímo v zařízení, takže aplikace funguje bez problémů i bez připojení k internetu.
- **Tmavý i světlý režim** – přizpůsobitelný vzhled podle preference uživatele.


## 🛠️ Použité technologie

- **[Flutter](https://flutter.dev/) & Dart** – základ pro Android i webovou (PWA) verzi z jedné kódové základny.
- **`fl_chart`** – vykreslování grafů a vizualizace statistik.
- **`pdf` & `screenshot`** – generování reportů a sdílení výsledků.
- **`shared_preferences`** – lokální ukládání historie her a nastavení.
- **`share_plus` & `url_launcher`** – sdílení exportovaných souborů a otevírání odkazů.
