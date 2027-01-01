import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import forge from "node-forge";

const { pki } = forge;

function newKey() {
  const { privateKey } = crypto.generateKeyPairSync("rsa", { modulusLength: 2048 });
  return pki.privateKeyFromPem(privateKey.export({ type: "pkcs1", format: "pem" }));
}

function issue(key, ca, addresses) {
  const cert = pki.createCertificate();
  cert.publicKey = pki.setRsaPublicKey(key.n, key.e);
  cert.serialNumber = "01" + crypto.randomBytes(16).toString("hex");
  cert.validity.notBefore = new Date(Date.now() - 86400000);
  cert.validity.notAfter = new Date(Date.now() + (ca ? 90 : 1825) * 86400000);
  cert.setSubject([{ name: "commonName", value: ca ? "localhost" : "Red Light Runner Local CA " + cert.serialNumber.slice(-8) }]);
  cert.setIssuer(ca ? ca.cert.subject.attributes : cert.subject.attributes);
  cert.setExtensions(ca ? [
    { name: "basicConstraints", cA: false, critical: true },
    { name: "keyUsage", digitalSignature: true, keyEncipherment: true, critical: true },
    { name: "extKeyUsage", serverAuth: true },
    { name: "subjectAltName", altNames: [
      { type: 2, value: "localhost" },
      ...addresses.map(ip => ({ type: 7, ip })),
    ] },
    { name: "subjectKeyIdentifier" },
    { name: "authorityKeyIdentifier", keyIdentifier: ca.cert.generateSubjectKeyIdentifier().getBytes() },
  ] : [
    { name: "basicConstraints", critical: true, cA: true, pathLenConstraint: 0 },
    { name: "keyUsage", keyCertSign: true, cRLSign: true, critical: true },
    { name: "subjectKeyIdentifier" },
  ]);
  cert.sign(ca ? ca.key : key, forge.md.sha256.create());
  return cert;
}

// Only the installed game uses this user-specific directory. Never ship these files.
export function prepareCertificates(dir) {
  if (!dir || !path.isAbsolute(dir)) throw new Error("Expected a local user data directory");
  fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
  const file = name => path.join(dir, name);
  const save = (name, bytes) => {
    const tmp = file(name + "." + process.pid + ".tmp");
    fs.writeFileSync(tmp, bytes, { mode: 0o600 });
    fs.renameSync(tmp, file(name));
  };
  const read = name => fs.readFileSync(file(name), "utf8");
  const caName = "red-light-runner-ca.pem";
  let ca;
  if (fs.existsSync(file(caName)) && fs.existsSync(file("ca-key.pem"))) {
    const cert = pki.certificateFromPem(read(caName));
    const key = pki.privateKeyFromPem(read("ca-key.pem"));
    if (cert.validity.notAfter.getTime() > Date.now() + 91 * 86400000 &&
        cert.publicKey.n.equals(key.n)) ca = { cert, key };
  }
  if (!ca) {
    const key = newKey();
    ca = { key, cert: issue(key) };
    save("ca-key.pem", pki.privateKeyToPem(key));
    save(caName, pki.certificateToPem(ca.cert));
  }
  save("red-light-runner-ca.cer", Buffer.from(forge.asn1.toDer(pki.certificateToAsn1(ca.cert)).getBytes(), "binary"));
  // Reissue the leaf on startup so changing Wi-Fi does not require a new CA on phones.
  const addresses = new Set(["127.0.0.1"]);
  for (const nic of Object.values(os.networkInterfaces()).flat()) {
    if (nic?.family === "IPv4" && !nic.internal) addresses.add(nic.address);
  }
  const key = newKey();
  const cert = issue(key, ca, [...addresses]);
  save("server-key.pem", pki.privateKeyToPem(key));
  save("server-cert.pem", pki.certificateToPem(cert));
  return dir;
}
