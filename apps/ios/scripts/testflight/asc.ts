// App Store Connect lookups for the TestFlight workflow, with Node's standard library only.
//
//   asc.ts next-build --floor N          the larger of N and one above the app's highest build
//   asc.ts state --build N [--wait S]    "build N: <processing state>", waiting up to S seconds
//                                        for the build to appear and leave PROCESSING
//   asc.ts revoke-run-certificates --keychain PATH
//                                        revokes the development certificates in that keychain
//   asc.ts certificates                  the team's certificates: type, serial, expiry, name
//   asc.ts what-to-test --build N --text T
//                                        sets build N's TestFlight "What to test" note (en-US)
//
// The key comes from ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH (the .p8 file); the app from
// BUNDLE_ID (default com.ourio.app). Nothing secret is printed.
import { execFileSync } from "node:child_process";
import { X509Certificate, createPrivateKey, sign } from "node:crypto";
import { readFileSync } from "node:fs";
import { parseArgs } from "node:util";

const API = "https://api.appstoreconnect.apple.com/v1";
const TOKEN_LIFETIME_SECONDS = 15 * 60;
const STATE_POLL_MS = 30_000;

// Distribution certificates sign what testers and the App Store install: never revoked here.
export const DEVELOPMENT = new Set(["DEVELOPMENT", "IOS_DEVELOPMENT", "MAC_APP_DEVELOPMENT"]);

type Resource = { id: string; attributes: Record<string, string | undefined> };
type Request = { method: "PATCH" | "POST"; path: string; body: unknown };

const fail = (message: string): never => {
  console.error(`asc.ts: ${message}`);
  process.exit(1);
};

const base64url = (data: string | Buffer) => Buffer.from(data).toString("base64url");

export function token(keyId: string, issuer: string, keyPem: string, now = Date.now() / 1000) {
  const issuedAt = Math.floor(now);
  const header = { alg: "ES256", kid: keyId, typ: "JWT" };
  const claims = {
    iss: issuer,
    iat: issuedAt,
    exp: issuedAt + TOKEN_LIFETIME_SECONDS,
    aud: "appstoreconnect-v1",
  };
  const input = `${base64url(JSON.stringify(header))}.${base64url(JSON.stringify(claims))}`;
  const key = createPrivateKey(keyPem);
  const signature = sign("sha256", Buffer.from(input), { key, dsaEncoding: "ieee-p1363" });
  return `${input}.${base64url(signature)}`;
}

class Client {
  private readonly keyId: string;
  private readonly issuer: string;
  private readonly keyPem: string;

  constructor(env: NodeJS.ProcessEnv) {
    const names = ["ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_PATH"] as const;
    const missing = names.filter((name) => !env[name]);
    if (missing.length > 0) fail(`${missing.join(", ")} not set`);
    this.keyId = env.ASC_KEY_ID!;
    this.issuer = env.ASC_ISSUER_ID!;
    this.keyPem = readFileSync(env.ASC_KEY_PATH!, "utf8");
  }

  get(path: string, query: Record<string, string>) {
    return this.call("GET", `${path}?${new URLSearchParams(query)}`);
  }

  async call(method: string, path: string, body?: unknown): Promise<{ data?: unknown }> {
    const init: RequestInit = {
      method,
      headers: { Authorization: `Bearer ${token(this.keyId, this.issuer, this.keyPem)}` },
      signal: AbortSignal.timeout(60_000),
    };
    if (body !== undefined) {
      init.headers = { ...init.headers, "Content-Type": "application/json" };
      init.body = JSON.stringify(body);
    }
    const response = await fetch(`${API}/${path}`, init);
    const text = await response.text();
    if (!response.ok) {
      const detail = JSON.parse(text || "{}")?.errors?.[0];
      const reason = detail ? `${detail.title ?? ""}: ${detail.detail ?? ""}` : response.statusText;
      fail(`App Store Connect said ${response.status} for /${path}: ${reason}`);
    }
    return text ? JSON.parse(text) : {};
  }

  async list(path: string, query: Record<string, string>) {
    return ((await this.get(path, query)).data ?? []) as Resource[];
  }

  async appId(bundleId: string) {
    const apps = await this.list("apps", {
      "filter[bundleId]": bundleId,
      "fields[apps]": "bundleId",
    });
    return apps[0]?.id ?? fail(`no app with bundle ID ${bundleId} in App Store Connect`);
  }

  builds(app: string, version?: string) {
    const query: Record<string, string> = {
      "filter[app]": app,
      "fields[builds]": "version,processingState",
      limit: "200",
    };
    if (version === undefined) query.sort = "-uploadedDate";
    else query["filter[version]"] = version;
    return this.list("builds", query);
  }

  certificates(filters: Record<string, string> = {}) {
    const query: Record<string, string> = {
      "fields[certificates]": "certificateType,serialNumber,name,displayName,expirationDate",
      limit: "200",
    };
    for (const [name, value] of Object.entries(filters)) query[`filter[${name}]`] = value;
    return this.list("certificates", query);
  }
}

export function nextBuild(builds: Resource[], floor: number) {
  const numbers = builds
    .map((build) => build.attributes.version ?? "")
    .filter((version) => /^\d+$/.test(version))
    .map((version) => Number(version) + 1);
  return Math.max(floor, ...numbers);
}

async function state(client: Client, app: string, build: number, waitSeconds: number) {
  const deadline = Date.now() + waitSeconds * 1000;
  let last = "NOT_FOUND";
  while (true) {
    const [found] = await client.builds(app, String(build));
    if (found) {
      last = found.attributes.processingState ?? last;
      if (last !== "PROCESSING") return last;
    }
    if (Date.now() >= deadline) return last;
    await new Promise((resolve) => setTimeout(resolve, STATE_POLL_MS));
  }
}

// App Store Connect and X509Certificate both write serials as hex, but with different case,
// separators and leading zeros.
export const normalizeSerial = (serial: string) =>
  serial
    .toUpperCase()
    .replace(/[^0-9A-F]/g, "")
    .replace(/^0+/, "") || "0";

export const pemBlocks = (text: string) =>
  text.match(/-----BEGIN CERTIFICATE-----[\s\S]+?-----END CERTIFICATE-----/g) ?? [];

export const pemSerials = (pems: string) =>
  new Set(pemBlocks(pems).map((pem) => normalizeSerial(new X509Certificate(pem).serialNumber)));

export const toRevoke = (certificates: Resource[], serials: Set<string>) =>
  certificates.filter(
    (certificate) =>
      DEVELOPMENT.has(certificate.attributes.certificateType ?? "") &&
      serials.has(normalizeSerial(certificate.attributes.serialNumber ?? "")),
  );

async function revokeRunCertificates(client: Client, keychain: string) {
  const pems = execFileSync("security", ["find-certificate", "-a", "-p", keychain], {
    encoding: "utf8",
  });
  const serials = pemSerials(pems);
  const found: Resource[] = [];
  for (const serial of [...serials].sort()) {
    found.push(...(await client.certificates({ serialNumber: serial })));
  }
  const revoked: string[] = [];
  for (const certificate of toRevoke(found, serials)) {
    await client.call("DELETE", `certificates/${certificate.id}`);
    const { certificateType, name, serialNumber } = certificate.attributes;
    revoked.push(`${certificateType} ${name ?? ""} ${serialNumber}`);
  }
  return revoked;
}

// A PATCH of the build's localization for `locale`, or a POST of a new one.
export function whatToTestRequest(
  buildId: string,
  localizations: Resource[],
  text: string,
  locale = "en-US",
): Request {
  const existing = localizations.find((localization) => localization.attributes.locale === locale);
  if (existing) {
    return {
      method: "PATCH",
      path: `betaBuildLocalizations/${existing.id}`,
      body: {
        data: { type: "betaBuildLocalizations", id: existing.id, attributes: { whatsNew: text } },
      },
    };
  }
  return {
    method: "POST",
    path: "betaBuildLocalizations",
    body: {
      data: {
        type: "betaBuildLocalizations",
        attributes: { locale, whatsNew: text },
        relationships: { build: { data: { type: "builds", id: buildId } } },
      },
    },
  };
}

async function whatToTest(client: Client, app: string, build: number, text: string) {
  const [found] = await client.builds(app, String(build));
  if (!found) fail(`no build ${build} in App Store Connect`);
  const localizations = await client.list(`builds/${found!.id}/betaBuildLocalizations`, {
    limit: "50",
  });
  const request = whatToTestRequest(found!.id, localizations, text);
  await client.call(request.method, request.path, request.body);
}

const wholeNumber = (value: string | undefined, name: string) => {
  if (value === undefined || !/^\d+$/.test(value)) fail(`--${name} must be a whole number`);
  return Number(value);
};

async function main() {
  const { positionals, values } = parseArgs({
    allowPositionals: true,
    options: {
      floor: { type: "string" },
      build: { type: "string" },
      wait: { type: "string", default: "0" },
      keychain: { type: "string" },
      text: { type: "string" },
    },
  });
  const command = positionals[0];
  const client = new Client(process.env);

  if (command === "revoke-run-certificates") {
    const keychain = values.keychain ?? fail("--keychain is required");
    const revoked = await revokeRunCertificates(client, keychain);
    const lines = revoked.map((line) => `revoked ${line}`);
    console.log(lines.join("\n") || "no development certificate in the run's keychain");
    return;
  }
  if (command === "certificates") {
    for (const { attributes } of await client.certificates()) {
      const expiry = (attributes.expirationDate ?? "").slice(0, 10);
      console.log(
        attributes.certificateType,
        attributes.serialNumber,
        expiry,
        attributes.name ?? "",
      );
    }
    return;
  }

  const app = await client.appId(process.env.BUNDLE_ID ?? "com.ourio.app");
  if (command === "next-build") {
    console.log(nextBuild(await client.builds(app), wholeNumber(values.floor, "floor")));
  } else if (command === "state") {
    const build = wholeNumber(values.build, "build");
    console.log(
      `build ${build}: ${await state(client, app, build, wholeNumber(values.wait, "wait"))}`,
    );
  } else if (command === "what-to-test") {
    const build = wholeNumber(values.build, "build");
    await whatToTest(client, app, build, values.text ?? fail("--text is required"));
    console.log(`build ${build}: What to test set`);
  } else {
    fail("usage: asc.ts next-build|state|revoke-run-certificates|certificates|what-to-test");
  }
}

if (import.meta.main) await main();
