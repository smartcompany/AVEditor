#!/usr/bin/env node
/**
 * Upload Google Play store listing + app contact details via Android Publisher API.
 *
 * Listings: title, shortDescription, fullDescription (per locale)
 * Details:  defaultLanguage, contactWebsite, contactEmail, contactPhone
 * Images:   icon (512×512) and featureGraphic (1024×500) from ./images/, per locale
 *
 * Privacy policy URL is NOT available via this API — set manually in Play Console
 * (App content → Privacy policy). URL is printed from app-config.json as a reminder.
 */

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  buildAppDetails,
  loadStoreConfig,
  printPrivacyPolicyReminder,
} from './lib/store-config.mjs';
import {
  createAndroidPublisher,
  loadListings,
  requirePlayEnv,
  withEdit,
} from './lib/play.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

const LISTING_FIELDS = ['title', 'shortDescription', 'fullDescription', 'video'];
const ALL_FIELDS = [...LISTING_FIELDS, 'details', 'images'];

/** Play image type → file in ./images/. Missing files are skipped. */
const IMAGE_FILES = {
  icon: 'icon.png',
  featureGraphic: 'feature-graphic.png',
};

/**
 * Store art lives outside git: AVEditor/docs/store-promo/out/play/<locale>/
 * holds numbered PNGs (1.png, 2.png …) uploaded in that order. Folder names
 * plus feature.png (feature graphic, 1024×500). Folder names
 * use the App Store locale codes (ko, en-US, ja, zh-Hans), mapped from the
 * Play ones below. Falls back to ./images/phone-screenshots[/<play locale>].
 */
const STORE_ART = path.resolve(__dirname, '../../../docs/store-promo/out/play');
const ART_LOCALE = { 'ko-KR': 'ko', 'en-US': 'en-US', 'ja-JP': 'ja', 'zh-CN': 'zh-Hans' };
const IMAGE_DIRS = {
  phoneScreenshots: 'phone-screenshots',
};

/** [{ imageType, files }] — each type is replaced as a whole. */
function imageUploads(locale) {
  const uploads = [];
  for (const [imageType, file] of Object.entries(IMAGE_FILES)) {
    const own =
      imageType === 'featureGraphic' && ART_LOCALE[locale]
        ? path.join(STORE_ART, ART_LOCALE[locale], 'feature.png')
        : null;
    const full =
      own && fs.existsSync(own) ? own : path.join(__dirname, 'images', file);
    if (fs.existsSync(full)) uploads.push({ imageType, files: [full] });
  }
  for (const [imageType, dir] of Object.entries(IMAGE_DIRS)) {
    const base = path.join(__dirname, 'images', dir);
    const art =
      imageType === 'phoneScreenshots' && locale && ART_LOCALE[locale]
        ? path.join(STORE_ART, ART_LOCALE[locale])
        : null;
    const own = locale ? path.join(base, locale) : null;
    const full =
      art && fs.existsSync(art) ? art : own && fs.existsSync(own) ? own : base;
    if (!fs.existsSync(full)) continue;
    const files = fs
      .readdirSync(full)
      .filter((name) => name.toLowerCase().endsWith('.png') && name !== 'feature.png')
      .sort((a, b) => a.localeCompare(b, undefined, { numeric: true }))
      .map((name) => path.join(full, name));
    if (files.length > 0) uploads.push({ imageType, files });
  }
  return uploads;
}

function parseArgs(argv) {
  const args = {
    dryRun: false,
    listingsFile: path.join(__dirname, 'listings.mjs'),
    only: new Set(ALL_FIELDS),
    locale: null,
    help: false,
  };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--dry-run') args.dryRun = true;
    else if (a === '--listings') args.listingsFile = path.resolve(argv[++i]);
    else if (a === '--locale') args.locale = argv[++i];
    else if (a === '--only') {
      args.only = new Set(
        argv[++i]
          .split(',')
          .map((s) => s.trim())
          .filter(Boolean),
      );
    } else if (a === '--help' || a === '-h') args.help = true;
  }
  return args;
}

function pickListing(entry, only) {
  const out = {};
  for (const key of LISTING_FIELDS) {
    if (!only.has(key)) continue;
    const v = entry[key];
    if (v != null && String(v).trim() !== '') {
      out[key] = String(v).trim();
    }
  }
  return out;
}

function wantsListings(only) {
  return LISTING_FIELDS.some((f) => only.has(f));
}

function wantsDetails(only) {
  return only.has('details');
}

function wantsImages(only) {
  return only.has('images');
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args.help) {
    console.log(`Usage: node update-metadata.mjs [options]

Options:
  --dry-run              Preview only
  --listings FILE        Default: ./listings.mjs
  --locale ko-KR         Only this Play locale
  --only title,shortDescription,fullDescription,video,details,images

Fields:
  title, shortDescription, fullDescription, video  Per-locale store listing (API)
  details                                   contactWebsite/email/phone + defaultLanguage (API)
  images                                    images/icon.png, images/feature-graphic.png,
                                            images/phone-screenshots/*.png (API, replaces)
  privacyPolicyUrl                          NOT via API — printed for manual Play Console setup
`);
    process.exit(0);
  }

  for (const f of args.only) {
    if (!ALL_FIELDS.includes(f)) {
      throw new Error(`Unknown field: ${f}. Valid: ${ALL_FIELDS.join(', ')}`);
    }
  }

  const storeConfig = loadStoreConfig(__dirname);
  const appDetails = buildAppDetails(storeConfig);
  const listings = await loadListings(args.listingsFile);
  if (args.locale && !listings[args.locale]) {
    throw new Error(`Unknown locale: ${args.locale}. Valid: ${Object.keys(listings).join(', ')}`);
  }
  const locales = args.locale ? [args.locale] : Object.keys(listings).sort();

  if (args.dryRun) {
    console.log(`Package: ${process.env.PLAY_PACKAGE_NAME || 'com.smartcompany.aveditor'}`);
    console.log(`Locales: ${locales.join(', ')}`);
    console.log(`Listing fields: ${LISTING_FIELDS.filter((f) => args.only.has(f)).join(', ') || '(none)'}`);
    console.log(`Details: ${wantsDetails(args.only) ? 'yes' : 'no'}\n`);

    if (wantsListings(args.only)) {
      for (const locale of locales) {
        const body = pickListing(listings[locale], args.only);
        console.log(`=== listing ${locale} ===`);
        for (const [k, v] of Object.entries(body)) {
          const preview = v.length > 100 ? `${v.slice(0, 100)}…` : v;
          console.log(`  ${k}: ${preview}`);
        }
      }
    }

    if (wantsDetails(args.only)) {
      console.log('\n=== app details (edits.details) ===');
      for (const [k, v] of Object.entries(appDetails)) {
        console.log(`  ${k}: ${v}`);
      }
    }

    if (wantsImages(args.only)) {
      console.log('\n=== images (edits.images) ===');
      for (const locale of locales) {
        for (const { imageType, files } of imageUploads(locale)) {
          const dir = path.relative(path.join(__dirname, 'images'), path.dirname(files[0]));
          console.log(`  ${locale} ${imageType} (${files.length}) from ${dir}/`);
        }
      }
    }

    printPrivacyPolicyReminder(storeConfig.privacyUrl);
    return;
  }

  const { jsonPath, packageName } = requirePlayEnv(__dirname);

  console.log(`Package: ${packageName}`);
  console.log(`Service account: ${jsonPath}`);
  console.log(`Locales: ${locales.join(', ')}`);
  console.log(
    `Fields: ${[...args.only].filter((f) => f !== 'details').join(', ')}${wantsDetails(args.only) ? ', details' : ''}\n`,
  );

  const androidpublisher = await createAndroidPublisher(jsonPath);

  await withEdit(androidpublisher, packageName, async (editId) => {
    if (wantsListings(args.only)) {
      for (const locale of locales) {
        const requestBody = pickListing(listings[locale], args.only);
        if (Object.keys(requestBody).length === 0) continue;
        console.log(`Updating listing ${locale}…`);
        // `update` replaces the whole listing: with --only it would clear the
        // fields left out, `patch` keeps them.
        const whole = LISTING_FIELDS.every((field) => requestBody[field]);
        await androidpublisher.edits.listings[whole ? 'update' : 'patch']({
          editId,
          packageName,
          language: locale,
          requestBody,
        });
        console.log(`✓ listing ${locale}`);
      }
    }

    if (wantsDetails(args.only)) {
      console.log('Updating app details (contact / default language)…');
      await androidpublisher.edits.details.update({
        editId,
        packageName,
        requestBody: appDetails,
      });
      console.log('✓ app details');
    }

    if (wantsImages(args.only)) {
      for (const locale of locales) {
        for (const { imageType, files } of imageUploads(locale)) {
          await androidpublisher.edits.images.deleteall({
            editId,
            packageName,
            language: locale,
            imageType,
          });
          for (const file of files) {
            await androidpublisher.edits.images.upload({
              editId,
              packageName,
              language: locale,
              imageType,
              media: { mimeType: 'image/png', body: fs.createReadStream(file) },
            });
          }
          console.log(`✓ ${imageType} ${locale} (${files.length})`);
        }
      }
    }
  });

  console.log('\nDone — changes committed.');
  printPrivacyPolicyReminder(storeConfig.privacyUrl);
}

main().catch((err) => {
  console.error(err.message || err);
  if (err.code === 'PLAY_PACKAGE_NOT_FOUND') {
    console.error(
      '\nCreate the app in Google Play Console first, upload the first AAB, then rerun metadata upload.',
    );
    process.exit(2);
  }
  process.exit(1);
});
