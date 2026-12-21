import { modules, questions } from './content.mjs';

// Public site copy only. Do not bundle the application or its source tree.
export function discovery({root, repo, description, download, profiles, conditions, installation}) {
  const intro = `# Better Stats

> ${description} Requires macOS 12 Monterey or later.

By Nishant Bhandari, adapted from [Stats](https://github.com/exelban/stats) by Serhiy Mytrovtsiy. The [website](${root}license.txt) is MIT-licensed. The current [application license](${repo}/blob/main/LICENSE) is MITNAI-1.0, not standard MIT. Earlier releases retain their bundled terms.`;
  const index = `${intro}

## Product

- [Official website](${root}): Overview and real screenshots with sample readings.
- [Full website guide](${root}llms-full.txt): Features, measurements, installation and FAQs in Markdown.
- [Features](${root}#features): Nine monitoring modules, widgets, popups and dashboard.
- [Installation](${root}#install): Universal disk image and first-launch information.
- [Latest release](${download}): Download the universal DMG under Assets.
- [Frequently asked questions](${root}#faq): Compatibility, licensing and common tasks.

## Evidence and support

- [Better Stats vs. Stats](${root}#performance): Matched menu bar benchmarks on one M1 Pro, not a general guarantee.
- [Benchmark report](${repo}/blob/main/docs/benchmark.md): Versions, methodology, individual trials and limitations.
- [Documentation](${repo}/tree/main/docs): Feature coverage, architecture and release process.
- [Issue tracker](${repo}/issues): Report problems and request features.
`;
  // Convert the limited inline markup used by our installation and FAQ copy.
  const markdown = text => text.replaceAll('@repo',repo)
    .replace(/<a href="([^"]+)">([^<]+)<\/a>/g,(_,href,label)=>`[${label}](${new URL(href,root)})`)
    .replace(/<\/?strong>/g,'**').replaceAll('&amp;','&');
  const full = `${intro}

[Official website](${root}) · [Latest release](${download}) · [Documentation](${repo}/tree/main/docs)

## Installation

${installation.map((line,i)=>i<3 ? `${i+1}. ${markdown(line)}` : `\n${markdown(line)}`).join('\n')}

## Features

${modules.map(([id,label,,copy])=>`### [${label}](${root}#${id})\n\n${copy}`).join('\n\n')}

## Better Stats vs. Stats

${profiles.map(([label,...metrics])=>`### ${markdown(label)}\n\n${metrics.map(([name,unit,better,stats,saving])=>`- ${name}: Better Stats ${better}${unit}; Stats ${stats}${unit} (${saving}% less for Better Stats).`).join('\n')}`).join('\n\n')}

${conditions.join('\n\n')}

[Full methodology and trials](${repo}/blob/main/docs/benchmark.md)

## Frequently asked questions

${questions.map(([q,a])=>`### ${q}\n\n${markdown(a)}`).join('\n\n')}

[Report an issue](${repo}/issues)
`;
  return {index, full};
}
