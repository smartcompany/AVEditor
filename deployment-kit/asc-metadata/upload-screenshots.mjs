/**
 * Replace the iPhone screenshots of the editable App Store version.
 *
 *   ./upload-screenshots.sh --dry-run          # show what would change
 *   ./upload-screenshots.sh                    # upload every locale folder
 *   ./upload-screenshots.sh --locale ko        # one locale
 *   ./upload-screenshots.sh --version 1.0.8
 *
 * Folder rule (shared by every app): AVEditor/docs/store-promo/out/ios/<locale>/
 * holds 1.png, 2.png … in store order (<locale> = App Store code: ko, en-US,
 * ja, zh-Hans …). The App Store slot comes from the image size, so any of
 * the sizes below works; other iPhone slots of that locale are cleared so
 * stale shots don't show on larger phones.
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

function parseArgs(argv) {
  const out = { dryRun: false, locale: null, version: null };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--dry-run') out.dryRun = true;
    else if (a === '--locale') out.locale = argv[++i];
    else if (a === '--version') out.version = argv[++i];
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
  const { token, appId: envAppId, bundleId } = requireAscEnv(__dirname);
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
  for (const loc of locs) {
    const locale = loc.attributes?.locale;
    if (args.locale && args.locale !== locale) continue;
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
