/**
 * Replace the iPhone screenshots, search-result image and product page header
 * of the editable App Store version.
 *
 *   ./upload-screenshots.sh --dry-run          # show what would change
 *   ./upload-screenshots.sh                    # upload every locale folder
 *   ./upload-screenshots.sh --locale ko        # one locale
 *   ./upload-screenshots.sh --version 1.0.8
 *   ./upload-screenshots.sh --only screenshots # 1.png, 2.png … only
 *   ./upload-screenshots.sh --only assets      # search.png + header.png only
 *
 * Folder rule (shared by every app): AVEditor/docs/store-promo/out/ios/<locale>/
 * holds 1.png, 2.png … in store order (<locale> = App Store code: ko, en-US,
 * ja, zh-Hans …). The App Store slot comes from the image size, so any of
 * the sizes below works; other iPhone slots of that locale are cleared so
 * stale shots don't show on larger phones.
 *
 * The same folder may hold two creative assets (no alpha):
 *   search.png  3:2, 1920×1280 – 3840×2560   App Store search result
 *   header.png  3840×1646                    product page header
 * They go to the app's asset library and are then placed on the locale. An
 * image that is already in the library (same content) is reused.
 */
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  EDITABLE_STATES,
  ascFetch,
  ascListAll,
  requireAscEnv,
  resolveAppId,
  resolveIosVersion,
  sleep,
  uploadAscAsset,
} from './lib/asc.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
// Store art lives outside git (it is large): AVEditor/docs/store-promo.
const ART = path.resolve(__dirname, '../../../docs/store-promo/out/ios');
const MAX = 10;

/** Portrait pixel size → App Store screenshot slot. */
const SLOT_BY_SIZE = {
  '1320x2868': 'APP_IPHONE_67', // 6.9"
  '1290x2796': 'APP_IPHONE_67', // 6.7"
  '1242x2688': 'APP_IPHONE_65', // 6.5"
  '1284x2778': 'APP_IPHONE_65',
  '1206x2622': 'APP_IPHONE_61', // 6.3"
  '1179x2556': 'APP_IPHONE_61', // 6.1"
  '1170x2532': 'APP_IPHONE_61',
  '1242x2208': 'APP_IPHONE_55', // 5.5"
};
const IPHONE_SLOTS = new Set(['APP_IPHONE_67', 'APP_IPHONE_65', 'APP_IPHONE_61', 'APP_IPHONE_58', 'APP_IPHONE_55', 'APP_IPHONE_47', 'APP_IPHONE_40', 'APP_IPHONE_35']);

function pngSize(file) {
  const b = fs.readFileSync(file);
  if (b.toString('ascii', 1, 4) !== 'PNG') throw new Error(`not a PNG: ${file}`);
  return `${b.readUInt32BE(16)}x${b.readUInt32BE(20)}`;
}

/** Numbered PNGs (1.png, 2.png …) of a locale folder, in order, with their slot. */
function shotsFor(locale) {
  const dir = path.join(ART, locale);
  if (!fs.existsSync(dir)) return { files: [], slot: null };
  const files = fs
    .readdirSync(dir)
    .filter((f) => /^\d+\.png$/i.test(f))
    .sort((a, b) => parseInt(a, 10) - parseInt(b, 10))
    .slice(0, MAX)
    .map((f) => path.join(dir, f));
  const sizes = [...new Set(files.map(pngSize))];
  if (sizes.length > 1) throw new Error(`${locale}: mixed sizes ${sizes.join(', ')}`);
  const slot = sizes[0] ? SLOT_BY_SIZE[sizes[0]] : null;
  if (sizes[0] && !slot) throw new Error(`${locale}: unsupported size ${sizes[0]}`);
  return { files, slot, size: sizes[0] };
}

/** Creative assets: file → placement. One of each per locale. */
const CREATIVE = [
  {
    file: 'search.png',
    placementType: 'APP_STORE_SEARCH_RESULTS_ASSET',
    fits: (w, h) => w * 2 === h * 3 && w >= 1920 && w <= 3840,
    want: '3:2, 1920x1280 to 3840x2560',
  },
  {
    file: 'header.png',
    placementType: 'PRODUCT_PAGE_HEADER_ASSET',
    fits: (w, h) => w === 3840 && h === 1646,
    want: '3840x1646',
  },
];
const PLACEMENT_GROUP = 'DEFAULT_PROFILE';
/** Library states in which an image can be placed. */
const PLACEABLE = new Set([
  'COMPLETE', 'PREPARE_FOR_SUBMISSION', 'READY_FOR_REVIEW', 'WAITING_FOR_REVIEW',
  'IN_REVIEW', 'ACCEPTED', 'APPROVED',
]);

function creativeFor(locale) {
  return CREATIVE.map((spec) => ({ ...spec, path: path.join(ART, locale, spec.file) }))
    .filter((c) => fs.existsSync(c.path))
    .map((c) => {
      const size = pngSize(c.path);
      const [w, h] = size.split('x').map(Number);
      if (!c.fits(w, h)) throw new Error(`${locale}/${c.file}: ${size}, needs ${c.want}`);
      // PNG colour type 4 and 6 carry alpha, which the store rejects.
      if ([4, 6].includes(fs.readFileSync(c.path)[25])) {
        throw new Error(`${locale}/${c.file}: has transparency`);
      }
      const buf = fs.readFileSync(c.path);
      const hash = crypto.createHash('md5').update(buf).digest('hex').slice(0, 10);
      const base = c.file.replace('.png', '');
      return { ...c, size, buf, referenceName: `${base}-${locale}-${hash}` };
    });
}

async function waitPlaceable(token, id) {
  let state;
  for (let i = 0; i < 80; i++) {
    const { data } = await ascFetch(token, `/appAssetLibraryImages/${id}`);
    state = data.attributes?.state;
    if (PLACEABLE.has(state)) return;
    if (state === 'FAILED' || state === 'REJECTED' || state === 'ARCHIVED') {
      throw new Error(`image ${id} ${state}: ${JSON.stringify(data.attributes.stateDetails)}`);
    }
    await sleep(1500);
  }
  throw new Error(`image ${id} still ${state}; run again later with --only assets`);
}

async function uploadLibraryImage(token, libraryId, asset) {
  const created = await ascFetch(token, '/appAssetLibraryImages', {
    method: 'POST',
    body: {
      data: {
        type: 'appAssetLibraryImages',
        attributes: {
          category: 'CREATIVE_ASSETS',
          fileName: `${asset.referenceName}.png`,
          fileSize: asset.buf.length,
          referenceName: asset.referenceName,
        },
        relationships: {
          assetLibrary: { data: { type: 'appAssetLibraries', id: libraryId } },
        },
      },
    },
  });
  const image = created.data;
  await uploadAscAsset(asset.buf, image.attributes.uploadOperations);
  await ascFetch(token, `/appAssetLibraryImages/${image.id}`, {
    method: 'PATCH',
    body: {
      data: { type: 'appAssetLibraryImages', id: image.id, attributes: { uploaded: true } },
    },
  });
  return image.id;
}

async function syncCreative(token, library, loc, locale, dryRun) {
  for (const asset of creativeFor(locale)) {
    const placed = await ascListAll(
      token,
      `/appStoreVersionLocalizations/${loc.id}/placements` +
        `?filter[placementType]=${asset.placementType}&include=image&limit=50`,
    );
    const inLibrary = library.images.find(
      (i) =>
        i.attributes?.referenceName === asset.referenceName &&
        !['FAILED', 'REJECTED', 'ARCHIVED', 'AWAITING_UPLOAD'].includes(i.attributes?.state),
    );
    const current = placed.some(
      (p) => inLibrary && p.relationships?.image?.data?.id === inLibrary.id,
    );
    const what = current
      ? 'already up to date'
      : `${placed.length} now → 1 new${inLibrary ? ' (image already in library)' : ''}`;
    console.log(`[${locale}] ${asset.file} (${asset.size}) ${asset.placementType}: ${what}`);
    if (dryRun || current) continue;

    process.stdout.write(`   ↑ ${asset.file} … `);
    const imageId = inLibrary?.id ?? (await uploadLibraryImage(token, library.id, asset));
    await waitPlaceable(token, imageId);
    // Only one placement per type is allowed, so the old one goes first. The
    // old image itself stays in the library.
    for (const p of placed) {
      await ascFetch(token, `/appAssetLibraryPlacements/${p.id}`, { method: 'DELETE' });
    }
    await ascFetch(token, '/appAssetLibraryPlacements', {
      method: 'POST',
      body: {
        data: {
          type: 'appAssetLibraryPlacements',
          attributes: {
            placementType: asset.placementType,
            placementGroup: PLACEMENT_GROUP,
          },
          relationships: {
            image: { data: { type: 'appAssetLibraryImages', id: imageId } },
            appStoreVersionLocalization: {
              data: { type: 'appStoreVersionLocalizations', id: loc.id },
            },
          },
        },
      },
    });
    console.log('ok');
  }
}

function parseArgs(argv) {
  const out = { dryRun: false, locale: null, version: null, only: null };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--dry-run') out.dryRun = true;
    else if (a === '--locale') out.locale = argv[++i];
    else if (a === '--version') out.version = argv[++i];
    else if (a === '--only') out.only = argv[++i];
    else throw new Error(`Unknown option ${a}`);
  }
  if (out.only && !['screenshots', 'assets'].includes(out.only)) {
    throw new Error('--only takes screenshots or assets');
  }
  return out;
}

async function waitDelivered(token, id) {
  for (let i = 0; i < 40; i++) {
    const json = await ascFetch(token, `/appScreenshots/${id}`);
    const state = json.data?.attributes?.assetDeliveryState?.state;
    if (state === 'COMPLETE') return;
    if (state === 'FAILED') {
      throw new Error(
        `screenshot ${id} failed: ${JSON.stringify(json.data.attributes.assetDeliveryState.errors)}`,
      );
    }
    await sleep(1500);
  }
  console.warn(`  (still processing: ${id})`);
}

async function uploadOne(token, setId, file) {
  const buf = fs.readFileSync(file);
  const created = await ascFetch(token, '/appScreenshots', {
    method: 'POST',
    body: {
      data: {
        type: 'appScreenshots',
        attributes: { fileName: path.basename(file), fileSize: buf.length },
        relationships: { appScreenshotSet: { data: { type: 'appScreenshotSets', id: setId } } },
      },
    },
  });
  const shot = created.data;
  await uploadAscAsset(buf, shot.attributes.uploadOperations);
  await ascFetch(token, `/appScreenshots/${shot.id}`, {
    method: 'PATCH',
    body: {
      data: {
        type: 'appScreenshots',
        id: shot.id,
        attributes: {
          uploaded: true,
          sourceFileChecksum: crypto.createHash('md5').update(buf).digest('hex'),
        },
      },
    },
  });
  await waitDelivered(token, shot.id);
  return shot.id;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const env = requireAscEnv(__dirname);
  const { appId: envAppId, bundleId } = env;
  let { token } = env;
  const appId = await resolveAppId(token, { appId: envAppId, bundleId });
  const version = await resolveIosVersion(token, appId, args.version);
  const state = version.attributes?.appStoreState;
  console.log(`Version ${version.attributes?.versionString} (${state})`);
  if (!EDITABLE_STATES.has(state)) {
    throw new Error(
      `Version is not editable (${state}). Create the next version in App Store Connect first.`,
    );
  }

  const locs = await ascListAll(
    token,
    `/appStoreVersions/${version.id}/appStoreVersionLocalizations?limit=50`,
  );
  if (args.locale && !locs.some((l) => l.attributes?.locale === args.locale)) {
    throw new Error(`Version has no locale ${args.locale}`);
  }
  if (args.only !== 'screenshots') {
    const lib = await ascFetch(token, `/apps/${appId}/assetLibrary`);
    const library = {
      id: lib.data.id,
      images: await ascListAll(
        token,
        `/appAssetLibraries/${lib.data.id}/images?filter[category]=CREATIVE_ASSETS&limit=200`,
      ),
    };
    for (const loc of locs) {
      const locale = loc.attributes?.locale;
      if (args.locale && args.locale !== locale) continue;
      await syncCreative(token, library, loc, locale, args.dryRun);
    }
  }
  if (args.only === 'assets') {
    console.log(args.dryRun ? '\nDry run: nothing changed.' : '\nDone.');
    return;
  }
  for (const loc of locs) {
    const locale = loc.attributes?.locale;
    if (args.locale && args.locale !== locale) continue;
    // A token lasts 15 minutes; take a new one per locale.
    ({ token } = requireAscEnv(__dirname));
    const { files, slot, size } = shotsFor(locale);
    if (files.length === 0) {
      console.log(`\n[${locale}] no out/ios/${locale}/ folder — skipped`);
      continue;
    }

    const sets = await ascListAll(
      token,
      `/appStoreVersionLocalizations/${loc.id}/appScreenshotSets?limit=50`,
    );
    let set = sets.find((s) => s.attributes?.screenshotDisplayType === slot);
    const existing = set
      ? await ascListAll(token, `/appScreenshotSets/${set.id}/appScreenshots?limit=50`)
      : [];
    const stale = sets.filter(
      (s) => s !== set && IPHONE_SLOTS.has(s.attributes?.screenshotDisplayType),
    );
    console.log(
      `\n[${locale}] ${slot} (${size}): ${existing.length} now → ${files.length} new` +
        (set ? '' : ' (slot will be created)'),
    );
    for (const f of files) console.log(`   ${path.relative(ART, f)}`);
    for (const s of stale) {
      console.log(`   clear other slot ${s.attributes.screenshotDisplayType}`);
    }
    if (args.dryRun) continue;

    for (const s of stale) {
      await ascFetch(token, `/appScreenshotSets/${s.id}`, { method: 'DELETE' });
    }
    if (!set) {
      const created = await ascFetch(token, '/appScreenshotSets', {
        method: 'POST',
        body: {
          data: {
            type: 'appScreenshotSets',
            attributes: { screenshotDisplayType: slot },
            relationships: {
              appStoreVersionLocalization: {
                data: { type: 'appStoreVersionLocalizations', id: loc.id },
              },
            },
          },
        },
      });
      set = created.data;
    }
    for (const old of existing) {
      await ascFetch(token, `/appScreenshots/${old.id}`, { method: 'DELETE' });
    }
    const ids = [];
    for (const f of files) {
      process.stdout.write(`   ↑ ${path.basename(f)} … `);
      ids.push(await uploadOne(token, set.id, f));
      console.log('ok');
    }
    // Keep the file order.
    await ascFetch(token, `/appScreenshotSets/${set.id}/relationships/appScreenshots`, {
      method: 'PATCH',
      body: { data: ids.map((id) => ({ type: 'appScreenshots', id })) },
    });
  }
  console.log(args.dryRun ? '\nDry run: nothing changed.' : '\nDone.');
}

main().catch((e) => {
  console.error(String(e?.stack || e));
  process.exit(1);
});
