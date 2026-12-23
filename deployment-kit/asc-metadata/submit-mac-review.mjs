/**
 * Submit the editable macOS (default) or iOS version for App Review.
 *
 *   ./submit-mac-review.sh --dry-run   # show the version and its build
 *   ./submit-mac-review.sh             # create a review submission and submit
 *   ./submit-ios-review.sh             # same for iOS (--platform IOS)
 *   ./submit-ios-review.sh --latest-build  # attach the newest VALID build first
 *
 * With no build on the version, the newest VALID build uploaded for that
 * version string is attached first.
 */
import { fileURLToPath } from 'node:url';
import path from 'node:path';

import { EDITABLE_STATES, ascFetch, ascListAll, requireAscEnv, resolveAppId } from './lib/asc.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PLATFORMS = new Set(['MAC_OS', 'IOS']);

async function main() {
  const dryRun = process.argv.includes('--dry-run');
  const at = process.argv.indexOf('--platform');
  const PLATFORM = at >= 0 ? process.argv[at + 1] : 'MAC_OS';
  if (!PLATFORMS.has(PLATFORM)) throw new Error(`Unknown --platform ${PLATFORM}`);
  const { token, bundleId } = requireAscEnv(__dirname);
  const appId = await resolveAppId(token, { bundleId });
  const versions = await ascListAll(token, `/apps/${appId}/appStoreVersions?filter[platform]=${PLATFORM}&limit=50`);
  const version = versions.find((v) => EDITABLE_STATES.has(v.attributes?.appStoreState));
  if (!version) throw new Error(`No editable ${PLATFORM} version.`);
  let build = (await ascFetch(token, `/appStoreVersions/${version.id}/build`)).data;
  // --latest-build: swap in the newest VALID build (a rebuild of the same version).
  const latest = process.argv.includes('--latest-build')
    ? await latestValidBuild(token, appId, PLATFORM, version.attributes.versionString)
    : null;
  const swap = latest && build && latest.id !== build.id;
  if (swap) console.log(`replacing build ${build.attributes.version} with ${latest.attributes.version}`);
  if (!build || swap) {
    build = latest ?? (await latestValidBuild(token, appId, PLATFORM, version.attributes.versionString));
    if (build && !dryRun) {
      await ascFetch(token, `/appStoreVersions/${version.id}/relationships/build`, {
        method: 'PATCH',
        body: { data: { type: 'builds', id: build.id } },
      });
      console.log(`attached build ${build.attributes.version}`);
    }
  }
  console.log(
    `${PLATFORM} ${version.attributes.versionString} (${version.attributes.appStoreState}), ` +
      `build ${build ? build.attributes.version : 'none'}`,
  );
  if (!build) throw new Error(`No VALID ${PLATFORM} build for ${version.attributes.versionString} yet.`);
  if (dryRun) {
    console.log('Dry run: nothing submitted.');
    return;
  }

  // Reuse an open submission for this platform, or start one.
  const open = await ascListAll(
    token,
    `/reviewSubmissions?filter[app]=${appId}&filter[platform]=${PLATFORM}` +
      '&filter[state]=READY_FOR_REVIEW&limit=10',
  );
  let submission = open[0];
  if (!submission) {
    submission = (
      await ascFetch(token, '/reviewSubmissions', {
        method: 'POST',
        body: {
          data: {
            type: 'reviewSubmissions',
            attributes: { platform: PLATFORM },
            relationships: { app: { data: { type: 'apps', id: appId } } },
          },
        },
      })
    ).data;
  }
  const items = await ascListAll(token, `/reviewSubmissions/${submission.id}/items?limit=20`);
  if (items.length === 0) {
    await ascFetch(token, '/reviewSubmissionItems', {
      method: 'POST',
      body: {
        data: {
          type: 'reviewSubmissionItems',
          relationships: {
            reviewSubmission: { data: { type: 'reviewSubmissions', id: submission.id } },
            appStoreVersion: { data: { type: 'appStoreVersions', id: version.id } },
          },
        },
      },
    });
  }
  const done = await ascFetch(token, `/reviewSubmissions/${submission.id}`, {
    method: 'PATCH',
    body: { data: { type: 'reviewSubmissions', id: submission.id, attributes: { submitted: true } } },
  });
  console.log(`Submitted for review: ${done.data.attributes.state}`);
}

/** Newest VALID build uploaded under [versionString] for [platform]. */
async function latestValidBuild(token, appId, platform, versionString) {
  const builds = await ascListAll(
    token,
    `/builds?filter[app]=${appId}&filter[preReleaseVersion.platform]=${platform}` +
      `&filter[preReleaseVersion.version]=${encodeURIComponent(versionString)}` +
      '&filter[processingState]=VALID&sort=-uploadedDate&limit=5',
  );
  return builds.find((b) => !b.attributes?.expired) ?? null;
}

main().catch((e) => {
  console.error(String(e?.stack || e));
  process.exit(1);
});
