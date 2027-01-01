#!/usr/bin/env node
/**
 * Upload an AAB and put it on a testing track (closed testing = "alpha").
 *
 * A Play app that has never been published only accepts draft releases over
 * the API; --status draft (the default) works in both cases. Roll the draft
 * out in Play Console → Testing → Closed testing.
 */

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { createAndroidPublisher, readWhatsNew, requirePlayEnv } from './lib/play.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
/** Play refuses longer release notes. */
const MAX_NOTES_LENGTH = 500;
const CLIENT_DIR = path.resolve(__dirname, '../..');

function parseArgs(argv) {
  const args = {
    aab: path.join(CLIENT_DIR, 'build/app/outputs/bundle/release/app-release.aab'),
    track: 'alpha',
    status: 'draft',
    notes: null,
    dryRun: false,
    help: false,
  };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--aab') args.aab = path.resolve(argv[++i]);
    else if (a === '--track') args.track = argv[++i];
    else if (a === '--status') args.status = argv[++i];
    else if (a === '--notes') args.notes = path.resolve(argv[++i]);
    else if (a === '--dry-run') args.dryRun = true;
    else if (a === '--help' || a === '-h') args.help = true;
  }
  return args;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args.help) {
    console.log(`Usage: node upload-bundle.mjs [options]

Options:
  --aab FILE         Default: client/build/app/outputs/bundle/release/app-release.aab
  --track alpha      internal | alpha (closed) | beta (open) | production | custom track id
  --status draft     draft | completed
  --notes FILE       Release notes per locale (whats-new.json); default: none
  --dry-run          Show what would be uploaded
`);
    return;
  }
  if (!fs.existsSync(args.aab)) throw new Error(`AAB not found: ${args.aab}`);
  const { jsonPath, packageName } = requirePlayEnv(__dirname);
  const sizeMb = (fs.statSync(args.aab).size / 1024 / 1024).toFixed(1);

  console.log(`Package: ${packageName}`);
  console.log(`AAB:     ${args.aab} (${sizeMb} MB)`);
  console.log(`Track:   ${args.track} (status ${args.status})`);

  const releaseNotes = args.notes
    ? [...readWhatsNew(args.notes)].map(([language, text]) => ({ language, text }))
    : [];
  if (args.notes && releaseNotes.length === 0) throw new Error(`No release notes in ${args.notes}`);
  for (const { language, text } of releaseNotes) {
    console.log(`Notes:   ${language} (${text.length} characters)`);
    if (text.length > MAX_NOTES_LENGTH) {
      throw new Error(`${language} notes are over Play's ${MAX_NOTES_LENGTH} characters`);
    }
  }
  if (args.dryRun) return;

  const play = await createAndroidPublisher(jsonPath);
  const { data: edit } = await play.edits.insert({ packageName });
  const editId = edit.id;
  try {
    console.log('Uploading bundle…');
    const { data: bundle } = await play.edits.bundles.upload({
      packageName,
      editId,
      media: {
        mimeType: 'application/octet-stream',
        body: fs.createReadStream(args.aab),
      },
    });
    console.log(`Uploaded versionCode ${bundle.versionCode}`);

    await play.edits.tracks.update({
      packageName,
      editId,
      track: args.track,
      requestBody: {
        track: args.track,
        releases: [
          {
            versionCodes: [String(bundle.versionCode)],
            status: args.status,
            ...(releaseNotes.length > 0 && { releaseNotes }),
          },
        ],
      },
    });
    await play.edits.commit({ packageName, editId });
    console.log(`Done — versionCode ${bundle.versionCode} on ${args.track} (${args.status}).`);
  } catch (err) {
    await play.edits.delete({ packageName, editId }).catch(() => {});
    throw err;
  }
}

main().catch((err) => {
  const detail = err?.response?.data?.error?.message ?? err?.message ?? err;
  console.error(`upload-bundle failed: ${detail}`);
  process.exit(1);
});
