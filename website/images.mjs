import sharp from 'sharp';

// Draw a small, deterministic Mac desktop wallpaper. No runtime canvas or downloads.
function landscape() {
  let seed = 17;
  const rand = () => (seed = seed * 16807 % 2147483647) / 2147483647;
  let svg = `<svg xmlns="http://www.w3.org/2000/svg" width="1600" height="1280" viewBox="0 0 800 640">
    <defs><linearGradient id="sky" x2="0" y2="1">
    <stop stop-color="#548ffa"/><stop offset=".36" stop-color="#aadcfb"/><stop offset=".61" stop-color="#ffe6cc"/><stop offset=".72" stop-color="#ffac84"/></linearGradient>
    <radialGradient id="sun"><stop stop-color="#fff6d5"/><stop offset="1" stop-color="#ffe3b0" stop-opacity="0"/></radialGradient></defs>
    <path fill="url(#sky)" d="M0 0H800V640H0Z"/><circle cx="670" cy="376" r="228" fill="url(#sun)"/><circle cx="670" cy="376" r="31" fill="#fffaeb"/>`;
  function ridge(color, heights, rough, trees = 0) {
    let d = 'M0 640';
    function line(x, y, w, end) {
      if (w > 1) {
        const mid = (y + end) / 2 + (rand() - .5) * rough * Math.pow(w, .71);
        line(x, y, w/2, mid);
        line(x+w/2, mid, w/2, end);
      } else {
        d += `L${x.toFixed(1)} ${y.toFixed(1)}`;
        if (trees && rand() > .62) {
          const h = rand() * trees;
          d += `l${-h/7} 1 ${h/7} ${-h} ${h/7} ${h}`;
        }
      }
    }
    heights.slice(1).forEach((y,i) => line(i*100, heights[i], 100, y));
    svg += `<path fill="${color}" d="${d}L800 640Z"/>`;
  }
  ridge('#c2b6d5',[340,365,407,380,425,398,433,401,366],2);
  ridge('#8d9fda',[331,400,450,440,475,453,426,434,397],1.9);
  ridge('#607fd0',[405,421,480,458,514,492,457,426,346],1.6);
  ridge('#4267b8',[365,432,462,487,530,541,502,476,447],1.1,5);
  ridge('#234b93',[427,485,500,538,575,543,511,486,418],1,11);
  ridge('#14336a',[440,497,543,574,601,617,599,553,521],1,23);
  ridge('#091d45',[509,548,601,635,657,627,591,566,498],.9,55);
  return Buffer.from(svg+'</svg>');
}

export async function images(out) {
  const icon = sharp('../docs/app-icon.png');
  for (const size of [32,180,256]) await icon.clone().resize(size).toFile(`${out}/icon-${size}.png`);
  await icon.clone().resize(96).webp({quality:91}).toFile(`${out}/brand.webp`);
  await sharp(landscape()).resize(1200).webp({quality:87}).toFile(`${out}/mountains.webp`);
  const sizes = {};
  // Pixel bounds of individual sample panels in docs/screenshots/popup-showcase.webp.
  const crops = {
    cpu:[874,156,496,934], gpu:[874,1132,496,508], ram:[1418,140,496,1155],
    network:[1963,226,495,945], disk:[186,1175,527,484], sensors:[2507,91,494,904],
    battery:[1963,1212,495,323], bluetooth:[1418,1337,496,298], clock:[2507,1037,494,640]
  };
  for (const name of ['combined-summary','dashboard','widget-settings','module-settings',...Object.keys(crops)]) {
    const crop = crops[name];
    const image = sharp(`../docs/screenshots/${crop ? 'popup-showcase.webp' : name+'.png'}`);
    if (crop) {
      const [left,top,width,height] = crop;
      image.extract({left,top,width,height});
    } else image.resize({width:1250,withoutEnlargement:true});
    const options = name === 'combined-summary' ? {lossless:true} : {quality:94};
    sizes[name] = await image.webp(options).toFile(`${out}/${name}.webp`);
  }
  return sizes;
}
