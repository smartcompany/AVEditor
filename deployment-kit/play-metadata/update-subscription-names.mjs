#!/usr/bin/env node
/**
 * Google Play subscription names: replaces the app's old name in every
 * listing. Touches `listings` only — never prices, base plans or product ids.
 *
 *   node update-subscription-names.mjs --dry-run
 *   node update-subscription-names.mjs
 */
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createAndroidPublisher, requirePlayEnv } from './lib/play.mjs';

const OLD = 'EasyClip';
const NEW = 'EasyCut';
const dryRun = process.argv.includes('--dry-run');

const { jsonPath, packageName } = requirePlayEnv(
  path.dirname(fileURLToPath(import.meta.url)),
);
const { subscriptions: api } = (await createAndroidPublisher(jsonPath))
  .monetization;

const { data } = await api.list({ packageName, pageSize: 50 });
for (const sub of data.subscriptions ?? []) {
  const plans = (sub.basePlans ?? []).map((b) => `${b.basePlanId}:${b.state}`);
  console.log(`\n=== ${sub.productId} (${plans.join(', ')})`);
  const rename = (text) => text?.replaceAll(OLD, NEW);
  const listings = (sub.listings ?? []).map((l) => ({
    ...l,
    title: rename(l.title),
    ...(l.description && { description: rename(l.description) }),
    ...(l.benefits && { benefits: l.benefits.map(rename) }),
  }));
  listings.forEach((l, i) => {
    const before = sub.listings[i].title;
    console.log(`  ${l.languageCode}: ${before}${before === l.title ? '' : ` → ${l.title}`}`);
  });
  if (JSON.stringify(listings) === JSON.stringify(sub.listings)) {
    console.log('  unchanged');
    continue;
  }
  if (dryRun) continue;
  await api.patch({
    packageName,
    productId: sub.productId,
    updateMask: 'listings',
    'regionsVersion.version': '2026/01',
    requestBody: { packageName, productId: sub.productId, listings },
  });
  console.log('  ✓ updated');
}
if (dryRun) console.log('\ndry run: nothing sent');
