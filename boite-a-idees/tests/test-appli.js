// Test de l'appli téléphone (pwa/) dans un navigateur de téléphone simulé, contre le simulateur.
// Lancer : node tests/simulateur.js 8787 & node tests/test-appli.js pwa /tmp/capture.png
// Demande Playwright (préinstallé dans les sessions Claude Code dans le cloud).
const { chromium, devices } = require('playwright');
const http = require('http'); const fs = require('fs'); const path = require('path');
const DOSSIER = process.argv[2], SIM = 'http://localhost:8787', SORTIE = process.argv[3];
const types = { '.html': 'text/html', '.js': 'text/javascript', '.svg': 'image/svg+xml', '.png': 'image/png', '.webmanifest': 'application/manifest+json' };
const statique = http.createServer((q, r) => {
  const f = path.join(DOSSIER, q.url.split('?')[0] === '/' ? 'index.html' : q.url.split('?')[0]);
  if (!fs.existsSync(f)) { r.statusCode = 404; return r.end(); }
  r.setHeader('Content-Type', types[path.extname(f)] || 'text/plain'); r.end(fs.readFileSync(f));
}).listen(8080);
const get = (u) => fetch(u).then((r) => r.json());
const ok = (m, c) => { console.log((c ? '  ✅ ' : '  ❌ ') + m); if (!c) process.exitCode = 1; };
(async () => {
  const { cle } = await get(SIM + '/_installer');
  const b = await chromium.launch();
  const ctx = await b.newContext({ ...devices['Pixel 7'], colorScheme: 'dark', deviceScaleFactor: 1 });
  const p = await ctx.newPage();
  const erreurs = []; p.on('pageerror', (e) => erreurs.push(e.message));
  await p.goto('http://localhost:8080/');
  ok('écran de configuration à la première ouverture', await p.isVisible('#config'));
  await p.fill('#lien', SIM + '/exec?k=mauvaise');
  await p.click('#enregistrerLien'); await p.waitForTimeout(500);
  ok('mauvaise clé refusée : ' + await p.textContent('#retourConfig'), (await p.textContent('#retourConfig')).includes('clé refusée'));
  await p.fill('#lien', SIM + '/exec?k=' + cle);
  await p.click('#enregistrerLien'); await p.waitForSelector('#appli:not([hidden])');
  ok('appli affichée après configuration', true);
  await p.fill('#texte', 'Idée pour l\'appli : un mode hors ligne qui garde les notes.');
  await p.click('#envoyer'); await p.waitForTimeout(800);
  ok('envoi confirmé : ' + await p.textContent('#retour'), (await p.textContent('#retour')).startsWith('✅'));
  let e = await get(SIM + '/_etat');
  ok('idée arrivée dans la file, source page', e.lignes.some((l) => l[3].includes('mode hors ligne') && l[2] === 'page' && l[4] === 'oui'));
  // Hors ligne
  await ctx.setOffline(true);
  await p.fill('#texte', 'Idée écrite dans le métro, sans réseau.');
  await p.click('#envoyer'); await p.waitForTimeout(800);
  ok('sans réseau : idée gardée sur le téléphone : ' + await p.textContent('#retour'), (await p.textContent('#retour')).includes('gardée'));
  await p.reload().catch(() => {}); await p.waitForTimeout(500);
  ok('appli toujours ouvrable hors ligne (service worker)', await p.isVisible('#appli').catch(() => false));
  await ctx.setOffline(false); await p.evaluate(() => window.dispatchEvent(new Event('online'))); await p.waitForTimeout(1200);
  e = await get(SIM + '/_etat');
  ok('réseau revenu : idée envoyée automatiquement', e.lignes.some((l) => l[3].includes('métro')));
  await p.waitForTimeout(500);
  await p.screenshot({ path: SORTIE, fullPage: true });
  ok('aucune erreur JavaScript' + (erreurs.length ? ' : ' + erreurs.join(' | ') : ''), !erreurs.length);
  await b.close(); statique.close();
})();
