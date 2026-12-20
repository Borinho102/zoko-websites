# Sites WordPress — CargoHub & TransHaul

Deux installations **WordPress** (`wordpress:latest`) isolées dans Docker :

| Site | Domaine | Port local (127.0.0.1) |
|------|---------|-------------------------|
| CargoHub Motors | [cargohubmotors.com](https://cargohubmotors.com) | `8090` |
| TransHaul Motors | [transhaulmotors.com](https://transhaulmotors.com) | `8091` |
| phpMyAdmin (les deux MariaDB) | [admin.transhaulmotors.com](https://admin.transhaulmotors.com) | `8092` |

Chaque site a son propre réseau Docker, MariaDB et volumes (`db` + `html`).

## Prérequis

- Docker Engine + plugin **Docker Compose v2**
- Mac : [Docker Desktop](https://www.docker.com/products/docker-desktop/)
- VPS : nginx + ports **80/443** ouverts (8090/8091 restent en localhost)

## Démarrage rapide (Mac ou VPS)

```bash
cd /chemin/vers/webistes
chmod +x setup.sh scripts/*.sh
./setup.sh
```

Le script crée `.env` (secrets DB générés), télécharge les images et démarre les conteneurs.

- CargoHub : http://127.0.0.1:8090  
- TransHaul : http://127.0.0.1:8091  
- phpMyAdmin : http://127.0.0.1:8092  

Compléter l’assistant WordPress dans le navigateur (une fois par site).

### phpMyAdmin

Conteneur `webistes-phpmyadmin` sur `127.0.0.1:8092` ; **public** via nginx : **https://admin.transhaulmotors.com**

**DNS** : enregistrement `A` (ou `CNAME`) `admin.transhaulmotors.com` → IP du VPS. Si Cloudflare : **DNS only (gris)** le temps du certificat Let’s Encrypt.

**VPS** (dans `.env`) :

```env
PHPMYADMIN_PUBLIC_URL=https://admin.transhaulmotors.com/
PHPMYADMIN_BASIC_AUTH_USER=admin
PHPMYADMIN_BASIC_AUTH_PASSWORD=<mot_de_passe_fort>
```

Puis :

```bash
./setup.sh          # recréer le conteneur pma avec PMA_ABSOLUTE_URI
sudo STUNNEL_TLS_EMAIL=you@transhaulmotors.com ./setup.sh nginx
# ou certificat seul :
sudo STUNNEL_TLS_EMAIL=you@transhaulmotors.com ./setup.sh cert admin
```

1. Navigateur : https://admin.transhaulmotors.com (Basic Auth nginx si configuré)  
2. **Server** : `CargoHub Motors` ou `TransHaul Motors`  
3. **User** : `root` + `*_DB_ROOT_PASSWORD` ou `wp_*` + `*_DB_PASSWORD` (`.env`)

**Local / sans DNS** : http://127.0.0.1:8092 ou tunnel SSH `ssh -L 8092:127.0.0.1:8092 root@wise-eat`.

Sans `PHPMYADMIN_BASIC_AUTH_PASSWORD`, phpMyAdmin reste accessible publiquement après TLS — à éviter en production.

#### Cloudflare / nginx **502 Bad gateway** sur `admin.transhaulmotors.com`

Souvent : **nginx + TLS + Basic Auth OK**, mais **aucun service** sur `127.0.0.1:8092` (conteneur `webistes-phpmyadmin` arrêté ou jamais démarré après ajout du service).

Sur le VPS :

```bash
cd /opt/zoko/zoko-websites   # ou votre chemin webistes
curl -sS -o /dev/null -w "%{http_code}\n" http://127.0.0.1:8092/   # attendu : 200 (pas 000)
docker compose --env-file .env ps phpmyadmin
docker compose --env-file .env up -d phpmyadmin
docker compose --env-file .env logs --tail=80 phpmyadmin
```

- **000 / connection refused** → `docker compose up -d` (les deux MariaDB doivent être healthy avant pma).
- **401** dans le navigateur sans identifiants nginx → normal ; après login, si **502** → revenir à la ligne `curl` ci-dessus.
- Vérifier `.env` : `PHPMYADMIN_PUBLIC_URL=https://admin.transhaulmotors.com/` puis `docker compose up -d phpmyadmin` pour `PMA_ABSOLUTE_URI`.

### Fichier `.env` (important)

- Chaque variable doit être **`CLE=valeur`** sur **une** ligne.
- **Ne pas** écrire seulement `/var/lib/zoko/wordpress` sans le préfixe — sinon erreur `Is a directory` à l’ancienne, ou ligne ignorée avec un avertissement.
- Les mots de passe vides (`CARGOHUB_DB_PASSWORD=`) sont **regénérés** au prochain `./setup.sh`.

Exemple VPS :

```env
WORDPRESS_DATA_ROOT=/var/lib/zoko/wordpress
CARGOHUB_DB_PASSWORD=…
CARGOHUB_DB_ROOT_PASSWORD=…
TRANS_HAUL_DB_PASSWORD=…
TRANS_HAUL_DB_ROOT_PASSWORD=…
```

### Données sur le VPS

```bash
sudo mkdir -p /var/lib/zoko/wordpress
sudo chown -R "$(id -un)":"$(id -gn)" /var/lib/zoko/wordpress
```

Puis corriger `.env` → `WORDPRESS_DATA_ROOT=/var/lib/zoko/wordpress` et relancer `./setup.sh`.

**Migration** si les données sont encore sous `./data` (premier démarrage) :

```bash
./setup.sh down
sudo rsync -a ./data/ /var/lib/zoko/wordpress/
# WORDPRESS_DATA_ROOT=/var/lib/zoko/wordpress dans .env
./setup.sh
```

## DNS (production)

Pour **chaque** domaine, chez le registrar :

| Type | Nom | Valeur |
|------|-----|--------|
| A | `@` | IP publique du VPS |
| A ou CNAME | `www` | même IP (ou CNAME vers `@`) |

Attendre la propagation DNS avant Certbot.

### Cloudflare (erreur Certbot 404 / IP `2606:4700:…`)

Si les domaines passent par le **proxy Cloudflare** (nuage **orange**), Let’s Encrypt voit Cloudflare, pas votre VPS. Le défi HTTP `.well-known/acme-challenge` renvoie souvent **404**.

**Procédure recommandée**

1. Cloudflare → DNS → enregistrements `A` de `@` et `www` : passer en **DNS only** (nuage **gris**).
2. Vérifier que l’IP pointe bien vers le VPS `wise-eat` (pas une autre origine).
3. Attendre 2–5 minutes.
4. Tester depuis le VPS :
   ```bash
   echo ok | sudo tee /var/www/certbot/.well-known/acme-challenge/ping-test
   curl -sS "http://cargohubmotors.com/.well-known/acme-challenge/ping-test"
   # doit afficher : ok
   ```
5. Tester **chaque** hôte (souvent `www` oublié sur le 2ᵉ domaine) :
   ```bash
   curl -sS http://transhaulmotors.com/.well-known/acme-challenge/ping-test
   curl -sS http://www.transhaulmotors.com/.well-known/acme-challenge/ping-test
   ```
6. Relancer tout : `sudo STUNNEL_TLS_EMAIL=admin@example.com ./setup.sh nginx`  
   Ou **un seul site** : `sudo STUNNEL_TLS_EMAIL=admin@example.com ./setup.sh cert transhaul`
7. Après certificats obtenus, vous pouvez réactiver le proxy orange ; dans Cloudflare : SSL/TLS → **Full (strict)**.

**Alternative** : certificat **Origin** Cloudflare + nginx (pas de Certbot webroot).

nginx HTTP seul (sans Certbot) : `sudo ./setup.sh nginx --http-only`

## nginx + HTTPS (VPS)

WordPress n’écoute que sur `127.0.0.1`. nginx termine TLS et proxy vers Docker.

```bash
cd /chemin/vers/webistes
# Conteneurs déjà up : ./setup.sh
sudo STUNNEL_TLS_EMAIL=you@example.com ./setup.sh nginx
```

Cela installe les vhosts dans `/etc/nginx/sites-available/`, demande un certificat Let’s Encrypt (`apex` + `www`) si besoin, et recharge nginx.

Renouvellement : le hook `certbot renew` du serveur recharge en général nginx ; sinon relancer `./setup.sh nginx`.

## Test des domaines en local (optionnel)

```text
127.0.0.1  cargohubmotors.com www.cargohubmotors.com
127.0.0.1  transhaulmotors.com www.transhaulmotors.com
```

Sans nginx local, utiliser toujours les ports `8090` / `8091`.

## Elementor — homepage hero

Modèle section : `elementor-templates/transhaul-home-hero.json` (voir `elementor-templates/README.md`).

MCP Elementor : activer le consentement **Angie** (`wp-admin/admin.php?page=angie-app`) si les outils renvoient une erreur de consentement.

## Google Tag Manager (TransHaul)

Conteneur **GTM-WTHKK84K** injecté via mu-plugin `mu-plugins/zoko-google-tag-manager.php` (snippet officiel head + body, pas de double `gtag.js`).

Dans `.env` :

```env
TRANS_HAUL_GTM_ID=GTM-WTHKK84K
```

Puis :

```bash
docker compose --env-file .env up -d transhaul-wp
# ou : ./scripts/install-transhaul-gtm.sh
```

Vérification : code source de https://transhaulmotors.com → `googletagmanager.com/gtm.js?id=GTM-WTHKK84K`.  
Si MonsterInsights charge déjà GA4, configurer **un seul** flux (GTM **ou** MI) pour éviter le double comptage.

## MonsterInsights — Site Notes

Pour annoter le trafic GA4 (changements infra, plugins, campagnes) :

1. **Insights → Site Notes** → **Add Site Note** (interface), ou
2. Script (notes infra TransHaul préremplies) :

```bash
chmod +x scripts/add-monsterinsights-site-notes.sh
./scripts/add-monsterinsights-site-notes.sh transhaul
```

Prérequis : plugin **MonsterInsights** actif (Lite ou Plus) ; **GA connecté** pour voir les annotations dans les rapports. Le script crée des posts `monsterinsights_note` même sans `monsterinsights_add_site_note()` (licence Agency). Éditer `scripts/monsterinsights-add-site-notes.php` pour d’autres événements.

## WooCommerce — Google Listings & Ads (`/google/setup-mc`)

Messages *There was an error loading Jetpack account info* / *target audience* : la connexion **WordPress.com** (services Jetpack, **sans** forcément le plugin Jetpack) ou les appels **REST** vers Google échouent.

### Checklist rapide

1. **Boutique** — WooCommerce → Réglages → Général : adresse complète, pays, téléphone si demandé.
2. **Connexions cassées** — en admin (connecté) ouvrir  
   `wp-admin/admin.php?page=connection-test-admin-page`  
   Déconnecter dans l’ordre : **Merchant Center** → **Compte Google** → **Jetpack** (si présent).
3. **Reconnecter WordPress.com** — installer temporairement le plugin **Jetpack** → **Connecter** au même compte WordPress.com / Google que pour Merchant Center → reprendre **Marketing → Google** (assistant étape 1). Une fois GLA OK, Jetpack peut rester désactivé si vous n’en avez pas besoin ailleurs.
4. **Réseau depuis le VPS** :

```bash
./scripts/diagnose-gla-connectivity.sh transhaulmotors.com
```

`wp-json` et `xmlrpc.php` ne doivent pas renvoyer **404** ou **000**.

5. **Cloudflare** — ne pas bloquer `/wp-json/*` ; mode SSL **Full (strict)** ; désactiver temporairement Bot Fight / règles WAF sur `wp-admin` et `wp-json` pour tester.
6. **Autoptimize / cache** — exclure `wp-json`, `wp-admin`, `woocommerce` du JS agrégé en admin (sinon écran wc-admin blanc ou snackbars d’erreur).
7. **Heure serveur** — `timedatectl` : horloge correcte (JWT WordPress.com sinon invalides).

Si l’assistant reste bloqué après reconnexion : notez la réponse de  
`https://transhaulmotors.com/wp-json/wc/gla/jetpack/connected` (onglet Réseau, filtre `gla`, en étant connecté admin).

### Bouton **Continue** grisé à l’étape 1 (comptes déjà « connectés »)

WooCommerce exige **tout** ceci avant d’activer **Continue** ([doc officielle](https://woocommerce.com/document/google-for-woocommerce/common-errors/#continue-button)) :

| Exigence | Où vérifier |
|----------|-------------|
| **Merchant Center** connecté (ID visible) | Carte Google de l’étape 1 |
| **Google Ads** connecté **et** lié à MC (invitation « claim » acceptée dans Google Ads si demandée) | Même carte ; recharger la page après liaison |
| **WordPress.com** connecté (services Jetpack) | Marketing → Google → Réglages → Comptes, ou plugin Jetpack connecté |
| **Adresse boutique complète** | WooCommerce → Réglages → Général → **Mettre à jour l’adresse de la boutique** (pas seulement Enregistrer) |
| Permissions Google **toutes** cochées à la connexion OAuth | [Compte Google](https://myaccount.google.com/permissions) → WooCommerce → accès complet |

**Correctifs fréquents**

1. **Plugin ≥ 3.12.0** — bug connu : Continue restait désactivé après connexion simultanée des comptes. Sur le VPS :  
   `./scripts/update-google-for-woocommerce.sh transhaul`
2. **Reset propre** —  
   `wp-admin/admin.php?page=connection-test-admin-page` → MC Disconnect → Disconnect Google ;  
   Marketing → Google → Réglages → **Disconnect from all accounts** ;  
   optionnel : révoquer WooCommerce dans les apps Google ; reconnecter **un compte à la fois**, attendre le vert, puis le suivant.
3. **Logs** — WooCommerce → État → Journaux → source `google-for-woocommerce` (erreur adresse MC, JWT, Ads link).
4. **MC côté Google** — onboarding Merchant Center (politique de retour, expédition) peut bloquer la synchro contact ; terminer les tâches dans [Merchant Center](https://merchants.google.com/).
5. **Langue du site** — Settings → General : langue supportée par MC (FR/EN OK pour la plupart des marchés).

**Diagnostic / réparation VPS** (bug `set_id` GLA, plugin ≥ 3.12.0) :

```bash
./scripts/gla-onboarding-repair.sh transhaul diagnose
./scripts/update-google-for-woocommerce.sh transhaul
./scripts/gla-onboarding-repair.sh transhaul repair
```

Recharger la page setup en **navigation privée**. La section **BLOQUEURS** du diagnostic indique la vraie cause (souvent **pas** `set_id`) :

| Diagnostic | Action |
|------------|--------|
| `account_access` **-1** « reconnect Google » | Révoquer WooCommerce dans [apps Google](https://myaccount.google.com/permissions) → GLA **Disconnect** → reconnecter avec **toutes** les cases cochées |
| Adresse `(vide)` | Remplir rue + ville + CP (CM) → **Mettre à jour l’adresse de la boutique** dans l’assistant |
| `billing` / `link_merchant` / `conversion_action` à 0 | Ouvrir `gla_ads_billing_url` (affichée en fin de diagnose), accepter invitation Ads, recharger setup |

Exemple adresse via WP-CLI (adapter les valeurs réelles) :

```bash
docker exec transhaul-motors-wp php /tmp/wp-cli.phar --path=/var/www/html --allow-root option update woocommerce_store_address "Votre rue"
docker exec transhaul-motors-wp php /tmp/wp-cli.phar --path=/var/www/html --allow-root option update woocommerce_store_city "Douala"
docker exec transhaul-motors-wp php /tmp/wp-cli.phar --path=/var/www/html --allow-root option update woocommerce_store_postcode "00000"
```

## WooCommerce — notice « MCP Adapter 0.7.2 »

WooCommerce exige le plugin **MCP Adapter** en **≥ 0.7.2** pour les abilities MCP. Si l’admin affiche *version 0.7.1 is active* :

**Option A — interface** : Extensions → **MCP Adapter** → Mettre à jour (ou installer depuis [wordpress.org/plugins/mcp-adapter](https://wordpress.org/plugins/mcp-adapter/)).

**Option B — script (Docker, même `.env` que `./setup.sh`)** :

```bash
chmod +x scripts/wp-cli-site.sh scripts/update-mcp-adapter.sh
./scripts/update-mcp-adapter.sh transhaul
# Si WP-CLI est « Killed » (manque de RAM) :
./scripts/install-mcp-adapter-zip.sh transhaul
# ou : ./scripts/update-mcp-adapter.sh --zip transhaul
# CargoHub si besoin : remplacer transhaul par cargohub
```

Sur le VPS : exécuter depuis le dossier `webistes` (WP-CLI tourne **dans** `transhaul-motors-wp`, pas sur le chemin hôte seul).

Si erreur *not a WordPress installation* :

1. Corriger `.env` (pas d’espace après `=`) : `WORDPRESS_DATA_ROOT=/var/lib/zoko/wordpress`
2. Le log doit afficher `transhaul-motors-wp` — sinon `git pull` n’a pas les scripts ; copier depuis le Mac ou commande directe :

```bash
docker exec -i transhaul-motors-wp bash -s -- plugin install mcp-adapter --activate <<'EOS'
set -e
[ -f /tmp/wp-cli.phar ] || curl -fsSL -o /tmp/wp-cli.phar https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar
php /tmp/wp-cli.phar --path=/var/www/html --allow-root "$@"
EOS
```

## Commandes utiles

```bash
# Arrêter
./setup.sh down

# État
docker compose --env-file .env ps

# Logs
docker compose --env-file .env logs -f cargohub-wp transhaul-wp

# Mise à jour images
docker compose --env-file .env pull
docker compose --env-file .env up -d

# Limites mémoire TransHaul WP (défaut 2 Go) — après changement dans .env :
# TRANS_HAUL_WP_MEM_LIMIT=2048m  TRANS_HAUL_WP_MEMSWAP_LIMIT=3072m
docker compose --env-file .env up -d transhaul-wp
```

### Épingler une version WordPress (prod recommandé)

Après une version stable, dans `.env` :

```env
WORDPRESS_IMAGE_TAG=6.7.2-apache
```

Puis `docker compose pull && docker compose up -d`.

## Sauvegarde base de données

```bash
# CargoHub
docker exec cargohub-motors-db mysqldump -u"${CARGOHUB_DB_USER}" -p"${CARGOHUB_DB_PASSWORD}" \
  "${CARGOHUB_DB_NAME}" > backup-cargohub-$(date +%F).sql

# TransHaul
docker exec transhaul-motors-db mysqldump -u"${TRANS_HAUL_DB_USER}" -p"${TRANS_HAUL_DB_PASSWORD}" \
  "${TRANS_HAUL_DB_NAME}" > backup-transhaul-$(date +%F).sql
```

(Lire les mots de passe dans `.env`.)

Volumes fichiers : sauvegarder `${WORDPRESS_DATA_ROOT}/cargohub/html` et `.../transhaul/html`.

## Dépannage

| Symptôme | Piste |
|----------|--------|
| `CARGOHUB_DB_PASSWORD requis` | Lancer `./setup.sh` pour générer `.env` ou remplir les champs vides |
| 502 derrière nginx | `curl -I http://127.0.0.1:8090` — conteneur up ? `docker compose logs cargohub-wp` |
| Boucle redirect HTTPS | Vérifier `X-Forwarded-Proto` (templates nginx) ; dans WP, URL site = `https://domaine` |
| `.env: Is a directory` | Remplacer par `WORDPRESS_DATA_ROOT=/var/lib/zoko/wordpress` (format `CLE=valeur`) |
| Certbot 404 + IP Cloudflare | Proxy orange → DNS only (gris) puis relancer `./setup.sh nginx` |
| Certbot échoue (autre) | DNS pas propagé ; port 80 ouvert ; `CERTBOT_WEBROOT=/var/www/certbot` servi par nginx |
| IndexNow clé 404 | Déposer `{KEY}.txt` à la racine WP (voir ci‑dessous) |

## IndexNow (Bing / Yandex)

**All in One SEO Free** n’intègre pas IndexNow (réservé Pro). Deux options :

1. **Plugin gratuit** [IndexNow Plugin](https://wordpress.org/plugins/indexnow/) (soumissions auto à la publication).
2. **Fichier de clé** à la racine du site (obligatoire pour la clé fournie par Bing) :

```bash
cd /opt/zoko/zoko-websites
INDEXNOW_KEY=<votre_cle_32_hex> INDEXNOW_SITE=transhaul ./scripts/install-indexnow-key.sh
curl -sS "https://transhaulmotors.com/${INDEXNOW_KEY}.txt"   # doit afficher la clé
```

Ne pas committer la clé dans git : la passer en variable d’environnement ou via `.env` local (non versionné).

## Structure du dépôt

```text
webistes/
  docker-compose.yml
  .env.example          # modèle — .env ignoré par git
  setup.sh
  php-uploads.ini
  nginx/*.conf.template
  scripts/install-nginx-gateway.sh
  scripts/enable-site-ssl.sh
  scripts/install-indexnow-key.sh
  data/                 # local (gitignored)
```

Déploiement VPS type : copier/rsync ce dossier vers `/opt/wise-eat/webistes` (ou autre) et exécuter les mêmes commandes.