/**
 * Mac App Store page of the editable macOS version: listing copy, screenshots,
 * app previews, build and review contact. Never submits for review.
 *
 *   ./upload-mac-store.sh --dry-run
 *   ./upload-mac-store.sh [--locale ko] [--only text|screenshots|previews|build]
 *
 * Copy comes from listings.mjs with the iPhone-only lines swapped (MAC_SWAPS).
 * Art (outside git): AVEditor/docs/store-promo/out/mac/<locale>/1.png … (2880×1800)
 * and preview.mp4 (1920×1080, ≤ 30 s); made by mac_shots.py / mac_preview.py.
 */
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { EDITABLE_STATES, ascFetch, ascListAll, requireAscEnv, resolveAppId, sleep, uploadAscAsset } from './lib/asc.mjs';
import listings from './listings.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ART = path.resolve(__dirname, '../../../docs/store-promo/out/mac');
const CONFIG = JSON.parse(fs.readFileSync(path.resolve(__dirname, '../app-config.json'), 'utf8'));
const PUBSPEC = fs.readFileSync(path.resolve(__dirname, '../../pubspec.yaml'), 'utf8');
const SCREEN_SLOT = 'APP_DESKTOP';
const SCREEN_SIZES = new Set(['1280x800', '1440x900', '2560x1600', '2880x1800']);
const PREVIEW_TYPE = 'DESKTOP';

/** iPhone-only lines → Mac wording (no Instagram/Facebook, no ads, file save). */
const MAC_SWAPS = {
  ko: [
    ['• 틱톡·인스타그램으로 공유\n• 기기 앨범에 저장', '• 틱톡으로 공유\n• 원하는 폴더에 파일로 저장'],
    ['• 데스크톱 없이 폰으로 편집을 끝내고 싶은 분', '• Mac 큰 화면에서 편하게 편집하고 싶은 분'],
    ['광고 시청, 크레딧 또는 구독', '크레딧 또는 구독'],
  ],
  'en-US': [
    ['• Share to TikTok and Instagram\n• Save to your photo library', '• Share to TikTok\n• Save as a file to any folder'],
    ['• People who want to finish edits without a computer', '• Anyone who likes editing on a big Mac screen'],
    ['by watching an ad, with credits or with a subscription', 'with credits or with a subscription'],
  ],
  ja: [
    ['• TikTok・Instagramに共有\n• 端末のアルバムに保存', '• TikTokに共有\n• 好きなフォルダにファイルで保存'],
    ['広告視聴、クレジット、またはサブスクリプション', 'クレジットまたはサブスクリプション'],
  ],
  'zh-Hans': [
    ['• 分享到 TikTok 和 Instagram\n• 保存到相册', '• 分享到 TikTok\n• 以文件保存到任意文件夹'],
    ['观看广告、积分或订阅', '积分或订阅'],
  ],
};

function macDescription(locale) {
  let text = listings[locale].description.trim();
  for (const [from, to] of MAC_SWAPS[locale] ?? []) {
    if (!text.includes(from)) throw new Error(`${locale}: description no longer has "${from.split('\n')[0]}"`);
    text = text.replace(from, to);
  }
  return text;
}

function parseArgs(argv) {
  const out = { dryRun: false, locale: null, only: null };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--dry-run') out.dryRun = true;
    else if (a === '--locale') out.locale = argv[++i];
    else if (a === '--only') out.only = argv[++i];
    else throw new Error(`Unknown option ${a}`);
  }
  if (out.only && !['text', 'screenshots', 'previews', 'build'].includes(out.only)) {
    throw new Error('--only takes text, screenshots, previews or build');
  }
  return out;
}

const md5 = (buf) => crypto.createHash('md5').update(buf).digest('hex');

function pngSize(file) {
  const b = fs.readFileSync(file);
  return `${b.readUInt32BE(16)}x${b.readUInt32BE(20)}`;
}

function artFor(locale) {
  const dir = path.join(ART, locale);
  if (!fs.existsSync(dir)) return { shots: [], preview: null };
  const shots = fs
    .readdirSync(dir)
    .filter((f) => /^\d+\.png$/.test(f))
    .sort((a, b) => parseInt(a, 10) - parseInt(b, 10))
    .slice(0, 10)
    .map((f) => path.join(dir, f));
  for (const f of shots) {
    if (!SCREEN_SIZES.has(pngSize(f))) throw new Error(`${f}: ${pngSize(f)} is not a Mac size`);
  }
  const preview = path.join(dir, 'preview.mp4');
  return { shots, preview: fs.existsSync(preview) ? preview : null };
}

async function waitState(token, kind, id) {
  for (let i = 0; i < 120; i++) {
    const json = await ascFetch(token, `/${kind}/${id}`);
    const st = json.data?.attributes?.assetDeliveryState?.state;
    if (st === 'COMPLETE') return;
    if (st === 'FAILED') throw new Error(`${kind} ${id} failed: ${JSON.stringify(json.data.attributes.assetDeliveryState.errors)}`);
    await sleep(2000);
  }
  console.warn(`  (still processing: ${kind} ${id})`);
}

async function uploadFile(token, kind, setRel, setId, file, extra = {}) {
  const buf = fs.readFileSync(file);
  const created = await ascFetch(token, `/${kind}`, {
    method: 'POST',
    body: {
      data: {
        type: kind,
        attributes: { fileName: path.basename(file), fileSize: buf.length, ...extra },
        relationships: { [setRel]: { data: { type: `${setRel}s`, id: setId } } },
      },
    },
  });
  await uploadAscAsset(buf, created.data.attributes.uploadOperations);
  await ascFetch(token, `/${kind}/${created.data.id}`, {
    method: 'PATCH',
    body: { data: { type: kind, id: created.data.id, attributes: { uploaded: true, sourceFileChecksum: md5(buf) } } },
  });
  await waitState(token, kind, created.data.id);
  return created.data.id;
}

async function ensureSet(token, loc, setsPath, kind, attr, value) {
  const sets = await ascListAll(token, `/appStoreVersionLocalizations/${loc.id}/${setsPath}?limit=50`);
  const found = sets.find((s) => s.attributes?.[attr] === value);
  if (found) return found;
  const created = await ascFetch(token, `/${kind}`, {
    method: 'POST',
    body: {
      data: {
        type: kind,
        attributes: { [attr]: value },
        relationships: { appStoreVersionLocalization: { data: { type: 'appStoreVersionLocalizations', id: loc.id } } },
      },
    },
  });
  return created.data;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const want = (part) => !args.only || args.only === part;
  let { token, bundleId } = requireAscEnv(__dirname);
  const appId = await resolveAppId(token, { bundleId });
  const versions = await ascListAll(token, `/apps/${appId}/appStoreVersions?filter[platform]=MAC_OS&limit=50`);
  const version = versions.find((v) => EDITABLE_STATES.has(v.attributes?.appStoreState));
  if (!version) throw new Error('No editable macOS version. Add one in App Store Connect first.');
  const versionName = PUBSPEC.match(/^version:\s*([\d.]+)/m)[1];
  console.log(`macOS version ${version.attributes.versionString} (${version.attributes.appStoreState}) → ${versionName}`);

  if (want('text') || want('build')) {
    const attrs = {};
    if (version.attributes.versionString !== versionName) attrs.versionString = versionName;
    if (version.attributes.copyright !== CONFIG.copyright) attrs.copyright = CONFIG.copyright;
    if (Object.keys(attrs).length) {
      console.log(`  version: ${JSON.stringify(attrs)}`);
      if (!args.dryRun) {
        await ascFetch(token, `/appStoreVersions/${version.id}`, {
          method: 'PATCH',
          body: { data: { type: 'appStoreVersions', id: version.id, attributes: attrs } },
        });
      }
    }
  }

  let locs = await ascListAll(token, `/appStoreVersions/${version.id}/appStoreVersionLocalizations?limit=50`);
  const locales = Object.keys(listings).filter((l) => !args.locale || l === args.locale);

  if (want('text')) {
    for (const locale of locales) {
      const l = listings[locale];
      const attrs = {
        description: macDescription(locale),
        keywords: l.keywords,
        promotionalText: l.promotionalText,
        supportUrl: CONFIG.supportUrl,
        marketingUrl: CONFIG.marketingUrl,
      };
      const loc = locs.find((x) => x.attributes?.locale === locale);
      console.log(`[${locale}] text: ${loc ? 'update' : 'create'} (description ${attrs.description.length} chars)`);
      if (args.dryRun) continue;
      if (loc) {
        await ascFetch(token, `/appStoreVersionLocalizations/${loc.id}`, {
          method: 'PATCH',
          body: { data: { type: 'appStoreVersionLocalizations', id: loc.id, attributes: attrs } },
        });
      } else {
        await ascFetch(token, '/appStoreVersionLocalizations', {
          method: 'POST',
          body: {
            data: {
              type: 'appStoreVersionLocalizations',
              attributes: { locale, ...attrs },
              relationships: { appStoreVersion: { data: { type: 'appStoreVersions', id: version.id } } },
            },
          },
        });
      }
    }
    locs = await ascListAll(token, `/appStoreVersions/${version.id}/appStoreVersionLocalizations?limit=50`);
  }

  for (const locale of locales) {
    if (!want('screenshots') && !want('previews')) break;
    const loc = locs.find((x) => x.attributes?.locale === locale);
    if (!loc) {
      console.log(`[${locale}] no localization yet — run text first`);
      continue;
    }
    ({ token } = requireAscEnv(__dirname));
    const { shots, preview } = artFor(locale);

    if (want('screenshots') && shots.length) {
      console.log(`[${locale}] ${SCREEN_SLOT}: ${shots.length} screenshots`);
      if (!args.dryRun) {
        const set = await ensureSet(token, loc, 'appScreenshotSets', 'appScreenshotSets', 'screenshotDisplayType', SCREEN_SLOT);
        for (const old of await ascListAll(token, `/appScreenshotSets/${set.id}/appScreenshots?limit=50`)) {
          await ascFetch(token, `/appScreenshots/${old.id}`, { method: 'DELETE' });
        }
        const ids = [];
        for (const f of shots) {
          process.stdout.write(`   ↑ ${path.basename(f)} … `);
          ids.push(await uploadFile(token, 'appScreenshots', 'appScreenshotSet', set.id, f));
          console.log('ok');
        }
        await ascFetch(token, `/appScreenshotSets/${set.id}/relationships/appScreenshots`, {
          method: 'PATCH',
          body: { data: ids.map((id) => ({ type: 'appScreenshots', id })) },
        });
      }
    }

    if (want('previews') && preview) {
      console.log(`[${locale}] ${PREVIEW_TYPE} preview: ${path.basename(preview)}`);
      if (!args.dryRun) {
        const set = await ensureSet(token, loc, 'appPreviewSets', 'appPreviewSets', 'previewType', PREVIEW_TYPE);
        for (const old of await ascListAll(token, `/appPreviewSets/${set.id}/appPreviews?limit=10`)) {
          await ascFetch(token, `/appPreviews/${old.id}`, { method: 'DELETE' });
        }
        process.stdout.write('   ↑ preview.mp4 … ');
        await uploadFile(token, 'appPreviews', 'appPreviewSet', set.id, preview, {
          mimeType: 'video/mp4',
          previewFrameTimeCode: '00:00:02:00',
        });
        console.log('ok');
      }
    }
  }

  if (want('build') && !args.locale) {
    ({ token } = requireAscEnv(__dirname));
    const builds = await ascListAll(
      token,
      `/builds?filter[app]=${appId}&filter[preReleaseVersion.platform]=MAC_OS` +
        `&filter[preReleaseVersion.version]=${versionName}&filter[processingState]=VALID&sort=-uploadedDate&limit=5`,
    );
    const build = builds[0];
    console.log(`build: ${build ? build.attributes.version : 'none VALID for ' + versionName}`);
    if (build && !args.dryRun) {
      await ascFetch(token, `/appStoreVersions/${version.id}/relationships/build`, {
        method: 'PATCH',
        body: { data: { type: 'builds', id: build.id } },
      });
    }

    const notesFile = path.join(__dirname, 'review-notes-mac.txt');
    const review = {
      contactFirstName: CONFIG.reviewContactFirstName,
      contactLastName: CONFIG.reviewContactLastName,
      contactEmail: CONFIG.reviewContactEmail,
      contactPhone: CONFIG.reviewContactPhone,
      demoAccountRequired: false,
      notes: fs.existsSync(notesFile) ? fs.readFileSync(notesFile, 'utf8').trim().slice(0, 4000) : '',
    };
    console.log('review contact: set');
    if (!args.dryRun) {
      let existing = null;
      try {
        existing = (await ascFetch(token, `/appStoreVersions/${version.id}/appStoreReviewDetail`)).data;
      } catch {
        existing = null;
      }
      if (existing) {
        await ascFetch(token, `/appStoreReviewDetails/${existing.id}`, {
          method: 'PATCH',
          body: { data: { type: 'appStoreReviewDetails', id: existing.id, attributes: review } },
        });
      } else {
        await ascFetch(token, '/appStoreReviewDetails', {
          method: 'POST',
          body: {
            data: {
              type: 'appStoreReviewDetails',
              attributes: review,
              relationships: { appStoreVersion: { data: { type: 'appStoreVersions', id: version.id } } },
            },
          },
        });
      }
    }
  }
  console.log(args.dryRun ? '\nDry run: nothing changed.' : '\nDone (not submitted for review).');
}

main().catch((e) => {
  console.error(String(e?.stack || e));
  process.exit(1);
});
