// Simulateur local d'Apps Script : charge Code.gs avec de faux services Google
// (Sheets, Tasks, Properties, Lock…) et l'expose en HTTP comme une application web.
// Sert uniquement aux tests : node tests/simulateur.js <port>
'use strict';
const fs = require('fs');
const path = require('path');
const http = require('http');
const vm = require('vm');
const crypto = require('crypto');

const DOSSIER_GAS = path.join(__dirname, '..', 'apps-script');

// --- Faux services ----------------------------------------------------------
const proprietes = {};
const PropertiesService = {
  getScriptProperties: () => ({
    getProperty: (k) => (k in proprietes ? proprietes[k] : null),
    setProperty: (k, v) => { proprietes[k] = String(v); },
  }),
};

const classeurs = {};
function fauxOnglet() {
  const o = {
    lignes: [], nom: 'Feuille 1',
    setName(n) { o.nom = n; return o; },
    getMaxRows() { return 1000; },
    setFrozenRows() {},
    appendRow(v) { o.lignes.push(v.map(String)); },
    getDataRange() {
      // Comme Sheets : l'apostrophe de tête (forçage texte) n'est pas rendue.
      return { getValues: () => o.lignes.map((l) => l.map((c) => (c.startsWith("'") ? c.slice(1) : c))) };
    },
    getRange(r, c, nr, nc) {
      return {
        setValues(vals) {
          vals.forEach((ligne, i) => {
            const idx = r - 1 + i;
            while (o.lignes.length <= idx) o.lignes.push([]);
            ligne.forEach((v, j) => { o.lignes[idx][c - 1 + j] = String(v); });
          });
          return this;
        },
        setFontWeight() { return this; },
        setNumberFormat() { return this; },
      };
    },
  };
  return o;
}
const SpreadsheetApp = {
  create(nom) {
    const id = 'classeur-' + Object.keys(classeurs).length;
    const onglet = fauxOnglet();
    const c = { id, nom, onglet, getId: () => id, getSheets: () => [onglet], getSheetByName: (n) => (onglet.nom === n ? onglet : null) };
    classeurs[id] = c;
    return c;
  },
  openById(id) { return classeurs[id]; },
};

const taches = []; // { id, title, notes, updated, status }
const Tasks = {
  Tasklists: { list: () => ({ items: [{ id: '@default', title: 'Mes tâches' }] }) },
  Tasks: {
    list: (liste, opts) => ({ items: taches.filter((t) => t.status !== 'completed').map((t) => ({ ...t })) }),
    remove: (liste, id) => {
      const i = taches.findIndex((t) => t.id === id);
      if (i === -1) throw new Error('Not found');
      taches.splice(i, 1);
    },
  },
};

const Utilities = {
  getUuid: () => crypto.randomUUID(),
  formatDate(d, tz, fmt) {
    const p = Object.fromEntries(new Intl.DateTimeFormat('fr-FR', {
      timeZone: tz, weekday: 'short', day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit', hour12: false,
    }).formatToParts(d).map((x) => [x.type, x.value]));
    if (fmt === 'u') {
      const j = new Intl.DateTimeFormat('en-US', { timeZone: tz, weekday: 'short' }).format(d);
      return String(['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].indexOf(j) + 1);
    }
    return fmt.replace('dd', p.day).replace('MM', p.month).replace('HH', p.hour).replace('mm', p.minute);
  },
};

// Verrou : on sérialise les requêtes HTTP, donc un faux verrou suffit,
// mais on vérifie qu'il n'est jamais pris deux fois (pas d'imbrication).
let verrouPris = false;
const LockService = {
  getScriptLock: () => ({
    waitLock() { if (verrouPris) throw new Error('Verrou imbriqué !'); verrouPris = true; },
    releaseLock() { verrouPris = false; },
  }),
};

function sortieTexte(contenu) {
  const s = { contenu, mime: 'text/plain', setMimeType(m) { s.mime = m; return s; } };
  return s;
}
const ContentService = { createTextOutput: sortieTexte, MimeType: { JSON: 'application/json' } };

const HtmlService = {
  createTemplateFromFile(nom) {
    const modele = {
      evaluate() {
        let html = fs.readFileSync(path.join(DOSSIER_GAS, nom + '.html'), 'utf8');
        html = html.replace(/<\?!?=\s*([\s\S]*?)\s*\?>/g, (_, expr) => new Function(...Object.keys(modele), 'return ' + expr)(...Object.values(modele)));
        const s = sortieTexte(html);
        s.mime = 'text/html';
        s.setTitle = () => s;
        s.addMetaTag = () => s;
        return s;
      },
    };
    return modele;
  },
};

const contexte = vm.createContext({
  PropertiesService, SpreadsheetApp, Tasks, Utilities, LockService, ContentService, HtmlService,
  Logger: { log: (m) => console.error('[Logger] ' + m) },
  console, Date, JSON, Object, String, Number, Boolean, Math,
});
vm.runInContext(fs.readFileSync(path.join(DOSSIER_GAS, 'Code.gs'), 'utf8'), contexte, { filename: 'Code.gs' });

// --- Serveur HTTP -----------------------------------------------------------
const port = Number(process.argv[2] || 8787);
http.createServer((req, res) => {
  let corps = '';
  req.on('data', (c) => { corps += c; });
  req.on('end', () => repondre(req, res, corps));
}).listen(port, () => console.error('Simulateur Apps Script sur http://localhost:' + port));

function repondre(req, res, corps) {
  res.setHeader('Access-Control-Allow-Origin', '*'); // comme script.googleusercontent.com
  const url = new URL(req.url, 'http://localhost');
  const parametres = Object.fromEntries(url.searchParams);
  try {
    if (url.pathname === '/_installer') {
      contexte.installer();
      return res.end(JSON.stringify({ cle: proprietes.CLE }));
    }
    if (url.pathname === '/_dicter') { // simule « Ok Google, ajoute une tâche : … »
      const t = { id: 't' + taches.length + crypto.randomUUID().slice(0, 4), title: parametres.titre, notes: '', updated: parametres.date || new Date().toISOString(), status: 'needsAction' };
      taches.push(t);
      return res.end(JSON.stringify(t));
    }
    if (url.pathname === '/_etat') {
      const c = classeurs[proprietes.CLASSEUR_ID];
      return res.end(JSON.stringify({ taches, lignes: c ? c.onglet.lignes : [], proprietes }));
    }
    if (url.pathname === '/_page') { // appelle une fonction de la page (google.script.run)
      try {
        return res.end(JSON.stringify({ ok: true, r: contexte[parametres.fn](parametres.cle, parametres.texte) }));
      } catch (err) { return res.end(JSON.stringify({ ok: false, erreur: err.message })); }
    }
    // Application web
    const sortie = req.method === 'POST'
      ? contexte.doPost({ parameter: parametres, postData: { contents: corps, type: req.headers['content-type'] || '' } })
      : contexte.doGet({ parameter: parametres });
    res.setHeader('Content-Type', sortie.mime + '; charset=utf-8');
    res.end(sortie.contenu);
  } catch (err) {
    res.statusCode = 500;
    res.end('ERREUR SIMULATEUR : ' + err.stack);
  }
}
