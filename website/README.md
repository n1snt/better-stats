# Better Stats website

Node 24, npm and Python 3 are enough to preview. From the repository root:

```sh
cd website
npm ci
npm run build && npm test
mkdir -p node_modules/preview
ln -sfn ../../dist node_modules/preview/better-stats
python3 -m http.server 8080 --bind 127.0.0.1 --directory node_modules/preview
```

Open http://127.0.0.1:8080/better-stats/. Rebuild after edits and refresh. The local server does not map missing URLs to the custom error page; visit `/better-stats/404.html` directly. Only `dist/` is published.

## Publish

1. In repository Settings → Pages → Build and deployment choose **GitHub Actions**. Allow the official actions in `.github/workflows/pages.yml` and, if deployment protection is enabled, allow `main` to deploy to `github-pages`.
2. Merge the website and workflow into `main`. Pushes changing the website, workflow, app icon, screenshots or benchmark automatically build, test and deploy. To retry or publish a configuration change, use Actions → Website → Run workflow on `main`. No PAT, app build or release tag is needed.
3. Check the job's deployment URL, download destination, social image, sitemap and a nonexistent URL (HTTP 404). Repeat Lighthouse against the deployed site; local HTTP lacks Pages caching and compression.
4. For a custom domain, verify domain ownership and configure DNS and HTTPS in Pages. Set the repository Actions variable `SITE_URL` to the full canonical URL, including a trailing slash, and redeploy. Root deployments emit `robots.txt`; project paths cannot set the host-wide file. Update search properties after a move.

## Maintain

- `build.mjs` generates the two HTML files, URLs, JSON-LD and sitemap. Keep the release link on `releases/latest`: the universal DMG filename changes by version. Revisit signing and installation copy if `docs/releases.md` changes.
- `discovery.mjs` generates [llms.txt](https://n1snt.github.io/better-stats/llms.txt) and [llms-full.txt](https://n1snt.github.io/better-stats/llms-full.txt) from the same public site copy, not application code. The homepage links both under the project path. These optional Markdown files do not grant additional rights or guarantee indexing by any service. Project Pages cannot publish them at the host root.
- `content.mjs` contains feature panels and FAQs. All text ships in HTML. `gallery.js` enhances ordinary anchor links. `style.css` uses system fonts and appearance preferences. No third-party browser runtime, analytics or cookies.
- `images.mjs` uses Sharp at build time for the icon, illustrated wallpaper and screenshots. If the README collage changes, adjust the crop bounds in source pixels. Check each panel at phone and desktop sizes. Replace `share.jpg` with a 1200×630 composition if branding or the combined summary changes.
- Read `docs/benchmark.md` before editing charts. Update the four `plot` calls, headline, FAQ, units, versions, conditions and exceptions together. Do not recompute savings from rounded display values. `npm test` checks the displayed pairs against the report, not the interpretation.
- Before publishing, verify the current license matches the footer, FAQ, product claims and JSON-LD. Keep original Stats attribution and third-party notices. Review benchmark and license changes with the maintainer.

## Search launch

Add `https://n1snt.github.io/better-stats/` as a URL-prefix property in Search Console. Verify with the provided HTML meta tag in the homepage head, redeploy, then submit `sitemap.xml` and inspect the homepage to request indexing. In Bing Webmaster Tools import the verified Search Console property, or verify separately with Bing's meta tag. Check that the sitemap was imported or submit its absolute URL. Leave verification tags in place. No verification values are shipped by default.

Link the live site from the repository About field and release notes. Follow real query impressions and support questions before adding standalone guides. Give new pages their own canonical URLs, internal links and sitemap entries. Do not turn the existing feature panels into near-duplicate search pages.
