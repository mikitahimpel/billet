import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { generateKeyPairSync, verify } from "node:crypto";
import { mkdirSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, test } from "node:test";
import {
  DEVELOPMENT,
  nextBuild,
  normalizeSerial,
  pemBlocks,
  pemSerials,
  token,
  toRevoke,
  whatToTestRequest,
} from "./asc.ts";

const here = new URL(".", import.meta.url).pathname;
const onMac = process.platform === "darwin";

const cert = (id: string, certificateType: string, serialNumber: string) => ({
  id,
  attributes: { certificateType, serialNumber, name: id },
});

describe("token", () => {
  test("is an ES256 JWT that App Store Connect can verify", () => {
    const { privateKey, publicKey } = generateKeyPairSync("ec", { namedCurve: "P-256" });
    const pem = privateKey.export({ type: "pkcs8", format: "pem" }).toString();
    const jwt = token("KEY", "ISSUER", pem, 1_000);
    const [header, claims, signature] = jwt.split(".");
    const decode = (part: string) => JSON.parse(Buffer.from(part!, "base64url").toString());
    assert.deepEqual(decode(header!), { alg: "ES256", kid: "KEY", typ: "JWT" });
    assert.deepEqual(decode(claims!), {
      iss: "ISSUER",
      iat: 1_000,
      exp: 1_900,
      aud: "appstoreconnect-v1",
    });
    const signed = Buffer.from(`${header}.${claims}`);
    const raw = Buffer.from(signature!, "base64url");
    assert.equal(raw.length, 64);
    assert.ok(verify("sha256", signed, { key: publicKey, dsaEncoding: "ieee-p1363" }, raw));
  });
});

describe("next build", () => {
  const builds = ["17", "15", "beta"].map((version, index) => ({
    id: String(index),
    attributes: { version },
  }));

  test("is one above the highest numbered build", () => {
    assert.equal(nextBuild(builds, 16), 18);
  });

  test("is never below the floor", () => {
    assert.equal(nextBuild(builds, 30), 30);
    assert.equal(nextBuild([], 16), 16);
  });
});

describe("serials", () => {
  test("compare without case, separators or leading zeros", () => {
    assert.equal(normalizeSerial("0a:1B:2c"), "A1B2C");
    assert.equal(normalizeSerial(" 00ff\n"), "FF");
    assert.equal(normalizeSerial("000"), "0");
  });

  test("of a keychain's PEMs match App Store Connect's", () => {
    const dir = mkdtempSync(join(tmpdir(), "asc-"));
    try {
      const key = join(dir, "k.pem");
      const pem = join(dir, "c.pem");
      execFileSync(
        "openssl",
        [
          "req",
          "-x509",
          "-newkey",
          "ec",
          "-pkeyopt",
          "ec_paramgen_curve:P-256",
          "-nodes",
          "-keyout",
          key,
          "-out",
          pem,
          "-subj",
          "/CN=test",
          "-days",
          "1",
          "-set_serial",
          "0x0ABCDEF0123",
        ],
        { stdio: "ignore" },
      );
      const text = readFileSync(pem, "utf8");
      const two = `${text}\nnoise\n${text}`;
      assert.equal(pemBlocks(two).length, 2);
      assert.deepEqual(pemSerials(two), new Set(["ABCDEF0123"]));
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });
});

describe("certificates to revoke", () => {
  const certificates = [
    cert("dev", "DEVELOPMENT", "0ABC"),
    cert("ios-dev", "IOS_DEVELOPMENT", "DEF"),
    cert("dist", "DISTRIBUTION", "ABC"),
    cert("ios-dist", "IOS_DISTRIBUTION", "DEF"),
    cert("other-dev", "DEVELOPMENT", "123"),
  ];

  test("are only the run's development certificates", () => {
    const ids = toRevoke(certificates, new Set(["ABC", "DEF"])).map((c) => c.id);
    assert.deepEqual(ids, ["dev", "ios-dev"]);
  });

  test("never include a distribution certificate", () => {
    const every = new Set(certificates.map((c) => normalizeSerial(c.attributes.serialNumber)));
    for (const c of toRevoke(certificates, every)) {
      assert.ok(DEVELOPMENT.has(c.attributes.certificateType ?? ""));
    }
  });

  test("are none for an empty keychain", () => {
    assert.deepEqual(toRevoke(certificates, new Set()), []);
  });
});

describe("what to test", () => {
  const note = "Labs build: do not submit for review";

  test("replaces an existing English note", () => {
    const localizations = [
      { id: "de", attributes: { locale: "de-DE" } },
      { id: "en", attributes: { locale: "en-US", whatsNew: "old" } },
    ];
    const request = whatToTestRequest("b1", localizations, note);
    assert.equal(request.method, "PATCH");
    assert.equal(request.path, "betaBuildLocalizations/en");
    assert.deepEqual((request.body as any).data.attributes, { whatsNew: note });
  });

  test("adds a note to a build without one", () => {
    const request = whatToTestRequest("b1", [], note);
    assert.equal(request.method, "POST");
    assert.equal(request.path, "betaBuildLocalizations");
    const { data } = request.body as any;
    assert.deepEqual(data.attributes, { locale: "en-US", whatsNew: note });
    assert.deepEqual(data.relationships.build.data, { type: "builds", id: "b1" });
  });
});

// check-archive.sh's errors that mention `about`, for a fake archive whose app has only `info` in
// its Info.plist; the other checks fail there and are ignored.
function checkArchiveErrors(
  info: Record<string, string>,
  env: Record<string, string>,
  about: string,
) {
  const dir = mkdtempSync(join(tmpdir(), "archive-"));
  try {
    const app = join(dir, "a.xcarchive", "Products", "Applications", "Billet.app");
    mkdirSync(app, { recursive: true });
    const plist = join(app, "Info.plist");
    execFileSync("plutil", ["-create", "xml1", plist]);
    for (const [key, value] of Object.entries(info)) {
      execFileSync("plutil", ["-insert", key, "-string", value, plist]);
    }
    const runEnv = { ...process.env };
    for (const name of ["EXPECT_LABS", "EXPECT_PAYMENTS", "API_HOST"]) delete runEnv[name];
    const run = spawnSync(join(here, "check-archive.sh"), [join(dir, "a.xcarchive"), "1"], {
      env: { ...runEnv, ...env },
      encoding: "utf8",
    });
    return run.stdout
      .split("\n")
      .filter((line) => line.startsWith("::error::") && line.includes(about));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

describe("check-archive.sh", { skip: !onMac && "PlistBuddy and codesign are macOS tools" }, () => {
  const labs = (inApp: string, expect?: string) =>
    checkArchiveErrors({ BilletLabs: inApp }, expect ? { EXPECT_LABS: expect } : {}, "Labs");
  const store = (inApp: string, expect?: string) =>
    checkArchiveErrors(
      { BilletPayments: inApp },
      expect ? { EXPECT_PAYMENTS: expect } : {},
      "store",
    );
  const devHost = "ourio-api-dev.example.workers.dev";
  const host = (inApp?: string, expected?: string) =>
    checkArchiveErrors(
      inApp ? { BilletAPIHost: inApp } : {},
      expected ? { API_HOST: expected } : {},
      "API_HOST",
    );

  test("review builds have no Labs", () => {
    assert.equal(labs("NO").length, 0);
    assert.equal(labs("YES").length, 1);
  });

  test("Labs builds have Labs", () => {
    assert.equal(labs("YES", "YES").length, 0);
    assert.equal(labs("NO", "YES").length, 1);
  });

  test("an unknown Labs expectation fails", () => {
    assert.equal(labs("NO", "maybe").length, 1);
  });

  test("builds sell nothing unless asked", () => {
    assert.equal(store("none").length, 0);
    assert.equal(store("storekit").length, 1);
  });

  test("storekit builds carry StoreKit", () => {
    assert.equal(store("storekit", "storekit").length, 0);
    assert.equal(store("none", "storekit").length, 1);
  });

  test("the mock store never passes", () => {
    assert.equal(store("mock").length, 1);
    assert.equal(store("mock", "mock").length, 1);
  });

  test("the app carries the expected host", () => {
    assert.equal(host(devHost, devHost).length, 0);
    assert.deepEqual(host(devHost), ["::error::API_HOST is not set"]);
    assert.equal(host("ourio-api.example.workers.dev", devHost).length, 1);
    assert.equal(host(undefined, devHost).length, 1);
  });
});
