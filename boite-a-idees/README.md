# Boîte à idées Claude

Dicte une idée à ton Google Home ou à ton téléphone. Elle attend dans ton compte Google, et
Claude Code la traite :

- **Claude Code est ouvert** : un prompt qui contient « Claude » (ou envoyé depuis la page) est lancé
  dans la minute, en mode prudent (il demande avant de modifier quoi que ce soit).
- **Claude Code est fermé** : rien ne se perd. Au prochain démarrage, une notification t'affiche
  `📥 Boîte à idées : 2 prompts en attente…`, et `/boite` te laisse choisir lesquels lancer. Rien ne
  consomme de crédits sans ton accord.

```
 Google Home / Gemini ──« ajoute une tâche : Claude, … »──► Google Tasks ─┐
                                                                         ├─► Apps Script + Google Sheet ◄── Claude Code
 Téléphone ── page « Boîte à idées » (longs prompts) ────────────────────┘     (ton compte Google)          (hook + /boite)
```

Tout reste dans ton compte Google : pas de serveur, pas d'abonnement, rien ne tourne quand ton
ordinateur est éteint.

## Comment parler à la boîte

| Où | Quoi dire / faire | Pour |
|---|---|---|
| 🔊 Google Home | « Ok Google, **ajoute une tâche** : Claude, ajoute l'export PDF à mon appli » | idées courtes (~10 s, il coupe vite) |
| 📱 Gemini sur le téléphone | pareil | idées courtes hors de chez toi |
| 📱 Appli « Idées » | taper ou dicter avec le micro du clavier, puis Envoyer | longs prompts, avec confirmation, même sans réseau |

- Dis bien **« ajoute une tâche »**, pas « rappelle-moi » : un rappel a une heure et déclenche une
  notification Google.
- **Avec « Claude »** dans les premiers mots, le prompt peut être lancé automatiquement.
  **Sans**, Claude le reconnaît s'il correspond à un de tes projets (liste dans `projets.md`), mais il
  te le **propose** toujours, sans jamais le lancer seul. Les tâches perso (« acheter du pain ») restent
  dans Google Tasks, Claude n'y touche pas.
- Dès qu'un prompt est traité ou refusé, sa tâche disparaît de Google Tasks. L'historique complet est
  dans le classeur **« Boîte à idées Claude »** sur ton Google Drive.

---

## Installation (environ 15 minutes)

### 0. Le test Google (2 minutes)

Dis « Ok Google, ajoute une tâche : Claude, test » au Google Home, puis ouvre Google Tasks (l'appli
Tasks, ou Agenda → Tâches). La tâche doit y être. Note si Google lui a mis une date ; si oui,
dis-le-moi, on ajustera la formule.

### 1. Le script Google (Apps Script)

1. Va sur [script.google.com](https://script.google.com) → **Nouveau projet**. Renomme-le
   « Boîte à idées Claude ».
2. ⚙️ **Paramètres du projet** → coche **« Afficher le fichier manifeste "appsscript.json" »**.
3. Retour à l'**Éditeur** (`< >`) :
   - `appsscript.json` : remplace tout par le contenu de [`apps-script/appsscript.json`](apps-script/appsscript.json) ;
   - `Code.gs` : remplace tout par [`apps-script/Code.gs`](apps-script/Code.gs) ;
   - **+** → **HTML**, nomme-le exactement `Page`, et colle [`apps-script/Page.html`](apps-script/Page.html).
   - 💾 Enregistre.
4. En haut, choisis la fonction **`installer`** → **Exécuter**. Google demande ton autorisation :
   « Google n'a pas validé cette application » est normal, c'est ton propre script →
   **Paramètres avancés** → **Accéder à Boîte à idées Claude** → **Autoriser**.
5. Le **journal d'exécution** affiche ta **clé secrète** et le lien du classeur. Garde la clé.

### 2. Le publier comme application web

1. **Déployer** → **Nouveau déploiement** → ⚙️ type **Application Web**.
2. **Exécuter en tant que** : *Moi*. **Qui a accès** : *Tout le monde*.
   (La clé secrète protège tout : sans elle, la page et l'API répondent « Accès refusé ».)
3. **Déployer** → copie l'**URL de l'application Web** (elle finit par `/exec`).

> **Mise à jour** (par exemple après le 15/12 : la version pour l'appli Cloudflare) : recolle
> `Code.gs`, enregistre, puis **Déployer → Gérer les déploiements → ✏️ → Version : Nouvelle version →
> Déployer**. L'URL ne change pas. (Pas besoin de relancer `installer`.)

### 3. L'appli sur ton téléphone (Cloudflare Pages)

Une vraie petite appli : icône à elle, plein écran, et les idées écrites sans réseau partent toutes
seules quand la connexion revient.

1. Sur [dash.cloudflare.com](https://dash.cloudflare.com) : **Workers & Pages** → **Créer** →
   **Pages** → **Importer des ressources** (« Upload assets »).
2. Nom du projet : `boite-a-idees` → glisse le **contenu du dossier [`pwa/`](pwa)** → **Déployer**.
   Ton appli est à l'adresse `https://boite-a-idees.pages.dev` (ou proche).
   *(En ligne de commande : `npx wrangler pages deploy boite-a-idees/pwa --project-name boite-a-idees`.)*
3. Ouvre cette adresse dans Chrome sur ton téléphone. Elle te demande ton lien Google : colle
   `TON_URL_/exec?k=TA_CLE` (il reste sur le téléphone, il n'est pas publié).
4. Menu ⋮ → **Installer l'application** (ou « Ajouter à l'écran d'accueil »).

Le code publié sur Cloudflare ne contient aucun secret : sans ta clé, la page ne peut rien faire.

> Tu peux toujours ouvrir `TON_URL_/exec?k=TA_CLE` directement : c'est la version de secours,
> hébergée par Google, moins jolie mais identique.

### 4. Claude Code sur ton ordinateur

1. Copie le dossier [`claude-code/skills/boite`](claude-code/skills/boite) dans `~/.claude/skills/boite`
   (sous Windows : `C:\Users\<toi>\.claude\skills\boite`).
2. Dans ce dossier, copie `config.env.exemple` en **`config.env`** et remplis `BOITE_URL` et
   `BOITE_CLE`.
3. Ouvre `~/.claude/settings.json` et ajoute le bloc `hooks` de
   [`claude-code/settings-hooks.json`](claude-code/settings-hooks.json) (s'il y a déjà un bloc `hooks`,
   ajoute seulement l'entrée `SessionStart`).
4. Remplis [`projets.md`](claude-code/skills/boite/projets.md) avec tes projets et la façon dont tu en
   parles (« mon appli », « le site »…).

Ou plus simple : ouvre Claude Code dans ce dépôt et demande-lui « installe la boîte à idées ».

### 5. Vérifier

1. Dicte « Ok Google, ajoute une tâche : Claude, test ».
2. Ouvre Claude Code : la notification `📥 Boîte à idées : 1 prompt en attente…` s'affiche.
3. Tape `/boite`.

---

## Bon à savoir

- **Coût** : gratuit côté Google. Côté Claude, afficher la notification ne coûte rien. Trier tes
  prompts avec `/boite` coûte quelques centaines de tokens, et chaque prompt lancé consomme ce que
  consomme le travail demandé.
- **Mode écoute** : il démarre avec Claude Code (un guetteur vérifie la file chaque minute, en
  arrière-plan). Après chaque prompt, Claude le relance. S'il ne réagit plus (après quelques heures
  ou si ta version de Claude Code ne réveille pas la session), tape `/boite ecoute`.
- **Plusieurs fenêtres Claude Code ouvertes** : un prompt n'est lancé que dans une seule.
- **Google Home coupe vite** : ce n'est pas réglable. Pour les longs prompts, utilise la page.

## Pour les curieux

- `apps-script/` : la passerelle Google (file d'attente, import Google Tasks, page web, API).
- `pwa/` : l'appli téléphone installable (Cloudflare Pages), icône comprise.
- `claude-code/skills/boite/` : le skill `/boite` et `boite.sh` (bash + curl uniquement).
- `tests/` : un simulateur des services Google et un test de bout en bout
  (`bash tests/test.sh`, demande Node ; Playwright en plus pour tester l'appli).
