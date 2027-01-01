import assert from "node:assert/strict";
import { X509Certificate, createPrivateKey } from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { prepareCertificates } from "../portable-certs.mjs";

test("portable startup reuses a private per-user CA and renews a valid LAN certificate", t => {
  const base = fs.mkdtempSync(path.join(os.tmpdir(), "runner-test-"));
  t.after(() => fs.rmSync(base, { recursive: true, force: true }));
  function boot(user) {
    const dir = prepareCertificates(path.join(base, user));
    const read = file => fs.readFileSync(path.join(dir, file));
    const ca = new X509Certificate(read("red-light-runner-ca.pem"));
    const leaf = new X509Certificate(read("server-cert.pem"));
    assert.deepEqual(ca.raw, read("red-light-runner-ca.cer"));
    assert.ok(ca.ca && !leaf.ca);
    assert.ok(leaf.verify(ca.publicKey));
    assert.ok(leaf.checkPrivateKey(createPrivateKey(read("server-key.pem"))));
    assert.equal(leaf.checkIP("127.0.0.1"), "127.0.0.1");
    for (const nic of Object.values(os.networkInterfaces()).flat()) {
      if (nic?.family === "IPv4" && !nic.internal) assert.equal(leaf.checkIP(nic.address), nic.address);
    }
    return { ca: ca.fingerprint256, serial: leaf.serialNumber };
  }
  const first = boot("体验 1");
  const next = boot("体验 1");
  assert.equal(first.ca, next.ca);
  assert.notEqual(first.serial, next.serial);
  assert.notEqual(first.ca, boot("体验 2").ca);
});
