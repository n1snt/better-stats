import assert from 'node:assert/strict';
import { readFile, access } from 'node:fs/promises';
import sharp from 'sharp';

const root = new URL(process.env.SITE_URL || 'https://n1snt.github.io/better-stats/');
const read = name => readFile(`dist/${name}`,'utf8');
const home = await read('index.html');
const sitemap = await read('sitemap.xml');
const full = await read('llms-full.txt');
const index = await read('llms.txt');
assert(index.includes(`(${root}llms-full.txt)`));
for (const guide of [index,full]) {
  assert(guide.startsWith('# Better Stats\n'));
  assert(guide.includes('MITNAI-1.0'));
  assert(!/(@repo|<[^>]+>|&amp;)/.test(guide));
  for (const [,href] of guide.matchAll(/\]\(([^)]+)\)/g)) {
    const url = new URL(href);
    assert.equal(url.protocol,'https:');
    if (url.hash && url.origin===root.origin) assert(home.includes(`id="${url.hash.slice(1)}"`));
  }
}
assert(full.includes('package-idle wakeups') && full.includes('not notarized'));
assert.equal(full.match(/^### /gm).length,24); // 12 features, two profiles, ten questions.
assert(sitemap.includes(`<loc>${root}</loc>`));
assert(home.includes(`<link rel="canonical" href="${root}">`));
assert(home.includes(`property="og:url" content="${root}"`));
assert(home.includes(`name="twitter:image" content="${root}share.jpg"`));
// Preserve all three pixels per point of the native 388 × 268 pt summary.
const summary = await sharp('dist/combined-summary.webp').metadata();
assert.deepEqual([summary.width,summary.height],[1164,804]);
const social = await sharp('dist/share.jpg').metadata();
assert.deepEqual([social.width,social.height],[1200,630]);
const data = JSON.parse(home.match(/application\/ld\+json">(.*?)<\/script>/)[1]);
const app = data['@graph'].find(entry => entry['@type']==='SoftwareApplication');
assert.equal(app.url,root.href);
assert.match(app.screenshot, /combined-summary\.webp\?v=[a-f0-9]{12}$/);
assert(home.includes(`src="${app.screenshot.slice(root.origin.length)}"`));
assert.match(home, /style\.css\?v=[a-f0-9]{12}/);
assert.equal(app.license,'https://github.com/n1snt/better-stats/blob/main/LICENSE');
assert(home.includes('MITNAI-1.0'));
assert.equal(await read('license.txt'),await readFile('../LICENSE-MIT','utf8'));
assert.equal(app.offers.price,0);
assert.equal(app.downloadUrl,'https://github.com/n1snt/better-stats/releases/latest');
assert.equal(home.match(/<article /g).length,12);
assert.equal(home.match(/<details>/g).length,10);
for (const html of [home,await read('404.html')]) {
  for (const [,url] of html.matchAll(/(?:href|src)="([^"]+)"/g)) {
    if (url.startsWith('#')) assert(home.includes(`id="${url.slice(1)}"`),url);
    else if (!url.startsWith('https://')) {
      assert(url.startsWith(root.pathname),url);
      await access(`dist/${new URL(url, root).pathname.slice(root.pathname.length)}`);
    }
  }
}
// Compare displayed pairs to the repository's matched menu-only measurements.
const report = await readFile('../docs/benchmark.md','utf8');
const rows = [...report.matchAll(/([\d.]+)(%?) → ([\d.]+)\2 \| [^|]+\(([\d.]+)% less\)/g)];
assert.equal(rows.length,4,'Review the benchmark table and website charts');
const plots = home.split('<div class="plot">').slice(1);
assert.equal(plots.length,rows.length);
rows.forEach(([,stats,percent,better,saving],i) => {
  const unit = percent || ' MiB';
  assert(plots[i].includes(`>${saving}% less<`));
  assert(full.includes(`Better Stats ${better}${unit}; Stats ${stats}${unit} (${saving}% less`));
  assert.deepEqual([...plots[i].matchAll(/<b>(.*?)<\/b>/g)].map(match=>match[1]),[better+unit,stats+unit]);
});
console.log('Site links, metadata, screenshots, FAQ and benchmark checks passed.');
