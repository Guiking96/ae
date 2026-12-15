#!/usr/bin/env bash
# Test de bout en bout : simulateur Apps Script + vrai boite.sh via curl.
# Lancer : bash tests/test.sh
set -u
ICI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BOITE="$ICI/../claude-code/skills/boite/boite.sh"
PORT=8787
export NO_PROXY="localhost,127.0.0.1" no_proxy="localhost,127.0.0.1"
SIM="http://localhost:$PORT"

echecs=0
ok()   { echo "  ✅ $1"; }
ko()   { echo "  ❌ $1"; echecs=$((echecs + 1)); }
verifie() { if eval "$2"; then ok "$1"; else ko "$1"; fi; }
etat() { curl -s "$SIM/_etat"; }
js()   { node -e "const e=JSON.parse(require('fs').readFileSync(0,'utf8'));console.log($1)"; }

node "$ICI/simulateur.js" $PORT 2>/dev/null &
PID_SIM=$!
trap 'kill $PID_SIM 2>/dev/null; kill $(jobs -p) 2>/dev/null' EXIT
for _ in $(seq 1 50); do curl -s "$SIM/_etat" >/dev/null 2>&1 && break; sleep 0.1; done

echo "1. Installation"
# Une tâche perso qui existait AVANT l'installation : ne doit jamais être touchée.
curl -s "$SIM/_dicter?titre=Ancienne+tache+perso&date=2020-01-01T00:00:00Z" >/dev/null
CLE="$(curl -s "$SIM/_installer" | js 'e.cle')"
verifie "clé générée" '[ ${#CLE} -ge 20 ]'
export BOITE_URL="$SIM/exec" BOITE_CLE="$CLE" BOITE_INTERVALLE=1

echo "2. Démarrage de Claude Code, file vide"
sortie="$(bash "$BOITE" demarrage)"
verifie "sortie JSON vide (aucune notification)" '[ "$sortie" = "{}" ]'

echo "3. Dictées Google Home + page"
curl -s "$SIM/_dicter?titre=Claude%2C+ajoute+le+mode+sombre+%C3%A0+mon+appli" >/dev/null
curl -s "$SIM/_dicter?titre=acheter+du+pain" >/dev/null
r="$(curl -s -G "$SIM/_page" --data-urlencode fn=pageAjouter --data-urlencode "cle=$CLE" \
  --data-urlencode "texte=Une longue idée tapée sur le téléphone, avec des pauses.
Et une deuxième ligne.")"
verifie "ajout depuis la page accepté" '[ "$(echo "$r" | js "e.ok")" = "true" ]'
r="$(curl -s -G "$SIM/_page" --data-urlencode fn=pageAjouter --data-urlencode "cle=mauvaise" --data-urlencode "texte=pirate")"
verifie "page : mauvaise clé refusée" '[ "$(echo "$r" | js "e.erreur")" = "Accès refusé." ]'

echo "4. Démarrage de Claude Code avec des prompts en attente"
sortie="$(bash "$BOITE" demarrage)"
msg="$(echo "$sortie" | js 'e.systemMessage')"
echo "     → $msg"
verifie "notification : 3 prompts dont 2 adressés à Claude" '[[ "$msg" == *"3 prompts en attente (dont 2 adressés à Claude)"* ]]'
ctx="$(echo "$sortie" | js 'e.hookSpecificOutput.additionalContext')"
verifie "contexte : hookEventName SessionStart" '[ "$(echo "$sortie" | js "e.hookSpecificOutput.hookEventName")" = "SessionStart" ]'
verifie "contexte : contient la dictée et la consigne de ne rien lancer" '[[ "$ctx" == *"mode sombre"* && "$ctx" == *"ne lance rien sans son accord"* ]]'
verifie "ancienne tâche perso ignorée" '[[ "$ctx" != *"Ancienne"* ]]'
verifie "Claude Code signalé présent" '[ -n "$(etat | js "e.proprietes.VU_LE||\"\"")" ]'

echo "5. Tri avec /boite (liste + maj)"
liste="$(bash "$BOITE" liste)"
id_pain="$(echo "$liste" | js 'e.prompts.find(p=>p.texte.includes("pain")).id')"
id_sombre="$(echo "$liste" | js 'e.prompts.find(p=>p.texte.includes("sombre")).id')"
id_page="$(echo "$liste" | js 'e.prompts.find(p=>p.source==="page").id')"
verifie "mot-clé détecté sur la dictée « Claude, … »" '[ "$(echo "$liste" | js "e.prompts.find(p=>p.id===\"$id_sombre\").mot_cle")" = "oui" ]'
verifie "pas de mot-clé sur « acheter du pain »" '[ "$(echo "$liste" | js "e.prompts.find(p=>p.id===\"$id_pain\").mot_cle")" = "non" ]'
bash "$BOITE" maj "$id_pain" pas_pour_claude >/dev/null
bash "$BOITE" maj "$id_sombre,$id_page" fait "Fait : mode sombre ajouté" >/dev/null
e="$(etat)"
verifie "note avec accents enregistrée intacte" '[[ "$(echo "$e" | js "e.lignes.map(l=>l[8]).join(\"|\")")" == *"Fait : mode sombre ajouté"* ]]'
verifie "« acheter du pain » reste dans Google Tasks" '[[ "$(echo "$e" | js "e.taches.map(t=>t.title).join(\"|\")")" == *"acheter du pain"* ]]'
verifie "la dictée traitée a disparu de Google Tasks" '[[ "$(echo "$e" | js "e.taches.map(t=>t.title).join(\"|\")")" != *"sombre"* ]]'
verifie "ancienne tâche perso toujours là" '[[ "$(echo "$e" | js "e.taches.map(t=>t.title).join(\"|\")")" == *"Ancienne"* ]]'
verifie "file vide après tri" '[ "$(bash "$BOITE" liste | js "e.prompts.length")" = "0" ]'
verifie "notification absente au démarrage suivant" '[ "$(bash "$BOITE" demarrage)" = "{}" ]'

echo "6. Mode écoute : un prompt dicté pendant que Claude Code est ouvert"
sortie_g="$(mktemp)"
bash "$BOITE" guetter > "$sortie_g" 2>&1 &
PID_G=$!
sleep 1.5
curl -s "$SIM/_dicter?titre=Claude+test+un+deux+trois" >/dev/null
curl -s "$SIM/_dicter?titre=penser+aux+impots" >/dev/null   # sans mot-clé : ne doit PAS réveiller
wait $PID_G; code=$?
verifie "le guetteur sort avec le code 2 (réveil)" '[ $code -eq 2 ]'
verifie "le message de réveil contient le prompt" 'grep -q "test un deux trois" "$sortie_g"'
verifie "le message rappelle le mode prudent et la relance" 'grep -q "mode prudent" "$sortie_g" && grep -q "boite.sh guetter 20" "$sortie_g"'
e="$(etat)"
verifie "prompt réservé (en_cours)" '[[ "$(echo "$e" | js "e.lignes.filter(l=>l[3].includes(\"un deux trois\")).map(l=>l[5]).join()")" = "en_cours" ]]'
verifie "« penser aux impôts » reste en attente pour /boite" '[ "$(bash "$BOITE" liste | js "e.prompts.map(p=>p.texte).join()")" = "penser aux impots" ]'

echo "7. Deux fenêtres Claude Code ouvertes : un prompt n'est lancé qu'une fois"
g1="$(mktemp)"; g2="$(mktemp)"
debut="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
bash "$BOITE" guetter "$debut" > "$g1" 2>&1 & P1=$!
bash "$BOITE" guetter "$debut" > "$g2" 2>&1 & P2=$!
sleep 1.5
curl -s "$SIM/_dicter?titre=Claude%2C+une+seule+fois" >/dev/null
sleep 3.5
gagnants=$(grep -l "une seule fois" "$g1" "$g2" 2>/dev/null | wc -l)
verifie "un seul guetteur a pris le prompt" '[ "$gagnants" -eq 1 ]'
kill $P1 $P2 2>/dev/null; wait $P1 $P2 2>/dev/null

echo "8. Sécurité et robustesse"
verifie "API : mauvaise clé refusée" '[ "$(curl -s "$SIM/exec?k=faux&action=attente")" = "Accès refusé." ]'
verifie "page sans clé refusée" '[ "$(curl -s "$SIM/exec")" = "Accès refusé." ]'
page="$(curl -s "$SIM/exec?k=$CLE")"
verifie "page servie avec la bonne clé" '[[ "$page" == *"Boîte à idées Claude"* && "$page" == *"$CLE"* ]]'
r="$(curl -s -G "$SIM/_page" --data-urlencode fn=pageAjouter --data-urlencode "cle=$CLE" --data-urlencode "texte==SOMME(A1:A9)")"
verifie "texte commençant par = stocké tel quel (pas de formule)" '[ "$(bash "$BOITE" recents 1 | js "e.prompts[0].texte")" = "=SOMME(A1:A9)" ]'
n_avant="$(etat | js 'e.lignes.length')"
for _ in 1 2; do curl -s -X POST -H 'Content-Type: text/plain' "$SIM/exec" \
  --data "{\"k\":\"$CLE\",\"action\":\"ajouter\",\"source\":\"page\",\"texte\":\"Renvoi\",\"cree_le\":\"2026-12-15T10:00:00.000Z\"}" >/dev/null; done
verifie "envoi en double (réponse perdue) enregistré une seule fois" '[ "$(etat | js "e.lignes.length")" -eq $((n_avant + 1)) ]'
verifie "statut invalide refusé" '[[ "$(bash "$BOITE" maj x nimporte)" == *"Statut invalide"* ]]'
verifie "démarrage silencieux si le serveur est injoignable" '[ -z "$(BOITE_URL=http://localhost:9/exec bash "$BOITE" demarrage)" ] && BOITE_URL=http://localhost:9/exec bash "$BOITE" demarrage'
verifie "démarrage silencieux si non configuré" '[ -z "$(env -u BOITE_URL -u BOITE_CLE bash "$BOITE" demarrage)" ]'

echo "9. Appli téléphone (si Playwright est installé)"
if node -e "require('playwright')" 2>/dev/null; then
  kill $PID_SIM 2>/dev/null; wait $PID_SIM 2>/dev/null
  node "$ICI/simulateur.js" $PORT 2>/dev/null & PID_SIM=$!
  for _ in $(seq 1 50); do curl -s "$SIM/_etat" >/dev/null 2>&1 && break; sleep 0.1; done
  sortie="$(node "$ICI/test-appli.js" "$ICI/../pwa" "$(mktemp -u).png")"
  echo "$sortie"
  echo "$sortie" | grep -q "❌" && echecs=$((echecs + 1))
  [ "$(curl -s "$SIM/_etat" | js 'e.lignes.filter(l=>l[3].includes("métro")).length')" = "1" ] && ok "idée hors ligne enregistrée une seule fois" || ko "idée hors ligne en double"
else
  echo "  (Playwright absent : test sauté)"
fi

echo
if [ $echecs -eq 0 ]; then echo "Tous les tests passent."; else echo "$echecs test(s) en échec."; exit 1; fi
