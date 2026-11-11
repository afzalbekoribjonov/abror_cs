// Yig'ilgan web versiyani (build/web) kompyuterda Render'dagi bilan bir
// xil sarlavhalar bilan ochadi - xavfsizlik siyosati (CSP) saytga
// chiqmasdan oldin shu yerda sinab ko'riladi.
//
//   flutter build web --release --no-web-resources-cdn
//   node tool/serve_web.mjs            -> http://localhost:5599
//
// Sarlavhalar va "mavjud bo'lmagan manzil -> index.html" qoidasi
// to'g'ridan-to'g'ri render.yaml dan o'qiladi, ya'ni alohida nusxa yo'q.

import { createServer } from 'node:http';
import { readFile, stat } from 'node:fs/promises';
import { extname, join, normalize, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(fileURLToPath(new URL('..', import.meta.url)));
const webRoot = join(root, 'build', 'web');
const port = Number(process.env.PORT || 5599);

const types = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.png': 'image/png',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.wasm': 'application/wasm',
  '.otf': 'font/otf',
  '.ttf': 'font/ttf',
  '.mp3': 'audio/mpeg',
  '.txt': 'text/plain; charset=utf-8',
  '.bin': 'application/octet-stream',
  '.symbols': 'text/plain; charset=utf-8',
};

/** render.yaml dagi `headers:` ro'yxati: [{path, name, value}]. */
async function loadHeaderRules() {
  const yaml = await readFile(join(root, 'render.yaml'), 'utf8');
  const rules = [];
  const pattern =
      /-\s+path:\s*(\S+)\s*\n\s+name:\s*(\S+)\s*\n\s+value:\s*(.+)\s*\n/g;
  for (const match of yaml.matchAll(pattern)) {
    let value = match[3].trim();
    if (value.startsWith('"') && value.endsWith('"')) {
      value = value.slice(1, -1);
    }
    rules.push({ path: match[1], name: match[2], value });
  }
  return rules;
}

/** Render'dagi kabi: `/*` va `/papka/*` - old qo'shimcha, aks holda aniq mos. */
function matches(rulePath, requestPath) {
  if (rulePath.endsWith('/*')) {
    return requestPath.startsWith(rulePath.slice(0, -1));
  }
  return rulePath === requestPath;
}

const rules = await loadHeaderRules();

async function findFile(urlPath) {
  const safe = normalize(decodeURIComponent(urlPath)).replace(/^([/\\])+/, '');
  let file = join(webRoot, safe);
  if (!file.startsWith(webRoot)) return null;
  try {
    const info = await stat(file);
    if (info.isDirectory()) file = join(file, 'index.html');
    await stat(file);
    return file;
  } catch {
    return null;
  }
}

createServer(async (request, response) => {
  const urlPath = new URL(request.url, 'http://localhost').pathname;
  // Mavjud bo'lmagan manzil - ilovaning o'zi (render.yaml: rewrite).
  const file = (await findFile(urlPath)) ?? join(webRoot, 'index.html');

  try {
    const body = await readFile(file);
    for (const rule of rules) {
      // HSTS kompyuterdagi http://localhost da ma'nosiz.
      if (rule.name === 'Strict-Transport-Security') continue;
      if (matches(rule.path, urlPath)) response.setHeader(rule.name, rule.value);
    }
    response.setHeader(
        'Content-Type', types[extname(file)] ?? 'application/octet-stream');
    response.writeHead(200);
    response.end(body);
  } catch {
    response.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
    response.end('build/web topilmadi. Avval: flutter build web --release');
  }
}).listen(port, () => {
  console.log(`Abror web: http://localhost:${port}  (${rules.length} ta sarlavha qoidasi)`);
});
