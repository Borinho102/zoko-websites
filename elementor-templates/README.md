# TransHaul — modèles Elementor

## Homepage hero (`transhaul-home-hero.json`)

Section pleine largeur alignée sur la marque : *Global fleet. Built to haul.*, sous-titre, texte AIOSEO, CTA **Browse inventory** (`/shop/`) et **Talk to sales** (`/contact/`).

### Import (Elementor classique)

1. **Modèles → Modèles enregistrés → Importer**
2. Choisir `transhaul-home-hero.json`
3. Ouvrir la **page d’accueil** avec Elementor
4. Icône dossier → **Mes modèles** → insérer **TransHaul — Homepage Hero** en haut
5. Ajuster image de fond (optionnel) : arrière-plan section → photo camions
6. **Mettre à jour** la page

### MCP Elementor (Cursor)

Si les outils MCP renvoient *Angie consent* :

1. Ouvrir [Angie — consentement scripts](https://transhaulmotors.com/wp-admin/admin.php?page=angie-app)
2. Accepter **external-scripts** (ou consentement requis affiché)
3. Redemander dans Cursor : *« build homepage hero via MCP »*

L’agent peut alors utiliser `elementor-build-composition` sur l’ID de la page d’accueil.

### Liens CTA

Adapter `/shop/` et `/contact/` si vos permaliens diffèrent (WooCommerce → Boutique, page Contact).