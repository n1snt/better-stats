import { createHash } from 'node:crypto';
import { copyFile, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { modules, questions } from './content.mjs';
import { discovery } from './discovery.mjs';
import { images } from './images.mjs';

const root = new URL(process.env.SITE_URL || 'https://n1snt.github.io/better-stats/');
if (!root.pathname.endsWith('/') || root.search || root.hash) throw Error('Use a site URL ending in /');
const base = root.pathname;
const repo = 'https://github.com/n1snt/better-stats';
const download = repo+'/releases/latest';
const out = 'dist';
await rm(out,{recursive:true,force:true});
await mkdir(out);
await copyFile('../LICENSE-MIT',`${out}/license.txt`);
const sizes = await images(out);
for (const file of ['style.css','gallery.js','share.jpg']) await copyFile(file,`${out}/${file}`);
// Keep old HTML working while making changed screenshots and styles bypass stale caches.
const assets = {};
for (const file of ['style.css', ...Object.keys(sizes).map(name => name+'.webp')]) {
  const hash = createHash('sha256').update(await readFile(`${out}/${file}`)).digest('hex').slice(0,12);
  assets[file] = `${file}?v=${hash}`;
}
const save = (name,body) => writeFile(`${out}/${name}`,body);
const title = 'Better Stats — Free Mac Menu Bar System Monitor';
const description = 'Monitor CPU, GPU, RAM, temperatures and network speed in your Mac menu bar. Better Stats is a lightweight, free Stats alternative for Apple silicon and Intel.';
const schema = {
  '@context':'https://schema.org','@graph':[
    {'@type':'WebSite',url:root.href,name:'Better Stats',inLanguage:'en'},
    {'@type':'SoftwareApplication', name:'Better Stats',url:root.href,description,
      applicationCategory:'UtilitiesApplication', operatingSystem:'macOS 12 or later',
      processorRequirements:'Apple silicon or Intel', image:root+'icon-256.png',
      screenshot:root+assets['combined-summary.webp'], downloadUrl:download,license:repo+'/blob/main/LICENSE',
      offers:{'@type':'Offer',price:0,priceCurrency:'USD',url:download}}
  ]
};
const head = `<!doctype html>
<html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light dark">
<link rel="icon" type="image/png" sizes="32x32" href="${base}icon-32.png">
<link rel="apple-touch-icon" href="${base}icon-180.png">
<link rel="stylesheet" href="${base}${assets['style.css']}">`;
const brand = `<a class="brand" href="${base}"><img src="${base}brand.webp" width="44" height="44" alt="">Better Stats</a>`;
const button = `<a class="button" href="${download}"><svg aria-hidden="true" viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3v12m-5-5 5 5 5-5M4 15v4q0 2 2 2h12q2 0 2-2v-4"/></svg>Download for macOS</a>`;
function shot(name,alt) {
  const {width,height} = sizes[name];
  return `<img src="${base}${assets[name+'.webp']}" width="${width}" height="${height}" alt="${alt}" ${name==='combined-summary'?'fetchpriority="high"':'loading="lazy"'}>`;
}
// docs/benchmark.md: published medians and savings (computed before rounding).
const profiles = [
  ['CPU, RAM &amp; Network', ['CPU','%','4.79','5.69','15.7'], ['Memory',' MiB','25.3','46.2','45.3']],
  ['Same widgets + one sensor', ['CPU','%','5.76','7.57','23.9'], ['Memory',' MiB','29.0','52.5','44.8']]
];
const conditions = [
  "Better Stats 1.0.1 vs. Stats 3.1.1 (build 858), macOS 27.2.1, 32 GiB RAM. Median of three 30-second trials per setup with popups closed and one update per second. CPU is a percentage of one core. Memory is the main process’s physical footprint at the end of each trial.",
  "These were matched widgets, not default settings or identical feature sets. Other apps were running. Better Stats had more package-idle wakeups and used 19% more CPU in one three-widget trial. The results don’t predict battery life."
];
const installation = [
  "Under <strong>Assets</strong> on the latest GitHub release, download the universal <strong>.dmg</strong> for Apple silicon and Intel.",
  "Open the disk image and drag Better Stats to Applications.",
  "Open Better Stats from Applications. Look for the readings in your menu bar.",
  "The app is ad-hoc signed, not notarized. If macOS blocks the first launch, verify the source before following <a href=\"https://support.apple.com/en-us/102445\">Apple’s instructions for opening a trusted app</a>."
];
const {index,full} = discovery({root,repo,description,download,profiles,conditions,installation});
await save('llms.txt',index);
await save('llms-full.txt',full);

function plot(label,unit,better,stats,saving) {
  return `<div class="plot"><h4>${label} <span>${saving}% less</span></h4>${[better,stats].map((value,i)=>`<div class="bar">${i?'Stats':'Better Stats'}<i style="width:${100*value/stats}%"></i><b>${value}${unit}</b></div>`).join('')}</div>`;
}
await save('index.html',`${head}
<link rel="preload" as="image" href="${base}mountains.webp" fetchpriority="high">
<title>${title}</title><meta name="description" content="${description}">
<link rel="alternate" type="text/plain" title="Better Stats guide" href="${base}llms-full.txt">
<link rel="help" type="text/plain" title="Documentation index" href="${base}llms.txt">
<link rel="canonical" href="${root}">
<meta property="og:type" content="website"><meta property="og:site_name" content="Better Stats">
<meta property="og:url" content="${root}"><meta property="og:title" content="${title}">
<meta property="og:description" content="${description}"><meta property="og:image" content="${root}share.jpg">
<meta property="og:image:width" content="1200"><meta property="og:image:height" content="630">
<meta property="og:image:alt" content="Better Stats for macOS with CPU, RAM and Network in the combined summary">
<meta name="twitter:card" content="summary_large_image"><meta name="twitter:title" content="${title}">
<meta name="twitter:description" content="${description}"><meta name="twitter:image" content="${root}share.jpg">
<meta name="twitter:image:alt" content="Better Stats for macOS and its combined summary popup">
<script type="application/ld+json">${JSON.stringify(schema)}</script>
<script defer src="${base}gallery.js"></script></head>
<body><a class="skip" href="#main">Skip to content</a>
<header><nav class="wrap" aria-label="Main">${brand}
<div class="links"><a href="#features">Features</a><a href="#performance">Performance</a><a href="#faq">FAQ</a><a href="${repo}">GitHub ↗</a></div>
<a class="button small" href="${download}">Download</a></nav></header>
<main id="main">
<div class="wrap hero"><div>
<p class="kicker"><svg width="31" height="20" viewBox="0 0 31 20" aria-hidden="true"><path d="M1 10h6l3-6 5 13 5-15 4 8h6" fill="none" stroke="currentColor" stroke-width="2.3" stroke-linejoin="round"/></svg> Mac system monitor</p>
<h1>Your Mac,<br><em>at a glance.</em></h1>
<p class="lead">Better Stats is a lightweight, native menu bar monitor for CPU, memory, network speed and more.</p>
<div class="actions">${button}<a href="${repo}">View on GitHub ↗</a></div>
<p class="fine">Free · macOS 12+ · Apple silicon &amp; Intel</p></div>
<div class="desktop"><div class="menubar" aria-hidden="true"><span>CPU <b>15%</b></span><span>RAM <b>59%</b></span>
<svg width="25" height="16" viewBox="0 0 25 16" fill="none" stroke="currentColor"><rect x="1" y="2" width="20" height="12" rx="3"/><path stroke-width="2" d="M24 6v4"/><rect fill="currentColor" x="3.5" y="4.5" width="13" height="7" rx="1"/></svg>
<svg width="20" height="16" viewBox="0 0 20 16" fill="none" stroke="currentColor" stroke-width="2.4"><path d="M1 5Q10-2 19 5M4 9Q10 4 16 9M7 13Q10 10 13 13"/></svg>
<svg width="17" height="17" viewBox="0 0 17 17" stroke="currentColor" stroke-width="2" fill="none"><circle cx="7" cy="7" r="5.6"/><path d="M11 11l5 5"/></svg>Mon 9:41 AM</div>
${shot('combined-summary','Better Stats combined summary with sample CPU load, memory pressure and network traffic')}</div></div>
<section id="features" class="wrap"><p class="kicker">Features</p><h2>What’s happening on your Mac?</h2>
<div class="picker" role="group" aria-label="Explore features">${modules.map(([key,label])=>`<a href="#${key}">${label}</a>`).join('')}</div>
${modules.map(([key,label,headline,copy,alt],i)=>`<article id="${key}" class="feature" aria-labelledby="${key}-title"><div><p class="kicker">${label}</p><h3 id="${key}-title">${headline}</h3><p>${copy}</p></div><div class="sample ${i>=9?'wide':''}">${shot(key,alt)}</div></article>`).join('')}
<p class="fine">Screenshots show sample readings. Available measurements depend on your hardware.</p></section>
<section class="wrap why"><h2>Why Better Stats?</h2><div>
<p><strong>Fewer background tasks.</strong> The widget and chart share a reading. Close the popup and detail work like checking top processes stops.</p>
<p><strong>Native Mac controls.</strong> Keep one number visible or combine several widgets. Pin a popup while you work, then close it when you’re done.</p>
<p><strong>Free to download. Source available.</strong> Inspect the <a href="${repo}/tree/main/Sources">Swift code</a>, build your own copy or suggest a change on GitHub.</p></div></section>
<section id="performance"><div class="wrap"><p class="kicker">Performance</p><h2>Better Stats vs. Stats</h2>
<p class="lead">On one M1 Pro Mac, Better Stats used about <strong>45% less memory</strong> and <strong>16–24% less CPU</strong> across two matched menu bar setups.</p>
<div class="plots">${profiles.map(([label,...metrics])=>`<div><h3>${label}</h3>${metrics.map(metric=>plot(...metric)).join('')}</div>`).join('')}</div>
<div class="notes">${conditions.map(note=>`<p>${note}</p>`).join('')}</div>
<a href="${repo}/blob/main/docs/benchmark.md">Read the methodology and individual trials ↗</a></div></section>
<section id="install" class="wrap split"><div><p class="kicker">Installation</p><h2>Get Better Stats</h2>${button}</div>
<div><ol>${installation.slice(0,3).map(step=>`<li>${step}</li>`).join('')}</ol>
<p class="fine">${installation[3]}</p></div></section>
<section id="faq" class="wrap split"><div><p class="kicker">FAQ</p><h2>Common questions</h2></div><div>
${questions.map(([q,a])=>`<details><summary>${q}</summary><p>${a.replaceAll('@repo',repo)}</p></details>`).join('')}</div></section>
</main><footer><div class="wrap">${brand}<nav aria-label="Resources"><a href="${repo}">GitHub</a><a href="${repo}/releases">Releases</a><a href="${repo}/tree/main/docs">Documentation</a><a href="${base}llms.txt">llms.txt</a><a href="${repo}/issues">Report an issue</a><a href="${repo}/blob/main/LICENSE">App license</a><a href="${base}license.txt">Website license</a></nav>
<p class="fine">Better Stats by Nishant Bhandari. Adapted from <a href="https://github.com/exelban/stats">Stats</a> by Serhiy Mytrovtsiy.</p></div></footer></body></html>`);
await save('404.html',`${head}<title>Page not found — Better Stats</title><meta name="robots" content="noindex"></head><body><main class="wrap missing">${brand}<h1>Page not found</h1><a href="${base}">Back to Better Stats</a></main></body></html>`);
await save('sitemap.xml',`<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"><url><loc>${root}</loc></url></urlset>\n`);
if (base==='/') await save('robots.txt',`User-agent: *\nAllow: /\nSitemap: ${root}sitemap.xml\n`);
