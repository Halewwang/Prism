import { readFile, writeFile } from 'node:fs/promises';

const dist = new URL('../dist/', import.meta.url);
const home = await readFile(new URL('index.html', dist), 'utf8');
const pages = {
  terms: 'Software license terms',
  privacy: 'Privacy',
  support: 'Purchase &amp; refund help',
};

await Promise.all(Object.entries(pages).map(([route, title]) => {
  const html = home
    .replaceAll('content="https://prismlink.cc/"', `content="https://prismlink.cc/${route}"`)
    .replace('href="https://prismlink.cc/"', `href="https://prismlink.cc/${route}"`)
    .replaceAll('Prism - Native Browser Router for macOS', `${title} | Prism`);
  return writeFile(new URL(`${route}.html`, dist), html);
}));
