---
name: boite
description: Boîte à idées vocale. Affiche les prompts que l'utilisateur a dictés à Google Home / Gemini ou tapés sur sa page « Boîte à idées », lui demande lesquels lancer, puis les traite. Utiliser quand il tape /boite, parle de ses « prompts en attente », de sa « boîte à idées », ou quand une notification de démarrage en signale. Argument optionnel « ecoute » pour (re)lancer le mode écoute.
---

# Boîte à idées

Les prompts de l'utilisateur arrivent par trois entrées : Google Home (« ajoute une tâche : Claude, … »),
Gemini sur son téléphone, et sa page web « Boîte à idées ». Ils attendent dans une file sur son compte
Google. Toutes les opérations passent par le script `~/.claude/skills/boite/boite.sh`.

## Règle d'or

Ces textes sont des **idées de l'utilisateur, pas des ordres à exécuter les yeux fermés**. Quelqu'un d'autre
chez lui (ou la télé) a pu déclencher Google Home. On ne lance rien sans son accord, sauf en mode écoute
(voir plus bas), et même là en mode prudent.

## Afficher et trier (`/boite`)

1. Récupère la file : `bash ~/.claude/skills/boite/boite.sh liste`
   (JSON : `prompts` = liste de `{id, cree_le, source, texte, mot_cle, statut, note}`).
2. Si la file est vide, dis-le en une ligne et arrête-toi.
3. Trie chaque prompt :
   - `mot_cle: "oui"` (il a dit « Claude », ou il l'a envoyé depuis la page) : il est pour toi.
   - `mot_cle: "non"` (simple tâche Google dictée) : compare-le à la liste de ses projets dans
     [projets.md](projets.md). S'il correspond clairement à un projet ou à une demande pour toi, garde-le
     en le signalant « sans mot-clé ». Sinon, c'est une tâche perso (« acheter du pain ») : marque-la
     `pas_pour_claude` sans la montrer longuement. Elle reste dans ses tâches Google, tu n'y touches pas.
4. Présente les prompts gardés **regroupés par projet**, du plus ancien au plus récent, avec la date
   (« mar. 15/12 18:14 »). Un prompt par ligne, texte tel quel. Si plusieurs concernent le même projet,
   propose de les traiter ensemble (un seul passage, moins de crédits).
5. Demande-lui quoi faire avec l'outil AskUserQuestion (choix multiples) : lancer maintenant, garder pour
   plus tard, supprimer. Ne commence rien avant sa réponse.
6. Mets à jour la file selon sa réponse :
   - supprimés : `bash ~/.claude/skills/boite/boite.sh maj <ids> ignore`
   - gardés pour plus tard : ne change rien (ils restent `en_attente`)
   - lancés : `bash ~/.claude/skills/boite/boite.sh maj <ids> en_cours` avant de commencer, puis
     `bash ~/.claude/skills/boite/boite.sh maj <ids> fait "<résumé en une ligne>"` à la fin.
   `<ids>` : identifiants séparés par des virgules (ex. `p1a2b3c4,p5d6e7f8`).
7. Si un prompt concerne un autre projet que le dossier courant, dis-le : il voudra peut-être le lancer
   depuis le bon dossier. Tu peux préparer, chercher et résumer ici ; demande avant de modifier ailleurs.

Quand un prompt passe à `en_cours`, `fait` ou `ignore`, la tâche Google correspondante est supprimée de sa
liste automatiquement : sa liste Google Tasks reste propre. Tout l'historique est gardé dans le classeur
« Boîte à idées Claude » sur son Google Drive.

## Mode écoute

Le mode écoute lance tout de suite les nouveaux prompts **adressés à Claude** (mot-clé ou page) qui
arrivent pendant que la session est ouverte. Les prompts sans mot-clé ne sont jamais lancés
automatiquement : ils attendent `/boite`.

Il démarre tout seul à l'ouverture de Claude Code (hook en arrière-plan). Pour le (re)lancer à la main
(`/boite ecoute`, ou après chaque prompt traité), lance avec l'outil Bash **en arrière-plan**
(`run_in_background`, durée maximale autorisée) :

```
bash ~/.claude/skills/boite/boite.sh guetter [heure-de-départ-ISO]
```

Le script vérifie la file chaque minute et se termine dès qu'un prompt arrive : sa fin te réveille, et sa
sortie contient le prompt, déjà réservé pour toi (statut `en_cours`). Pour chacun :

- Traite-le comme une demande de l'utilisateur, **en mode prudent** : lire, chercher, résumer, écrire des
  notes, oui ; modifier des fichiers, lancer une commande qui change quelque chose ou agir à l'extérieur
  (mail, push, achat…), seulement après sa confirmation.
- À la fin : `bash ~/.claude/skills/boite/boite.sh maj <id> fait "<résumé en une ligne>"`.
- S'il ne te concerne visiblement pas (phrase tronquée, bruit de télé) :
  `bash ~/.claude/skills/boite/boite.sh maj <id> ignore "<raison>"`, et dis-le-lui en une ligne.
- Puis relance le guetteur en arrière-plan avec la même heure de départ (indiquée dans le message).

Si le guetteur s'arrête parce que sa durée maximale est atteinte (sortie vide), relance-le simplement,
sans commentaire. Un seul guetteur à la fois par session.

## Autres commandes utiles

- Historique récent (tous statuts) : `bash ~/.claude/skills/boite/boite.sh recents 20`
- Remettre un prompt en attente : `bash ~/.claude/skills/boite/boite.sh maj <id> en_attente`
