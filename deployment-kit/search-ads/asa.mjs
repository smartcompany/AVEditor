#!/usr/bin/env node
/**
 * Apple Search Ads (Advanced) read-only reports for EasyClip.
 *
 * Credentials live outside the repo in ~/.config/apple-search-ads/:
 *   config.json      { clientId, teamId, keyId }
 *   private-key.pem  EC P-256 key whose public half is on the API user
 *
 * Usage:
 *   node asa.mjs orgs                         # accounts (orgId) the key can read
 *   node asa.mjs campaigns                    # campaigns with status / budget
 *   node asa.mjs report [days] [name]         # campaign + ad group + keyword +
 *                                             # search term totals, JSON to stdout
 * `name` filters campaigns by substring (default "EasyClip KR").
 */
import { createPrivateKey, sign } from "node:crypto";
import { readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

const DIR = join(homedir(), ".config/apple-search-ads");
const cfg = JSON.parse(readFileSync(join(DIR, "config.json"), "utf8"));
const key = createPrivateKey(readFileSync(join(DIR, "private-key.pem")));
const API = "https://api.searchads.apple.com/api/v5";

const b64 = (v) => Buffer.from(typeof v === "string" ? v : JSON.stringify(v)).toString("base64url");

function clientSecret() {
  const now = Math.floor(Date.now() / 1000);
  const head = b64({ alg: "ES256", kid: cfg.keyId });
  const body = b64({
    sub: cfg.clientId,
    iss: cfg.teamId,
    aud: "https://appleid.apple.com",
    iat: now,
    exp: now + 60 * 60,
  });
  const sig = sign("sha256", Buffer.from(`${head}.${body}`), { key, dsaEncoding: "ieee-p1363" });
  return `${head}.${body}.${sig.toString("base64url")}`;
}

async function accessToken() {
  const qs = new URLSearchParams({
    grant_type: "client_credentials",
    client_id: cfg.clientId,
    client_secret: clientSecret(),
    scope: "searchadsorg",
  });
  const res = await fetch(`https://appleid.apple.com/auth/oauth2/token?${qs}`, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
  });
  const json = await res.json();
  if (!res.ok) throw new Error(`token ${res.status}: ${JSON.stringify(json)}`);
  return json.access_token;
}

let token;
let orgId = cfg.orgId;

async function call(path, { method = "GET", body } = {}) {
  token ??= await accessToken();
  const res = await fetch(`${API}${path}`, {
    method,
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
      ...(orgId ? { "X-AP-Context": `orgId=${orgId}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  let json;
  try {
    json = JSON.parse(text);
  } catch {
    json = { raw: text };
  }
  if (!res.ok) throw new Error(`${method} ${path} ${res.status}: ${text.slice(0, 500)}`);
  return json;
}

async function ensureOrg() {
  if (orgId) return;
  const acls = await call("/acls");
  const first = acls.data?.[0];
  if (!first) throw new Error("no accessible org");
  orgId = first.orgId;
}

const day = (d) => d.toISOString().slice(0, 10);

function reportBody(days, extra = {}) {
  const end = new Date();
  const start = new Date(end.getTime() - (days - 1) * 86_400_000);
  return {
    startTime: day(start),
    endTime: day(end),
    selector: {
      orderBy: [{ field: "localSpend", sortOrder: "DESCENDING" }],
      pagination: { offset: 0, limit: 1000 },
    },
    timeZone: "ORTZ",
    returnRowTotals: true,
    returnRecordsWithNoMetrics: true,
    returnGrandTotals: true,
    ...extra,
  };
}

/** Flatten report rows: metadata + total metrics. */
function rows(report) {
  const r = report?.data?.reportingDataResponse;
  return (r?.row ?? []).map((row) => ({ ...row.metadata, ...row.total }));
}

const [cmd = "report", a1, a2] = process.argv.slice(2);

try {
  if (cmd === "orgs") {
    console.log(JSON.stringify((await call("/acls")).data, null, 2));
  } else if (cmd === "campaigns") {
    await ensureOrg();
    console.log(JSON.stringify((await call("/campaigns?limit=100")).data, null, 2));
  } else if (cmd === "report") {
    const days = Math.max(1, Number(a1) || 7);
    const name = (a2 ?? "EasyClip KR").toLowerCase();
    await ensureOrg();
    const campaigns = (await call("/campaigns?limit=100")).data.filter((c) =>
      c.name.toLowerCase().includes(name),
    );
    const out = { orgId, days, campaigns: [] };
    for (const c of campaigns) {
      const id = c.id;
      const groups = (await call(`/campaigns/${id}/adgroups?limit=100`)).data.map((g) => ({
        id: g.id,
        name: g.name,
        status: g.status,
        servingStatus: g.servingStatus,
        defaultBid: g.defaultBidAmount,
        cpaGoal: g.cpaGoal,
        searchMatch: g.automatedKeywordsOptIn,
        ageGender: g.targetingDimensions?.age ?? null,
      }));
      const daily = await call(`/reports/campaigns/${id}/adgroups`, {
        method: "POST",
        body: reportBody(days, { granularity: "DAILY", returnRowTotals: false, returnGrandTotals: false }),
      }).catch((e) => ({ error: String(e) }));
      const adgroups = await call(`/reports/campaigns/${id}/adgroups`, {
        method: "POST",
        body: reportBody(days),
      }).catch((e) => ({ error: String(e) }));
      const keywords = await call(`/reports/campaigns/${id}/keywords`, {
        method: "POST",
        body: reportBody(days),
      }).catch((e) => ({ error: String(e) }));
      const terms = await call(`/reports/campaigns/${id}/searchterms`, {
        method: "POST",
        // Search terms only come with metrics.
        body: reportBody(days, { returnRecordsWithNoMetrics: false }),
      }).catch((e) => ({ error: String(e) }));
      out.campaigns.push({
        id,
        name: c.name,
        status: c.status,
        servingStatus: c.servingStatus,
        dailyBudget: c.dailyBudgetAmount,
        // MAX_CONVERSIONS bids automatically toward targetCpa; ad group and
        // keyword bids then read 0, which does not mean "no bid".
        biddingStrategy: c.biddingStrategy,
        targetCpa: c.targetCpa,
        startTime: c.startTime, // UTC
        endTime: c.endTime, // UTC
        countries: c.countriesOrRegions,
        groupSettings: groups,
        adgroups: adgroups.error ?? rows(adgroups),
        adgroupsDaily: daily.error ?? daily.data?.reportingDataResponse?.row ?? [],
        keywords: keywords.error ?? rows(keywords),
        searchTerms: terms.error ?? rows(terms),
        grandTotals: adgroups.data?.reportingDataResponse?.grandTotals?.total ?? null,
      });
    }
    console.log(JSON.stringify(out, null, 2));
  } else {
    console.error("usage: node asa.mjs orgs | campaigns | report [days] [name]");
    process.exit(2);
  }
} catch (e) {
  console.error(String(e));
  process.exit(1);
}
