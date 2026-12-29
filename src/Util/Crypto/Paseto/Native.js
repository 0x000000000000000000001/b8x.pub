import crypto from 'crypto';

const HEADER = Buffer.from('v3.local.', 'ascii');
const ENC_INFO = Buffer.from('paseto-encryption-key', 'ascii');
const AUTH_INFO = Buffer.from('paseto-auth-key-for-aead', 'ascii');
const EMPTY = Buffer.alloc(0);

const le64 = (n) => {
  const b = Buffer.alloc(8);
  b.writeBigUInt64LE(BigInt(n));
  return b;
};

const pae = (pieces) => {
  const parts = [le64(pieces.length)];
  for (const p of pieces) {
    parts.push(le64(p.length), p);
  }
  return Buffer.concat(parts);
};

const decodeKey = (keyHex) => {
  if (typeof keyHex !== 'string' || keyHex.length !== 64 || !/^[0-9a-fA-F]{64}$/.test(keyHex)) {
    throw new Error('Paseto V3 local key must be exactly 32 bytes (64 hex characters)');
  }
  return Buffer.from(keyHex, 'hex');
};

const computeExpIso = (expiresIn) => {
  const m = /^(\d+)([hdms])$/.exec(expiresIn);
  if (!m) return null;
  const val = Number(m[1]);
  const mult = m[2] === 'h' ? 3600_000 : m[2] === 'd' ? 86_400_000 : m[2] === 'm' ? 60_000 : 1000;
  return new Date(Date.now() + val * mult).toISOString();
};

export const encryptV3LocalJson = (keyHex) => (payloadJson) => (expiresIn) => () => {
  try {
    const key = decodeKey(keyHex);
    const claims = JSON.parse(payloadJson);
    if (!claims || typeof claims !== 'object' || Array.isArray(claims)) {
      throw new Error('Paseto payload must be a JSON object');
    }
    const nowIso = new Date().toISOString();
    const outClaims = { ...claims, iat: claims.iat ?? nowIso };
    const expIso = computeExpIso(expiresIn);
    if (expIso !== null) outClaims.exp = expIso;

    const plaintext = Buffer.from(JSON.stringify(outClaims), 'utf8');
    const n = crypto.randomBytes(32);
    const tmp = Buffer.from(crypto.hkdfSync('sha384', key, EMPTY, Buffer.concat([ENC_INFO, n]), 48));
    const ek = tmp.subarray(0, 32);
    const n2 = tmp.subarray(32, 48);
    const ak = Buffer.from(crypto.hkdfSync('sha384', key, EMPTY, Buffer.concat([AUTH_INFO, n]), 48));

    const cipher = crypto.createCipheriv('aes-256-ctr', ek, n2);
    const c = Buffer.concat([cipher.update(plaintext), cipher.final()]);
    const preAuth = pae([HEADER, n, c, EMPTY, EMPTY]);
    const t = crypto.createHmac('sha384', ak).update(preAuth).digest();
    const token = 'v3.local.' + Buffer.concat([n, c, t]).toString('base64url');
    return 'OK:' + token;
  } catch (e) {
    return 'ERR:' + (e && e.message ? e.message : String(e));
  }
};

export const decryptV3LocalJson = (keyHex) => (token) => () => {
  try {
    const key = decodeKey(keyHex);
    if (typeof token !== 'string' || !token.startsWith('v3.local.')) {
      throw new Error('Invalid Paseto v3.local token');
    }
    const parts = token.split('.');
    if (parts.length !== 3 && parts.length !== 4) {
      throw new Error('Invalid Paseto v3.local token format');
    }
    const raw = Buffer.from(parts[2], 'base64url');
    if (raw.length < 80) {
      throw new Error('Paseto v3.local token too short');
    }
    const footer = parts.length === 4 ? Buffer.from(parts[3], 'base64url') : EMPTY;
    const n = raw.subarray(0, 32);
    const t = raw.subarray(raw.length - 48);
    const c = raw.subarray(32, raw.length - 48);

    const tmp = Buffer.from(crypto.hkdfSync('sha384', key, EMPTY, Buffer.concat([ENC_INFO, n]), 48));
    const ek = tmp.subarray(0, 32);
    const n2 = tmp.subarray(32, 48);
    const ak = Buffer.from(crypto.hkdfSync('sha384', key, EMPTY, Buffer.concat([AUTH_INFO, n]), 48));

    const preAuth = pae([HEADER, n, c, footer, EMPTY]);
    const t2 = crypto.createHmac('sha384', ak).update(preAuth).digest();
    if (!crypto.timingSafeEqual(t, t2)) {
      throw new Error('Invalid Paseto v3.local authentication tag');
    }

    const decipher = crypto.createDecipheriv('aes-256-ctr', ek, n2);
    const plaintext = Buffer.concat([decipher.update(c), decipher.final()]).toString('utf8');
    const claims = JSON.parse(plaintext);
    if (claims && typeof claims.exp === 'string') {
      const expMs = Date.parse(claims.exp);
      if (Number.isNaN(expMs) || Date.now() > expMs) {
        throw new Error('Paseto token expired');
      }
    }
    return 'OK:' + JSON.stringify(claims);
  } catch (e) {
    return 'ERR:' + (e && e.message ? e.message : String(e));
  }
};

