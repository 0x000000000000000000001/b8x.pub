const MASK64 = 0xffffffffffffffffn;
const P1 = 11400714785074694791n;
const P2 = 14029467366897019727n;
const P3 = 1609587929392839161n;
const P4 = 9650029242287828579n;
const P5 = 2870177450012600261n;

const rotl64 = (x, r) => ((x << r) | (x >> (64n - r))) & MASK64;
const round64 = (acc, input) => (rotl64((acc + ((input * P2) & MASK64)) & MASK64, 31n) * P1) & MASK64;
const mergeRound64 = (acc, val) => {
  val = round64(0n, val);
  acc ^= val;
  return ((acc * P1) + P4) & MASK64;
};

// Pure synchronous XXH64 (seed 0) fallback for --single-target js / standalone purjs.
export const _xxhash64 = (input) => {
  const buf = Buffer.from(input, "utf8");
  const len = buf.length;
  let i = 0;
  let h64;

  if (len >= 32) {
    let v1 = (P1 + P2) & MASK64;
    let v2 = P2;
    let v3 = 0n;
    let v4 = (-P1) & MASK64;
    const limit = len - 32;
    while (i <= limit) {
      v1 = round64(v1, buf.readBigUInt64LE(i)); i += 8;
      v2 = round64(v2, buf.readBigUInt64LE(i)); i += 8;
      v3 = round64(v3, buf.readBigUInt64LE(i)); i += 8;
      v4 = round64(v4, buf.readBigUInt64LE(i)); i += 8;
    }
    h64 = (rotl64(v1, 1n) + rotl64(v2, 7n) + rotl64(v3, 12n) + rotl64(v4, 18n)) & MASK64;
    h64 = mergeRound64(h64, v1);
    h64 = mergeRound64(h64, v2);
    h64 = mergeRound64(h64, v3);
    h64 = mergeRound64(h64, v4);
  } else {
    h64 = P5;
  }

  h64 = (h64 + BigInt(len)) & MASK64;

  while (i + 8 <= len) {
    const k1 = round64(0n, buf.readBigUInt64LE(i));
    h64 ^= k1;
    h64 = ((rotl64(h64, 27n) * P1) + P4) & MASK64;
    i += 8;
  }
  if (i + 4 <= len) {
    h64 ^= (BigInt(buf.readUInt32LE(i)) * P1) & MASK64;
    h64 = ((rotl64(h64, 23n) * P2) + P3) & MASK64;
    i += 4;
  }
  while (i < len) {
    h64 ^= (BigInt(buf[i]) * P5) & MASK64;
    h64 = (rotl64(h64, 11n) * P1) & MASK64;
    i += 1;
  }

  h64 ^= h64 >> 33n;
  h64 = (h64 * P2) & MASK64;
  h64 ^= h64 >> 29n;
  h64 = (h64 * P3) & MASK64;
  h64 ^= h64 >> 32n;

  return h64.toString(16);
};
